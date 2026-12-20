#!/bin/bash
# Puts the IPv4 address on stdin on CrowdSec's home-wan allowlist for an hour, replacing
# the one this set last. pve1's wan_allowlist timer sends the router's WAN address every
# 15 minutes. An allowlisted IP is never banned and skips AppSec; a ban it already has is
# deleted too. Runs on secsvcs, where the LAPI is.
# Usage:
#   ... | src/services/crowdsec/allowlist_ip_addr.sh allowlist_ip_addr

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

list=home-wan
state=/var/lib/homelab/allowlist_ip_addr

cs() { podman exec crowdsec cscli "$@"; }

case ${1:-} in
  allowlist_ip_addr) ;;
  *) die "unknown command: ${1:-}" ;;
esac

read -r addr || true
python3 -I -c 'import ipaddress, sys
a = ipaddress.ip_address(sys.argv[1])
sys.exit(0 if a.version == 4 and a.is_global else 1)' "${addr:-}" 2> /dev/null ||
  die "'${addr:-}' isn't a public IPv4 address"

cs allowlists inspect "$list" &> /dev/null ||
  cs allowlists create "$list" -d "The home's public IP, from pve1's wan_allowlist timer"

old=$(cat "$state" 2> /dev/null || true)
if [[ -n $old && $old != "$addr" ]]; then
  cs allowlists remove "$list" "$old" > /dev/null || true
  log "home's public IP changed from ${old} to ${addr}"
fi
# An entry can't be added twice, so a refresh removes it first.
cs allowlists remove "$list" "$addr" &> /dev/null || true
cs allowlists add "$list" "$addr" -e 1h -d "Home's public IP (router WAN)" > /dev/null
cs decisions delete --ip "$addr" > /dev/null || warn "couldn't delete ${addr}'s decisions"
install -D -m 644 /dev/null "$state"
echo "$addr" > "$state"
