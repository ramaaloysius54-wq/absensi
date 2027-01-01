#!/usr/bin/env bash
# Executed as root on the authenticated VPS. The only stdout is a public CA.
set -euo pipefail
umask 077
ip=$1
[[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]
dir=/var/lib/rhris/tls
install -d -m 0700 "$dir"
cd "$dir"
exec 8>.issue.lock
flock -w 30 8
if [[ ! -e ca.key && ! -e ca.crt ]]; then
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes \
    -keyout ca.key -out ca.crt -days 1825 -sha256 -subj '/CN=RHRIS mobile private root' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign'
fi
[[ -s ca.key && -s ca.crt ]]
openssl x509 -in ca.crt -checkend 2592000 -noout >/dev/null || { echo 'Renew RHRIS trust root and rebuild Android.' >&2; exit 1; }
if [[ ! -s tls.key || ! -s tls.crt ]] || ! openssl x509 -in tls.crt -noout -checkend 2592000 >/dev/null ||
    ! openssl verify -CAfile ca.crt -purpose sslserver -verify_ip "$ip" tls.crt >/dev/null 2>&1; then
  tmp=$(mktemp -d ./issue.XXXXXXXX)
  trap 'rm -rf -- "$tmp"' EXIT
  printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' "subjectAltName=IP:$ip" > "$tmp/ext"
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$tmp/tls.key" \
    -out "$tmp/tls.csr" -subj '/CN=RHRIS API'
  openssl x509 -req -in "$tmp/tls.csr" -CA ca.crt -CAkey ca.key -CAcreateserial \
    -days 365 -sha256 -extfile "$tmp/ext" -out "$tmp/tls.crt"
  openssl verify -CAfile ca.crt -purpose sslserver -verify_ip "$ip" "$tmp/tls.crt" >/dev/null
  mv "$tmp/tls.key" tls.key
  mv "$tmp/tls.crt" tls.crt
fi
cat ca.crt
