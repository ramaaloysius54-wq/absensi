#!/usr/bin/env bash
# Fetch only the authenticated public trust anchor, never the signing or server keys.
set -euo pipefail
umask 077
ip=$(python3 -c 'import ipaddress,os;print(ipaddress.IPv4Address(os.environ["VPS_HOST"]))')
[[ "$VPS_USERNAME" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
python3 deploy/render.py hosts > "$temp/known_hosts"
ssh-keygen -F "$VPS_HOST" -f "$temp/known_hosts" >/dev/null || {
  echo 'SSH_KNOWN_HOST must contain a host-key entry matching VPS_HOST or the public SSH host key.' >&2
  exit 1
}
export SSHPASS=$VPS_PASSWORD
sshpass -e ssh -T -o ConnectTimeout=15 -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$temp/known_hosts" -o PreferredAuthentications=password -o PubkeyAuthentication=no \
  "$VPS_USERNAME@$ip" "if [ \$(id -u) = 0 ]; then bash -s -- $ip; else sudo -n bash -s -- $ip; fi" \
  < deploy/tls.sh > "$temp/root.pem"
openssl x509 -in "$temp/root.pem" -out "$RUNNER_TEMP/rhris-public.pem"
python3 - <<'PY'
import base64,os,json,pathlib
folder=pathlib.Path(os.environ["RUNNER_TEMP"])
ca=base64.b64encode((folder/"rhris-public.pem").read_bytes()).decode()
(folder/"rhris-mobile.json").write_text(json.dumps({
    "API_URL":"https://"+os.environ["VPS_HOST"]+":30443/v1", "RHRIS_TRUST":ca}))
PY
