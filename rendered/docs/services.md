# Services

Container catalog, host services, observability and backups. Hostnames use the placeholder
`janedoe.com`; subnets are the `vars.template.yml` placeholders.

- Every container is a Podman quadlet (`src/services/<service>/*.container`) with a static IP on its
  node's bridge network ([ADR 0001](adr/0001-podman-quadlets-over-kubernetes.md))
- The catalog is what the repo defines; what runs is whatever `install_svcs.sh` installed
  (`systemctl list-units "*.service"` on the node)
- Raw list: `grep -rn "^IP=" src`, which also finds the shared services' drop-ins
  (`src/nodes/<node>/<container>.container.d/`)
- Not in use, so not in any `inventory.yml` or the tables below, though their quadlets exist:
  frigate and the `wyoming` quadlets piper, whisper and openwakeword (websvcs)

## secsvcs: identity, certificates, observability (pve1, 10.10.0.0/24)

| IP | Service | Image | Purpose | URL |
| ----- | --------- | ------- | --------- | ----- |
| .3 | postgres | postgres | Storage for Authelia, LLDAP, Gatus, Grafana and Vaultwarden | pgdb (internal DNS only) |
| .4 | lldap | lldap | User/group directory | ldap.janedoe.com |
| .5 | authelia | authelia | SSO portal, OIDC provider | auth.janedoe.com |
| .6 | traefik | traefik | Node ingress, TLS termination | secproxy.janedoe.com |
| .7 | victoriametrics | victoriametrics | Metrics TSDB | metrics.janedoe.com |
| .8 | victorialogs | victorialogs | Log storage/query | logs.janedoe.com |
| .9 | gatus | gatus | Uptime checks | uptime.janedoe.com |
| .10 | alertmanager | alertmanager | Alert routing | alert.janedoe.com |
| .11 | vmalert | vmalert | Alert rule evaluation | vmalert.janedoe.com |
| .12 | grafana | grafana-oss | Dashboards | graph.janedoe.com |
| .13 | ntfy | ntfy | Push notification server | push.janedoe.com |
| .14 | ntfy-alertmanager | ntfy-alertmanager | Alertmanager → ntfy bridge | ntfy-alertmanager.janedoe.com |
| .15 | olive_tin | olivetin | Web buttons for admin actions (via SSH dispatcher) | command.janedoe.com |
| .16 | crowdsec | crowdsec | IP bans from the logs, LAPI for the VPS's bouncer ([Security](security.md#the-edge-haproxy)) | crowdsec (internal DNS only), port 8455 |
| .17 | vaultwarden | vaultwarden/server | Password manager, public, SSO-only via Authelia | vault.janedoe.com |
| .18 | ntfy_idp_push | ntfy-idp-push | People's ntfy accounts from LLDAP; Authelia's mobile push over ntfy once Authelia can call it (authelia#7647) | idp-push.janedoe.com |
| .20 | fluentbit | fluent-bit | Journal → VictoriaLogs forwarder | n/a |
| .23 | crowdsec_appsec | crowdsec | WAF for the node's Traefik ([Security](security.md#the-edge-haproxy)) | n/a |

## websvcs: user-facing web apps (pve2, 10.11.0.0/24)

| IP | Service | Image | Purpose | URL |
| ----- | --------- | ------- | --------- | ----- |
| .6 | traefik | traefik | Node ingress, TLS termination | webproxy.janedoe.com |
| .7 | vmagent | vmagent | Local metrics scraper | n/a |
| .8 | nginx | nginx | Static site + error pages | `www.janedoe.com`, apex |
| .9 | homepage | homepage | Service dashboard | dash.janedoe.com |
| .10 | isso | isso | Blog comments | comment.janedoe.com |
| .17 | linkding | linkding:latest-plus, Debian-upgraded on websvcs | Bookmarks and page archive | archive.janedoe.com |
| .18 | readeck | readeck | Read-it-later reader | read.janedoe.com |
| .19 | copyparty | copyparty/ac | File server (behind Authelia) | files.janedoe.com |
| .20 | fluentbit | fluent-bit | journald → VictoriaLogs forwarder | n/a |
| .21 | storyteller | storyteller:web-v2 | Read-along book library, OPDS | books.janedoe.com |
| .22 | calliope | built from babraham123/TTS-Narrated-Ebook-Creator | GPU batch job: EPUB → read-along EPUB | n/a |
| .23 | crowdsec_appsec | crowdsec | WAF for the node's Traefik ([Security](security.md#the-edge-haproxy)) | n/a |
| .24 | bookmark_handoff | built from babraham123/bookmark-handoff | linkding `toread` → Readeck, Readeck `listen` → Calliope inbox, linkding `tolisten` → video inbox (timer) | n/a |
| .25 | yt_to_audiobook | built from babraham123/yt-to-audiobook | Batch job: YouTube audio + captions → read-along EPUB for Storyteller | n/a |
| .26 | car_ingest | built from babraham123/car-ingest | Car Scanner `.brc` recordings and WiCAN or ELM327 `.jsonl.gz` batches in copyparty's `/car` → VictoriaMetrics, every 15 min (timer); files from a source not in `cars.sources` wait | n/a |
| .50 | finance_exporter | built from babraham123/finance-exporter | Market prices, FRED rates and Treasury yields for VictoriaMetrics | n/a |

- `nginx` serves `/var/opt/nginx/www` by subdomain (`www/`, `wifi/` (redirects to the AP's admin
  page), shared `error/`; `src/services/nginx/nginx.conf.j2`)
- `www` links to `/var/opt/nginx/releases/<UTC timestamp>/`, so a deploy or rollback is an atomic
  symlink swap; the container mounts all of `/var/opt/nginx` at `/srv`
- The content isn't in this repo, e.g. [homesite](https://github.com/babraham123/homesite) deploys
  with its own `tools/deploy_src.sh`; this repo owns the nginx config and quadlet

linkding, Readeck, Calliope, yt_to_audiobook and Storyteller form one pipeline, joined by
host timers and path units; see the [reading guide](guides/reading.md). The calliope and
yt_to_audiobook images carry their own batch runners (`/opt/*_batch.py`, from each repo's
`batch/`), which their quadlets run: one book or video from the inbox per run.

## homesvcs: home automation (pve1, 10.12.0.0/24)

| IP | Service | Image | Purpose | URL |
| ----- | --------- | ------- | --------- | ----- |
| .6 | traefik | traefik | Node ingress, TLS termination | homeproxy.janedoe.com |
| .7 | vmagent | vmagent | Local metrics scraper | n/a |
| .8 | mosquitto | eclipse-mosquitto | MQTT broker | mqtt (internal DNS only) |
| .9 | zigbee2mqtt | zigbee2mqtt | Zigbee ↔ MQTT bridge | zigbee.janedoe.com |
| .10 | esphome | esphome | ESP32/ESP8266 firmware builder, OTA updates ([guide](guides/esphome.md)) | iot.janedoe.com |
| .11 | home_assistant | home-assistant | Home automation hub | home.janedoe.com |
| .20 | fluentbit | fluent-bit:5.1 | Journal → VictoriaLogs forwarder | n/a |
| .23 | crowdsec_appsec | crowdsec | WAF for the node's Traefik ([Security](security.md#the-edge-haproxy)) | n/a |

## vpnsvcs: public edge (Linode, 10.13.0.0/24)

| IP | Service | Image | Purpose | URL |
| ----- | --------- | ------- | --------- | ----- |
| .7 | vmagent | vmagent | Local metrics scraper | n/a |
| .20 | fluentbit | fluent-bit | Journal → VictoriaLogs forwarder | n/a |
| .30 | geoip_generator | built from babraham123/haproxy-mapper | Weekly GeoIP maps for HAProxy (timer) | n/a |

## Host-level services (not containerized)

| Host | Service | Purpose |
| ------ | --------- | --------- |
| container VMs | mdns_repeater | Bridge mDNS between VM NIC and Podman network |
| container VMs, vpnsvcs | image_updater (timer) | Nightly image updates behind a Trivy scan ([podman-image-updater](https://github.com/babraham123/podman-image-updater), [Maintenance](maintenance.md#container-images)) |
| container VMs, vpnsvcs, pve1, pve2 | node_exporter | Host metrics |
| websvcs, devtop, gaming | nvidia_gpu_exporter | GPU temperature, power, clocks for the cards pve2 passes through; "GPUs" dashboard |
| pve1, pve2 | vm_watchdog | Resets a VM that froze ([VM watchdog](#vm-watchdog)) |
| pve1 | cert_notifier (timer) | Email warnings before cert expiry (msmtp) |
| pve1 | ct_watch (timer) | Daily ctlogs.dev check for certs the homelab didn't request ([Security](security.md#tls-and-trust-hierarchy)) |
| secsvcs | net_probe (timer) | Hourly pings, speed tests and iperf3 across the network ([net-probe](https://github.com/babraham123/net-probe), pinned by release tag and sha256; [Networking](networking.md#throughput-monitoring)); "Network" dashboard |
| websvcs, vpnsvcs | iperf3_server | iperf3 target for net_probe, `:5201`, secsvcs only |
| pve1 | wan_allowlist (timer) | Every 15 min, the home's public IP onto CrowdSec's `home-wan` allowlist ([Security](security.md#the-edge-haproxy)) |
| pve1 | backup_orchestrator (timer) | Weekly backup run ([Storage and backups](#storage-and-backups)) |
| websvcs | snapraid sync/scrub (timers), smartmontools, smartctl_exporter, hd-idle | Media array parity, disk health and spin-down; "Disks" dashboard |
| vpnsvcs | haproxy | Public ingress ([Networking](networking.md#ingress-the-three-tier-chain)) |
| vpnsvcs | headscale, tailscaled | Mesh VPN coordinator + client |
| vpnsvcs | crowdsec-firewall-bouncer | Drops CrowdSec's banned IPs in nftables ([Security](security.md#the-edge-haproxy)) |
| vpnsvcs | fail2ban | SSH brute-force bans ([Security](security.md#vps-hardening)) |
| vpnsvcs | deadman (timer) | Watches the alerting path from outside ([Observability](#observability)) |
| websvcs | calliope (path + timer) | Starts the Calliope job while its inbox has EPUBs |
| websvcs | yt_to_audiobook (path + timer) | Starts the yt_to_audiobook job while its inbox has requests |
| router | Unbound, mDNS-Bridge, ntopng, Telegraf | DNS, discovery, traffic + metrics |

pve1, pve2, pbs2 and the router serve their own web UIs as pve1/pve2/pbs2/router.janedoe.com:

- websvcs Traefik's ACME routes (`src/nodes/websvcs/traefik/acme_routes.yml.j2`) only obtain the
  certs; requests to them get a 403
- `acme_transfer.sh` (`src/nodes/pve1/certificates/`) installs the certs on each host

### VM watchdog

`src/base/vm_watchdog/vm_watchdog.py` checks each running VM on pve1 and pve2 every 30 seconds
through its QEMU guest agent (the `qemu-guest-agent` service in the guest, enabled per VM in PVE):

- **Frozen** means the agent answered after the VM started, then went silent for 3 minutes in which
  the guest also sent no network traffic and did no disk I/O. A guest that reboots or installs
  updates without its agent keeps doing I/O, so it gets an hour before a reset. A VM whose agent
  never answered is never reset (no agent installed, or still booting)
- **Reset** is `qm stop` and `qm start`, at most 3 times in 6 hours per VM; then it is left as it is
  and `VMWatchdogGaveUp` fires
- **On hold**, checking nothing and starting every VM's silence over afterwards: while paused by
  hand, while `backup_orchestrator` runs, during any vzdump, while apt, dpkg or unattended-upgrades
  runs on the host, and while pve-guests starts or stops the guests. A VM is also skipped while it
  is locked (backup, snapshot), paused by QEMU, or the target of a running PVE task (start,
  shutdown, migrate)
- **Pause by hand** for maintenance a VM goes through without its agent, like a pfSense upgrade:
  `ssh autoadmin@pve1 pause_vm_watchdog` (2 hours, also an OliveTin button) and
  `resume_vm_watchdog`; the pause also ends at the host's next boot
- **Metrics** in `homelab_vm_watchdog.prom` on the host's textfile collector feed the
  `vm_watchdog` alert group in `homelab.yml`

## Observability

Metrics and logs converge on secsvcs; alerts end as phone push notifications. Labels, log fields
and example queries: [queries](queries.md).

```mermaid
flowchart LR
    subgraph sources["Every VM and host"]
        ne["node_exporter"]
        sm["service /metrics endpoints"]
        jd["systemd journal"]
    end

    tg["Telegraf on pfSense"]
    sl["syslogd on pfSense"]

    subgraph agents["Agents"]
        vmagent["vmagent<br/>homesvcs, websvcs, VPS"]
        fb["Fluent Bit<br/>secsvcs, homesvcs, websvcs, VPS"]
    end

    subgraph sec["secsvcs (10.10.0.0/24)"]
        vm["VictoriaMetrics .7<br/>metrics TSDB"]
        vl["VictoriaLogs .8<br/>log store"]
        va["vmalert .11"]
        am["Alertmanager .10"]
        nam["ntfy-alertmanager .14"]
        ntfy["ntfy .13"]
        graf["Grafana .12<br/>dashboards"]
        gatus["Gatus .9<br/>uptime + cert checks"]
    end

    phone["ntfy mobile app"]

    ne -- "scrape" --> vmagent
    sm -- "scrape" --> vmagent
    jd -- "tail" --> fb
    vmagent -- "remote write" --> vm
    ne & sm -- "scrape (secsvcs targets)" --> vm
    tg -- "remote write" --> vm
    fb -- "push" --> vl
    sl -- "syslog UDP :5140" --> vl
    vm -- "rules" --> va
    va -- "alerts" --> am
    am -- "route" --> nam
    nam --> ntfy
    ntfy -- "push" --> phone
    vm -- "query" --> graf
    vl -- "query" --> graf
    gatus -- "scrape" --> vm

    style sources stroke:#4ade80,stroke-width:2px,fill:transparent
    style agents stroke:#fbbf24,stroke-width:2px,fill:transparent
    style sec stroke:#a78bfa,stroke-width:2px,fill:transparent
    classDef src stroke:#4ade80,fill:transparent
    classDef agent stroke:#fbbf24,fill:transparent
    classDef data stroke:#22d3ee,fill:transparent
    class ne,sm,jd,phone src
    class tg,sl,vmagent,fb,va,am,nam,ntfy,gatus agent
    class vm,vl,graf data
```

- **Traefik**, on each VM:
  - Prometheus metrics on a `metrics` entrypoint (`:8082`, Podman network only), `instance`
    secproxy, homeproxy or webproxy
  - JSON access log to stdout; Fluent Bit splits it into fields, keeps only the User-Agent, Referer
    and Remote-User headers, and redacts `access_token`
  - "Traefik" dashboard; `Traefik5xxRate` and `TraefikCertExpiry`
- **journald**: capped at 1 GB per node (`src/base/debian/journald.conf`)
- **VPS** ([ADR 0007](adr/0007-vps-metrics-pushed.md)):
  - The same node_exporter, vmagent and Fluent Bit as the VMs, on its own Podman network with
    nothing published
  - Pushes to secsvcs over the tailnet (`metrics.SITE`, `logs.SITE` pinned in `/etc/hosts`); a 1 GiB
    disk queue rides out an outage
  - vmagent scrapes HAProxy's exporter (`:8405`) and Headscale on the bridge gateway (ufw lets only
    vmagent in), tailscaled and node_exporter
  - `VpsMetricsAbsent` fires on silence, since a pushing host can't raise `up == 0`; `HaproxyDown`
    and `HaproxyBackendConnectErrors` cover the edge; "HAProxy" dashboard
  - Bandwidth: Linode bills what leaves `eth0` past the plan's monthly pool
    (`vps_mb_limit` in `vars.yml`, which vmalert records in bytes as
    `homelab_vps_transfer_pool_bytes` from `plans.yml.j2` so the rules and dashboards stay free of
    Jinja). The "VPS bandwidth" dashboard shows the rolling 30-day `eth0` transmit against it
    (needs `retention.metric_days` of 30 or more), and stacks `eth0` transmit by source:
    `tailnet` is `tailscale0` transmit (WireGuard to home: funnel requests, backups, pushes);
    `derp + headscale` and `funnel` are HAProxy's bytes to clients from the `vpn.SITE` backends
    and the `*svcs` proxies, since DERP ends on Headscale and never touches `tailscale0`; `other`
    is the rest, mostly per-packet headers. `tailscale0` receive stays out: much of it ends on the
    VPS (acks, replies to its pushes, net_probe's iperf3 upload). `VpsTransferHigh` fires at 80%
    of the pool. Per subdomain: the bytes-per-SNI LogsQL query in [queries](queries.md)
- **CrowdSec**: the engine's and LAPI's metrics (`:6060`) scraped on secsvcs, each node's AppSec
  (`appsec:6060`) by that node's scraper, the VPS's firewall bouncer (`:60601` on the bridge
  gateway) by the VPS's vmagent; "CrowdSec" dashboard
- **Scrape targets**: by hand in each node's `src/nodes/<node>/prometheus.yml.j2`, each relabelled
  with `host` = the bare node name (`secsvcs`), the same value as the journal's `hostname` field in
  VictoriaLogs, so one dashboard variable filters both
- **Retention** for metrics, logs and Home Assistant history: `vars.yml`
- **Gatus**, independent of the metrics pipeline:
  - HTTPS checks generated from the `uptime` keys in `src/nodes/<node>/inventory.yml`, every 10
    minutes; every 2 for `uptime_tier: 1` (the login portal, the pages opened first)
  - Every HTTPS check fails with under 14 days of cert left; a `tls://` check covers LDAPS;
    cert_notifier emails cover Postgres and Mosquitto
  - No notifier of its own: results are scraped, and `EndpointDown` and the cert rules fire through
    vmalert
- **Alert rules**, `src/services/vmalert/configs/`, one file per concern; severity `critical` >
  `error` > `warning` > `info` maps to ntfy priority:
  - `homelab.yml`: hosts (`NodeDown`, `DiskAlmostFull`, `DiskFillingIn24h`, `MemoryPressure`,
    `HighLoad`, `HighCpuTemp`, `OomKill`, `SystemdUnitFailed` for any "Homelab:" unit,
    `ServiceRestartLoop`, `ClockSkew`),
    `TargetDown`, `AuthFailureBurst` (Authelia), and the Gatus-fed `EndpointDown`,
    `CertExpiringSoon` (14 days), `CertExpiringCritical` (3 days), and vm_watchdog's
    `VMWatchdogReset`, `VMWatchdogGaveUp`, `VMAgentDown`, `VMWatchdogOnHold`, `VMWatchdogStale`,
    and the image updater's `ImageUpdaterStale` and `ImageUpdateBlocked`; Alertmanager sends
    `ImageUpdateBlocked` only as a Monday-morning email digest, never to ntfy
  - `backups.yml`: `BackupStale`, `BackupNeverRan`, `SnapraidStale`
  - `hardware.yml`: GPUs (`GpuHot`, `GpuThermalThrottling`, `GpuRecoveryNeeded`, `GpuLost`) and
    the media array's SMART (`DiskUnhealthy`, `DiskHot`, `DiskSectorsGrowing`, `DiskCrcErrors`)
  - `network.yml`: `WanSlow` (three speed tests under half the plan), `VpsPathDown`,
    `NetProbeStale`, `NetProbeAbsent`
  - `vps.yml`: `VpsMetricsAbsent`, `HaproxyDown`, `HaproxyBackendConnectErrors`,
    `VpsTransferHigh`; `plans.yml.j2` records plan limits from `vars.yml` as series
  - `crowdsec.yml`: `CrowdsecDown`, `CrowdsecBouncerStale` (no pull in 10 minutes),
    `CrowdsecAppsecDown` (a node's WAF), `CrowdsecNotParsing` (no Traefik line parsed in an hour)
  - `pipeline.yml`: `Watchdog`
  - `health.yml`, `vmagent.yml`, `vmalert.yml`, `vmsingle.yml`, `fluentbit.yml`: the pipeline's own
    components, upstream rule sets
  - "Homelab alerts" dashboard: what is firing and the signals behind it
- **Delivery**:
  - Alertmanager: grouped by alert and instance, 30 s wait, 24 h repeat; emails `+alert@` and
    posts to ntfy-alertmanager
  - Slow alerts repeat less often: 7 d for `backups.yml`, `VpsTransferHigh`, `CarFilesWaiting`
    and `CertExpiringSoon`; 3 d for `TraefikCertExpiry`, `DiskAlmostFull`, `ImageUpdaterStale`
    and `VMWatchdogOnHold`
  - ntfy-alertmanager: severity → ntfy priority, `host` label → tag; pushes to ntfy's `alert` topic
    (the phone app, iOS via ntfy.sh)
  - Mute for maintenance: OliveTin's Alerts buttons (`ssh autoadmin@secsvcs mute_alerts_4h`,
    `unmute_alerts`) add or end a silence on everything but Watchdog; it expires on its own.
    The weekly backup run brackets itself with `mute_backup_run`/`unmute_backup_run`, a silence
    on pve2 and its VMs only, since waking and sleeping pve2 trips their alerts
  - Container-to-container URLs are `<name>.SITE:<port>`, never through Traefik
- **Dead-man switch**, since the path above lives entirely on secsvcs:
  - vmalert's `Watchdog` always fires; Alertmanager routes it to a null receiver
  - `deadman.timer` on the VPS (`src/nodes/vpnsvcs/deadman.sh`, every 5 minutes, over the tailnet)
    checks the alert is in Alertmanager and ntfy is healthy
  - Three failures in a row: an email and a push to a private ntfy.sh topic, neither touching
    secsvcs
  - Annual check: [Maintenance](maintenance.md#alerting-pipeline-test)

## Key data flows

- **Zigbee**: devices → SMLight SLZB-06 coordinator → Zigbee2MQTT → Mosquitto → Home Assistant,
  which records them and exports entity state to VictoriaMetrics
- **Remote admin**: OliveTin (command.janedoe.com, behind Authelia) buttons run allowlisted commands
  over SSH as `autoadmin`, e.g. waking pve2 ([Security](security.md#host-access-the-ssh-dispatcher))

## Storage and backups

- **Container state**: named Podman volumes (`postgres18`, `grafanadata`, `vmdata`, `vldata`,
  `ntfydb`, `vaultwardendata`, `hassdb`, `hassconfig`, `mqttdata`, `z2mdb`, `esphomeconfig`, …),
  `/etc/opt` and `/var/opt`
- **VM disks**: LVM-thin on each host's NVMe, ext4 guests; no ZFS or RAID, backups over redundancy
- **Media array** on pve2: four HDDs on a passed-through SATA card, snapraid parity, mergerfs, owned
  by websvcs. Not backed up; parity is its protection ([pve2 storage guide](guides/pve2_storage.md))
- **pfSense**: the Auto Config Backup package
- **Weekly run**, Saturday 02:00, `backup_orchestrator.service` on pve1. First it dumps the router
  VM to pve1's `local` storage (`/var/lib/vz/dump`, image retention), so the router restores
  without pve2 or PBS, both of which need it. Then it wakes pve2 (PBS) and:
  1. `backup.sh` on every node (homesvcs, secsvcs, vpnsvcs, websvcs, then pve1 and pve2) through the
     SSH dispatcher as `backup` (pve1's runs directly), rebuilding `/var/opt/backups/`:
     - `dumps/`: `pg_dumpall`, Home Assistant's native backup, a Headscale SQLite snapshot
     - `files/`: config trees and small volumes, paths as on the live system; large or rebuildable
       data is excluded by name
     - the node streams the stage as a tar on `backup`'s stdout, with a `SHA256SUMS` manifest, and
       deletes it; pve1 checks the manifest, then replaces `/root/backups/<node>/files/` and adds
       the dumps. Nothing stays on the node between runs
     - `src/base/debian/backup_lib.sh` owns both ends of the stage: the node scripts and the
       orchestrator source it; `src/nodes/pve1/collect_stage.sh NODE` pulls one node by hand
  2. pve1 and pve2: VM images to PBS through the API (`pvesh create /nodes/<n>/vzdump`, snapshot
     mode). devtop and gaming share pve2's GPU: back up the running one, shut it down, back up the
     other, start the first again
  3. pve1 → PBS with `proxmox-backup-client`, encrypted with `/root/secrets/pbs_client.key`:
     - `/root/backups/vpnsvcs` as `host/vpnsvcs` in namespace `pve1`, standing in for the VPS's
       image
     - the rest of `/root/backups` as `host/pve1` in namespace `files`, including `repo/` (the repo
       and `vars.yml`, written by every `tools/deploy_src.sh`)
     - once both succeed the dumps are deleted from pve1; they live only in PBS
  4. `prune.sh` on pve2 (dispatcher `prune`): the PBS prune jobs, then garbage collection. After
     the upload, so this run's snapshots count, and while PBS is up
  5. `acme_transfer.sh`: Traefik's renewed certs onto pve1, pve2, PBS and pfSense, while pve2 is up
  6. pve2 off again if it was off
  - `backup_orchestrator.py` runs the steps, which are in `backup_steps.sh`, each under a 1 h
    limit, so a hung step fails alone and the run moves on. Each step writes its
    `homelab_backup_last_success_timestamp_seconds{step}` metric as it succeeds; `BackupStale`
    fires after 15 days (`src/services/vmalert/configs/backups.yml`). An ntfy summary goes out
    however the run ends, a timeout or signal included
- **Retention**, PBS prune jobs per namespace, set in `src/nodes/pve2/prune.sh`:
  - images (`pve1`, `pve2`, including `host/vpnsvcs`, and the router's copy on pve1's `local`):
    last 1, weekly 2, monthly 2 (`image_retention` in `src/base/debian/backup_lib.sh`)
  - `files`: last 1, weekly 3, monthly 6
- pve1 and pve2 stage all of `/etc`, PVE and PBS configs (`/etc/pve`, `/etc/proxmox-backup`)
  included, so PBS's own config is kept outside PBS
- Restores of a file, a VM or a host: [restore guide](guides/restore.md)
