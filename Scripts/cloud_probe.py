"""Run the native backup probe on a disposable iPhone simulator.

No provider value goes in a command line, the checkout, an xcresult attachment
or a public log. A new completion nonce prevents a skipped test from passing.
"""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys

FIELDS = ("MEGA_TEST_APP_KEY", "MEGA_TEST_SESSION", "MEGA_TEST_EMAIL", "MEGA_TEST_PASSWORD",
          "KOOFR_TEST_EMAIL", "KOOFR_TEST_APP_PASSWORD")


def configured(values):
    available = []
    if values["MEGA_TEST_APP_KEY"] and (values["MEGA_TEST_SESSION"] or
                                       (values["MEGA_TEST_EMAIL"] and values["MEGA_TEST_PASSWORD"])):
        available.append("mega")
    elif any(values[k] for k in FIELDS[:4]):
        raise SystemExit("Incomplete MEGA test account settings.")
    if values["KOOFR_TEST_EMAIL"] and values["KOOFR_TEST_APP_PASSWORD"]:
        available.append("koofr")
    elif any(values[k] for k in FIELDS[4:]):
        raise SystemExit("Incomplete Koofr test account settings.")
    if not available:
        raise SystemExit("No dedicated test account configured in calc84-cloud-tests.")
    return available


def inputs(provider, values):
    result = dict(provider=provider, nonce=secrets.token_hex(32), email="", password="", appKey="", session="")
    if provider == "koofr":
        result.update(email=values["KOOFR_TEST_EMAIL"], password=values["KOOFR_TEST_APP_PASSWORD"])
    elif provider == "mega":
        result.update(appKey=values["MEGA_TEST_APP_KEY"], session=values["MEGA_TEST_SESSION"])
        if not result["session"]:
            result.update(email=values["MEGA_TEST_EMAIL"], password=values["MEGA_TEST_PASSWORD"])
    elif provider != "loopback":
        raise ValueError("Unexpected provider")
    return result


def simulator_library(device):
    container = subprocess.check_output(["xcrun", "simctl", "get_app_container", device,
                                         "studio.n3mo.calc84", "data"], text=True).strip()
    library = Path(container) / "Library"
    if not library.is_absolute() or not library.is_dir() or device.upper() not in {p.upper() for p in library.parts}:
        raise SystemExit("Invalid simulator app container.")
    return library


def failure_stage(process, result):
    # Never print raw output from Xcode, even when a test fails before setup.
    failed = re.search(rb"Transfer check failed during (authentication|upload and readback|incremental backup|reconnect|restore|cleanup|completion)", process.stdout)
    if failed:
        return failed[1].decode()
    if b"Run with Scripts/cloud_probe.py" in process.stdout:
        return "input delivery (test skipped)"
    if b"testConfiguredTransfer" not in process.stdout:
        return "test discovery or simulator launch"
    if process.returncode:
        return "XCTest execution"
    if not result.is_file():
        return "completion file lookup"
    return "completion nonce verification"


def run(provider, values):
    sim = Path(".build/simulator")
    device = (sim / "device-id.txt").read_text().strip()
    if not re.fullmatch(r"[0-9A-Fa-f-]{36}", device):
        raise SystemExit("Invalid disposable simulator ID.")
    app = sim / "DerivedData/Build/Products/Debug-iphonesimulator/Calc84.app"
    subprocess.run(["xcrun", "simctl", "install", device, app], check=True)
    library = simulator_library(device)
    config = library / "calc84-probe-input.json"
    result = library / "calc84-probe-passed"
    record = inputs(provider, values)
    if result.exists() or config.exists():
        raise SystemExit("Expected a clean simulator.")
    current = None
    try:
        with os.fdopen(os.open(config, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as stream:
            json.dump(record, stream)
        # Never stream Xcode's output or publish its result bundle for a live run.
        process = subprocess.run([
            "xcodebuild", "test-without-building", "-project", sim / "Calc84Simulator.xcodeproj",
            "-scheme", "Calc84", "-destination", "platform=iOS Simulator,id=" + device,
            "-derivedDataPath", sim / "DerivedData", "-parallel-testing-enabled", "NO",
            "-only-testing:Calc84AppTests/CloudProbeTests/testConfiguredTransfer",
            "CODE_SIGN_IDENTITY=-", "CODE_SIGNING_ALLOWED=YES"
        ], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=480)
        # Xcode can reinstall the host under a new data-container UUID.
        current = simulator_library(device)
        result = current / result.name
        passed = re.search(rb"Test Case .*CloudProbeTests[ .]testConfiguredTransfer[^\n]*? passed", process.stdout)
        if process.returncode or not passed or not result.is_file() or result.read_text() != record["nonce"]:
            print(provider + " failed during " + failure_stage(process, result), file=sys.stderr)
            return False
        print(provider + " passed initial and incremental backup, reconnect, restore, exclusion and cleanup.")
        return True
    finally:
        if current is None:
            try:
                current = simulator_library(device)
            except (OSError, subprocess.CalledProcessError, SystemExit):
                current = library  # CoreSimulator may have shut down.
        for location in {library, current}:
            (location / config.name).unlink(missing_ok=True)
            (location / result.name).unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("loopback", "check", "live"))
    mode = parser.parse_args().mode
    # Do not inherit secrets in xcrun, simctl or Xcode child processes.
    values = {key: os.environ.pop(key, "") for key in FIELDS}
    providers = ["loopback"] if mode == "loopback" else configured(values)
    if mode == "check":
        print("Dedicated test account settings are present.")
    else:
        outcomes = [run(provider, values) for provider in providers]
        if not all(outcomes):
            sys.exit(1)
