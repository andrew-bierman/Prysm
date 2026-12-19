"""Install CI profiles and derive archive and upload settings from the same UUIDs."""

import base64
import hashlib
import os
import plistlib
import re
import subprocess
from pathlib import Path
from uuid import UUID

TEMP = Path(os.environ["RUNNER_TEMP"])
PROFILES = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
APP = "andrewbierman.prysm"
TARGETS = {"APP": APP}


def identity(prefix):
    output = subprocess.check_output(
        ["security", "find-identity", "-v", TEMP / "prysm-signing.keychain-db"],
        text=True,
    )
    match = re.search(r'([0-9A-Fa-f]{40}) "' + prefix + ":", output)
    if not match:
        raise SystemExit(f"::error::Include {prefix} and its private key in APPLE_DIST_CERT_P12_BASE64")
    return match[1].upper()


def install(platform, target, certificate):
    secret = f"APPLE_{platform}_{target}_PROFILE_BASE64"
    if not os.environ.get(secret):
        raise SystemExit(f"::error::Missing required secret: {secret}")

    data = base64.b64decode(os.environ[secret])
    source = TEMP / "prysm-profile.cms"
    source.write_bytes(data)
    profile = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", source]))
    fingerprints = {hashlib.sha1(cert).hexdigest().upper() for cert in profile["DeveloperCertificates"]}
    if certificate not in fingerprints:
        raise SystemExit(f"::error::{secret} does not match the Apple Distribution identity")

    identifier = str(UUID(profile["UUID"])).upper()
    suffix = "mobileprovision" if platform == "IOS" else "provisionprofile"
    path = PROFILES / f"{identifier}.{suffix}"
    with (TEMP / "prysm-profiles").open("a") as files:
        print(path, file=files)
    path.write_bytes(data)
    with open(os.environ["GITHUB_ENV"], "a") as env:
        print(f"{platform}_{target}_PROFILE={identifier}", file=env)
    return identifier


def main():
    PROFILES.mkdir(parents=True, exist_ok=True)
    certificate = identity("Apple Distribution")
    template = Path(__file__).resolve().parent.parent / "ExportOptions-AppStore.plist"
    for platform in ("IOS", "MACOS"):
        if os.environ["PLATFORM"] not in ("all", platform.lower()):
            continue
        options = plistlib.loads(template.read_bytes())
        options.update(
            signingStyle="manual",
            signingCertificate=certificate,
            teamID=os.environ["APPLE_TEAM_ID"],
            provisioningProfiles={
                bundle: install(platform, target, certificate) for target, bundle in TARGETS.items()
            },
        )
        if platform == "MACOS":
            options["installerSigningCertificate"] = identity("3rd Party Mac Developer Installer")
        (TEMP / f"ExportOptions-{platform}.plist").write_bytes(plistlib.dumps(options))


if __name__ == "__main__":
    main()
