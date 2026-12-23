#!/bin/bash
# Checks the laptop can reach the nodes before an apply session
# (docs/guides/claude_apply.md): each node's name resolves, through the system resolver ssh
# uses, to its address in vars.yml, and the node answers a ping. A resolver that sends a
# home name elsewhere (docs/debugging.md, "Laptop resolvers") fails here instead of
# halfway through a deploy.
# Usage:
#   tools/apply_preflight.sh            # every node but gaming and devtop, which are usually off
#   tools/apply_preflight.sh NODE...

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
[[ -f vars.yml ]] || die "no vars.yml: run from the main checkout"
for node in "$@"; do
  [[ -d src/nodes/$node ]] || die "no node ${node} (src/nodes/)"
done
nodes=("$@")
if (( ! $# )); then
  for dir in src/nodes/*/; do
    node=$(basename "$dir")
    [[ $node == gaming || $node == devtop ]] || nodes+=("$node")
  done
fi

url=$(yq --yaml-fix-merge-anchor-to-spec=true ".site.url" vars.yml)
echo "resolver: $(scutil --dns | awk '/nameserver\[0\]/ { print $3; exit }')"
failed=0
for node in "${nodes[@]}"; do
  want=$(yq --yaml-fix-merge-anchor-to-spec=true ".${node}.ip" vars.yml)
  # dscacheutil asks the system resolver, as ssh does; dig would bypass it
  got=$(dscacheutil -q host -a name "${node}.${url}" | awk '/^ip_address:/ { print $2; exit }')
  if [[ $got != "$want" ]]; then
    echo "FAIL  ${node}: resolves to ${got:-nothing}, vars.yml has ${want}"
    failed=1
  elif ! ping -c1 -W3000 "$got" > /dev/null; then
    echo "FAIL  ${node}: ${got} doesn't answer a ping (off, or no route from here)"
    failed=1
  else
    echo "ok    ${node}: ${got}"
  fi
done
(( ! failed )) || die "fix the resolver or start the node before deploying"
