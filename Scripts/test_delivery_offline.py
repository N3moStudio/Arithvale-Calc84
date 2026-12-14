"""Exercise local key generation and delivery against a disposable encrypted fixture."""
import hashlib
import os
from pathlib import Path
import tempfile

from cryptography.hazmat.primitives import serialization
from playwright.sync_api import sync_playwright
from seal_ipa import seal


def exercise(engine):
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        browser = engine.launch()
        page = browser.new_page()
        page.on("request", lambda req: requests.append(req.url))
        requests = []
        page.goto(Path("Scripts/Delivery/Calc84-Delivery.html").resolve().as_uri())
        page.set_default_timeout(30000)
        with page.expect_download() as event:
            page.locator("#make").click()
        path = folder / "test.pk8"
        event.value.save_as(path)
        public = serialization.load_pem_public_key(page.locator("#pub").input_value().encode())
        sample = os.urandom(1024 * 1536)
        checksum = hashlib.sha256(sample).hexdigest()
        seal(sample, "c"*40, public, folder/"sealed")
        # Start in a new document to prove that only the downloaded private file is needed.
        page.reload()
        page.locator("#key").set_input_files(path)
        page.locator("#manifest").set_input_files(folder/"sealed"/"summary.json")
        payload = folder/"sealed"/"Calc84.ipa.enc"
        page.locator("#payload").set_input_files(payload)
        page.locator("#expected").fill(checksum)
        page.locator("#decrypt").click()
        with page.expect_download() as result:
            page.locator("#save").click()
        result.value.save_as(folder/"sample")
        assert (folder/"sample").read_bytes() == sample
        page.locator("#expected").fill("0"*64)
        assert page.locator("#save").is_hidden()
        page.locator("#decrypt").click()
        page.get_by_text("Verification failed", exact=False).wait_for()
        assert page.locator("#save").is_hidden()
        page.locator("#expected").fill(checksum)
        corrupted = bytearray(payload.read_bytes())
        corrupted[12] ^= 1
        payload.write_bytes(corrupted)
        page.locator("#payload").set_input_files(payload)
        page.locator("#decrypt").click()
        page.get_by_text("Verification failed", exact=False).wait_for()
        assert page.locator("#save").is_hidden()
        assert all(url.startswith(("file:", "blob:")) for url in requests)
        browser.close()
        print(engine.name, "local key, reload, authenticated readback, digest rejection, corruption rejection, offline passed")


with sync_playwright() as browsers:
    for engine in [browsers.chromium, browsers.webkit]:
        exercise(engine)
