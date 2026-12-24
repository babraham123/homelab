# VPN Services setup

- Buy a domain name from a DNS registrar / provider (ie Namecheap)
  - In the future may need to use Cloudflare as the provider (while using the existing registrar)

## Linode

### Basic setup

- Setup smallest, CPU shared VM in [Linode](https://www.linode.com/)
- Basic [Debian Linux setup](./debian.md)
  - `ssh root@12.34.56.78`

### Security hardening

- Move the ssh port

```bash
ssh manualadmin@12.34.56.78
sudo su
# write "Port 2202"
vim /etc/ssh/sshd_config
ufw allow 2202/tcp
ufw reload
systemctl restart ssh
exit
```

- Firewall rules

```bash
ssh -p 2202 manualadmin@12.34.56.78
sudo su
ufw deny 22/tcp
ufw allow http
ufw allow https
ufw allow 3478
ufw allow 41641
ufw enable
```

- Block brute force attempts with fail2ban (`src/nodes/vpnsvcs/jail.local`)

```bash
cd /root/homelab-rendered
src/nodes/vpnsvcs/install_svcs.sh fail2ban

# Verify the jails
fail2ban-client status sshd
fail2ban-client status recidive
fail2ban-client -d | grep "'sshd'.*port"
fail2ban-client get logtarget
```

### VPN setup

- Setup Headscale ([src](https://headscale.net/stable/setup/install/official/))

```bash
mkdir -p /etc/opt/secrets
chmod 711 /etc/opt/secrets
src/nodes/vpnsvcs/install_svcs.sh headscale
cp src/services/headscale/headscale_private.yaml /etc/headscale/config.yaml
systemctl restart headscale
```

- Create an A record in your DNS provider that maps the `vpn` subdomain to Linode's public IP
  ([src](https://www.namecheap.com/support/knowledgebase/article.aspx/9776/2237/how-to-create-a-subdomain-for-my-domain/))
- Create pre-auth key

```bash
headscale completion bash > /etc/bash_completion.d/headcompletion
headscale users create admin
headscale --user USER_ID preauthkeys create --expiration 100y
```

## Remote access

- Install HAProxy first: Headscale listens on 8443 (and 8080 for its certificate), and only
  HAProxy maps 443 and 80 to them, so nothing can log in without it

```bash
sudo su
cd /root/homelab-rendered
src/nodes/vpnsvcs/install_svcs.sh haproxy
```

- For home network, use Tailscale plugin on pfSense
  ([src](https://www.wundertech.net/how-to-set-up-tailscale-on-pfsense/),
  [ref](https://davidisaksson.dev/posts/tailscale-on-pfsense/))
  - Install the Tailscale package (Go to System >> Package Manager)
  - Go to VPN >> Tailscale
  - Setup as an [Exit Node](https://headscale.net/stable/ref/routes/#exit-node) for the desired
    subnet
  - Apply the [Tailscale package patch](./router.md#tailscale-package-patch)
  - Restart pfSense ([issue](https://github.com/tailscale/tailscale/issues/7780))
  - On the VPN server, enable pfSense's routes, [ref](https://headscale.net/stable/ref/routes/)

```bash
headscale nodes list-routes
# Every route in one call: each call replaces the node's whole approved list
headscale nodes approve-routes --identifier NODE_ID \
  --routes 0.0.0.0/0,::/0,192.168.2.0/24,192.168.4.0/24
```

- Machine users can connect now; skip [Add public endpoint](#add-public-endpoint) for a private VPN

## Add public endpoint

HAProxy sends `vpn` to Headscale and every other subdomain over the tailnet to its VM's Traefik.
Refs: [site-to-site](https://tailscale.com/kb/1214/site-to-site/),
[ACLs](https://tailscale.com/kb/1018/acls/#debugging-acls),
[troubleshooting](https://tailscale.com/kb/1023/troubleshooting/#unable-to-make-a-tcp-connection-between-two-nodes)

- Create the OIDC credentials

```bash
exit
exit
ssh manualadmin@secsvcs
sudo podman run --rmi docker.io/authelia/authelia:latest authelia crypto rand --length 72 --charset rfc3986
sudo podman run docker.io/authelia/authelia:latest authelia crypto hash generate sha2crypt --iterations 1000 --random --random.length 72 --random.charset rfc3986
# Store hashed and raw version of secret under hs_oidc_secret(_hash). id under hs_oidc_id
ssh -t manualadmin@pve1 'sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs'
# Restart authelia to pick up hashed secret version
sudo systemctl restart authelia
exit
```

- Store the secrets

```bash
ssh -p 2202 manualadmin@12.34.56.78
sudo su
# Grab the oidc client id and the raw version of the client secret from the steps above
vim /etc/opt/secrets/hs_oidc_id
vim /etc/opt/secrets/hs_oidc_secret
chown headscale:headscale /etc/opt/secrets/hs_oidc_*
chmod 600 /etc/opt/secrets/*
```

- HAProxy, installed under [Remote access](#remote-access), already routes every subdomain
- Update Headscale
  - `src/nodes/vpnsvcs/install_svcs.sh headscale`
- Update your DNS A record
  - Change the host from `vpn` to all subdomains `*`
  - Add another A record for the bare domain, host = `@`

- Add a DNS CAA record,
  [ref](https://really-simple-ssl.com/instructions/edit-dns-caa-records-to-allow-lets-encrypt-ssl-certificates/)

```text
@ issue      letsencrypt.org
* issue      letsencrypt.org
@ issuewild  ;
* issuewild  ;
@ iodep      mailto:jdoe@gmail.com
* iodep      mailto:jdoe@gmail.com
```

- Create public user and connect, [ref](https://tailscale.com/kb/1080/cli/#up),
  [snat](https://tailscale.com/kb/1214/site-to-site)

```bash
# Create user
headscale users create public
headscale --user USER_ID preauthkeys create --expiration 100y
# Setup client
src/nodes/vpnsvcs/install_svcs.sh tailscaled
tailscale up --login-server https://vpn.janedoe.com:443 --accept-routes --snat-subnet-routes=false --authkey AUTH_KEY
# Clamp MTU and hack ACLs via ufw; prints NET_IFACE_REPLACE_ME for the rules below
src/nodes/vpnsvcs/install_firewall.sh

# Add permanent iptables rules
vim /etc/ufw/before.rules
```

```text
# clamp Tailscale MSS, insert before the *filter
*mangle
:FORWARD ACCEPT [0:0]
-A FORWARD -i tailscale0 -o NET_IFACE_REPLACE_ME -p tcp -m tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
COMMIT

...

# allow outbound ICMP, insert before the COMMIT
-A ufw-before-output -p icmp -m state --state NEW,ESTABLISHED,RELATED -j ACCEPT
-A ufw-before-output -p icmp -m state --state ESTABLISHED,RELATED -j ACCEPT
```

```bash
ufw enable
ufw status verbose
```

- Resolve the telemetry and CrowdSec names to secsvcs over the tailnet, not the VPS's public IP

```bash
cat >> /etc/hosts <<'EOF'
# homelab: telemetry endpoints and CrowdSec's LAPI on secsvcs, reached over the tailnet
192.168.4.20 metrics.janedoe.com logs.janedoe.com alert.janedoe.com push.janedoe.com crowdsec.janedoe.com
EOF
getent hosts metrics.janedoe.com   # should print 192.168.4.20
```

### Optimize search results

- Log into the `Google Search Console` under `jdoe@gmail.com` or another gmail account
- Start verification, enter janedoe.com
- In your DNS provider, add a TXT record with the provided string (use host = @)
- View the insights report

## Machine users (optional)

- Create user and key

```bash
headscale users create USERNAME
headscale --user USER_ID preauthkeys create --expiration 1h
```

- For MacOS, use [Tailscale app](https://headscale.net/stable/usage/connect/apple/), then login

```bash
echo 'alias tailscale="/Applications/Tailscale.app/Contents/MacOS/Tailscale"' >> ~/.zshrc
tailscale login --login-server https://vpn.janedoe.com:443 --accept-routes --auth-key AUTH_KEY

tailscale status
tailscale ping --tsmp other_node
# sudo tailscale set --exit-node=router
```

- For an Apple TV, use the Tailscale app. [Ref](https://tailscale.com/kb/1280/appletv)
  - It gets its own user, so its grants live in `tailscale_extra_acls`: `headscale users create
    appletv`, then register the code the app shows with
    `headscale nodes register --user appletv --key KEY`

- For Debian ([src](https://tailscale.com/kb/1626/install-debian-trixie))

```bash
src/nodes/vpnsvcs/install_svcs.sh tailscaled
sudo tailscale up --login-server https://vpn.janedoe.com:443 --accept-routes --authkey AUTH_KEY
# --exit-node=router
```

- In cloud VM, check connected nodes: `sudo headscale nodes list`

## ACL policy

- Policy: `src/services/headscale/headscale_acl.hujson.j2`, members from `vars.yml` (`users`,
  `tailscale_admin`, `tailscale_extra_acls`)
- Create each user in Headscale under the same name, without the `@`
- Reload after a change

```bash
# after tools/upload_src.sh vpnsvcs ...
cd /root/homelab-rendered/src
cp services/headscale/headscale_acl.hujson /etc/headscale/acl.hujson
# Runs the policy's tests against the DB, which needs headscale stopped
systemctl stop headscale
headscale policy check --file /etc/headscale/acl.hujson --bypass-grpc-and-access-database-directly
systemctl start headscale         # a failing policy is rejected at load
journalctl -eu headscale --no-pager | tail -20
```

- Spot-check from a node: `tailscale debug netmap | jq '.PacketFilter'`, `nc -zv HOST PORT`
- Rollback to allow-all: set `path: ""` under `policy:` in `/etc/headscale/config.yaml` and
  `systemctl restart headscale`

## Guest users

- `guest1` (`group:guests`) reaches the web apps and Moonlight only
- Create a short-lived key per visit

```bash
headscale users create guest1
headscale --user USER_ID preauthkeys create --expiration 1h
```

- On the guest's device, log in as under [Machine users](#machine-users-optional), without
  `--accept-routes` unless they use Moonlight
- Moonlight: add the gaming VM by its LAN IP, then approve the PIN in the Sunshine web UI
- Revoke: `headscale nodes list --user USER_ID`, then `headscale nodes delete -i NODE_ID`

## Telemetry agents

[ADR 0007](../adr/0007-vps-metrics-pushed.md)

- Do the `/etc/hosts` step in [Add public endpoint](#add-public-endpoint)
- Follow the [Podman guide](./podman.md): Install Podman, Networking, Secrets, Monitoring and Image
  updater
- Open the containers' path to secsvcs (`install_network.sh` opened the gateway's exporter
  ports to vmagent)

```bash
sudo su
cd /root/homelab-rendered
POD_IFACE=$(podman network inspect systemd-net | jq -r '.[0].network_interface')
ufw allow in on $POD_IFACE from 10.13.0.0/24 to any port 53 proto udp
ufw route allow in on $POD_IFACE out on tailscale0 to 192.168.4.20 port 443 proto tcp
ufw route allow in on $POD_IFACE out on tailscale0 to 100.100.100.100 port 80 proto tcp
# HAProxy and Headscale re-bind on the gateway; Headscale keeps its OIDC config and policy
src/nodes/vpnsvcs/install_svcs.sh haproxy
src/nodes/vpnsvcs/install_svcs.sh headscale
```

- On pve1: `sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh vpnsvcs`
  - Copy the two passwords and `ntfy_alert_token` from `secsvcs.yaml`; add `docker_hub_username`
    and `docker_hub_token`
- Install and check

```bash
src/base/podman/install_svcs.sh fluentbit
src/base/podman/install_svcs.sh vmagent
ss -ltnp | grep -E ':(8405|9090|9100) '   # 8405, 9090 on 10.13.0.1 only
podman exec vmagent wget -qO- 10.13.0.1:8405/metrics | head -3
podman exec vmagent wget -qO- 100.100.100.100/metrics | head -3   # tailscaled through tailscale0
```

- Verify
  - From outside, `nmap -Pn -p- 12.34.56.78` shows no new ports
  - In VictoriaMetrics, `up{host="vpnsvcs.janedoe.com"}` is 1 for every job
  - `logs.janedoe.com` shows the VPS's journal

## Geoblock by country

- `geoip_generator` rebuilds HAProxy's country maps weekly
- Do [Telemetry agents](#telemetry-agents) first
- On pve1, copy `maxmind_license_key` from `pve1.yaml` into `vpnsvcs.yaml`
  - `sudo /root/homelab-rendered/src/nodes/pve1/secret_update.sh vpnsvcs`

```bash
sudo su
cd /root/homelab-rendered
POD_IFACE=$(podman network inspect systemd-net | jq -r '.[0].network_interface')
NET_IFACE=$(ip -j -4 route show to default | jq -r '.[0].dev')
# Only the generator reaches the internet, for download.maxmind.com
ufw route allow in on $POD_IFACE out on $NET_IFACE from 10.13.0.30 to any port 443 proto tcp
src/nodes/vpnsvcs/install_svcs.sh geoip_generator
systemctl start geoip_generator    # one run now
ls /etc/haproxy/countries | wc -l  # about 250 maps
```

## CrowdSec bouncer

[Security](../security.md#the-edge-haproxy), [ADR 0009](../adr/0009-crowdsec-lapi-on-secsvcs.md)

- Do first: [secsvcs CrowdSec](./secsvcs.md#crowdsec), the `/etc/hosts` step in [Add public
  endpoint](#add-public-endpoint), `install_ca` and [Telemetry agents](#telemetry-agents)
- Reload the Headscale ACL as in [ACL policy](#acl-policy)
- Store the bouncer's LAPI key

```bash
sudo su
# From pve1: age -d -i /root/secrets/age.txt /root/secrets/secsvcs.yaml.age | yq .crowdsec_bouncer_vpnsvcs
vim /etc/opt/secrets/crowdsec_bouncer_key
chmod 600 /etc/opt/secrets/*
```

- Open the LAPI egress and install (`install_network.sh` opened `60601` to vmagent)

```bash
cd /root/homelab-rendered
ufw allow out on tailscale0 from any to 192.168.4.20 port 8455 proto tcp
src/nodes/vpnsvcs/install_svcs.sh crowdsec_firewall_bouncer
nft list tables                       # crowdsec and crowdsec6
journalctl -u crowdsec-firewall-bouncer --no-pager | tail   # no TLS or 403 errors
```

- On secsvcs, `podman exec crowdsec cscli bouncers list` shows a recent pull from `vpnsvcs`
- Test a ban from secsvcs

  ```bash
  sudo podman exec crowdsec cscli decisions add --ip 203.0.113.7 --duration 5m --reason test
  ```

  - On the VPS, `nft list ruleset | grep 203.0.113.7` within 10 s
  - On secsvcs, `sudo podman exec crowdsec cscli decisions delete --ip 203.0.113.7` removes it

- Rotate the key
  - Update both secrets
  - On secsvcs: `podman exec crowdsec cscli bouncers delete vpnsvcs`, `systemctl restart crowdsec`
  - Rerun the install here

## Dead-man switch

- Alerts by email and ntfy.sh when secsvcs's alerting is down
  ([Services](../services.md#observability))
- Do the `/etc/hosts` step in [Add public endpoint](#add-public-endpoint) first
- Store the secrets

```bash
sudo su
# From pve1: age -d -i /root/secrets/age.txt /root/secrets/secsvcs.yaml.age | yq .alertmanager_admin_password
vim /etc/opt/secrets/alertmanager_admin_password
# From pve1: age -d -i /root/secrets/age.txt /root/secrets/pve1.yaml.age | yq .msmtp_password
vim /etc/opt/secrets/msmtp_password
# A long random topic name; subscribe to https://ntfy.sh/<topic> in the phone's ntfy app
LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32 | tee /etc/opt/secrets/deadman_ntfy_topic; echo
chmod 600 /etc/opt/secrets/*
```

- Set up msmtp as on [pve1](./pve1.md#notifications)

```bash
apt install -y jq curl msmtp
vim /etc/apparmor.d/usr.bin.msmtp +82
```

```text
/usr/bin/hostname PUx,
/root/homelab-rendered/src/nodes/vpnsvcs/msmtp_password.sh PUx,
```

```bash
apparmor_parser -r /etc/apparmor.d/usr.bin.msmtp
cp /root/homelab-rendered/src/base/debian/msmtprc /etc
echo test | msmtp -a default jdoe@gmail.com
```

- Install the checker

```bash
/root/homelab-rendered/src/nodes/vpnsvcs/install_svcs.sh deadman
journalctl -u deadman --no-pager | tail       # silent when healthy
```

- State: `/var/lib/deadman/` (`failures` counter, `firing` flag)

## Backup and restore

- pve1's orchestrator runs `backup` weekly; PBS keeps it as `host/vpnsvcs`
  - `dumps/`: the Headscale DB
  - `files/`: `/var/lib/headscale`, `/etc/headscale`, `/var/lib/tailscale`, `/etc/haproxy`,
    `/etc/ssh`, `/etc/ufw`, `/etc/opt`, `/etc/systemd/system`, `/etc/letsencrypt`, `/root/.ssh`
- One file, e.g. the Headscale DB: [restore guide](./restore.md#application-restores)
- The whole VPS onto a new Linode:
  1. Same Debian release; follow this guide up to [VPN setup](#vpn-setup)
  2. From pve1, put the files back

     ```bash
     scp -P 2202 -r /root/backups/vpnsvcs manualadmin@NEW_IP:
     ssh -p 2202 -t manualadmin@NEW_IP 'sudo cp -a vpnsvcs/files/. / && sudo rm -rf vpnsvcs'
     ```

  3. Continue the guide
  4. Restore `dumps/headscale/db-*.sqlite` from PBS `host/vpnsvcs`, then
     `systemctl restart headscale haproxy tailscaled`
  5. Point the public DNS at the new IP; check `headscale nodes list`

## Upgrade

- [Headscale docs](https://github.com/juanfont/headscale/blob/main/docs/setup/upgrade.md)
- Back up first, on pve1: `/root/homelab-rendered/src/nodes/pve1/collect_stage.sh vpnsvcs`
- Verify afterwards, on vpnsvcs. The HTTPS check asks for ntfy's health, a request the VPS already
  makes (`deadman.sh`): any other request from the VPS to a home Traefik, a bare address included,
  fires `ProxyChainBroken` ([networking](../networking.md#the-client-ip)).

```bash
headscale version
sudo headscale nodes list                              # router and vpnsvcs online
sudo tailscale ping --tsmp -c 2 ROUTER_TS_IP           # pong via TSMP
curl -fsS -m 5 https://push.janedoe.com/v1/health   # {"healthy":true}, across the tunnel
```
