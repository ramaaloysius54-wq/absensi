#!/usr/bin/env bash
# Read-only validation on the deployed RHRIS service. No usernames, tokens,
# record contents or request payloads are included in the report.
set -euo pipefail
umask 077
[[ "$VPS_USERNAME" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
python3 deploy/render.py hosts > "$tmp/hosts"
ssh-keygen -F "$VPS_HOST" -f "$tmp/hosts" >/dev/null
remote=(sshpass -e ssh -T -o ConnectTimeout=15 -o StrictHostKeyChecking=yes
  -o UserKnownHostsFile="$tmp/hosts" -o PreferredAuthentications=password -o PubkeyAuthentication=no
  "$VPS_USERNAME@$VPS_HOST")
args=()
if [[ -z "${API_URL:-}" ]]; then
  "${remote[@]}" 'if [ "$(id -u)" = 0 ]; then cat /var/lib/rhris/tls/ca.crt; else sudo -n cat /var/lib/rhris/tls/ca.crt; fi' >"$tmp/ca.crt"
  args+=(--cacert "$tmp/ca.crt")
  url="https://$VPS_HOST:30443"
else
  url=${API_URL%/}
fi
curl -fsS --max-time 15 --retry 2 "${args[@]}" "${url%/v1}/v1/readyz" |
  python3 -c "import json,sys; assert json.load(sys.stdin)['status']=='ready'"
echo 'Login health: public HTTPS and readiness OK'
"${remote[@]}" '
  set -eu
  if command -v k3s >/dev/null; then set -- k3s kubectl; else set -- kubectl; fi
  if [ "$(id -u)" != 0 ]; then set -- sudo -n "$@"; fi
  "$@" -n rhris get deployment rhris-api -o custom-columns=NAME:.metadata.name,READY:.status.readyReplicas
  "$@" -n rhris logs deployment/rhris-api -c api --since=4h --tail=500 2>/dev/null |
    grep -E "^[a-f0-9-]{36} (ER_[A-Z0-9_]+|TypeError|SyntaxError|RangeError|ECONNRESET|ETIMEDOUT)$" |
    cut -d" " -f2 | sort | uniq -c || true
  exec "$@" -n rhris exec -i deployment/rhris-api -c api -- node --input-type=module -
' <deploy/check-login.mjs
