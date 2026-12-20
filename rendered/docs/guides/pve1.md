# PVE1 setup specific for hosting secsvcs

Initial setup for the primary VM host, PVE1. Handles the self signed CA and other certificates,
secrets management, notifications and VM management services.

- Make sure that [Proxmox setup](./proxmox.md) has been completed.
- Create the secsvcs and homesvcs VMs (websvcs is on [PVE2](./pve2.md)). Configure podman on them.
- PVE1 is where some maintenance actions occur, like refreshing TLS certs.

## Configs

- Install tools

```bash
sudo su
/root/homelab-rendered/src/base/debian/install_render_tools.sh
```

## SSH Certificates

### CA certs

[Ref](https://free-pmx.org/guides/ssh-certs/)

- Generate the CA keys. They should be kept as secure as possible.

```bash
# Include a passphrase for the user CA, remember it
/root/homelab-rendered/src/nodes/pve1/certificates/init_ssh_ca.sh
```

- Once all VMs exist, bootstrap trust in the CA: sign root's key as `pve1` and add the CA key to
  every host. Asks for `manualadmin`'s password on each host. Also used for a new CA
  ([Nothing escrowed](./pve1_recovery.md#nothing-escrowed))

```bash
cd /root/ssh
ssh-keygen -s ca_ssh_key -I pve1 -n manualadmin,autoadmin -V +395d /root/.ssh/id_ed25519.pub
# vpnsvcs's SSH port
install -m 644 /root/homelab-rendered/src/base/debian/ssh_config /etc/ssh/ssh_config.d/homelab.conf
tee -a /etc/ssh/ca_ssh_key.pub < ca_ssh_key.pub > /dev/null
for host in devtop homesvcs pve2 secsvcs vpnsvcs websvcs; do
  scp ca_ssh_key.pub "manualadmin@${host}:"
  ssh -t "manualadmin@${host}" 'sudo tee -a /etc/ssh/ca_ssh_key.pub < ca_ssh_key.pub > /dev/null && rm ca_ssh_key.pub'
done
```

- Sign and distribute everything

```bash
/root/homelab-rendered/src/nodes/pve1/certificates/ssh_cert_gen.sh
# The cert for the gaming VM will be generated later
```

## Secrets

- Generate the AGE keys

```bash
/root/homelab-rendered/src/nodes/pve1/init_secrets.sh
cd /root/secrets
```

- Generate the pve1 secrets file

```bash
# Fill in all of the secrets you can based on `src/nodes/pve1/secrets_template.yaml`
/root/homelab-rendered/src/nodes/pve1/secret_update.sh pve1
```

- Generate the secsvcs secrets file

```bash
scp manualadmin@secsvcs:/home/manualadmin/.ssh/id_ed25519.pub secsvcs_id_ed25519.pub
chmod 400 secsvcs_id_ed25519.pub
# Fill in all of the secrets you can based on `src/nodes/secsvcs/secrets_template.yaml`
/root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs
```

- Generate the websvcs secrets file

```bash
scp manualadmin@websvcs:/home/manualadmin/.ssh/id_ed25519.pub websvcs_id_ed25519.pub
chmod 400 websvcs_id_ed25519.pub
# Fill in all of the secrets you can based on `src/nodes/websvcs/secrets_template.yaml`
/root/homelab-rendered/src/nodes/pve1/secret_update.sh websvcs
```

- Generate the homesvcs secrets file

```bash
scp manualadmin@homesvcs:/home/manualadmin/.ssh/id_ed25519.pub homesvcs_id_ed25519.pub
chmod 400 homesvcs_id_ed25519.pub
# Fill in all of the secrets you can based on `src/nodes/homesvcs/secrets_template.yaml`
/root/homelab-rendered/src/nodes/pve1/secret_update.sh homesvcs
```

## Self-Signed Certificates

Use self-signed certs for server to server traffic. Use Let's Encrypt certs for user facing sites.

### CA infra

[Ref](https://jamielinux.com/docs/openssl-certificate-authority/index.html)

- Setup CA infrastructure for self signed certs. The root CA key should be kept as secure as
  possible.

```bash
# Include a passphrase for each CA key, remember them
/root/homelab-rendered/src/nodes/pve1/certificates/init_ca.sh
/root/homelab-rendered/src/nodes/pve1/certificates/upload_ca_chain.sh
```

- Example cert, normally done via gen script

```bash
cd /root/ca
openssl genrsa -out intermediate/private/www.example.com.key.pem 2048
chmod 400 intermediate/private/www.example.com.key.pem
openssl req -config intermediate/openssl.cnf \
  -key intermediate/private/www.example.com.key.pem \
  -addext 'subjectAltName = DNS:www.example.com' \
  -new -sha256 -out intermediate/csr/www.example.com.csr.pem
openssl ca -config intermediate/openssl.cnf \
  -extensions server_cert -days 365 -notext -md sha256 \
  -in intermediate/csr/www.example.com.csr.pem \
  -out intermediate/certs/www.example.com.cert.pem
chmod 444 intermediate/certs/www.example.com.cert.pem
openssl verify -CAfile intermediate/certs/ca-chain.cert.pem intermediate/certs/www.example.com.cert.pem
```

### Manage certs

- Create domain specific keys and certs

```bash
# Wait until the services in secsvcs, websvcs and homesvcs are setup but not yet started
/root/homelab-rendered/src/nodes/pve1/certificates/self_signed_key_gen.sh
/root/homelab-rendered/src/nodes/pve1/certificates/self_signed_cert_gen.sh
```

## ACME Certificates

### Transfer certs from Traefik

- Copy job

```bash
mkdir /root/acme
cd /root/acme
TCD_VERSION=$(curl -s "https://api.github.com/repos/ldez/traefik-certs-dumper/releases/latest" | grep -Po '"tag_name": "v\K[0-9.]+')
url="https://github.com/ldez/traefik-certs-dumper/releases/download/v${TCD_VERSION}"
tcd="traefik-certs-dumper_v${TCD_VERSION}_linux_amd64.tar.gz"
wget "$url/$tcd" "$url/traefik-certs-dumper_${TCD_VERSION}_checksums.txt"
sha256sum --check --ignore-missing "traefik-certs-dumper_${TCD_VERSION}_checksums.txt"
tar xzf "$tcd"
mv traefik-certs-dumper /usr/local/bin/traefik-certs-dumper
rm "$tcd" "traefik-certs-dumper_${TCD_VERSION}_checksums.txt"
# Wait until the services in secsvcs, websvcs and homesvcs are started
/root/homelab-rendered/src/nodes/pve1/certificates/acme_transfer.sh
```

- Delete pfSense's default cert: the web GUI now uses the imported one, and pfSense refuses to
  delete a cert in use
  - Go to System >> Certificates >> Certificates
  - Delete `webConfigurator default`

## Notifications

- Create a custom Gmail account
- Enable 2 Step verification
- Generate app passwords for lldap, authelia and msmtp,
  [Ref](https://support.google.com/accounts/answer/185833?hl=en)

```bash
# Update the secrets files
/root/homelab-rendered/src/nodes/pve1/secret_update.sh secsvcs
/root/homelab-rendered/src/nodes/pve1/secret_update.sh pve1
```

- Setup notifications

```bash
# Enable AppArmor
apt install -y msmtp msmtp-mta
vim /etc/apparmor.d/usr.bin.msmtp +82
```

```text
/usr/bin/hostname PUx,
/root/homelab-rendered/src/nodes/pve1/msmtp_password.sh PUx,
```

- Install the notifier

```bash
apparmor_parser -r /etc/apparmor.d/usr.bin.msmtp
cd /root/homelab-rendered
cp src/base/debian/msmtprc /etc
src/nodes/pve1/install_svcs.sh cert_notifier
# Daily ntfy alert on certificates for the domain this homelab didn't request
src/nodes/pve1/install_svcs.sh ct_watch
# Every 15 min, the home's public IP onto CrowdSec's allowlist (needs the router's and
# secsvcs's dispatchers)
src/nodes/pve1/install_svcs.sh wan_allowlist
```

## Backups

- Add the `pbs2` storage and client key ([Proxmox guide](./proxmox.md#backups))
- Install the weekly backup

```bash
cd /root/homelab-rendered
src/nodes/pve1/install_svcs.sh backup_orchestrator
```
