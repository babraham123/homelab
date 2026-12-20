#!/bin/bash
# Keeps the home's public IP on CrowdSec's home-wan allowlist. Home devices that resolve
# through public DNS, Gatus among them, reach the services through the VPS from that IP, and
# a ban on it makes the VPS drop the home's tailnet, metrics and logs. The router reports
# its WAN address (DHCP) and secsvcs, which holds the LAPI, swaps the entry; each entry
# expires an hour after this sets it, so if the timer stops the IP falls off on its own.
# Usage:
#   src/nodes/pve1/wan_allowlist.sh

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

ssh_opts=(-o BatchMode=yes -o ConnectTimeout=10)

# A router or secsvcs restart shouldn't fail the unit: retry for a few minutes first.
# Usage: retry CMD...
retry() {
  local i
  for i in 1 2 3 4; do
    "$@" && return 0
    (( i < 4 )) && sleep 60
  done
  return 1
}

addr=$(retry ssh "${ssh_opts[@]}" autoadmin@router wan_ip_addr) || die "router: wan_ip_addr failed"
# secsvcs validates it in full; this only keeps garbage from crossing over.
[[ $addr =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "router: WAN address '${addr}' isn't IPv4"
# Its own function, so each retry gets the address on stdin again
send() { ssh "${ssh_opts[@]}" autoadmin@secsvcs allowlist_ip_addr <<< "$addr"; }
retry send || die "secsvcs: allowlist_ip_addr failed"
