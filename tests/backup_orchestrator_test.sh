# shellcheck shell=bash
# src/nodes/pve1/backup_orchestrator.py.j2 against docs/services.md's "Weekly run": the steps
# run in order, router_local first and whether or not it succeeds, the PBS steps only once
# pve2 is awake, sleep_pve2 only if pve2 was off; a step that fails or runs past its limit
# fails alone and the run goes on; each success is written to the textfile as the step
# finishes, a failed step keeping its previous time; the run is muted throughout and posts one
# ntfy summary however it ends, a signal included; --skip-next skips the next timer run only.
# shellcheck source=tests/lib.sh
source tests/lib.sh

# Renders the orchestrator for nodes homesvcs and secsvcs, with a backup_steps.sh beside it
# that logs each call to $tmp/calls and then, per step named in TERM_AT, FAIL or HANG,
# sends the orchestrator SIGTERM, exits 1, or sleeps (in a child process, as ssh would be).
setup() {
  cat > "${tmp}/vars.yml" <<EOF
site: {url: example.com}
inv: {nodes_with: {backup: [homesvcs, pve1, pve2, secsvcs]}}
EOF
  jinjanate --quiet src/nodes/pve1/backup_orchestrator.py.j2 "${tmp}/vars.yml" > "${tmp}/orchestrator.py"
  cat > "${tmp}/backup_steps.sh" <<'EOF'
#!/bin/bash
echo "$1" >> "$(dirname "$0")/calls"
[[ " ${TERM_AT:-} " == *" $1 "* ]] && kill -TERM "$PPID"
[[ " ${FAIL:-} " == *" $1 "* ]] && exit 1
if [[ " ${HANG:-} " == *" $1 "* ]]; then
  sleep 30 &
  echo $! > "$(dirname "$0")/hung_pid"
  wait
fi
exit 0
EOF
  chmod +x "${tmp}/backup_steps.sh"
  mkdir -p "${tmp}/state"
}

# Runs the orchestrator with ARGS, the steps' limit at 1 s, pve2 on if PVE2_ON is set and a
# systemctl that knows the timer's next run;
# prints its exit code and each ntfy summary as `title | message | priority`, with the
# minutes as M. Python on stdin runs first, with the module as w.
orchestrate() {
  mkdir -p "${tmp}/bin"
  printf '#!/bin/sh\necho Sat 02:00\n' > "${tmp}/bin/systemctl"
  chmod +x "${tmp}/bin/systemctl"
  PATH="${tmp}/bin:${PATH}" python3 -I -B -c '
import importlib.util, json, os, re, sys
sys.path[:0] = ["src/base", "src/nodes/pve1"]
spec = importlib.util.spec_from_file_location("orchestrator", sys.argv[1] + "/orchestrator.py")
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)
from pathlib import Path
tmp = Path(sys.argv[1])
w.STEPS_SH = tmp / "backup_steps.sh"
w.METRICS = tmp / "homelab_backup.prom"
w.STATE = tmp / "state"
w.STEP_TIMEOUT = 1
w.KILL_AFTER = 1
w.log = lambda message: None
w.reachable = lambda host: bool(os.environ.get("PVE2_ON"))
sent = []
def notify(title, message, priority):
  message = re.sub(r"\(\d+ min\)", "(M min)", message)
  sent.append(f"{title} | {message} | {priority}")
w.notify = notify
exec(sys.stdin.read())
rc = w.main(sys.argv[2:])
print(rc, *sent, sep="\n")
' "$tmp" "$@" 2> /dev/null
}

calls() { tr '\n' ' ' < "${tmp}/calls"; }

# The textfile's step=time pairs, sorted, times relative to now: "new" if this run wrote it
metrics() {
  sed -nE 's/^homelab_backup_last_success_timestamp_seconds\{step="([^"]+)"\} ([0-9]+)$/\1 \2/p' \
    "${tmp}/homelab_backup.prom" | sort | while read -r step time; do
    if (( time > $(date +%s) - 60 )); then echo "${step}=new"; else echo "${step}=${time}"; fi
  done | tr '\n' ' '
}

test_all_steps_succeed_with_pve2_off() {
  setup
  assert_eq "$(orchestrate < /dev/null)" <<EOF
0
Backups OK | router_local wake_pve2 backup_homesvcs backup_secsvcs backup_pve1 backup_pve2 upload prune acme_transfer sleep_pve2 (M min) | 2
EOF
  assert_eq "$(calls)" <<< "mute router_local wake_pve2 backup_homesvcs backup_secsvcs backup_pve1 backup_pve2 upload prune acme_transfer sleep_pve2 unmute "
  assert_eq "$(metrics)" <<< "acme_transfer=new backup_homesvcs=new backup_pve1=new backup_pve2=new backup_secsvcs=new prune=new router_local=new upload=new "
}

test_pve2_left_on_if_it_was_on() {
  setup
  PVE2_ON=1 orchestrate < /dev/null > /dev/null
  assert_eq "$(calls)" <<< "mute router_local wake_pve2 backup_homesvcs backup_secsvcs backup_pve1 backup_pve2 upload prune acme_transfer unmute "
}

test_failed_and_hung_steps_fail_alone_and_keep_their_previous_time() {
  setup
  cat > "${tmp}/homelab_backup.prom" <<EOF
homelab_backup_last_success_timestamp_seconds{step="router_local"} 1000
homelab_backup_last_success_timestamp_seconds{step="backup_secsvcs"} 2000
homelab_backup_last_success_timestamp_seconds{step="renamed_step"} 3000
EOF
  out=$(FAIL=router_local HANG=backup_secsvcs PVE2_ON=1 orchestrate < /dev/null)
  assert_eq "$out" <<EOF
1
Backups failed | failed: router_local backup_secsvcs; ok: wake_pve2 backup_homesvcs backup_pve1 backup_pve2 upload prune acme_transfer (M min) | 4
EOF
  assert_eq "$(metrics)" <<< "acme_transfer=new backup_homesvcs=new backup_pve1=new backup_pve2=new backup_secsvcs=2000 prune=new router_local=1000 upload=new "
  # The hung step's child went with it
  kill -0 "$(cat "${tmp}/hung_pid")" 2> /dev/null && flunk "the hung step's sleep is still running"
  true
}

test_no_pbs_steps_without_pve2() {
  setup
  out=$(FAIL=wake_pve2 orchestrate < /dev/null)
  assert_eq "$out" <<EOF
1
Backups failed | failed: wake_pve2; ok: router_local sleep_pve2 (M min) | 4
EOF
  assert_eq "$(calls)" <<< "mute router_local wake_pve2 sleep_pve2 unmute "
}

test_signal_mid_step_posts_interrupted_and_unmutes() {
  setup
  # SIGTERM, as systemd sends at TimeoutStartSec, once upload has started and hangs
  out=$(TERM_AT=upload HANG=upload PVE2_ON=1 orchestrate <<< 'w.STEP_TIMEOUT = 30')
  assert_eq "$out" <<EOF
143
Backups interrupted | stopped during upload (exit 143); failed: none; ok: router_local wake_pve2 backup_homesvcs backup_secsvcs backup_pve1 backup_pve2 (M min) | 4
EOF
  assert_eq "$(calls)" <<< "mute router_local wake_pve2 backup_homesvcs backup_secsvcs backup_pve1 backup_pve2 upload unmute "
  assert_eq "$(metrics)" <<< "backup_homesvcs=new backup_pve1=new backup_pve2=new backup_secsvcs=new router_local=new "
  kill -0 "$(cat "${tmp}/hung_pid")" 2> /dev/null && flunk "the interrupted step's sleep is still running"
  true
}

test_skip_next_skips_one_timer_run_but_not_a_manual_one() {
  setup
  orchestrate --skip-next < /dev/null > /dev/null
  assert_eq "$(orchestrate < /dev/null)" <<EOF
0
Backups skipped | skip_next_backup was set; the next run is next week | 2
EOF
  [[ -e "${tmp}/calls" ]] && flunk "a skipped run ran steps: $(calls)"
  # A manual run (backup_now's marker) runs despite the skip, and leaves it for the timer
  orchestrate --skip-next < /dev/null > /dev/null
  touch "${tmp}/state/manual"
  assert_eq "$(PVE2_ON=1 orchestrate < /dev/null | head -1)" <<< "0"
  [[ -e "${tmp}/state/skip_next" && ! -e "${tmp}/state/manual" ]] || flunk "flags after a manual run"
}
