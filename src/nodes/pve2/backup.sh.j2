#!/bin/bash
# pve2 backup: stages the host's and PBS's config under /var/opt/backups for pve1's
# backup_orchestrator to pull, then backs up every VM on this host to PBS through the
# API. Retention is prune.sh, which the orchestrator runs after its own upload.
# Usage:
#   src/nodes/pve2/backup.sh

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"

# shellcheck source=src/base/debian/backup_lib.sh
source "${rendered}/base/debian/backup_lib.sh"

vm_running() { qm status "$1" | grep -qw running; }
backup_vm() { vzdump_to pbs2 --vmid "$1"; }
# The VM's QEMU outlives this script and inherits qm's descriptors: left on stderr, the
# ssh channel to pve1, it keeps pve1's ssh from seeing EOF until the step's time limit.
start_vm() {
  local out rc=0
  out=$(mktemp)
  qm start "$1" </dev/null >"$out" 2>&1 || rc=$?
  cat "$out"
  rm -f "$out"
  return "$rc"
}

stage_init
# All of /etc, so no host config is missed. It includes /etc/pve (pmxcfs: storage,
# VM configs, users) and /etc/proxmox-backup, PBS itself: datastore and namespace
# definitions, users, tokens and ACLs, prune/GC jobs, the one thing PBS can't restore
# from PBS.
stage_paths /etc /root/.ssh /var/lib/vz/snippets /usr/local/bin
stage_send

websvcs=$("${rendered}/nodes/pve2/get_vm_id.sh" websvcs)
devtop=$("${rendered}/nodes/pve2/get_vm_id.sh" devtop)
gaming=$("${rendered}/nodes/pve2/get_vm_id.sh" gaming)

# gaming's OS disk is the small one; its games disk is backup=0 (reinstalled, not restored).
# devtop and gaming share the GPU. vzdump launches a paused QEMU, GPU attached, to read
# a stopped VM's disks whatever the mode, and the hookscript then stops the other VM.
# So: back up whichever is running, shut it down, back up the other, then put things
# back as they were.
was_running=""
for vm in "$devtop" "$gaming"; do
  vm_running "$vm" && was_running=$vm
done

backup_vm "$websvcs"
if [[ -n $was_running ]]; then
  backup_vm "$was_running"
  # The gaming VM can ignore ACPI mid-session; forceStop makes the timeout a hard stop.
  qm shutdown "$was_running" --timeout 180 --forceStop 1
fi
for vm in "$devtop" "$gaming"; do
  [[ $vm == "$was_running" ]] || backup_vm "$vm"
done
if [[ -n $was_running ]]; then
  start_vm "$was_running"
fi
