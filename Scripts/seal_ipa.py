"""Encrypt a verified IPA in Actions. Generate keys or decrypt only on the recipient's computer."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT/'xtool/Calc84.ipa'
OUT = ROOT/'.build/sealed'
PUBLIC = ROOT/'Scripts/Delivery/recipient.pub'
PRIVATE = Path.home()/'.calc84-delivery'/'recipient.pem'
LABEL = b'Calc84 private device build v1'
OAEP = padding.OAEP(mgf=padding.MGF1(hashes.SHA256()), algorithm=hashes.SHA256(), label=LABEL)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def public_data(key):
    return key.public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)


def seal(raw, revision, public, dest):
    if not isinstance(public, rsa.RSAPublicKey) or public.key_size < 3072:
        raise ValueError('Expected a 3072-bit or stronger RSA public key')
    key = AESGCM.generate_key(256)
    nonce = os.urandom(12)
    summary = dict(schema=1, sha256=sha(raw), size=len(raw), commit=revision,
                   recipient=sha(public_data(public)),
                   wrapped=base64.b64encode(public.encrypt(key, OAEP)).decode())
    manifest = (json.dumps(summary, sort_keys=True, indent=2)+'\n').encode()
    sealed = nonce + AESGCM(key).encrypt(nonce, raw, manifest)
    if AESGCM(key).decrypt(nonce, sealed[12:], manifest) != raw:
        raise ValueError('Encrypted package failed readback')
    dest.mkdir(parents=True, exist_ok=False)
    (dest/'Calc84.ipa.enc').write_bytes(sealed)
    (dest/'summary.json').write_bytes(manifest)


def unseal(folder, private):
    manifest = (folder/'summary.json').read_bytes()
    summary = json.loads(manifest)
    if summary['schema'] != 1 or summary['recipient'] != sha(public_data(private.public_key())):
        raise ValueError('Wrong recipient or version')
    key = private.decrypt(base64.b64decode(summary['wrapped'], validate=True), OAEP)
    sealed = (folder/'Calc84.ipa.enc').read_bytes()
    raw = AESGCM(key).decrypt(sealed[:12], sealed[12:], manifest)
    if len(raw) != summary['size'] or sha(raw) != summary['sha256']:
        raise ValueError('IPA failed integrity checks')
    return raw


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--generate', action='store_true')
    mode.add_argument('--decrypt', type=Path, help='Folder containing the encrypted file and summary')
    mode.add_argument('--self-test', action='store_true')
    options = parser.parse_args()
    if options.self_test:
        from cryptography.exceptions import InvalidTag
        private = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)/'sealed'
            sample = os.urandom(8192)
            seal(sample, 'disposable', private.public_key(), folder)
            if unseal(folder, private) != sample:
                raise ValueError('Failed round trip')
            encrypted = folder/'Calc84.ipa.enc'
            encrypted.write_bytes(encrypted.read_bytes()[:-1])
            try:
                unseal(folder, private)
            except InvalidTag:
                print('Disposable encryption and tamper checks passed')
                return
            raise ValueError('Corruption was accepted')
    if options.generate or options.decrypt:
        if os.environ.get('CI'):
            raise SystemExit('Private keys belong on the recipient computer only')
        if options.generate:
            if not PRIVATE.exists():
                PRIVATE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
                private = rsa.generate_private_key(public_exponent=65537, key_size=3072)
                with os.fdopen(os.open(PRIVATE, os.O_WRONLY|os.O_CREAT|os.O_EXCL, 0o600), 'wb') as f:
                    f.write(private.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                                  serialization.NoEncryption()))
            key = serialization.load_pem_private_key(PRIVATE.read_bytes(), password=None)
            PUBLIC.parent.mkdir(parents=True, exist_ok=True)
            with PUBLIC.open('xb') as f:
                f.write(public_data(key.public_key()))
            print('Public key saved at', PUBLIC)
            return
        raw = unseal(options.decrypt, serialization.load_pem_private_key(PRIVATE.read_bytes(), password=None))
        with Path('Calc84.ipa').open('xb') as f:
            f.write(raw)
        print('Compare with the verified build SHA-256', sha(raw))
        return
    if OUT.exists():
        raise SystemExit('Unexpected prior delivery output')
    revision = subprocess.check_output(['git','rev-parse','HEAD'], cwd=ROOT, text=True).strip()
    raw = APP.read_bytes()
    print('Verified device package', revision, len(raw), sha(raw))
    if not PUBLIC.exists():
        print('::warning::No recipient public key supplied. Keeping the unencrypted build on the disposable runner.')
        return
    seal(raw, revision, serialization.load_pem_public_key(PUBLIC.read_bytes()), OUT)


if __name__ == '__main__':
    main()
