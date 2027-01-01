#!/usr/bin/env bash
# Runs on GitHub Actions. The host key is compared with an out-of-band pin.
set -euo pipefail
umask 077
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
python3 deploy/render.py hosts > "$dir/known_hosts"
printf '%s\n' "$GITHUB_SHA" > "$dir/commit"
python3 deploy/render.py runtime > "$dir/runtime.json"
python3 deploy/render.py manifest > "$dir/resources.yaml"
sed -n '1,/^---$/ { /^---$/!p; }' "$dir/resources.yaml" > "$dir/namespace.yaml"
cp deploy/remote.sh "$dir/"
cp image.tar.gz "$dir/"
if [[ -z "$API_URL" ]]; then
  bash deploy/endpoint.sh
fi
ssh-keygen -F "$VPS_HOST" -f "$dir/known_hosts" >/dev/null || {
  echo 'SSH_KNOWN_HOST must contain a host-key entry matching VPS_HOST or the public SSH host key.' >&2
  exit 1
}
export SSHPASS=$VPS_PASSWORD
# Remote shell uses a private disposable directory. No password or key in argv.
tar -C "$dir" -cf - remote.sh commit namespace.yaml resources.yaml runtime.json image.tar.gz |
  sshpass -e ssh -T -o ConnectTimeout=15 -o ServerAliveInterval=20 -o ServerAliveCountMax=4 \
  -o UserKnownHostsFile="$dir/known_hosts" -o StrictHostKeyChecking=yes \
  -o PreferredAuthentications=password -o PubkeyAuthentication=no \
  "$VPS_USERNAME@$VPS_HOST" '
    set -eu
    umask 077
    dir=$(mktemp -d /tmp/rhris-deploy.XXXXXXXX)
    trap "rm -rf -- \"$dir\"" EXIT
    cd "$dir"
    tar -xf -
    if [ "$(id -u)" = 0 ]; then bash remote.sh; else sudo -n bash remote.sh; fi
  '
if [[ -n "$API_URL" ]]; then
  url=${API_URL%/}
  curl --fail --silent --show-error --retry 8 --retry-all-errors --retry-delay 8 --max-time 10 \
    "${url%/v1}/v1/readyz" | python3 -c "import json,sys; assert json.load(sys.stdin)['status']=='ready'"
  echo 'HTTPS and database readiness verified.' >> "$GITHUB_STEP_SUMMARY"
else
  curl --fail --silent --show-error --retry 4 --retry-all-errors --retry-delay 5 --max-time 10 \
    --cacert "$RUNNER_TEMP/rhris-public.pem" "https://$VPS_HOST:30443/v1/readyz" | \
    python3 -c "import json,sys; assert json.load(sys.stdin)['status']=='ready'"
  echo 'IP HTTPS on port 30443 and database verified.' >> "$GITHUB_STEP_SUMMARY"
fi
