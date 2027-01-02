import unittest
import base64
import yaml
import render

ENV = dict(GITHUB_SHA="a"*40, GITHUB_RUN_ID="100", GITHUB_RUN_ATTEMPT="2",
           VPS_HOST="192.0.2.1", MYSQL_PASSWORD="test #\nonly", MYSQL_USER="api")


class ReleaseTest(unittest.TestCase):
    def test_https_on_ip_without_domain(self):
        docs = list(yaml.safe_load_all(render.manifest(ENV)))
        self.assertEqual([d["kind"] for d in docs], ["Namespace", "Deployment", "Service"])
        self.assertEqual(docs[-1]["spec"]["type"], "NodePort")
        self.assertEqual(docs[-1]["spec"]["ports"][0]["nodePort"], 30443)
        self.assertIn("RHRIS_TLS", render.runtime(ENV)["data"])
        pod = docs[1]["spec"]["template"]["spec"]
        self.assertEqual(pod["containers"][0]["readinessProbe"]["httpGet"]["scheme"],"HTTPS")
        self.assertFalse(pod["automountServiceAccountToken"])
        self.assertEqual(pod["containers"][0]["image"], "localhost/rhris-api:" + ENV["GITHUB_SHA"])
        self.assertNotIn(ENV["MYSQL_PASSWORD"], str(docs))
        self.assertEqual(set(render.runtime(ENV)["data"]),
                         {"MYSQL_HOST","MYSQL_PORT","MYSQL_USER","MYSQL_PASSWORD","MYSQL_SOCKET","RHRIS_TLS","FILE_QUOTA_MB"})

    def test_socket_when_mysql_local(self):
        doc = list(yaml.safe_load_all(render.manifest(ENV)))[1]
        self.assertTrue(doc["spec"]["template"]["spec"]["containers"][0]["volumeMounts"][0]["readOnly"])
        self.assertIn("MYSQL_SOCKET", render.runtime(ENV)["data"])
        tcp = dict(ENV, MYSQL_CA="trusted-ca")
        self.assertNotIn("MYSQL_SOCKET", render.runtime(tcp)["data"])
        self.assertNotIn("hostPath", render.manifest(tcp))
        with self.assertRaises(SystemExit):
            render.runtime(dict(ENV, MYSQL_HOST="db.internal"))

    def test_ingress_tls(self):
        docs = list(yaml.safe_load_all(render.manifest(dict(ENV, API_URL="https://hr.example.org/v1", CLUSTER_ISSUER="acme"))))
        self.assertEqual(docs[-2]["spec"]["type"], "ClusterIP")
        self.assertNotIn("RHRIS_TLS",render.runtime(dict(ENV, API_URL="https://hr.example.org"))["data"])
        ing = docs[-1]
        self.assertEqual(ing["kind"], "Ingress")
        self.assertEqual(ing["spec"]["tls"][0]["hosts"], ["hr.example.org"])
        self.assertEqual(ing["metadata"]["annotations"]["cert-manager.io/cluster-issuer"], "acme")
        self.assertEqual(ing["spec"]["rules"][0]["http"]["paths"][0]["path"], "/v1")

    def test_host_key_formats(self):
        host = ENV["VPS_HOST"]
        key = "ssh-ed25519 test"
        self.assertEqual(render.known_hosts(dict(ENV,SSH_KNOWN_HOSTS=key)), host+" "+key)
        self.assertEqual(render.known_hosts(dict(ENV,SSH_KNOWN_HOSTS=host+" "+key)), host+" "+key)
        self.assertNotIn(host, render.known_hosts(dict(ENV,SSH_KNOWN_HOSTS="different "+key)))

    def test_configuration(self):
        for url in ["http://hr.example.org", "https://x@hr.example.org", "https://hr.example.org/api", "https://hr.example.org/#data"]:
            with self.assertRaises(SystemExit):
                render.domain(dict(ENV, API_URL=url))
        for host in ["", "db.internal"]:
            obj = render.runtime(dict(ENV, MYSQL_HOST=host, MYSQL_CA="ca"))
            data = {k:base64.b64decode(v).decode() for k,v in obj["data"].items()}
            self.assertEqual(data["MYSQL_HOST"], host or ENV["VPS_HOST"])
            self.assertEqual(data["MYSQL_PASSWORD"], ENV["MYSQL_PASSWORD"])
            self.assertEqual(data["MYSQL_PORT"], "3306")
            self.assertNotIn("VPS_PASSWORD", data)


if __name__ == "__main__":
    unittest.main()
