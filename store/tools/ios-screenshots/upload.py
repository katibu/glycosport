#!/usr/bin/env python3
"""Uploads App Store screenshots through the App Store Connect API, replacing the ones in each set.

    python3 store/tools/ios-screenshots/upload.py --issuer <Issuer ID> [--key-id DB7SVCA2G9] FOLDER DISPLAY_TYPE
    python3 store/tools/ios-screenshots/upload.py --issuer <Issuer ID> --list      # display types the version already has
    python3 store/tools/ios-screenshots/upload.py --issuer <Issuer ID> store/listing/iphone-duo-open,store/listing/iphone-duo IPHONE_DUO

IPHONE_DUO has no screenshot set: it goes through the asset library (API 4.6), one image per file, placed in the order
given (folders separated by commas). The screenshots must have no alpha channel.

FOLDER holds {ca,es,en}-*.png (store/listing/iphone-duo, ...); they go to the editable iOS version in name order.
The key is ~/.appstoreconnect/private_keys/AuthKey_<key id>.p8 (App Manager role). Standard library and openssl only.
"""
import argparse, base64, hashlib, json, os, subprocess, sys, time, urllib.error, urllib.request
from pathlib import Path

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE = "com.katibu.glycosport"
LOCALES = {"ca": "ca", "es": "es-ES", "en": "en-GB"}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """openssl gives an ECDSA signature as DER; a JWT wants r||s, 32 bytes each."""
    assert der[0] == 0x30
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        assert der[i] == 0x02
        n = der[i + 1]
        parts.append(der[i + 2:i + 2 + n].lstrip(b"\0").rjust(32, b"\0"))
        i += 2 + n
    return b"".join(parts)


def token(key_id, issuer, key_path):
    header = b64(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    now = int(time.time())
    claims = b64(json.dumps({"iss": issuer, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"}).encode())
    signing = f"{header}.{claims}".encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(key_path)], input=signing,
                         capture_output=True, check=True).stdout
    return f"{header}.{claims}.{b64(der_to_raw(der))}"


class Client:
    def __init__(self, jwt):
        self.jwt = jwt

    def call(self, method, path, body=None):
        url = path if path.startswith("http") else API + path
        req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": f"Bearer {self.jwt}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                raw = r.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            sys.exit(f"{method} {path}: HTTP {e.code}\n{e.read().decode()[:1500]}")


def editable_version(c, any_state=False):
    app = c.call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"]
    if not app:
        sys.exit(f"No app with bundle id {BUNDLE}")
    versions = c.call("GET", f"/apps/{app[0]['id']}/appStoreVersions?filter[platform]=IOS&limit=10")["data"]
    for v in versions:
        if any_state or v["attributes"]["appStoreState"] in EDITABLE:
            return v
    sys.exit("No editable iOS version: " + ", ".join(f"{v['attributes']['versionString']} {v['attributes']['appStoreState']}" for v in versions))


def upload(c, set_id, png):
    data = png.read_bytes()
    shot = c.call("POST", "/appScreenshots", {"data": {"type": "appScreenshots",
        "attributes": {"fileName": png.name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        part = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    c.call("PATCH", f"/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


def upload_duo(c, loc_id, files):
    """Each file into the app's asset library, then placed as an iPhone Duo screenshot of this localization."""
    app_id = c.call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"][0]["id"]
    for f in files:
        data = f.read_bytes()
        image = c.call("POST", "/appAssetLibraryImages", {"data": {"type": "appAssetLibraryImages",
            "attributes": {"category": "APP_SCREENSHOTS_AND_PREVIEWS", "fileName": f.name, "fileSize": len(data)},
            "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": app_id}}}}})["data"]
        for op in image["attributes"]["uploadOperations"]:
            part = data[op["offset"]:op["offset"] + op["length"]]
            urllib.request.urlopen(urllib.request.Request(op["url"], method=op["method"], data=part,
                headers={h["name"]: h["value"] for h in op["requestHeaders"]})).read()
        c.call("PATCH", f"/appAssetLibraryImages/{image['id']}", {"data": {"type": "appAssetLibraryImages",
            "id": image["id"], "attributes": {"uploaded": True}}})
        c.call("POST", "/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
            "attributes": {"placementType": "APP_SCREENSHOT", "placementGroup": "IPHONE_DUO_PROFILE"},
            "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image["id"]}},
                              "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--issuer", required=True)
    p.add_argument("--key-id", default="DB7SVCA2G9")
    p.add_argument("--list", action="store_true")
    p.add_argument("folder", nargs="?")
    p.add_argument("display_type", nargs="?")
    a = p.parse_args()
    key = Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{a.key_id}.p8"
    c = Client(token(a.key_id, a.issuer, key))
    version = editable_version(c, any_state=a.list)   # listing also works while a version is in review
    print(f"Version {version['attributes']['versionString']} ({version['attributes']['appStoreState']})")
    locs = {l["attributes"]["locale"]: l for l in c.call("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]}
    if a.list:
        for locale, l in locs.items():
            sets = c.call("GET", f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")["data"]
            print(locale, sorted(s["attributes"]["screenshotDisplayType"] for s in sets))
        return
    if not (a.folder and a.display_type):
        p.error("FOLDER and DISPLAY_TYPE are needed unless --list")
    for lang, locale in LOCALES.items():
        pngs = [f for folder in a.folder.split(",") for f in sorted(Path(folder).glob(f"{lang}-*"))
                if f.suffix in (".png", ".jpg")]
        if not pngs or locale not in locs:
            print(f"{locale}: skipped ({'no localization' if pngs else 'no screenshots'})")
            continue
        loc_id = locs[locale]["id"]
        if a.display_type == "IPHONE_DUO":
            # shortcut: adds to what the version already has, so run it once on a fresh version; delete in App Store Connect to redo.
            upload_duo(c, loc_id, pngs)
            print(f"{locale}: {len(pngs)} iPhone Duo screenshots")
            continue
        sets = c.call("GET", f"/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?filter[screenshotDisplayType]={a.display_type}")["data"]
        if sets:
            set_id = sets[0]["id"]
            for old in c.call("GET", f"/appScreenshotSets/{set_id}/appScreenshots")["data"]:
                c.call("DELETE", f"/appScreenshots/{old['id']}")
        else:
            set_id = c.call("POST", "/appScreenshotSets", {"data": {"type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": a.display_type},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})["data"]["id"]
        for png in pngs:
            upload(c, set_id, png)
        print(f"{locale}: {len(pngs)} screenshots in {a.display_type}")


if __name__ == "__main__":
    main()
