#!/bin/bash
# PBS retention: creates or updates one prune job per namespace, runs them, then runs
# garbage collection with a short atime cutoff. The orchestrator calls this after its
# upload step, so the newest snapshots are counted, and only then, since PBS is only up
# during the run.
# Retention lives here, not in the PBS UI. One job per namespace because prune jobs
# can't tell images from host backups otherwise.
# Usage:
#   src/nodes/pve2/prune.sh

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"

# shellcheck source=src/base/debian/backup_lib.sh
source "${rendered}/base/debian/backup_lib.sh"

store=backup1

# PBS tasks (prune, GC) return a UPID and run on.
pbs_task() {
  local upid=$1 task
  until task=$(proxmox-backup-manager task list --all --limit 200 --output-format json | \
      jq -e --arg u "$upid" '.[] | select(.upid == $u and .endtime != null)'); do
    sleep 15
  done
  proxmox-backup-manager task log "$upid" || true
  [[ $(jq -r .status <<< "$task") == OK ]] ||
    die "PBS task ${upid} ended with $(jq -r .status <<< "$task")"
}

# Usage: prune_job NAME NAMESPACE RETENTION. RETENTION is vzdump's keep-last=1,... syntax,
# so the image retention is shared with the router's local copy.
prune_job() {
  local job=$1 ns=$2 keep opts=()
  for keep in ${3//,/ }; do opts+=("--${keep%%=*}" "${keep#*=}"); done
  if proxmox-backup-manager prune-job show "$job" &> /dev/null; then
    proxmox-backup-manager prune-job update "$job" "${opts[@]}"
  else
    proxmox-backup-manager prune-job create "$job" --store "$store" --ns "$ns" --max-depth 0 \
      --schedule daily "${opts[@]}"
  fi
  pbs_task "$(proxmox-backup-manager prune-job run "$job" --output-format json | jq -r .)"
}

# Images (pve1, pve2 namespaces; vpnsvcs' host backup sits with pve1's images) are
# kept short; the files collection longer.
prune_job images-pve1 pve1 "$image_retention"
prune_job images-pve2 pve2 "$image_retention"
prune_job files files keep-last=1,keep-weekly=3,keep-monthly=6
# GC only frees chunks untouched for the atime cutoff, a day by default, so a failed
# backup's orphans would wait for next week's run. Here nothing writes to the datastore
# (every backup is done before the orchestrator prunes), so this GC may use a short
# cutoff; the default comes back for PBS's own scheduled GC, which can overlap a backup.
# --tuning replaces the whole property string, so the other tuning options are kept and
# the saved string is restored.
tuning=$(proxmox-backup-manager datastore show "$store" --output-format json | jq -r '.tuning // ""')
restore_tuning() {
  if [[ -n $tuning ]]; then
    proxmox-backup-manager datastore update "$store" --tuning "$tuning"
  else
    proxmox-backup-manager datastore update "$store" --delete tuning
  fi
}
trap restore_tuning EXIT
# sed, not grep: a grep that drops every line exits 1, and pipefail ends the script.
short=$(sed -E 's/(^|,)gc-atime-cutoff=[^,]*//; s/^,//' <<< "$tuning")
proxmox-backup-manager datastore update "$store" --tuning "${short:+${short},}gc-atime-cutoff=5"
pbs_task "$(proxmox-backup-manager garbage-collection start "$store" --output-format json | jq -r .)"
