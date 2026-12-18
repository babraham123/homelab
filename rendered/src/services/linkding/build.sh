#!/bin/bash
# Builds localhost/linkding for the image updater, which scans the result before it replaces
# the running image: upstream's latest-plus with `apt-get upgrade` on top (Containerfile).
# Its inputs are the Containerfile, upstream's digest and the ISO week, so Debian's updates
# land within a week even while upstream's digest stands still.
# Usage:
#   src/services/linkding/build.sh versions    # the inputs, one per line
#   src/services/linkding/build.sh build TAG   # builds localhost/linkding:TAG

# shellcheck source=src/base/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/lib.sh"
# shellcheck source=src/base/podman/build_lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../base/podman/build_lib.sh"

[[ ${1:-} == versions ]] && echo "apt-upgrade@$(date -u +%G-W%V)"
local_build linkding "$(dirname "${BASH_SOURCE[0]}")/Containerfile" "$@"
