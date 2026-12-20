# Secure Services setup

Guide to setup secsvcs on PVE1. Includes service installation and network configuration.

- Setup [Podman](./podman.md)

## Setup containers

- Install and start services. Each install loads its images through the
  [image updater](./podman.md#image-updater)

```bash
sudo su
cd /root/homelab-rendered
src/nodes/secsvcs/install_svcs.sh postgres
src/nodes/secsvcs/install_svcs.sh lldap
src/nodes/secsvcs/install_svcs.sh authelia
src/base/podman/install_svcs.sh traefik
src/nodes/secsvcs/install_svcs.sh victoriametrics
src/nodes/secsvcs/install_svcs.sh victorialogs
src/nodes/secsvcs/install_svcs.sh gatus
src/nodes/secsvcs/install_svcs.sh alertmanager
src/nodes/secsvcs/install_svcs.sh vmalert
src/nodes/secsvcs/install_svcs.sh grafana
src/nodes/secsvcs/install_svcs.sh ntfy
src/nodes/secsvcs/install_svcs.sh ntfy-alertmanager
# needs the prerequisites in Vaultwarden below
src/nodes/secsvcs/install_svcs.sh vaultwarden
src/nodes/secsvcs/install_svcs.sh olive_tin
# needs the prerequisites in CrowdSec below
src/nodes/secsvcs/install_svcs.sh crowdsec
src/base/podman/install_svcs.sh crowdsec_appsec
src/base/podman/install_svcs.sh fluentbit

systemctl restart mdns_repeater
systemctl list-units | grep Homelab
# Expect every image unchanged
image_updater --dry-run
```

## Networking

- Enable LAN access to postgres, lldap, authelia and ntfy smtp

```bash
POD_IFACE=$(podman network inspect systemd-net | jq -r '.[0].network_interface')
NET_IFACE=$(ip -j -4 route show to default | jq -r '.[0].dev')

ufw allow in from 192.168.4.21 to any port 5432,6360,9091,465 proto tcp
ufw allow in from 192.168.2.20 to any port 5432,6360,9091,465 proto tcp
# Published ports are DNATed, so the route rules admit the traffic
ufw route allow in on $NET_IFACE out on $POD_IFACE from 192.168.4.21 to any port 5432,6360,9091,465 proto tcp
ufw route allow in on $NET_IFACE out on $POD_IFACE from 192.168.2.20 to any port 5432,6360,9091,465 proto tcp
```

- Admit pfSense's syslog to VictoriaLogs, from the router's address on this subnet
  ([router guide](./router.md#remote-logging))

```bash
ufw allow in from 192.168.4.1 to any port 5140 proto udp
ufw route allow in on $NET_IFACE out on $POD_IFACE from 192.168.4.1 to any port 5140 proto udp
```

- Confirm that the logs for traefik, authelia and lldap look good

```bash
# Check service status, logs
systemctl status authelia
journalctl -eu authelia
```

- Setup LLDAP
  - Remove authelia from the lldap router: `middlewares: [secure-headers@file]`
    - `vim /etc/opt/traefik/config/dynamic/routes.yml`
  - Navigate to `ldap.janedoe.com` and login User = admin, get the password below
    `/root/homelab-rendered/src/base/podman/get_secret.sh lldap_admin_password`
  - Add regular users, not in `lldap_password_manager` (it can reset others' passwords)
    - jane
    - jane, jayden, jasper
  - Create the `authelia_gen_access`, `headscale_access`, `command_general` and `ntfy_access`
    groups, add users to them
  - Create the `telemetry_access` group (metrics, logs and alert UIs), add your user to it
  - Create the `grafana_admin`, `hass_admin`, `command_admin` and `files_admin` groups, add your
    user to them
  - Create the user `car_uploader` with a long random password, in no group: BT Courier uploads
    car data with it ([car guide](./car.md#upload-target)). Authelia lets it only `PUT`/`POST`
    under `files.janedoe.com/car/`; keep the password in Vaultwarden
  - Restore the authelia middleware
    `/root/homelab-rendered/src/base/podman/install_svcs.sh traefik`

- Confirm that authelia is working, open <https://auth.janedoe.com>

## CrowdSec

[ADR 0009](../adr/0009-crowdsec-lapi-on-secsvcs.md), [VPS bouncer](./vpnsvcs.md#crowdsec-bouncer)

- Prerequisites, on pve1:
  - Run `self_signed_key_gen.sh` and `self_signed_cert_gen.sh` for the `crowdsec.janedoe.com`
    key and cert, then restart the secure services
  - Add `crowdsec_bouncer_vpnsvcs` to `/root/secrets/secsvcs.yaml`, then
    `sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs`
- Admit the VPS (from its tailnet IP) and the other Traefiks to the LAPI port

```bash
sudo su
cd /root/homelab-rendered
POD_IFACE=$(podman network inspect systemd-net | jq -r '.[0].network_interface')
NET_IFACE=$(ip -j -4 route show to default | jq -r '.[0].dev')
for src in 100.64.0.2 192.168.4.21 192.168.2.20; do
  ufw allow in from $src to any port 8455 proto tcp
  ufw route allow in on $NET_IFACE out on $POD_IFACE from $src to any port 8455 proto tcp
done
```

- Install and check

```bash
src/nodes/secsvcs/install_svcs.sh crowdsec
podman exec crowdsec cscli lapi status
podman exec crowdsec cscli capi status          # registered, blocklist pulled
podman exec crowdsec cscli metrics show acquisition parsers   # traefik and authelia lines parsed
src/base/podman/install_svcs.sh fluentbit     # ship the new unit's journal
```

- New online API identity: delete `/etc/opt/crowdsec/config/online_api_credentials.yaml` and the
  `online_client` block in `config.yaml`, then restart
- Day to day

```bash
podman exec crowdsec cscli decisions list             # local bans; add -a for the blocklist
podman exec crowdsec cscli alerts list
podman exec crowdsec cscli decisions delete --ip IP   # unban
```

- Test from an outside IP (a phone off Wi-Fi): expect a ban in `cscli decisions list` and
  `nft list ruleset` on the VPS, and `:443` timing out

```bash
for i in $(seq 40); do curl -s -o /dev/null https://www.janedoe.com/nope$i; done
```

- Test `auth.janedoe.com`: six failed logins from outside with different usernames, expect a ban
- Check that LAN, tailnet and VPS addresses never appear in `cscli decisions list`
- Monitor: Grafana "CrowdSec" dashboard, alerts in `src/services/vmalert/configs/crowdsec.yml`

### Traefik WAF

[Security](../security.md#the-edge-haproxy). Follow this order: an unknown key gets a 403 on every
request.

1. On pve1: add `crowdsec_bouncer_secsvcs`, `crowdsec_bouncer_homesvcs` and
   `crowdsec_bouncer_websvcs` to `/root/secrets/secsvcs.yaml` and each node's secrets file. Run
   `self_signed_key_gen.sh` and `self_signed_cert_gen.sh` for the `appsec-<node>` certs

   ```bash
   for node in secsvcs homesvcs websvcs; do
     sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh $node
   done
   ```

2. On secsvcs

   ```bash
   src/nodes/secsvcs/install_svcs.sh crowdsec
   podman exec crowdsec cscli bouncers list    # vpnsvcs, and traefik_<node> for all three
   src/base/podman/install_svcs.sh crowdsec_appsec
   src/base/podman/install_svcs.sh traefik
   ```

3. On homesvcs and websvcs: `src/base/podman/install_svcs.sh crowdsec_appsec`, then
   `src/base/podman/install_svcs.sh traefik`
4. Check, on secsvcs

   ```bash
   podman exec crowdsec cscli machines list   # appsec-<node>@<IP>, validated, for all three
   podman exec crowdsec cscli bouncers list   # each traefik_<node> seen after the first request
   podman exec crowdsec_appsec cscli metrics show appsec   # requests processed
   journalctl -u traefik | grep -i crowdsec   # no plugin errors
   ```

- Test from an outside IP: expect a 403 from the `vpatch-env-access` virtual patch and an alert in
  `cscli alerts list`. From the LAN: a 200 and the same alert, never a ban. One request alerts
  without a ban; the `appsec-vpatch` scenario bans after more

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://www.janedoe.com/.env
```

- The Core Rule Set blocks without a ban: from an outside IP, an XSS probe such as
  `?q=<script>alert(1)</script>` gets a 403 and an `xss` alert; from the LAN, a 200 and the alert.
  Review the LAN's alerts for false positives and add rule exclusions for them

## Vaultwarden

<https://vault.janedoe.com>: SSO-only; any Authelia user can sign in

- Prerequisites:
  - On pve1, add `vaultwarden_*` to `/root/secrets/secsvcs.yaml` (recipes in the template), then
    `sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs`
  - Keep the plaintext admin token in the escrow bundle; the secrets file holds only its hash
  - Set your LLDAP email to `jdoe@gmail.com` (`ORG_CREATION_USERS`)
- Install. On an existing Postgres cluster, create the database by hand once

```bash
sudo su
cd /root/homelab-rendered
src/nodes/secsvcs/install_svcs.sh postgres
src/nodes/secsvcs/install_svcs.sh authelia
sed -n '/Vaultwarden DB/,/CREATE DATABASE vaultwarden/p' /var/opt/db/pg_init.sql \
  | podman exec -i postgres psql -U postgres -v ON_ERROR_STOP=1
src/nodes/secsvcs/install_svcs.sh vaultwarden
src/base/podman/install_svcs.sh traefik
curl -fsS https://vault.janedoe.com/alive
```

- First login: "Use single sign-on" (any organization identifier), Authelia two-factor and consent,
  then set the master password (12+ characters)
- Add a user to an organization only after they've signed in once
- Treat `/admin` as read-only: change settings in `src/services/vaultwarden/vaultwarden.container.j2`,
  since saving in `/admin` writes `/data/config.json`, which overrides it
- Linux desktop app: needs a `bitwarden://` protocol handler in the browser
- Phones sync when opened or on pull-to-refresh (no push relay)
- Failed admin logins: `journalctl -u vaultwarden | grep "Invalid admin token"`
- Keep a password-protected JSON export (Tools >> Export vault, `.json (Password protected)`) in the
  escrow bundle

## Ntfy

- Users, access and tokens come from the config file,
  [ref](https://docs.ntfy.sh/config/#users-via-the-config)
- Lock down the databases. Remove any user or token not marked `server config`, except people's
  accounts (`role: user`, not provisioned), which ntfy-idp-push keeps in step with LLDAP

```bash
chmod 600 /var/opt/ntfy/*.db*
chmod 600 /var/lib/containers/storage/volumes/systemd-ntfydb/_data/*.db*
podman exec ntfy ntfy access
podman exec ntfy ntfy token list
```

## ntfy-idp-push

<https://idp-push.janedoe.com>: mobile push for Authelia, and each `ntfy_access` member's ntfy
account, created from LLDAP with a welcome email

- Prerequisites:
  - On pve1, add `ntfy_idp_push_*` and `duo_*` to `/root/secrets/secsvcs.yaml` (recipes in the
    template), then `sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs`
  - In LLDAP, create the user `ntfy_idp_push` with that `ntfy_idp_push_ldap_password`, in
    `lldap_strict_readonly` only
  - In LLDAP, create the group `ntfy_access`: the shim won't start until it exists
- Install. ntfy first: the shim refuses to start until ntfy accepts its admin token

```bash
sudo su
cd /root/homelab-rendered
src/nodes/secsvcs/install_svcs.sh ntfy
src/nodes/secsvcs/install_svcs.sh ntfy_idp_push
src/base/podman/install_svcs.sh traefik
curl -fsS https://idp-push.janedoe.com/healthz
podman exec ntfy_idp_push ntfy-idp-push user list
```

- Accounts: within 15 minutes of joining `ntfy_access`, a person gets an ntfy account and a
  welcome email. Leaving the group deletes it: its phones are revoked and its ntfy user removed
- Never empty, rename or delete `ntfy_access`: an empty group deletes every account and phone at
  the next sync. Only an LDAP error skips a sync
- Phones: `https://idp-push.janedoe.com/enroll` after an Authelia two-factor login, so the first
  phone needs another second factor (TOTP or a security key), or a single-use link:
  `podman exec ntfy_idp_push ntfy-idp-push enroll-link USER`
- Lost phone: `podman exec ntfy_idp_push ntfy-idp-push device list USER`, then
  `device revoke DEVICE_ID`
- Authelia's "Mobile Push" option stays off until Authelia stops pinning Duo's CA (authelia#7647);
  until then the shim only manages accounts and enrollment
- Config changes: reinstall, or edit `/etc/opt/ntfy_idp_push/server.yml` and
  `podman kill -s HUP ntfy_idp_push` for per-request settings

## Network probe

`net_probe.timer` runs hourly: pings to websvcs and the VPS every run; at fixed hours, one at a
time and only when the path isn't busy, an Ookla speed test (03, 09, 15, 21) and 10-second iperf3
runs both ways to websvcs (01, 07, 13, 19) and to the VPS (04). Results land in node_exporter's
textfile collector. The probe is [net-probe](https://github.com/babraham123/net-probe), which
`install_net_probe` fetches the release pinned in `src/base/debian/install_svcs.sh` and checks
against its sha256; `src/base/net_probe/config.json.j2` has the targets, slots and busy thresholds.

- Set `isp.down_mbps` and `isp.up_mbps` in `vars.yml` to the plan's advertised speeds, then
  `tools/deploy_src.sh`
- The iperf3 servers. On websvcs (`install_network.sh` opened 5201 to secsvcs):

```bash
ssh autoadmin@websvcs install_iperf3_server
```

- On the VPS: `ssh autoadmin@vpnsvcs install_iperf3_server`, the 5201 rule from
  `src/nodes/vpnsvcs/install_firewall.sh` (`ufw allow in on tailscale0 from 192.168.4.20 to any
  port 5201 proto tcp`), and the reloaded [ACL policy](./vpnsvcs.md#acl-policy), which lets
  secsvcs reach it
- Then on secsvcs:

```bash
ssh autoadmin@secsvcs install_net_probe
ssh -t manualadmin@secsvcs sudo systemctl start net_probe   # every test is due on the first run
journalctl -u net_probe --no-pager -n 20
grep -v '^#' /var/lib/node_exporter/textfile_collector/homelab_net_probe.prom
```

- Monitor: Grafana "Network" dashboard, alerts in `src/services/vmalert/configs/network.yml`

## Debugging (optional)

- Find container image name
  - `podman search traefik --limit 10`

- Check unit generation

```bash
/usr/lib/systemd/system-generators/podman-system-generator -v --dryrun

/usr/lib/systemd/system-generators/podman-system-generator
ls /run/systemd/generator/
```

- Confirm generator ran successfully
  - `journalctl -e`

- List services and status

```bash
systemctl list-unit-files
systemctl --type=service
```

## Upgrade Postgres

[Why upgrade](https://why-upgrade.depesz.com/)

- From 14: hand each database to its app's role first, so the dump carries the owners

```bash
for db in lldap authelia gatus grafana; do
  podman exec postgres psql -U postgres -c "ALTER DATABASE $db OWNER TO $db"
done
```

- Backup the DB instance

```bash
sudo su
cd /root/backups
systemctl list-units | grep Homelab
# Stop all other homelab services in reserve order of installation
systemctl stop ALL_OTHER_SERVICES
container=$(podman container ls | grep postgres | awk '{print $1}')
now=$(date -I)
# No -t: a terminal would turn the dump's line endings into CRLF
podman exec --user 70 "$container" pg_dumpall -U postgres --clean --if-exists > pgdump-$now.sql
gzip *.sql
systemctl stop postgres
```

- Upgrade and restore from backup

```bash
cd /root/backups
/root/homelab-rendered/src/nodes/secsvcs/install_svcs.sh postgres
gunzip FILE.sql.gz
container=$(podman container ls | grep postgres | awk '{print $1}')
podman exec -i --user 70 "$container" psql -U postgres < FILE.sql
systemctl start ALL_OTHER_SERVICES
```

## Backup Victoriametrics

[Ref](https://docs.victoriametrics.com/vmbackup/)

- Backup
  - TODO: fix the 401 returned by VM

```bash
sudo su
mkdir /root/backups/metrics
podman run --replace -it --name=vmbackup \
  --network=systemd-net -v /root/backups/metrics:/backup -v systemd-vmdata:/data \
  --secret victoriametrics_admin_password,type=env,target=httpAuth_password \
  docker.io/victoriametrics/vmbackup:latest \
  -envflag.enable -httpAuth.username="admin" -storageDataPath=/data -snapshot.createURL=http://metrics.janedoe.com:8428/snapshot/create -dst=fs:///backup
```

- Restore

```bash
systemctl stop victoriametrics
podman run --replace -it --name=vmrestore \
  -v /root/backups/metrics:/backup -v systemd-vmdata:/data \
  docker.io/victoriametrics/vmrestore:latest \
  -storageDataPath=/data -src=fs:///backup
systemctl start victoriametrics
```
