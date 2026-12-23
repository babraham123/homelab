# shellcheck shell=bash
# src/nodes/router/tailscale.patch, which pfSense's System >> Patches applies by hand
# (docs/guides/router.md): it parses as a patch, with every hunk's line counts matching its
# body, touches only the Tailscale package's three runtime files, and still defines the
# function the router's Telegraf plugin and the RouterTailscalePatchMissing alert key on.
# shellcheck source=tests/lib.sh
source tests/lib.sh

patch_file=src/nodes/router/tailscale.patch

test_patch_parses_and_touches_only_the_package_files() {
  local files
  files=$(git apply --numstat "$patch_file" | cut -f3)
  assert_eq "$files" <<'EOF'
usr/local/etc/rc.d/pfsense_tailscaled
usr/local/pkg/tailscale.xml
usr/local/pkg/tailscale/tailscale_common.inc
EOF
}

test_patch_defines_the_function_the_plugin_looks_for() {
  local marker=wait_for_tailscaled_exit
  grep -q "^+${marker}()" "$patch_file" || flunk "the patch no longer adds ${marker}()"
  grep -q "\"${marker}\"" src/nodes/router/plugins/telegraf_pfifgw.php ||
    flunk "telegraf_pfifgw.php no longer looks for ${marker}"
}
