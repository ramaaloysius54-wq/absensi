"""Render the release manifest and a separate Secret stream for kubectl."""
import base64
import ipaddress
import json
import os
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = ("VPS_HOST", "VPS_USERNAME", "VPS_PASSWORD", "SSH_KNOWN_HOSTS",
            "MYSQL_USER", "MYSQL_PASSWORD", "HRD_REGISTER_CODE")


def valid(value, regex, field):
    if not re.fullmatch(regex, value):
        raise SystemExit(f"Invalid configuration for {field}")
    return value


def domain(env):
    raw = env.get("API_URL", "").strip().rstrip("/")
    if not raw:
        return ""
    u = urlsplit(raw)
    if u.scheme != "https" or u.path not in ("", "/v1") or u.query or u.fragment or u.netloc != u.hostname:
        raise SystemExit("API_URL must be a public HTTPS origin with optional /v1")
    return valid(u.hostname or "", r"(?=.{1,253}$)(?:[a-z0-9][a-z0-9-]*\.)+[a-z]{2,63}", "API_URL")


def number(env, name, default, low, high):
    raw = env.get(name) or default
    if not raw.isdecimal() or not low <= int(raw) <= high:
        raise SystemExit(f"Invalid {name}")
    return raw


def socket_name(env):
    path = env.get("MYSQL_SOCKET")
    if path:
        return valid(path, r"/(?:var/)?run/mysqld/[a-zA-Z0-9_-]+\.sock", "MYSQL_SOCKET")
    if env.get("MYSQL_CA") or env.get("MYSQL_SERVER_PUBLIC_KEY"):
        return ""
    if env.get("MYSQL_HOST"):
        raise SystemExit("A MySQL network connection requires MYSQL_CA or MYSQL_SERVER_PUBLIC_KEY")
    return "/run/mysqld/mysqld.sock"


def manifest(env):
    sha = valid(env["GITHUB_SHA"], r"[a-f0-9]{40}", "GITHUB_SHA")
    revision = valid(env["GITHUB_RUN_ID"] + "-" + env["GITHUB_RUN_ATTEMPT"], r"\d+-\d+", "run")
    base = (ROOT / "k8s/rhris.yaml").read_text().replace("__SHA__", sha).replace("__REVISION__", revision)
    socket = socket_name(env)
    mounts, volumes = [], []
    if socket:
        folder = str(Path(socket).parent)
        volumes.append({"name":"mysqld", "hostPath":{"path":folder, "type":"Directory"}})
        mounts.append({"name":"mysqld", "mountPath":folder, "readOnly":True})
    host = domain(env)
    if not host:
        volumes.append({"name":"tls", "secret":{"secretName":"rhris-ip-tls","defaultMode":288}})
        mounts.append({"name":"tls","mountPath":"/run/rhris-tls","readOnly":True})
        base = base.replace("type: ClusterIP", "type: NodePort\n  externalTrafficPolicy: Local")
        base = base.replace("{name: http, port: 80, targetPort: http}", "{name: https, port: 443, targetPort: http, nodePort: 30443}")
        base = base.replace(", port: http}", ", port: http, scheme: HTTPS}")
    if volumes:
        base = base.replace("# SOCKET_VOLUME", "volumes: " + json.dumps(volumes))
        base = base.replace("# SOCKET_MOUNT", "volumeMounts: " + json.dumps(mounts))
    if not host:
        return base
    ing = (ROOT / "k8s/ingress.yaml").read_text().replace("__DOMAIN__", host)
    if env.get("CLUSTER_ISSUER"):
        issuer = valid(env["CLUSTER_ISSUER"], r"[a-z0-9][a-z0-9.-]{0,62}", "CLUSTER_ISSUER")
        ing = ing.replace("# ISSUER_ANNOTATION", 'cert-manager.io/cluster-issuer: "' + issuer + '"')
    return base + "---\n" + ing


def runtime(env):
    values = {key: env[key] for key in ("MYSQL_USER", "MYSQL_PASSWORD", "HRD_REGISTER_CODE")}
    if not 24 <= len(values["HRD_REGISTER_CODE"]) <= 128 or values["HRD_REGISTER_CODE"].strip() != values["HRD_REGISTER_CODE"]:
        raise SystemExit("HRD_REGISTER_CODE must be 24-128 characters without surrounding spaces")
    if not domain(env):
        try:
            ipaddress.IPv4Address(env["VPS_HOST"])
        except ValueError as error:
            raise SystemExit("IP mode requires a numeric VPS_HOST IPv4 address") from error
        values["RHRIS_TLS"]="1"
    values.update(MYSQL_HOST=env.get("MYSQL_HOST") or env["VPS_HOST"],
                  MYSQL_PORT=number(env, "MYSQL_PORT", "3306", 1, 65535),
                  FILE_QUOTA_MB=number(env, "FILE_QUOTA_MB", "2048", 2, 1048576))
    socket = socket_name(env)
    if socket:
        values["MYSQL_SOCKET"] = socket
    elif env.get("MYSQL_SERVER_PUBLIC_KEY"):
        values["MYSQL_SERVER_PUBLIC_KEY"] = env["MYSQL_SERVER_PUBLIC_KEY"]
    if not socket and env.get("MYSQL_CA"):
        values["MYSQL_CA"] = env["MYSQL_CA"]
    return {"apiVersion": "v1", "kind": "Secret", "type": "Opaque",
            "metadata": {"name": "rhris-runtime", "namespace": "rhris"},
            "data": {k: base64.b64encode(v.encode()).decode() for k, v in values.items()}}


def known_hosts(env):
    host = valid(env["VPS_HOST"], r"[a-zA-Z0-9][a-zA-Z0-9.-]*", "VPS_HOST")
    result = []
    for line in env["SSH_KNOWN_HOSTS"].splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        fields = line.split()
        if fields[0].startswith(("ssh-", "ecdsa-")):
            line = host + " " + line
        result.append(line)
    return "\n".join(result)


def main(env):
    op = sys.argv[1]
    if op == "check":
        missing = [("SSH_KNOWN_HOST" if n == "SSH_KNOWN_HOSTS" else n) for n in REQUIRED if not env.get(n)]
        if missing:
            status = "Deployment skipped. Missing repository secrets " + ", ".join(missing)
        else:
            runtime(env)
            valid(env["VPS_USERNAME"], r"[a-zA-Z_][\w-]*", "VPS_USERNAME")
            valid(env["VPS_HOST"], r"[a-zA-Z0-9][a-zA-Z0-9.-]*", "VPS_HOST")
            status = "Deployment configured."
        if not domain(env):
            status += " IP mode on HTTPS port 30443. No domain required."
        print(status)
        with open(env["GITHUB_STEP_SUMMARY"], "a") as output:
            print(status, file=output)
        with open(env["GITHUB_OUTPUT"], "a") as output:
            print("enabled=" + str(not missing).lower(), file=output)
    elif op == "manifest":
        print(manifest(env), end="")
    elif op == "hosts":
        print(known_hosts(env))
    elif op == "runtime":
        if sys.stdout.isatty():
            raise SystemExit("Refusing to print credentials to terminal")
        print(json.dumps(runtime(env)))
    else:
        raise SystemExit("Unknown command")


if __name__ == "__main__":
    main(os.environ)
