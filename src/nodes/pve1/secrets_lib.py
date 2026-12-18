# pve1's secrets for its Python scripts, as secrets_lib.sh has them for bash: one age file per
# host, /root/secrets/<host>.yaml.age. Scripts that run in place from the rendered tree import
# it with:
#   sys.path.insert(0, "/root/homelab-rendered/src/nodes/pve1")
#   import secrets_lib
# Standard library only.

import subprocess

SECRETS = "/root/secrets"


def secret_get(host, name):
  """Returns one of HOST's secrets."""
  plain = subprocess.run(["age", "-d", "-i", f"{SECRETS}/age.txt", f"{SECRETS}/{host}.yaml.age"],
                         check=True, stdout=subprocess.PIPE).stdout
  return subprocess.run(["yq", f".{name}"], input=plain, check=True,
                        stdout=subprocess.PIPE).stdout.decode().strip()


def alert_token():
  """The ntfy alert token: a secsvcs secret, as pve1 holds every host's secrets file."""
  return secret_get("secsvcs", "ntfy_alert_token")
