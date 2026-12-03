"""Install temporary release signing material on a macOS CI runner."""
import base64
import json
import os
from pathlib import Path
import plistlib
import secrets
import subprocess

assert os.environ["BUILD_NUMBER"].isdigit(), "Build number must be numeric"
for name in ["CERTIFICATE_B64", "CERTIFICATE_PASSWORD", "PROFILE_B64"]:
    assert os.environ[name], f"Missing signing secret: {name}"
root = Path(os.environ["RUNNER_TEMP"])
certificate = root / "distribution.p12"
profile = root / "profile.mobileprovision"
certificate.write_bytes(base64.b64decode(os.environ["CERTIFICATE_B64"], validate=True))
profile.write_bytes(base64.b64decode(os.environ["PROFILE_B64"], validate=True))
certificate.chmod(0o600)
profile.chmod(0o600)
data = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", str(profile)]))
team = data["TeamIdentifier"][0]
uuid = data["UUID"]
assert data["Entitlements"]["application-identifier"].endswith(".app.sterm.ssh"), "Wrong provisioning profile"
destination = Path.home() / "Library/MobileDevice/Provisioning Profiles/sterm.mobileprovision"
destination.parent.mkdir(parents=True, exist_ok=True)
destination.write_bytes(profile.read_bytes())
keychain = root / "sterm-signing.keychain-db"
password = secrets.token_urlsafe(32)
for args in [
    ["create-keychain", "-p", password, str(keychain)],
    ["set-keychain-settings", "-lut", "21600", str(keychain)],
    ["unlock-keychain", "-p", password, str(keychain)],
    ["import", str(certificate), "-P", os.environ["CERTIFICATE_PASSWORD"], "-A", "-t", "cert", "-f", "pkcs12", "-k", str(keychain)],
    ["set-key-partition-list", "-S", "apple-tool:,apple:", "-k", password, str(keychain)],
    ["list-keychains", "-d", "user", "-s", str(keychain)],
]:
    result = subprocess.run(["security", *args], capture_output=True)
    if result.returncode:
        raise SystemExit(f"Signing setup failed at security {args[0]}")
(root / "signing.json").write_text(json.dumps({"team": team, "uuid": uuid}))
with (root / "ExportOptions.plist").open("wb") as output:
    plistlib.dump({"method": "app-store-connect", "teamID": team, "signingStyle": "manual",
                  "provisioningProfiles": {"app.sterm.ssh": uuid}, "uploadSymbols": True}, output)
