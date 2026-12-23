# pfSense setup on Proxmox

Setups PVE1 from scratch to run pfsense as a VM on proxmox. You probably want a combo wifi/router on
hand as backup in case you run into any issues.

## Install Proxmox

- Make a [usb
  installer](https://www.lewan.com/blog/2012/02/10/making-a-bootable-usb-stick-on-an-apple-mac-os-x-from-an-iso)
  with proxmox [iso](https://www.proxmox.com/en/downloads/category/iso-images-pve)

```bash
cd Downloads
# The latest proxmox-ve_9.x ISO
hdiutil convert -format UDRW -o proxmox.img proxmox-ve_9.X-Y.iso
mv proxmox.img.dmg proxmox.img
diskutil list
diskutil unmountDisk /dev/disk2
sudo dd if=proxmox.img of=/dev/rdisk2 bs=1m
diskutil eject /dev/disk2
```

- Change boot order to favor USB via BIOS (press F2)
- Boot and run thru installer
- Shell in with root, password
- Connect to network directly for installs, plug eth0 into existing router,
  [src](https://www.cyberciti.biz/faq/setting-up-an-network-interfaces-file/)
  - `sudo nano /etc/network/interfaces`

```text
auto enp2s0
iface enp2s0 inet dhcp
```

`systemctl restart networking`

- Test connection: `ping 1.1.1.1`
- Add proxmox repo, [ref](https://pve.proxmox.com/wiki/Package_Repositories)

```bash
# As root. PVE 9 lists its repos as deb822 .sources files: turn off the enterprise and Ceph ones
sed -i '/^Types:/a Enabled: false' /etc/apt/sources.list.d/pve-enterprise.sources \
  /etc/apt/sources.list.d/ceph.sources
tee /etc/apt/sources.list.d/proxmox.sources > /dev/null <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF
```

- Install desktop env,
  [src](https://pve.proxmox.com/wiki/Developer_Workstations_with_Proxmox_VE_and_X11)

```bash
sudo su
apt update && apt upgrade
apt install -y xfce4 chromium lightdm sudo ufw
adduser manualadmin
usermod -aG sudo manualadmin
ip addr
systemctl start lightdm
# login, reboot
```

- Basic [debian setup](./debian.md)

## pfSense basic setup

### Install pfSense

- Connect to pve console: https://HOST_IP_ADDR:8006/
- Upload pfSense ISO using USB,
  [src](https://www.virtualizationhowto.com/2022/08/pfsense-proxmox-install-process-and-configuration/)
- Create VM
  - 96GB disk, 2 cores, 12GB memory, no network
  - startup order 1 with a 120 s startup delay (`up=120`), so the VMs after it boot once DHCP
    and DNS answer; ssd emulation, discard=1, cache=none
- Enable IOMMU / NIC passthrough,
  [src](https://www.servethehome.com/how-to-pass-through-pcie-nics-with-proxmox-ve-on-intel-and-amd/)
  - BIOS >> Advanced >> CPU Configuration >> VMX >> Enabled
  - `efibootmgr -v` # is grub or systemd
  - `nano /etc/default/grub`

    ```sh
    GRUB_CMDLINE_LINUX_DEFAULT="quiet intel_iommu=on iommu=pt"
    ```

  - `update-grub && reboot`
  - `nano /etc/modules`

    ```text
    vfio
    vfio_iommu_type1
    vfio_pci
    ```

- Check that the drivers are loaded

```bash
reboot
dmesg | grep -e DMAR -e IOMMU | grep able
dmesg | grep remapping
lspci
```

- Add passed thru NICs to VM, via [PCI passthrough](https://pve.proxmox.com/wiki/PCI(e)_Passthrough)
  - VM >> Hardware >> Add >> PCI Device >> Raw Device >> [pick hw id]
  - `lspci -nn -vvv | grep Ethernet` # get hw id
- Pass in a bridge iface as Network Device (see below)
- Plug eth0 into modem, eth1 to WiFi AP
- Start VM and run thru pfSense install via Console,
  [src](https://www.virtualizationhowto.com/2022/08/pfsense-proxmox-install-process-and-configuration/)
  - UFS, GPT
  - Assign Interfaces: WAN=igc0, LAN=igc1, LAN2=igc3, rest as optional
  - Set LAN Interface IPs; the router is `.1` on every subnet
    - LAN: `192.168.1.1/24`, DHCP range `192.168.1.100` - `192.168.1.200`
    - LAN2: `192.168.3.1/24`, DHCP range `192.168.3.100` - `192.168.3.200`
- Log into pfSense GUI
  - Connect eth1 (LAN) directly to laptop
  - Connect to admin console via LAN ip address (192.168.1.1)
  - Go thru Setup Wizard
    - name: router, etc
  - GUI address will change to 192.168.1.1
- Setup WiFi AP
  - `http://tplinkeap.net/`
  - Set all SSIDs to use WPA-Personal, WPA2-PSK security
    - Go to Wireless >> Wireless Settings
    - For each SSID >> Action >> click the edit icon
  - Backup settings
    - Go to System >> Backup & Restore >> click Backup (local)
- Test connectivity / DNS issues,
  [src](https://docs.netgate.com/pfsense/en/latest/troubleshooting/connectivity.html)
  - Disabled IPv6 and DNSSEC (for now)
- Enable auto backup (ACB)

### Add an interface

TODO: integrate these instructions with above

- Go to Interfaces >> Assignments >> Add
- Go to Interface >> OPT4
  - Enable, Description = LAN2
  - IPv4 Configuration Type = Static IPv4
  - IPv4 Address = 192.168.3.1/24
- Go to Services >> DHCP Server >> LAN2
  - Enable, Address Pool Range is 192.168.3.100 - 200
- Go to Firewall >> Rules. Copy existing rules from LAN
- Go to Services >> mDNS Bridge. Add LAN2
- Go to Services >> DNS Resolver >> Network Interfaces. Add LAN2
- Reboot the pfSense VM

### QEMU Agent

[ref](https://forum.netgate.com/topic/162083/pfsense-vm-on-proxmox-qemu-agent-installation/6)

- Go to System >> Advanced >> Admin Access >> Secure Shell
  - Check Enable Secure Shell
- Install and enable agent

```bash
ssh admin@router
fetch https://raw.githubusercontent.com/Weehooey/pfSense-scripts/refs/heads/main/install-qemu-guest-agent.sh
sh install-qemu-guest-agent.sh
```

- Turn off the backup freeze on the VM: the agent can't freeze pfSense's UFS root
  ("Resource deadlock avoided"), so a snapshot-mode vzdump logs an error and goes on
  unquiesced either way. pfSense keeps its config in a file it rewrites atomically, so an
  unquiesced image restores fine.

```bash
# On pve1 as root, with the router's VMID
qm set VMID --agent enabled=1,freeze-fs-on-backup=0
```

### Serial console

pve1 reaches the network only through the router, so when pfSense is down or stuck at a prompt,
the web UI and its VM console are out of reach too. A serial port gives a pfSense console from
pve1's local keyboard and monitor. It adds no access: the socket on pve1 is root-only, and root
there already owns the VM's display and disk.

- Go to System >> Advanced >> Admin Access >> Console Options
  - Check Serial Terminal
  - Keep Primary Console on VGA, so the Proxmox console still shows the menu
- Add the port, then restart the VM

```bash
# On pve1 as root
qm shutdown VMID
qm set VMID -serial0 socket
qm start VMID
qm terminal VMID   # Enter for the menu; exit with Ctrl+O
```

Use it as in [debugging](../debugging.md#serial-console).

### q35 machine type

The VM keeps SeaBIOS; only the machine type changes, and the passed-through NIC ports move to
PCIe root ports (`pcie=1`, which i440fx lacks). Do it at pve1's local console: if the router
doesn't come back, the web UI and SSH go with it. Add the [serial port](#serial-console) first
so `qm terminal` reaches pfSense without the network, and keep a current router image as the
fallback.

Before, while the network works:

- Go to Interfaces >> Assignments and note which `igcN` is WAN, LAN and LAN2
- Enable the serial terminal as above

```bash
# On pve1's local console as root
qm shutdown VMID
qm set VMID --machine q35 \
  --hostpci0 PCI_ADDR,pcie=1 --hostpci1 PCI_ADDR,pcie=1 \
  --hostpci2 PCI_ADDR,pcie=1 --hostpci3 PCI_ADDR,pcie=1
qm start VMID
qm terminal VMID   # watch it boot; the menu must show WAN, LAN and LAN2 on the noted names
```

From the laptop: internet works and the pve1 web UI loads. If pfSense asks to assign interfaces,
answer in `qm terminal` with the noted names (no VLANs; WAN, LAN, then LAN2 as an optional
interface). If it still doesn't come up, roll back and keep the serial port:

```bash
# On pve1's local console as root
qm shutdown VMID
qm set VMID --delete machine \
  --hostpci0 PCI_ADDR --hostpci1 PCI_ADDR --hostpci2 PCI_ADDR --hostpci3 PCI_ADDR
qm start VMID
```

### System Patches

Apply security updates and fixes since the last release

- Go to System >> Package Manager
- Install the System_Patches package
- Go to System >> Patches
- Click "Apply All Recommended"

### Bufferfloat

Improve latency when under heavy load

- Follow all the steps in Netgate's
  [CoDel limiters recipe](https://docs.netgate.com/pfsense/en/latest/recipes/codel-limiters.html).
  That includes:
  - Run the load test
  - Create a download limiter and queue
  - Create an upload limiter and queue
  - Create a floating rule

## Networking

### Share connectivity with the PVE host and other VMs

- Configure `vmbr0` to be static, use the LAN network and have no physical interface.
  - Paste in `src/nodes/pve1/interfaces`
    - `sudo nano /etc/network/interfaces`
  - Paste in `src/nodes/pve1/resolv.conf`
    - `sudo nano /etc/resolv.conf`
- In pfSense,
  - Attach `vmbr0` as a network device
  - Enable the interface as a LAN with a static address
  - Enable the DHCP service, create a static lease for each PVE host
    - Go to Services >> DHCP Server >> PVE1 >> DHCP Static Mappings
  - Copy the firewall rules from an existing LAN and apply them
- Reboot the host

### Custom subdomains

- Go to Services >> DNS Resolver
- Add host overrides
- Under Network Interfaces, select all the local ones. Exclude WAN and the "IPv6 Link-Local" ones.
- On your computer (MacOS), go to Settings >> Network >> Wi-Fi >> Details >> DNS
  - Delete the old DNS Servers
  - Add 192.168.1.1, 1.1.1.1 (Chrome only uses 8.8.8.8 if it's present in the list)
  - Add `janedoe.com` to Search Domains

For local-only overrides of existing routes

- Go to Services >> DNS Resolver
- Set "System Domain Local Zone Type" to "Redirect"
- Paste `src/services/dns/unbound.conf` into "Custom options"

### Certificate

- Setup cert import

  ```bash
  wget https://raw.githubusercontent.com/stompro/pfsense-import-certificate/master/pfsense-import-certificate.php
  scp pfsense-import-certificate.php admin@router:/root
  rm pfsense-import-certificate.php
  ```

  - The default cert `webConfigurator default` stays until the first import replaces it in the web
    GUI ([ACME certificates](./pve1.md#acme-certificates))
- Setup API access, [Ref](https://github.com/jaredhendrickson13/pfsense-api)

```bash
# Reinstall after update
pkg-static add https://github.com/jaredhendrickson13/pfsense-api/releases/latest/download/pfSense-2.9.0-pkg-RESTAPI.pkg && /etc/rc.restart_webgui
```

### mDNS

[src](https://forums.lawrencesystems.com/t/avahi-with-google-chromecast-on-pfsense/2074/4)

- Go to System >> Package Manager
- Install the mDNS-Bridge package
- Go to Services >> mDNS Bridge
  - Enable daemon
  - Select all the available interfaces
  - Save

### VLANs

The goal is to divide up the WiFi interface (LAN) into 3 VLANs:

- WiFiTrusted: 10
- WiFiIoT: 11
- WiFiGuest: 12

Repeat these steps for each VLAN. This is similar to the "Add an interface" section above.

- Go to Interfaces >> Assignments >> VLANs >> Add
  - Set the parent interface to lan, the VLAN tag to the ID # and the description to the VLAN name.
- Go to Interfaces >> Interface Assignments
  - Under "Available ...", select the VLAN and click Add
  - Click the new interface (OPT#).
    - Enable, Description = VLAN name
    - IPv4 Configuration Type = Static IPv4
    - IPv4 Address has the VLAN ID in the 3rd octet and ends in `.1` (example:
      192.168.10.1/24)
- Go to Services >> DHCP Server >> VLAN name
  - Enable, Address Pool Range is SUBNET.10 - SUBNET.254
- Trusted only: Go to Services >> mDNS Bridge. Add WiFiTrusted

Now work on the firewall rules.

- Go to Firewall >> Aliases >> IP >> Add
  - Name, description = RFC1918
  - Type = Network(s)
  - 192.168.0.0/16, 172.16.0.0/12, 10.0.0.0/8
- Create another alias for IPv6Local, fc00::/7, fe80::/10
- Go to Firewall >> Rules
  - All: Copy existing rules from LAN
  - WiFiIoT, WiFiGuest: Create the following rules
    - Block IPv4+6 TCP WiFiIoT subnets to This Firewall (self) 443
    - Allow IPv4+6 WiFiIoT subnets to WiFiIoT address
    - WiFiIoT only, the allowlisted services ([networking](../networking.md#vlans)), above the
      RFC1918 block:
      - Allow IPv4 TCP WiFiIoT subnets to 192.168.4.21 port 443 (Home Assistant, via
        homesvcs's Traefik). A browser there without a session stops at the redirect to `auth.`,
        which stays blocked: the rule is for devices, not for signing in from this network.
      - Allow IPv4 TCP WiFiIoT subnets to 192.168.4.21 port 8883 (Mosquitto; clients need a
        cert from the internal CA)
    - Block IPv4 WiFiIoT subnets to RFC1918
    - Block IPv6 WiFiIoT subnets to IPv6Local
    - Move the default allows down here

TODO: configure wired VLANs when I get a proper switch (planning/camera-webrtc/issues/07);
WiredIoT gets the WiFiIoT rules, exceptions included

### WiFi continued

- Open the admin console: `http://tplinkeap.net/` while on one of the trusted SSIDs.
- Create SSIDs for each of the new VLANs
  - Go to Wireless >> Wireless Settings
    - machines - disable broadcast
    - welcome - enable guest
- Assign the SSIDs to VLANs. For now omit the one you're currently connected to.
  - Go to Wireless >> VLAN. Enable and set the VLAN ID
- Enable admin console access
  - Go to Management >> Management Access >> Management VLAN
  - Enable on VLAN ID 10
  - Connect to the other trusted SSID and refresh the page
- Assign the previous trusted SSID to the trusted VLAN
- Backup

### Tailscale outbound NAT

Endpoint-independent mapping (EIM) lets Tailscale peers connect directly.

- Go to Firewall >> Aliases >> IP >> Add
  - Name = TS_NETS, Type = Network(s)
  - 192.168.4.0/24, 192.168.2.0/24, 192.168.10.0/24, 192.168.20.0/24
- Go to Firewall >> NAT >> Outbound
  - Select "Hybrid Outbound NAT rule generation", Save
  - Add a rule at the top
    - Interface = WAN, Address Family = IPv4, Protocol = UDP
    - Source = Network or Alias, TS_NETS
    - Translation Address = WAN address, Port blank
    - Static Port unchecked (EIM has no effect with it)
    - Endpoint-independent Mapping checked
  - Save, Apply Changes
- Go to Services >> UPnP IGD & PMP, leave it disabled
- Verify from a LAN client: `tailscale netcheck` shows `MappingVariesByDestIP: false` and an empty
  `PortMapping`

### Tailscale package patch

`src/nodes/router/tailscale.patch` patches the Tailscale package's runtime files (built on package
0.1.12, CE 2.9.2; started from branch `tailscale-router-0.1.10` of the FreeBSD-ports fork):

- A `SNAT Subnet Routes` checkbox (pfsense/FreeBSD-ports#1462). Unchecked, tailscaled runs with
  `TS_DEBUG_NETSTACK_SUBNETS=0`, so the kernel forwards tailnet traffic through pf and LAN hosts
  see the client's 100.x address. `--snat-subnet-routes=false` is passed only on Tailscale ≥ 1.104,
  the first FreeBSD build that defines it.
- The auth key stays out of the system log, and is passed only when the node needs to log in,
  through a temporary file: `tailscale up` prints its flags back when it rejects them.
- A restart waits for the old tailscaled to exit, so new settings always reach the new one.

A package update overwrites the patched files; System >> Patches then lists the patch as not
applied. Re-apply it as below. When Test fails, the package's files changed: copy the three files
off the router, rebase the patch on them, and check `pkg query '%n %v' pfSense-pkg-Tailscale`
against the version above.

- Go to System >> Patches >> Add (or edit the existing one)
  - Description = `Tailscale: SNAT knob, auth key, restart`
  - Patch Contents: the file, copied raw so its tabs and trailing space survive
    (`pbcopy < src/nodes/router/tailscale.patch`)
  - Path Strip Count = 1, Base Directory = `/`, Auto Apply off
  - Save, Test (must report it can be applied), Apply
- Go to Firewall >> Rules >> Tailscale, add pass rules, Apply. Kernel-forwarded packets meet pf
  here; without them they hit the default deny. Set Protocol = Any on both: the form defaults to
  TCP, which passes web checks but drops UDP (Moonlight's 47998–48000, QUIC, DNS).
  - Subnet routes: IPv4+IPv6, source `100.64.0.0/10` and `fd7a:115c:a1e0::/48`, destination the
    advertised subnets
  - Exit node: IPv4, source `100.64.0.0/10`, destination the `RFC1918` alias with Invert match
- Check that both rules read `*` in the Protocol column, and that UDP crosses: Moonlight from the
  tailnet to the gaming VM.
- Go to Firewall >> NAT >> Outbound, add a rule: WAN, IPv4, protocol any, source `100.64.0.0/10`,
  translation WAN address, Static Port and EIM off. Exit-node traffic otherwise leaves with its
  100.x source.
- Go to VPN >> Tailscale >> Settings, uncheck SNAT Subnet Routes, Save. Check from the shell:

```sh
grep -c wait_for_tailscaled_exit /usr/local/etc/rc.d/pfsense_tailscaled    # 3
/usr/local/etc/rc.d/pfsense_tailscaled restart
procstat -e $(pgrep -x tailscaled) | grep -o 'TS_DEBUG_NETSTACK_SUBNETS=0'
tailscale debug prefs | grep -i -A2 autoupdate                             # "Apply": false
grep -E 'Bringing up|Setting runtime|already running|killing it' /var/log/system.log | tail -n 4
```

- From a phone on mobile data, open the Proxmox UI on pve1: pveproxy's access log shows the phone's
  100.x address. Browse through the exit node. Both still work after Status >> Filter Reload and a
  reboot.

### Tailscale from FreeBSD's packages

Netgate's repo lags FreeBSD's `security/tailscale` port (CE 2.9.0 ships 1.98.5). Install FreeBSD's
package and lock it until Netgate catches up. Run from the LAN, not over the tailnet, with the
patch above already applied.

Tailscale 1.106 picks its WireGuard handshake per peer from the capability version Headscale
reports for that peer, and Headscale before 0.29.8 reports the wrong one: a 1.106 router and a
1.104 VPS then ping each other (disco) but pass no traffic, and public ingress stops. Before moving
the router to 1.106 or later, check `headscale version` on the VPS is 0.29.8 or later
([upgrade](vpnsvcs.md#upgrade)).

- Pause the vm_watchdog (`ssh autoadmin@pve1 pause_vm_watchdog`), back up the pfSense config, and
  take a disk-only snapshot on pve1 (the passthrough NICs rule out RAM state)

```bash
# On pve1 as root
qm list | grep -i router
qm snapshot VMID pre-tailscale --description "before FreeBSD's tailscale"
```

- Check that FreeBSD's repo key is on the router; stop if `trusted` is empty

```sh
# On the router as root
tailscale version
pkg config abi
ls /usr/share/keys/pkg/trusted
```

- Fetch the package through a throwaway repo config, so pkg checks FreeBSD's signature

```sh
mkdir -p /root/fbsd-repo /root/fbsd-pkgs
cat > /root/fbsd-repo/FreeBSD.conf <<'CONF'
FreeBSD-latest: {
  url: "pkg+https://pkg.freebsd.org/${ABI}/latest",
  mirror_type: "srv",
  signature_type: "fingerprints",
  fingerprints: "/usr/share/keys/pkg",
  enabled: yes
}
CONF
export IGNORE_OSVERSION=yes    # FreeBSD's packages are built for an older 16-CURRENT than pfSense's
pkg -R /root/fbsd-repo update -f
pkg -R /root/fbsd-repo rquery '%n %v %dn' tailscale    # newest version; ca_root_nss is already on pfSense
pkg -R /root/fbsd-repo fetch -y -o /root/fbsd-pkgs tailscale
```

- Install, lock (so a package reinstall or pfSense update can't bring Netgate's back), restart

```sh
pkg add -f /root/fbsd-pkgs/All/Hashed/tailscale-*.pkg
pkg lock -y tailscale
/usr/local/bin/tailscaled --version                # runs; a failure here means an ABI mismatch
/usr/local/etc/rc.d/pfsense_tailscaled restart
```

- Verify: the new `tailscale version`; `tailscale up --help 2>&1 | grep -c snat-subnet-routes` is
  `1`; the "Bringing up" line ends in `--snat-subnet-routes=false`; `tailscale debug prefs` shows
  `"NoSNAT": true`; `pfctl -s Anchors | grep -ci tailscale` is `0`; then the patch section's checks.
  In VictoriaLogs, `_time:15m app_name:tailscale` shows the start and
  `_time:1d app_name:* (tskey OR "auth-key")` returns nothing.
- Verify the VPS path, which the LAN checks above don't cover: `tailscale ping --tsmp -c 2 VPS_TS_IP`
  answers, `tailscale status | grep vpnsvcs` shows a non-zero `rx`, and a public site loads from
  outside. No answer with a growing `tx` and `rx 0`: roll back.
- Resume the vm_watchdog (`ssh autoadmin@pve1 resume_vm_watchdog`). After a few days, delete the
  snapshot (`qm delsnapshot VMID pre-tailscale`) and `rm -r /root/fbsd-repo /root/fbsd-pkgs`.
- Rollback: `pkg unlock -y tailscale`, `pkg install -f -y -r pfSense tailscale`, restart
  `pfsense_tailscaled`; or `qm rollback VMID pre-tailscale`.
- Once Netgate's repo reaches the same version, unlock and reinstall from the pfSense repo.

## PVE1 remaining setup

Do the following sections from the [proxmox guide](./proxmox.md):

- VM Management
- Networking
- Monitoring

## Automation

Create a mechanism to programmatic execute commands remotely

- Install the homelab source code

```bash
# From your local machine
out=$(mktemp -d)/homelab-rendered
tools/render_src.sh "$out"
tools/upload_src.sh router "$out"
```

- Create autoadmin user
  - Go to System >> User Manager >> Add
  - Username = autoadmin, Password
  - Add Privileges
    - User - System: Shell account access
    - User - Config: Deny Config Write
- Enable key based access

```bash
ssh admin@router
pkg install sudo

/root/router-src/commands.sh install_dispatcher
```

## Monitoring

Upload to Victoria Metrics:

- Get the metrics admin password from secsvcs

```bash
ssh manualadmin@secsvcs
sudo /root/homelab-rendered/src/base/podman/get_secret.sh victoriametrics_admin_password
exit
```

- Install the plugins

```bash
ssh admin@router
cd /root/router-src/plugins
cp telegraf_* /usr/local/bin
chmod 555 /usr/local/bin/telegraf_*
```

- Go to System >> Package Manager
- Install the Telegraf package
- Go to Services >> Telegraf
- Set Enable, Telegraf Output = `InfluxDB`, InfluxDB Server = `https://metrics.janedoe.com`,
  InfluxDB Database = pfsense, InfluxDB Username = admin, InfluxDB Password
- In Additional configuration, paste in `telegraf.conf`

Monitor traffic flows, [ref](https://www.youtube.com/watch?v=P8oxTUoF2Nw):

- Go to System >> Package Manager
- Install the nmap package
- Install the ntopng, ntopng-data package
- Go to Diagnostics >> ntopng Settings
- Set ntopng Admin Password, select all interfaces
- Use the MaxMind license key from the pve1 secrets file
- Leave this disabled unless you want to investigate an issue

Watch for new devices:

- Go to System >> Package Manager
- Install the ARPwatch package
- Go to Service >> ARPwatch
- Add `jdoe@gmail.com` to "Notifications recipient"
- Set "Enable Arpwatch"

Service Watchdog:

- Go to System >> Package Manager
- Install the Service Watchdog package
- Go to Services >> Service Watchdog
- Add all of the services present (especially Tailscale and sshd)

### Remote logging

System notices go to VictoriaLogs on secsvcs over UDP syslog; firewall and DNS events stay local,
being mostly scanner noise and query volume. secsvcs's ufw admits only `192.168.4.1`
([secsvcs guide](./secsvcs.md#networking)).

- Go to Status >> System Logs >> Settings
- Log Message Format = syslog (RFC 5424), so timestamps carry the year and the UTC offset
- Remote Logging Options:
  - Enable Remote Logging, Source Address = PVE1, IP Protocol = IPv4
  - Remote log servers = `192.168.4.20:5140`
  - Remote Syslog Contents: System Events, DHCP Events, General Authentication Events, Gateway
    Monitor Events, Routing Daemon Events, Network Time Protocol Events. Leave Everything, Firewall
    Events and DNS Events off; VPN Events covers IPsec and OpenVPN, not Tailscale
- Check from the laptop: `_time:10m app_name:*` in the logs UI lists pfSense's daemons

## Updates

- Pause the vm_watchdog on pve1 for 2 hours, so it can't reset the router mid-upgrade

```bash
ssh autoadmin@pve1 pause_vm_watchdog
```

- Backup the pfsense VM image
- Backup the pfsense config
- Uninstall all of the pfsense pkgs if recommended
- Apply the upgrade and reboot
- Restore the pfsense config and re-install all pkgs
- If necessary, manual re-install pkgs
- Re-apply the [Tailscale package patch](#tailscale-package-patch); check that `tailscale` is
  still locked (`pkg lock -l`) or reinstall [FreeBSD's](#tailscale-from-freebsds-packages)
- Resume the vm_watchdog

```bash
ssh autoadmin@pve1 resume_vm_watchdog
```

## USB Ethernet adapter (optional)

I found the USB passthru to be a little flaky, after which I would have to restart pfsense.

- Do the USB Passthrough section the [proxmox guide](./proxmox.md)
- Do additional setup if it's not autodetected,
  [ref](https://getlabsdone.com/how-to-fix-usb-ethernet-not-recognized-by-pfsense/)
- Add the new interface, see above

## References

### Networking

- <https://docs.netgate.com/pfsense/en/latest/recipes/virtualize-proxmox-ve.html#basic-proxmox-ve-networking>
- <https://forum.proxmox.com/threads/proxmox-isp-modem-without-a-router.105338/>
- <https://forum.proxmox.com/threads/proxmox-management-interface-and-pfsense.120231/>
- <https://developers.redhat.com/blog/2018/10/22/introduction-to-linux-interfaces-for-virtual-networking#>
- <https://pve.proxmox.com/wiki/Network_Configuration>
- <https://pve.proxmox.com/pve-docs/chapter-sysadmin.html#_choosing_a_network_configuration>

### VM sizing

- <https://docs.netgate.com/pfsense/en/latest/hardware/size.html>
- <https://www.intel.com/content/www/us/en/products/sku/212328/intel-celeron-processor-n5105-4m-cache-up-to-2-90-ghz/specifications.html>
- <https://www.reddit.com/r/Proxmox/comments/u3imdm/how_bad_is_the_overcommitting_of_cpu_and_memory/>
- <https://www.aliexpress.us/item/3256804315368607.html?spm=a2g0o.order_detail.order_detail_item.3.3a7cf19cWI0ORL&gatewayAdapt=glo2usa&_randl_shipto=US>

### Other

- <https://www.servethehome.com/new-fanless-4x-2-5gbe-intel-n5105-i226-v-firewall-tested/>
- <https://pve.proxmox.com/wiki/Pci_passthrough>
- <https://pve.proxmox.com/wiki/SPICE>

### Ad Block (optional)

I found DNS based blocking to be too limiting / finicky. Instead I now use browser extensions. In
case you're still interested, see [ref](https://www.youtube.com/watch?v=xizAeAqYde4)

- Go to System >> Package Manager
- Install the pfBlockerNG-devel package
- Go to Firewall >> pfBlockerNG
- Run thru wizard
  - inbound interface = internet facing, outbound = internal LAN ones
  - Ensure the VIP Address does not lie within any networks
- Geo data:
  - Use the MaxMind acct # and license key from the pve1 secrets file
  - Go to IP, add license key and account id
- Go to DNSBL
  - Set DNSBL Mode to "Unbound python mode"
  - Enable Wildcard Blocking (TLD)
  - Disable DNS Reply Logging
  - Go to DNSBL Groups
    - TODO ???
