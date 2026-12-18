#!/usr/bin/env python3
# Weekly backup run. Dumps the router VM to pve1's own disk, wakes pve2 (PBS lives there),
# runs backup.sh on every node and receives the stage each streams back into
# /root/backups/<node>/ (backup_lib's stage_collect; src/nodes/pve1/collect_stage.sh does one
# node outside the weekly run), sends /root/backups to PBS as host backups, has pve2 prune and
# garbage-collect PBS, installs the renewed ACME certs on the hosts (acme_transfer.sh), then
# powers pve2 back off if it was off to begin with. The steps themselves are in
# backup_steps.sh; this runs them in order, each under STEP_TIMEOUT, writes each one's success
# metric as it finishes, and posts a one-line ntfy summary however the run ends.
# --skip-next makes the next timer-started run do nothing but clear the skip; a run started by
# hand (pve1's backup_now) still runs. Standard library only.
# Usage:
#   src/nodes/pve1/backup_orchestrator.py [--skip-next]
# Adding a node: give it a backup.sh and a `backup` dispatcher command, which puts it in NODES.
# Adding another step: give backup_steps.sh a step_<name> and list it in LOCAL_STEPS if it
# doesn't need pve2, else PBS_STEPS.

import os
import re
import signal
import subprocess
import sys
import time
import traceback
from datetime import datetime
from pathlib import Path

rendered = Path("/root/homelab-rendered/src")
sys.path.insert(0, str(rendered / "base"))
sys.path.insert(0, str(rendered / "nodes" / "pve1"))
import ntfy  # noqa: E402
import secrets_lib  # noqa: E402

STEPS_SH = Path(__file__).with_name("backup_steps.sh")
NTFY_URL = "https://push.janedoe.com/alert"
METRICS = Path("/var/lib/node_exporter/textfile_collector/homelab_backup.prom")
METRIC = "homelab_backup_last_success_timestamp_seconds"
STATE = Path("/var/lib/backup_orchestrator")

# In step order. The VMs first, so their dumps are on the VM disks before the hosts' backup.sh
# images them; pve1 runs its own backup.sh, so it has no `backup` command. prune comes after
# upload so this week's snapshots count; acme_transfer comes last, as it reloads PBS's proxy
# and resets pve1's PBS fingerprint.
NODES = "homesvcs secsvcs vpnsvcs websvcs pve1 pve2".split()
# Run before wake_pve2, and whether or not it succeeds.
LOCAL_STEPS = ["router_local"]
# wake_pve2 and sleep_pve2 bracket these.
PBS_STEPS = [f"backup_{node}" for node in NODES] + ["upload", "prune", "acme_transfer"]
# The steps with a success metric.
STEPS = LOCAL_STEPS + PBS_STEPS

# A hung step costs its limit and the run goes on to the next. Generous: a whole run takes
# about 20 minutes. The unit's TimeoutStartSec bounds the run.
STEP_TIMEOUT = 3600
# After the limit's SIGTERM, how long a step has to exit before SIGKILL.
KILL_AFTER = 60
# The mute and unmute are one ssh call each.
MUTE_TIMEOUT = 120


def log(message):
  print(f"{datetime.now().astimezone().isoformat(timespec='seconds')} {message}", flush=True)


class Stopped(Exception):
  """A signal ended the run: systemd's SIGTERM once TimeoutStartSec runs out, or a person."""

  def __init__(self, signum):
    super().__init__(signal.Signals(signum).name)
    self.signum = signum


def on_signal(signum, frame):
  raise Stopped(signum)


def kill_group(proc):
  """Stops a step and everything it started: SIGTERM, then SIGKILL after KILL_AFTER."""
  for sig, wait in ((signal.SIGTERM, KILL_AFTER), (signal.SIGKILL, None)):
    try:
      os.killpg(proc.pid, sig)
    except ProcessLookupError:
      return
    try:
      proc.wait(timeout=wait)
      return
    except subprocess.TimeoutExpired:
      pass


def call(step, timeout):
  """Runs one backup_steps.sh step in a process group of its own and returns its exit code,
  or None if it ran past TIMEOUT and was killed."""
  proc = subprocess.Popen([str(STEPS_SH), step], start_new_session=True)
  try:
    return proc.wait(timeout=timeout)
  except subprocess.TimeoutExpired:
    return None
  finally:
    # Also on Stopped, so no step outlives the run.
    if proc.poll() is None:
      kill_group(proc)


def write_metrics(done_at):
  """Rewrites the textfile with each step's last success: this run's where it has one, else
  the previous file's, so staleness alerts fire per step. Steps no longer in STEPS are
  dropped, or a renamed step would alert as stale forever."""
  previous = {}
  if METRICS.exists():
    pattern = re.compile("^" + re.escape(METRIC) + r'\{step="([^"]+)"\} (\S+)$')
    for line in METRICS.read_text().splitlines():
      if match := pattern.match(line):
        previous[match[1]] = match[2]
  last = {step: done_at.get(step, previous.get(step)) for step in STEPS}
  lines = [f"# HELP {METRIC} Unix time of the last successful backup_orchestrator step.",
           f"# TYPE {METRIC} gauge"]
  # Concatenated, as braces doubled in an f-string would be Jinja's.
  lines += [METRIC + '{step="' + step + '"} ' + str(value) for step, value in last.items() if value]
  METRICS.parent.mkdir(parents=True, exist_ok=True)
  tmp = METRICS.with_suffix(".tmp")
  tmp.write_text("\n".join(lines) + "\n")
  tmp.chmod(0o644)
  # node_exporter only reads *.prom, and the rename is atomic.
  tmp.replace(METRICS)


def notify(title, message, priority):
  try:
    sent = ntfy.notify(NTFY_URL, secrets_lib.alert_token(), priority, title, message,
                       "floppy_disk", attempts=3)
  except Exception as e:
    log(f"warning: ntfy alert token: {e}")
    sent = False
  if not sent:
    log("warning: ntfy post failed")


def reachable(host):
  return subprocess.run(["ping", "-c3", "-W3", host], stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL).returncode == 0


class Run:
  def __init__(self):
    self.started = time.time()
    self.ok = []
    self.failed = []
    self.current = None
    self.done_at = {}

  def step(self, step):
    """Runs a step, records the outcome and writes the metrics, so a run killed later keeps
    the steps already done. Returns whether it succeeded."""
    log(f"==> {step}")
    self.current = step
    rc = call(step, STEP_TIMEOUT)
    self.current = None
    if rc != 0:
      self.failed.append(step)
      log(f"error: step {step} " + (f"timed out after {STEP_TIMEOUT // 60} min" if rc is None
                                    else f"failed (exit {rc})"))
      return False
    self.ok.append(step)
    self.done_at[step] = int(time.time())
    try:
      write_metrics(self.done_at)
    except OSError as e:
      log(f"error: writing {METRICS}: {e}")
      if "write_metrics" not in self.failed:
        self.failed.append("write_metrics")
    return True

  def summary(self, rc):
    """The ntfy title, message and priority for a run that ends with exit code RC."""
    minutes = int(time.time() - self.started) // 60
    if not rc and not self.failed:
      return "Backups OK", f"{' '.join(self.ok)} ({minutes} min)", 2
    message = (f"failed: {' '.join(self.failed) or 'none'}; ok: {' '.join(self.ok) or 'none'}"
               f" ({minutes} min)")
    if self.current:
      return "Backups interrupted", f"stopped during {self.current} (exit {rc}); {message}", 4
    return "Backups failed", (f"exit {rc}; " if rc else "") + message, 4


def skip():
  """Handles --skip-next and the flags it and backup_now leave. Returns whether this run is
  skipped. backup_now leaves the manual marker; the timer's starts have none. (systemd's
  TRIGGER_UNIT cannot tell them apart: the service keeps the timer's activation details and
  passes them to every later start, manual ones included.) Skipping writes no metrics, so
  BackupStale's threshold leaves room for one skipped week."""
  skip_flag, manual_flag = STATE / "skip_next", STATE / "manual"
  if manual_flag.exists():
    manual_flag.unlink()
    return False
  if skip_flag.exists():
    skip_flag.unlink()
    notify("Backups skipped", "skip_next_backup was set; the next run is next week", 2)
    return True
  return False


def main(args):
  if args == ["--skip-next"]:
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    (STATE / "skip_next").touch()
    due = subprocess.run(["systemctl", "show", "-P", "NextElapseUSecRealtime",
                          "backup_orchestrator.timer"], stdout=subprocess.PIPE, text=True)
    print(f"Skipping the run due {due.stdout.strip()}")
    return 0
  if args:
    sys.exit(f"usage: {sys.argv[0]} [--skip-next]")
  if skip():
    return 0

  for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
    signal.signal(sig, on_signal)
  run = Run()
  rc = 0
  try:
    pve2_was_on = reachable("pve2")
    log(f"pve2 initially {'on' if pve2_was_on else 'off'}")
    # A failed mute is not a failed backup; its 3 h expiry only covers a killed host.
    if call("mute", MUTE_TIMEOUT) != 0:
      log("warning: mute_backup_run failed")
    for step in LOCAL_STEPS:
      run.step(step)
    if run.step("wake_pve2"):
      for step in PBS_STEPS:
        run.step(step)
    if not pve2_was_on:
      run.step("sleep_pve2")
  except Stopped as e:
    log(f"error: stopped by {e}")
    rc = 128 + e.signum
  except Exception:
    traceback.print_exc()
    rc = 1
  finally:
    # The summary first, as it matters more; the unit's TimeoutStopSec leaves room for both
    # after systemd's SIGTERM. A further signal is let pass, so it can't cut them short; a
    # handler rather than SIG_IGN, which the unmute's ssh would inherit.
    for sig in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
      signal.signal(sig, lambda signum, frame: None)
    notify(*run.summary(rc))
    if call("unmute", MUTE_TIMEOUT) != 0:
      log("warning: unmute_backup_run failed")
  return rc or (1 if run.failed else 0)


if __name__ == "__main__":
  sys.exit(main(sys.argv[1:]))
