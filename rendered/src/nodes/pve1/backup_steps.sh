#!/bin/bash
# The steps of the weekly backup run, one per call; backup_orchestrator.py runs them in
# order, each in a process group of its own so it can bound and kill one. Kept in bash for
# backup_lib.sh, which the nodes' backup.sh scripts share.
# Usage:
#   src/nodes/pve1/backup_steps.sh STEP
# STEP is router_local, wake_pve2, backup_<node>, upload, prune, acme_transfer,
# sleep_pve2, or mute / unmute (the alerts on pve2's VMs during the run).

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

# shellcheck source=src/base/debian/backup_lib.sh
source "${rendered}/base/debian/backup_lib.sh"
# shellcheck source=src/nodes/pve1/secrets_lib.sh
source "${rendered}/nodes/pve1/secrets_lib.sh"

storage=pbs2
backups=/root/backups
# backup_lib's ssh_opts, so these calls and the stage transport behave alike.
ssh=(ssh "${ssh_opts[@]}")
keyfile=/root/secrets/pbs_client.key

# The router is the network: with it broken, pve2 can't be woken and PBS can't be
# reached, so its images are also kept where pve1 restores them alone, with PBS's
# image retention; vzdump prunes once the new one is written.
step_router_local() {
  local vmid
  vmid=$(qm list | awk '$2 == "router" { print $1 }')
  [[ -n $vmid ]] || die "no router VM"
  vzdump_to local --vmid "$vmid" --compress zstd --prune-backups "$image_retention"
}

step_wake_pve2() {
  "${ssh[@]}" autoadmin@router start_pve2
  wait_reachable pbs2 600
  wait_for 300 "PBS storage $storage inactive" storage_active
}

# Usage: step_backup NODE; the node's backup.sh, its stage received into /root/backups
step_backup() {
  stage_collect "$1" "${backups}/$1"
}

# Host backups of the collection, encrypted on this side with the client key, so PBS,
# its disk and any offsite copy only ever hold ciphertext; losing the key loses the
# backups, so it is in the escrow set (docs/guides/pve1_recovery.md). The vpnsvcs
# stage is its own group next to pve1's VM images, since it stands in for the VPS's
# image and takes that retention; everything else goes to the `files` namespace.
# Dumps are deleted once both uploads succeed: PBS holds them from here on.
step_upload() {
  [[ -f $keyfile ]] || die "${keyfile} missing"
  export PBS_REPOSITORY='pve1@pbs!backup@pbs2.janedoe.com:backup1'
  PBS_PASSWORD=$(secret_get pve1 pbs2_backup_token)
  export PBS_PASSWORD
  proxmox-backup-client backup "vpnsvcs.pxar:${backups}/vpnsvcs" --ns pve1 --backup-id vpnsvcs \
    --keyfile "$keyfile"
  proxmox-backup-client backup "backups.pxar:${backups}" --ns files --backup-id pve1 \
    --keyfile "$keyfile" --exclude /vpnsvcs --skip-lost-and-found true
  find "$backups" -path '*/dumps/*' -type f -delete
}

# Retention and GC run on pve2, where proxmox-backup-manager is.
step_prune() {
  "${ssh[@]}" autoadmin@pve2 prune
}

# Traefik renews 30 days before expiry, so weekly keeps the hosts well inside a cert's
# life; it needs pve2 up, which this run provides.
step_acme_transfer() {
  "${rendered}/nodes/pve1/certificates/acme_transfer.sh"
}

step_sleep_pve2() {
  # The connection can drop as the host goes down, so the ping check is the real result.
  "${ssh[@]}" autoadmin@pve2 shutdown || true
  wait_for 300 "pve2 still up" is_down pve2
}

# Waking and sleeping pve2 trips the alerts on its VMs (the rules only skip websvcs while
# pve2 is absent, not while it boots or shuts down), so they are silenced for the run.
step_mute() { "${ssh[@]}" autoadmin@secsvcs mute_backup_run; }
step_unmute() { "${ssh[@]}" autoadmin@secsvcs unmute_backup_run; }

storage_active() { pvesm status --storage "$storage" | grep -qw active; }
is_down() { ! is_reachable "$1"; }

case ${1:-} in
  backup_?*) step_backup "${1#backup_}" ;;
  router_local | wake_pve2 | upload | prune | acme_transfer | sleep_pve2 | mute | unmute)
    "step_$1" ;;
  *) die "unknown step: ${1:-}" ;;
esac
