# pve1 disaster recovery

Recover pve1 after a dead SSD or a lost trust root (AGE key, private CA, SSH CA, `vars.yml`).

- pve1's host files are outside every VM backup; the weekly run sends them to PBS as `host/pve1`
- Everything in PBS is encrypted with `/root/secrets/pbs_client.key`
- Escrow is planned; until it exists, see [Nothing escrowed](#nothing-escrowed)

## What must exist off-box

- **PBS VM backup**: inside a VM disk
- **PBS host backup**: pve1's `/root/backups`; needs the client key and a token to restore
- **Escrow**: planned
- **Repo backup**: `/root/backups/repo/`, written by `tools/deploy_src.sh`
- **Regenerate**: rebuild with the listed script or guide

### On pve1

| Path on pve1 | What | Covered by | If lost |
| --- | --- | --- | --- |
| `/root/secrets/age.txt`, `age.pub` | AGE identity for every host's secrets file | Escrow, PBS host backup | [Only the AGE key is lost](#only-the-age-key-is-lost) |
| `/root/secrets/pbs_client.key` | PBS client encryption key | Escrow; pve2's `/etc/pve/priv/storage/pbs2.enc` | Nothing in PBS restores; rebuild from the guides |
| `/root/secrets/pve1.yaml.age` | pve1's secrets | Escrow, PBS host backup | Re-enter from `src/nodes/pve1/secrets_template.yaml` |
| `/root/secrets/{secsvcs,homesvcs,websvcs,vpnsvcs}.yaml.age` | each host's secrets, the same file the host has in `/etc/opt/secrets/` | Escrow, PBS host backup, the host's copy | [AGE scenario](#only-the-age-key-is-lost) |
| `/root/secrets/<host>_id_ed25519.pub` | host recipient key | Regenerate | re-`scp` from the host ([pve1 guide](./pve1.md#secrets)) |
| `/root/ca/private/ca.key.pem`, `certs/ca.cert.pem`, `index.txt`, `serial`, `crlnumber` | root CA | Escrow, PBS host backup | [Only the private CA is lost](#only-the-private-ca-is-lost) |
| `/root/ca/intermediate/private/intermediate.key.pem`, `certs/`, `index.txt`, `serial`, `crlnumber`, `crl/` | intermediate CA | Escrow, PBS host backup | same |
| `/root/ca/intermediate/private/*.janedoe.com.key.pem`, `certs/`, `csr/` | service keys and certs | Escrow, PBS host backup | `self_signed_key_gen.sh`, `self_signed_cert_gen.sh` |
| `/root/ca/openssl.cnf`, `/root/ca/intermediate/openssl.cnf` | CA config | Regenerate | `init_ca.sh` |
| `/root/ssh/ca_ssh_key`, `ca_ssh_key.pub` | SSH user CA | Escrow, PBS host backup | [Only the SSH CA is lost](#only-the-ssh-ca-is-lost) |
| `/root/ssh/ca_ssh_host_key`, `ca_ssh_host_key.pub` | SSH host CA | Escrow, PBS host backup | same |
| `/root/ssh/known_hosts`, `public/`, `date_ssh_certs*.txt` | host certs, renewal dates | Regenerate | `ssh_cert_gen.sh`, `ssh_cert_gen_windows.sh` |
| Passphrases of `ca.key.pem`, `intermediate.key.pem`, `ca_ssh_key` | asked for at signing time | Maintainer's offline copy | escrowed keys are useless without them |
| `/root/acme/` | Traefik certs, `date_acme_certs.txt` | Regenerate | `acme_transfer.sh` |
| `/root/.ssh/id_ed25519`, `id_ed25519-cert.pub` | root's client key | Regenerate | [step 10](#10-ssh-root-key-and-host-certs) |
| `/etc/pve/storage.cfg`, `/etc/pve/priv/storage/pbs2.*` | `pbs2` storage, token, key | PBS host backup | [step 3](#3-reconnect-the-pbs-storage) |
| `/etc/pve/qemu-server/*.conf` | VM configs | PBS host backup, PBS VM backup | `qmrestore` |
| `/etc/network/interfaces`, `/etc/resolv.conf` | host network | Regenerate | `src/nodes/pve1/interfaces.j2`, `resolv.conf.j2` |
| `/root/homelab-rendered/` | rendered repo | Regenerate | `tools/deploy_src.sh` |
| `/etc/msmtprc`, host scripts and units, AppArmor edit, node_exporter | host services | Regenerate | [step 11](#11-host-services) |
| `/root/backups/` | every node's files and dumps, `repo/` | PBS host backup | nothing; nodes keep no stage |

### Elsewhere

| Where | What | Covered by | If lost |
| --- | --- | --- | --- |
| `vars.yml` on the workstation | render values | Repo backup, Escrow | [Only vars.yml is lost](#only-varsyml-is-lost) |
| `acme.json` on secsvcs, homesvcs, websvcs | Let's Encrypt account + certs | PBS VM backup | Traefik re-issues on start |
| `/etc/opt/olive_tin/ssh/` on secsvcs | OliveTin's `autoadmin` key + cert | PBS VM backup | `ssh_cert_gen.sh` |
| `/etc/opt/secrets/id_ed25519`, `secrets.yaml.age` on each host | host key + secrets | PBS VM backup; vpnsvcs: `host/vpnsvcs` | new key, re-collect pubkey, `secret_update.sh <host>` |
| pfSense `config.xml` | firewall, VLANs, DHCP, DNS | PBS VM backup, Auto Config Backup | [Router without a VM backup](#router-without-a-vm-backup) |
| ACB device key + encryption password | pulls ACB backups onto a new pfSense | Maintainer's offline copy | ACB backups unusable |
| PBS datastore `backup1` on pve2 | every backup | nothing (offsite planned) | rebuild from the guides |

## Rebuild pve1 from bare metal

- Needs a new SSD, pve2 with its datastore, and `vars.yml`
- No LAN until the router VM is back; work from pve1's console until step 5
- VM restores: [restore guide](./restore.md#a-vm)

### 1. Install Proxmox with a temporary link to pve2

- Install Proxmox as in the [router guide](./router.md#install-proxmox); skip user and desktop steps
- Hostname `pve1.janedoe.com`; the node name must be `pve1`
- Network: the NIC cabled to pve2 (third controller in `lspci -nn | grep -i ethernet`), static
  `192.168.2.250/24`, gateway `192.168.2.1`
  - PCI `BB:00.0` → `enp<N>s0`, `N` = `BB` in decimal
  - `ip -br link`: only cabled ports are `UP`
- Enable IOMMU and vfio ([router guide](./router.md#install-pfsense), "Enable IOMMU / NIC
  passthrough")

### 2. Power on pve2 by hand

- Press pve2's power button; PBS comes up on `192.168.2.10:8007`

### 3. Reconnect the PBS storage

- Key: escrow or pve2's `/etc/pve/priv/storage/pbs2.enc` → `install -m 400` to
  `/root/pbs_client.key`. Not `/root/secrets/` yet: `init_secrets.sh` (step 8) refuses to run once
  that exists
- Token: `pbs2_backup_token` from escrow, or a new one ([Proxmox guide](./proxmox.md#backups))

```bash
# On pve2's console
proxmox-backup-manager cert info | grep Fingerprint

# On pve1
pvesm add pbs pbs2 --server 192.168.2.10 --datastore backup1 --namespace pve1 \
  --username 'pve1@pbs!backup' --password 'TOKEN_SECRET' --fingerprint 'FINGERPRINT' \
  --encryption-key /root/pbs_client.key
pvesm list pbs2
```

### 4. Restore the VMs

- Restore the router, secsvcs and homesvcs; don't start them

```bash
pvesm list pbs2    # newest backup per VMID
qmrestore pbs2:backup/vm/VMID/TIMESTAMP VMID --storage local-lvm
```

- No router backup: [Router without a VM backup](#router-without-a-vm-backup)

### 5. Switch pve1 to its normal network and start the router

- Write by hand, from `src/nodes/pve1/interfaces.j2` and `resolv.conf.j2`:
  - `/etc/network/interfaces`: `vmbr0` static `192.168.4.10/24`, gateway `192.168.4.1`,
    `bridge-ports none`
  - `/etc/resolv.conf`: `search janedoe.com`, `nameserver 192.168.4.1`

```bash
ifreload -a
qm start ROUTER_VMID
ping 192.168.2.10
```

- From a LAN client, open `https://192.168.1.1/`

### 6. Start the remaining VMs

```bash
# pve1
qm start SECSVCS_VMID
qm start HOMESVCS_VMID
# pve2, if not started at boot
qm start WEBSVCS_VMID
qm start DEVTOP_VMID
```

- Log in at `https://auth.janedoe.com`

### 7. Base host setup

- Proxmox repos and `manualadmin`: [router guide](./router.md#install-proxmox)
- [Debian setup](./debian.md) up to, not including, "Homelab Repo"

### 8. Re-render and upload

```bash
# On the workstation, repo root
ssh-keygen -R pve1; ssh-keygen -R pve1.janedoe.com; ssh-keygen -R 192.168.4.10
tools/deploy_src.sh
```

- Check the output for `pve1 upload failed`. `pve1 repo archive failed` and `pve1
  install_dispatcher failed` are expected: pve1 has no `autoadmin` yet (next step)
- On pve1:
  - [Debian setup, Automation](./debian.md#automation): `autoadmin`, `install_dispatcher`
  - [pve1 guide, Configs](./pve1.md#configs)
  - [pve1 guide, Secrets](./pve1.md#secrets): `init_secrets.sh` only; step 9 replaces its new key

### 9. Restore the trust roots

- From PBS, then copy `pve1/files/root/{secrets,ca,ssh,acme,.ssh}` into place. The [restore
  guide](./restore.md#from-pbs)'s token comes from pve1's secrets, which this step restores, so set
  it by hand from step 3:

```bash
/root/homelab-rendered/src/nodes/pve1/install_svcs.sh backup_orchestrator
export PBS_REPOSITORY='pve1@pbs!backup@pbs2.janedoe.com:backup1'
export PBS_PASSWORD='TOKEN_SECRET'
proxmox-backup-client restore host/pve1/TIMESTAMP backups.pxar /tmp/restore --ns files \
  --keyfile /root/pbs_client.key --pattern 'pve1/*'
unset PBS_PASSWORD
```

- Or from escrow, at the paths in [On pve1](#on-pve1)
- Neither: [Nothing escrowed](#nothing-escrowed)
- Permissions, with the PBS key from step 3 moved in:

```bash
mv /root/pbs_client.key /root/secrets/
chmod 700 /root/secrets /root/ca/private /root/ca/intermediate/private /root/ssh/public
chmod 400 /root/secrets/age.* /root/secrets/*.yaml.age /root/secrets/*_id_ed25519.pub \
  /root/secrets/pbs_client.key
chmod 400 /root/ca/private/ca.key.pem /root/ca/intermediate/private/*.key.pem
chmod 400 /root/ssh/ca_ssh_key /root/ssh/ca_ssh_host_key
```

### 10. SSH: root key and host certs

```bash
sudo su
# pve1's own sshd trusts the CA again, so ssh_cert_gen.sh can log in to pve1
tee -a /etc/ssh/ca_ssh_key.pub < /root/ssh/ca_ssh_key.pub > /dev/null
systemctl restart ssh
# Step 9 restored root's key; a new one only if it didn't
[[ -f /root/.ssh/id_ed25519 ]] || ssh-keygen -t ed25519 -f /root/.ssh/id_ed25519 -N ""
# Asks for the ca_ssh_key passphrase
ssh-keygen -s /root/ssh/ca_ssh_key -I pve1 -n manualadmin,autoadmin -V +395d /root/.ssh/id_ed25519.pub
echo "@cert-authority *.janedoe.com $(cat /root/ssh/ca_ssh_host_key.pub)" > /etc/ssh/ssh_known_hosts
# Needs pve2, vpnsvcs, websvcs, devtop and router up
/root/homelab-rendered/src/nodes/pve1/certificates/ssh_cert_gen.sh
```

### 11. Host services

- Install the CA chain on pve1:

```bash
cd /root/ca
/root/homelab-rendered/src/base/debian/send_files.sh intermediate/certs/ca-chain.cert.pem | ssh autoadmin@pve1 install_ca
```

- [pve1 guide, ACME Certificates](./pve1.md#acme-certificates): `traefik-certs-dumper`,
  `mkdir -p /root/acme`
- [pve1 guide, Notifications](./pve1.md#notifications): msmtp, AppArmor, `cert_notifier`,
  `ct_watch`; skip the Gmail account
- [Proxmox guide](./proxmox.md): VM management, Networking, Monitoring

### 12. Certificates

```bash
/root/homelab-rendered/src/nodes/pve1/certificates/acme_transfer.sh
```

### 13. Backups and verification

- `install_svcs.sh backup_orchestrator` if step 9 didn't, then `systemctl start backup_orchestrator`
- Check:
  - Login at `https://auth.janedoe.com`
  - `ssh manualadmin@pve1` from the workstation, no host-key prompt
  - `pvesm status` shows `pbs2` active
  - `systemctl status cert_notifier.timer ct_watch.timer wan_allowlist.timer vm_watchdog
    node_exporter backup_orchestrator.timer --no-pager`
- Power off pve2: `ssh autoadmin@pve2 shutdown`

### Router without a VM backup

- Recreate the VM ([debugging](../debugging.md#recreate-the-vm)) and install pfSense
  ([router guide](./router.md#install-pfsense))
- Diagnostics >> Backup & Restore: restore `config.xml` from Auto Config Backup or escrow
  ([decrypt offline](../debugging.md#decrypt-a-config-backup))
- Restore by hand:
  - `/root/router-src` and the dispatcher ([router guide, Automation](./router.md#automation))
  - `/root/pve2_mac_address.txt` ([pve2 guide, Automation](./pve2.md#automation))
  - `/root/pfsense-import-certificate.php` ([router guide, Certificate](./router.md#certificate))

## Partial loss

### Only the AGE key is lost

- From escrow or the PBS host backup: restore `age.txt`/`age.pub` and stop
- Otherwise rebuild from each host's copy, which its own SSH key decrypts, starting with a new key:

```bash
ssh manualadmin@pve1
sudo su
cd /root/secrets
mkdir -p lost && mv age.* ./*.yaml.age lost/
age-keygen -o age.txt
age-keygen -y age.txt > age.pub
chmod 400 age.*
```

- For each host (websvcs needs pve2 on); asks for `manualadmin`'s sudo password:

```bash
host=secsvcs
umask 077
ssh -t "manualadmin@${host}" 'umask 077; sudo age -d -i /etc/opt/secrets/id_ed25519 /etc/opt/secrets/secrets.yaml.age > /dev/shm/secrets.yaml'
scp "manualadmin@${host}:/dev/shm/secrets.yaml" "/dev/shm/${host}.yaml"
ssh "manualadmin@${host}" 'rm /dev/shm/secrets.yaml'
age -e -R /root/secrets/age.pub -R "/root/secrets/${host}_id_ed25519.pub" "/dev/shm/${host}.yaml" > "/root/secrets/${host}.yaml.age"
rm "/dev/shm/${host}.yaml"
chmod 400 "/root/secrets/${host}.yaml.age"
# Save and quit the editor
/root/homelab-rendered/src/nodes/pve1/secret_update.sh "$host"
```

- Host SSH broken: decrypt through the guest agent on its Proxmox host, then continue from `age -e`:

```bash
umask 077
qm guest exec VMID -- age -d -i /etc/opt/secrets/id_ed25519 /etc/opt/secrets/secrets.yaml.age \
  | jq -r '."out-data"' > /dev/shm/HOST.yaml
```

- pve1's own file was encrypted to the lost key only: recreate it with
  `/root/homelab-rendered/src/nodes/pve1/secret_update.sh pve1` from
  `src/nodes/pve1/secrets_template.yaml`:
  - a new Gmail app password ([Notifications](./pve1.md#notifications))
  - a new PBS token ([Proxmox guide, Backups](./proxmox.md#backups))
  - MaxMind keys from the MaxMind account
- `rm -rf /root/secrets/lost`

### Only the private CA is lost

- Existing certs work until they expire; rebuild before the next
  [yearly renewal](../maintenance.md#refresh-certificates), in one sitting
- [CA infra](./pve1.md#ca-infra): `init_ca.sh` with new passphrases, then `upload_ca_chain.sh`
- Re-issue every service key and cert:

```bash
/root/homelab-rendered/src/nodes/pve1/certificates/self_signed_key_gen.sh
/root/homelab-rendered/src/nodes/pve1/certificates/self_signed_cert_gen.sh
```

- Restart the secure services on secsvcs, homesvcs and websvcs
- Replace the CA in any device trust store you added it to

### Only the SSH CA is lost

- Existing certs work until they expire
- A new user CA with a new passphrase: `init_ssh_ca.sh` ([CA certs](./pve1.md#ca-certs)) creates
  only the keys that are missing, so the host CA and root's key stay
- Re-sign everything, then the gaming VM:

```bash
/root/homelab-rendered/src/nodes/pve1/certificates/ssh_cert_gen.sh
ssh autoadmin@router start_pve2
ssh autoadmin@pve2 start_gaming_vm
/root/homelab-rendered/src/nodes/pve1/certificates/ssh_cert_gen_windows.sh
```

- If the host CA (`ca_ssh_host_key`) was lost too, replace the `@cert-authority` line in
  `~/.ssh/known_hosts` on each client with the one the script prints

### Only vars.yml is lost

- Take it from the newest `/root/backups/repo/homelab-*.tar.gz` on pve1, the PBS host backup, or
  escrow
- Otherwise diff a template render against a host's `/root/homelab-rendered`, which holds only
  that host's files; repeat for pve1 and each container VM:

```bash
# On the workstation, repo root, at the last deployed commit
cp vars.template.yml vars.yml
work=$(mktemp -d)
tools/render_src.sh "$work/homelab-template"
ssh -t manualadmin@pve1 'sudo tar -C /root -czf /tmp/homelab-rendered.tgz homelab-rendered && sudo chown manualadmin /tmp/homelab-rendered.tgz'
scp manualadmin@pve1:/tmp/homelab-rendered.tgz "$work/"
ssh manualadmin@pve1 'rm /tmp/homelab-rendered.tgz'
tar -C "$work" -xzf "$work/homelab-rendered.tgz"
# Only the files the host has; DEPLOYED (the commit and time) always differs
(cd "$work/homelab-rendered" && find . -type f ! -name DEPLOYED -exec diff -u "$work/homelab-template/{}" {} \;)
```

- Edit `vars.yml` and re-render until that prints nothing, then `rm -rf "$work"`

### Nothing escrowed

Do steps 1–8, then in place of step 9:

1. SSH CA:
   - New CA keys: `init_ssh_ca.sh` from [CA certs](./pve1.md#ca-certs)
   - Step 10, running the bootstrap block of [CA certs](./pve1.md#ca-certs) before
     `ssh_cert_gen.sh`
   - The gaming VM block and client `@cert-authority` lines from
     [Only the SSH CA is lost](#only-the-ssh-ca-is-lost)
2. AGE key: re-collect each `<host>_id_ed25519.pub` ([pve1 guide, Secrets](./pve1.md#secrets)), then
   [Only the AGE key is lost](#only-the-age-key-is-lost)
3. Private CA: [Only the private CA is lost](#only-the-private-ca-is-lost)
4. Steps 11–13
