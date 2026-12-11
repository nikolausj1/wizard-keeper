#!/usr/bin/env python3
"""Uploads the store screenshots in _review/app-store/<locale>/<device>/ to one
App Store version, per locale and device, in file-name order.

    set -a; source ~/.secrets/api-keys.env; set +a
    python3 tools/upload_store_screenshots.py <appStoreVersion id>

The version must be editable (Prepare for Submission). The screenshots are
built by tools/build_store_screenshots.py. API calls go through tools/asc.rb
(which reads the key from the environment); the image bytes go to Apple's
presigned upload URLs. Stops before uploading anything into a screenshot set
that already has images, so a second run never doubles them. Prints no
secrets or URLs. Used for the 1.0 release on 2026-12-11 (20 images, all
processed).
"""
import glob, hashlib, json, os, subprocess, sys, tempfile, time, urllib.request

TOOLS = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(TOOLS)
# folder name under _review/app-store/<locale>/ -> App Store screenshot set
TYPES = {"iphone-6.9": "APP_IPHONE_67", "ipad-13": "APP_IPAD_PRO_3GEN_129"}


def api(method, path, body=None):
    args = ["ruby", os.path.join(TOOLS, "asc.rb"), method, path]
    tmp = None
    if body is not None:
        tmp = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False)
        json.dump(body, tmp)
        tmp.close()
        args.append(tmp.name)
    p = subprocess.run(args, capture_output=True, text=True)
    if tmp:
        os.unlink(tmp.name)
    code = p.stderr.strip().split("-> ")[-1]
    return code, (json.loads(p.stdout) if p.stdout.strip() else {})


if len(sys.argv) != 2:
    sys.exit(__doc__)
version_id = sys.argv[1]
code, d = api("GET", f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
if code != "200":
    sys.exit(f"could not read the version's localizations: {code} {d.get('errors')}")
locs = {x["attributes"]["locale"]: x["id"] for x in d["data"]}
print("locales:", ", ".join(sorted(locs)))

for locale, loc_id in locs.items():
    code, d = api("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets")
    existing = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in d.get("data", [])}
    for dev, dtype in TYPES.items():
        files = sorted(glob.glob(f"{REPO}/_review/app-store/{locale}/{dev}/*.png"))
        if not files:
            print(locale, dev, "no images in _review/app-store; skipped")
            continue
        set_id = existing.get(dtype)
        if not set_id:
            code, d = api("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": dtype},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})
            if code != "201":
                sys.exit(f"{locale} {dev} set create failed {code} {d.get('errors')}")
            set_id = d["data"]["id"]
        code, d = api("GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots")
        if d.get("data"):
            sys.exit(f"{locale} {dev} set already has {len(d['data'])} screenshots; stopping so nothing doubles")
        for path in files:
            data = open(path, "rb").read()
            name = os.path.basename(path)
            code, d = api("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
                "attributes": {"fileName": name, "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
            if code != "201":
                sys.exit(f"{locale} {dev} {name} reserve failed {code} {d.get('errors')}")
            shot_id = d["data"]["id"]
            for op in d["data"]["attributes"]["uploadOperations"]:
                chunk = data[op["offset"]: op["offset"] + op["length"]]
                req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
                for h in op.get("requestHeaders", []):
                    req.add_header(h["name"], h["value"])
                with urllib.request.urlopen(req) as r:
                    if r.status >= 300:
                        sys.exit(f"{name} upload part failed {r.status}")
            code, d = api("PATCH", f"/v1/appScreenshots/{shot_id}", {"data": {"type": "appScreenshots", "id": shot_id,
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            print(locale, dev, name, "commit", code)

# give Apple a moment to process, then report each image's state
time.sleep(20)
for locale, loc_id in locs.items():
    code, d = api("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets")
    for s in d.get("data", []):
        code, e = api("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")
        states = [(x["attributes"]["fileName"], x["attributes"]["assetDeliveryState"]["state"],
                   [er.get("code") for er in (x["attributes"]["assetDeliveryState"].get("errors") or [])])
                  for x in e.get("data", [])]
        print(locale, s["attributes"]["screenshotDisplayType"], states)
