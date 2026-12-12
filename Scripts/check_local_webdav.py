"""Exercise encrypted fixture transport against a private loopback WebDAV server.

No external endpoint, account or persistent certificate is configured. This is
an independent test of the wire protocol and Python recovery, not the iOS SDK.
"""
import base64
from datetime import datetime, timedelta, timezone
from http.client import HTTPSConnection
from ipaddress import ip_address
import json
import secrets
import ssl
import threading
import unittest
import uuid
from xml.etree import ElementTree

from cheroot.ssl.builtin import BuiltinSSLAdapter
from cheroot.wsgi import Server
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from wsgidav.wsgidav_app import WsgiDAVApp

from test_recovery import RedundantRecoveryTests, SECRET, recover

HOST = "127.0.0.1"


def ephemeral_tls(folder):
    key = ec.generate_private_key(ec.SECP256R1())
    subject = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, HOST)])
    now = datetime.now(timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(subject).issuer_name(subject)
            .public_key(key.public_key()).serial_number(x509.random_serial_number())
            .not_valid_before(now - timedelta(minutes=1)).not_valid_after(now + timedelta(hours=1))
            .add_extension(x509.SubjectAlternativeName([x509.IPAddress(ip_address(HOST))]), critical=False)
            .sign(key, hashes.SHA256()))
    pem = folder / "local.pem"
    private = folder / "local.key"
    pem.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    with private.open("xb") as stream:
        private.chmod(0o600)
        stream.write(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                       serialization.NoEncryption()))
    return BuiltinSSLAdapter(str(pem), str(private)), ssl.create_default_context(cafile=str(pem))


class WebDAVTransportTests(unittest.TestCase):
    def test_reconnect_recover_and_reject_corruption(self):
        fixture = RedundantRecoveryTests()
        fixture.setUp()
        self.addCleanup(fixture.tearDown)
        catalog = fixture.cloud_fixture()
        source = catalog.parent.parent
        server_files = fixture.base / "server"
        server_files.mkdir()
        password = secrets.token_hex(24)
        auth = "Basic " + base64.b64encode(("fixture:" + password).encode()).decode()
        app = WsgiDAVApp({
            "provider_mapping": {"/": str(server_files)}, "verbose": 0,
            "logging": {"enable": False}, "dir_browser": {"enable": False},
            "http_authenticator": {"accept_basic": True, "accept_digest": False, "default_to_digest": False},
            "simple_dc": {"user_mapping": {"*": {"fixture": {"password": password}}}},
        })
        server = Server((HOST, 0), app, numthreads=2)
        server.ssl_adapter, context = ephemeral_tls(fixture.base)
        server.prepare()
        worker = threading.Thread(target=server.serve, daemon=True)
        worker.start()
        self.addCleanup(worker.join, 5)
        self.addCleanup(server.stop)
        port = server.bind_addr[1]

        def request(method, path, expected, body=None, anonymous=False, **headers):
            conn = HTTPSConnection(HOST, port, context=context, timeout=10)
            try:
                if not anonymous:
                    headers["Authorization"] = auth
                conn.request(method, "/" + path, body=body, headers=headers)
                response = conn.getresponse()
                data = response.read()
                self.assertEqual(response.status, expected, f"{method} {path}")
                return data, response
            finally:
                conn.close()

        request("PROPFIND", "", 401, anonymous=True, Depth="0")
        request("PROPFIND", "", 207, Depth="0")
        root = "c84/v1/" + str(uuid.UUID(json.loads(catalog.read_text())["vaultID"])).upper() + "/"
        for path in ["c84/", "c84/v1/", root, root + "objects/", root + "snapshots/"]:
            request("MKCOL", path, 201)
        objects = sorted((source / "objects").glob("*.enc"))
        self.assertEqual(len(objects), 3)
        files = [(p, "objects/" + p.name) for p in objects]
        for original, name in files:
            request("PUT", root + name, 201, original.read_bytes(), **{"If-None-Match": "*"})
            self.assertEqual(request("GET", root + name, 200)[0], original.read_bytes())
        request("PUT", root + files[0][1], 412, b"duplicate", **{"If-None-Match": "*"})
        remote_catalog = "snapshots/" + str(uuid.uuid4()).upper() + ".c84cloud"
        request("PUT", root + remote_catalog, 201, catalog.read_bytes())
        listing, _ = request("PROPFIND", root + "snapshots/", 207, Depth="1")
        hrefs = [e.text for e in ElementTree.fromstring(listing).iter("{DAV:}href")]
        self.assertIn("/" + root + remote_catalog, hrefs)

        fresh = fixture.base / "download"
        for original, name in [(catalog, remote_catalog)] + files:
            _, head = request("HEAD", root + name, 200)
            self.assertEqual(int(head.getheader("Content-Length")), original.stat().st_size)
            payload, _ = request("GET", root + name, 200)
            self.assertEqual(payload, original.read_bytes())
            local = fresh / name
            local.parent.mkdir(parents=True, exist_ok=True)
            local.write_bytes(payload)
        output = fixture.base / "restored"
        result = recover(fresh / remote_catalog, SECRET, output)
        self.assertTrue(result["complete"])
        self.assertEqual(result["authenticatedRecords"], 3)
        metadata = json.loads((output / "metadata.json").read_text(encoding="utf-8"))
        recovered = [(output / item["exportedFilename"]).read_bytes() for item in metadata]
        self.assertCountEqual(recovered, [b"", b"portable original bytes", b"\xa7" * (1024 * 1024 + 7)])

        damaged = fresh / files[0][1]
        data = bytearray(damaged.read_bytes())
        data[-1] ^= 1
        damaged.write_bytes(data)
        rejected = fixture.base / "rejected"
        with self.assertRaises(ValueError):
            recover(fresh / remote_catalog, SECRET, rejected)
        self.assertFalse(rejected.exists())


if __name__ == "__main__":
    unittest.main(defaultTest="WebDAVTransportTests", verbosity=2)
