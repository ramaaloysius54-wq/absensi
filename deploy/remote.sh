#!/usr/bin/env bash
# Runs inside a private, automatically removed directory on the single VPS.
set -euo pipefail
umask 077
[[ "$(id -u)" = 0 ]] || { echo 'Deployment requires root or passwordless sudo for the remote script.'; exit 1; }
exec 9>/run/lock/rhris-deploy.lock
flock -w 90 9

if command -v k3s >/dev/null; then
  kubernetes() { k3s kubectl "$@"; }
  containerd() { k3s ctr --namespace k8s.io "$@"; }
else
  command -v kubectl >/dev/null
  command -v ctr >/dev/null
  kubernetes() { kubectl "$@"; }
  containerd() { ctr --namespace k8s.io "$@"; }
fi
read -r sha < commit
[[ "$sha" =~ ^[0-9a-f]{40}$ ]]
image="localhost/rhris-api:$sha"
[[ "$(kubernetes get nodes -o name | wc -l)" = 1 ]] || { echo 'This workflow targets a single-node cluster.'; exit 1; }
kubernetes wait --for=condition=Ready nodes --all --timeout=45s
[[ "$(kubernetes get nodes -o jsonpath='{.items[0].status.conditions[?(@.type=="DiskPressure")].status}')" = False ]] || { echo 'Node has disk pressure. Deployment stopped.'; exit 1; }
space=$(df -Pk /var/lib | awk 'END { print $4 }')
[[ $space -gt 2097152 ]] || { echo 'Insufficient free space on VPS.'; exit 1; }
kubernetes apply --server-side --field-manager=rhris-actions -f namespace.yaml
if grep -q '^  type: NodePort$' resources.yaml; then
  kubernetes -n rhris create secret tls rhris-ip-tls \
    --cert=/var/lib/rhris/tls/tls.crt --key=/var/lib/rhris/tls/tls.key \
    --dry-run=client -o yaml | kubernetes apply --server-side --field-manager=rhris-actions -f - >/dev/null
elif grep -q '^kind: Ingress$' resources.yaml; then
  if grep -q 'cert-manager.io/cluster-issuer:' resources.yaml; then
    issuer=$(awk -F'"' '/cert-manager.io\/cluster-issuer:/ {print $2}' resources.yaml)
    kubernetes get clusterissuer "$issuer" >/dev/null
  else
    kubernetes -n rhris get secret rhris-tls >/dev/null || { echo 'Missing rhris-tls. Configure TLS before publishing an Ingress.'; exit 1; }
  fi
fi
kubernetes apply --server-side --field-manager=rhris-actions --dry-run=server -f resources.yaml >/dev/null
previous=$(kubernetes -n rhris get deployment rhris-api --ignore-not-found -o jsonpath='{.spec.template.spec.containers[0].image}')
gzip -dc image.tar.gz | containerd images import - >/dev/null
rm -f image.tar.gz
containerd images ls -q | grep -Fx "$image" >/dev/null
kubernetes apply --server-side --field-manager=rhris-actions -f runtime.json >/dev/null
rm -f runtime.json
kubernetes apply --server-side --field-manager=rhris-actions -f resources.yaml
if ! kubernetes -n rhris rollout status deployment/rhris-api --timeout=210s; then
  kubernetes -n rhris get pods -l app.kubernetes.io/name=rhris-api \
    -o 'custom-columns=NAME:.metadata.name,PHASE:.status.phase,READY:.status.containerStatuses[*].ready,REASON:.status.containerStatuses[*].state.waiting.reason'
  # Limit diagnostics to fixed startup codes. Do not dump environment or logs.
  kubernetes -n rhris logs -l app.kubernetes.io/name=rhris-api -c api --tail=5 2>/dev/null | \
    grep -E '^API startup failed [A-Z_0-9]+$' || true
  exit 1
fi
deployed=$(kubernetes -n rhris get deployment rhris-api -o jsonpath='{.spec.template.spec.containers[0].image}')
[[ "$deployed" = "$image" ]]
kubernetes -n rhris get deployment rhris-api
# Preserve the current release and the previous one. Never prune the whole node.
while read -r old; do
  if [[ "$old" =~ ^localhost/rhris-api:[0-9a-f]{40}$ && "$old" != "$image" && "$old" != "$previous" ]]; then
    containerd images rm "$old" >/dev/null
  fi
done < <(containerd images ls -q)
