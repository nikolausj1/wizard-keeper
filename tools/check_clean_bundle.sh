#!/bin/bash
# Release guard for the announcer packs in a built .app. Run it against the
# built bundle before any upload.
#
# The 18+ Spicy pack must only ever ship in TrashTalkKeeper. The 13+ app
# (WizardKeeper) ships a milder third tier, Savage, whose lines are split into
# two groups in AnnouncerSavage/pool.json: "base" lines that are always on, and
# "extra" lines that only play when the switch in Settings is on. A line is
# "extra" when it uses one of the stronger words (see EXTRA_WORDS in
# tools/generate_announcer.py); a base line must never contain one.
#
# Two levels, picked by the second argument:
#
#   all-ages  (default; OhHellKeeper)
#       No third announcer tier at all: no AnnouncerSpicy directory, no
#       AnnouncerSavage directory, and no tail_3_* / leadin_3_* clip
#       anywhere in the bundle.
#
#   13plus    (WizardKeeper)
#       Passes only if there is no AnnouncerSpicy directory, every tail_3_* /
#       leadin_3_* clip sits inside AnnouncerSavage/, and no clip in the
#       bundle is byte-identical to a clip in the repo's 18+ pack
#       (Sources/App/Resources/AnnouncerSpicy), in case a Spicy file was
#       ever copied into the wrong folder under a Savage name. It also needs
#       AnnouncerSavage/pool.json: the tail_3_* / leadin_3_* clips in
#       AnnouncerSavage must be exactly the ids the pool lists, the "extra"
#       list must not be empty, and no base id's caption (from
#       AnnouncerSavage/captions.json) may match the stronger-word rule, so a
#       stronger line can never sit in the always-on pool.
#
# Both levels also check that the shared tail_1_*/tail_2_*/leadin_1_*/leadin_2_*
# clips under Announcer/ are exactly the ids listed in Announcer/manifest.json
# (a clip cut in review but left in the bundle, or a listed clip with no file,
# fails with the ids printed), and the captions: Announcer/captions.json is
# shared by every target and must carry no tail_3_* / leadin_3_* key (the 18+
# caption text would show under Savage audio). At 13plus, AnnouncerSavage/
# captions.json must exist and none of its lines may be the 18+ caption for the
# same key (Sources/App/Resources/AnnouncerSpicy/captions.json), unless the
# Savage source text for that key is itself identical.
#
# Usage: tools/check_clean_bundle.sh /path/to/Built.app [all-ages|13plus]
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
    echo "usage: $0 /path/to/Built.app [all-ages|13plus]" >&2
    exit 2
fi

APP_PATH="$1"
LEVEL="${2:-all-ages}"

if [ ! -d "$APP_PATH" ]; then
    echo "check_clean_bundle: no such app bundle: $APP_PATH" >&2
    exit 2
fi
if [ "$LEVEL" != "all-ages" ] && [ "$LEVEL" != "13plus" ]; then
    echo "check_clean_bundle: unknown level '$LEVEL' (use all-ages or 13plus)" >&2
    exit 2
fi

FAILED=0

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CAPTION_SRC="$REPO_ROOT/Sources/App/Resources"

# Style-3 keys in the shared captions file would carry 18+ text into every bundle.
if [ -f "$APP_PATH/Announcer/captions.json" ]; then
    CAP_KEYS=$(/usr/bin/python3 - "$APP_PATH/Announcer/captions.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
for k in sorted(d):
    if k.startswith("tail_3_") or k.startswith("leadin_3_"):
        print(k)
PY
) || { echo "FAIL: could not read $APP_PATH/Announcer/captions.json." >&2; CAP_KEYS=""; FAILED=1; }
    if [ -n "$CAP_KEYS" ]; then
        echo "FAIL: $APP_PATH/Announcer/captions.json has $(echo "$CAP_KEYS" | wc -l | tr -d ' ') third-tier caption key(s) (tail_3_* / leadin_3_*); style-3 captions belong beside their own pack:" >&2
        echo "$CAP_KEYS" | head -5 >&2
        FAILED=1
    fi
fi

# The shared clips (styles 1 and 2) must match the manifest exactly.
if [ ! -f "$APP_PATH/Announcer/manifest.json" ]; then
    echo "FAIL: $APP_PATH has no Announcer/manifest.json." >&2
    FAILED=1
else
    MANIFEST_PROBLEMS=$(/usr/bin/python3 - "$APP_PATH/Announcer" <<'PY'
import json, os, re, sys
root = sys.argv[1]
m = json.load(open(os.path.join(root, "manifest.json"), encoding="utf-8"))
listed = set()
for section, prefix in (("styles", "tail"), ("leadins", "leadin")):
    for tier in ("1", "2"):
        for kind, idxs in m[section].get(tier, {}).items():
            for i in idxs:
                listed.add(f"{prefix}_{tier}_{kind}_{i}")
on_disk = set()
for dirpath, _, files in os.walk(root):
    for f in files:
        if f.endswith(".mp3") and re.match(r"(tail|leadin)_[12]_", f):
            on_disk.add(f[:-4])
extra = sorted(on_disk - listed)
missing = sorted(listed - on_disk)
if extra:
    print("clip(s) in the bundle but not listed in manifest.json (cut lines?): " + " ".join(extra))
if missing:
    print("clip(s) listed in manifest.json but missing from the bundle: " + " ".join(missing))
PY
) || { echo "FAIL: could not read $APP_PATH/Announcer/manifest.json." >&2; MANIFEST_PROBLEMS=""; FAILED=1; }
    if [ -n "$MANIFEST_PROBLEMS" ]; then
        echo "FAIL: $APP_PATH shared clips do not match Announcer/manifest.json:" >&2
        echo "$MANIFEST_PROBLEMS" >&2
        FAILED=1
    fi
fi

if [ -d "$APP_PATH/AnnouncerSpicy" ]; then
    echo "FAIL: $APP_PATH bundles an AnnouncerSpicy directory: only TrashTalkKeeper may ship the 18+ pack." >&2
    FAILED=1
fi

if [ "$LEVEL" = "all-ages" ]; then
    if [ -d "$APP_PATH/AnnouncerSavage" ]; then
        echo "FAIL: $APP_PATH bundles an AnnouncerSavage directory: an all-ages target ships no third tier." >&2
        FAILED=1
    fi
    TIER3=$(find "$APP_PATH" \( -name "tail_3_*" -o -name "leadin_3_*" \) 2>/dev/null || true)
    if [ -n "$TIER3" ]; then
        echo "FAIL: $APP_PATH contains third-tier clip file(s):" >&2
        echo "$TIER3" >&2
        FAILED=1
    fi
else
    STRAY=$(find "$APP_PATH" \( -name "tail_3_*" -o -name "leadin_3_*" \) -not -path "$APP_PATH/AnnouncerSavage/*" 2>/dev/null || true)
    if [ -n "$STRAY" ]; then
        echo "FAIL: $APP_PATH has third-tier clip file(s) outside AnnouncerSavage/:" >&2
        echo "$STRAY" >&2
        FAILED=1
    fi
    SAVAGE_COUNT=$(find "$APP_PATH/AnnouncerSavage" -name "*.mp3" 2>/dev/null | wc -l | tr -d ' ')
    BASE_COUNT=0
    EXTRA_COUNT=0
    if [ ! -f "$APP_PATH/AnnouncerSavage/pool.json" ]; then
        echo "FAIL: $APP_PATH has no AnnouncerSavage/pool.json: the app could not tell the always-on Savage lines from the switch-only ones." >&2
        FAILED=1
    else
        POOL_OUT=$(/usr/bin/python3 - "$APP_PATH/AnnouncerSavage" <<'PY'
import json, os, re, sys
root = sys.argv[1]
# Same rule as EXTRA_WORDS in tools/generate_announcer.py.
extra_words = re.compile(r"\b(bastards?|arses?|piss\S*|crap|finger out)\b", re.IGNORECASE)
pool = json.load(open(os.path.join(root, "pool.json"), encoding="utf-8"))
base, extra = set(), set()
for section, prefix in (("tails", "tail_3_"), ("leadins", "leadin_3_")):
    for kind, groups in pool[section].items():
        for i in groups["base"]:
            base.add(f"{prefix}{kind}_{i}")
        for i in groups["extra"]:
            extra.add(f"{prefix}{kind}_{i}")
on_disk = set()
for dirpath, _, files in os.walk(root):
    for f in files:
        if f.endswith(".mp3") and re.match(r"(tail|leadin)_3_", f):
            on_disk.add(f[:-4])
listed = base | extra
problems = []
if base & extra:
    problems.append("id(s) in both base and extra: " + " ".join(sorted(base & extra)))
if sorted(on_disk - listed):
    problems.append("Savage clip(s) not listed in pool.json: " + " ".join(sorted(on_disk - listed)))
if sorted(listed - on_disk):
    problems.append("pool.json lists clip(s) with no file: " + " ".join(sorted(listed - on_disk)))
if not extra:
    problems.append("pool.json has an empty extra list: the Settings switch would do nothing")
try:
    caps = json.load(open(os.path.join(root, "captions.json"), encoding="utf-8"))
except Exception:
    caps = None
if caps is not None:
    for k in sorted(base):
        if k not in caps:
            problems.append(f"base clip {k} has no caption, so it cannot be checked")
        elif extra_words.search(caps[k]):
            problems.append(f"base clip {k} has a stronger-word caption: {caps[k]}")
for p in problems:
    print("PROBLEM " + p)
print(f"COUNTS {len(base)} {len(extra)}")
PY
) || { echo "FAIL: could not read $APP_PATH/AnnouncerSavage/pool.json." >&2; POOL_OUT=""; FAILED=1; }
        POOL_PROBLEMS=$(echo "$POOL_OUT" | grep '^PROBLEM ' | sed 's/^PROBLEM //' || true)
        POOL_COUNTS=$(echo "$POOL_OUT" | grep '^COUNTS ' || true)
        if [ -n "$POOL_COUNTS" ]; then
            BASE_COUNT=$(echo "$POOL_COUNTS" | awk '{print $2}')
            EXTRA_COUNT=$(echo "$POOL_COUNTS" | awk '{print $3}')
        fi
        if [ -n "$POOL_PROBLEMS" ]; then
            echo "FAIL: $APP_PATH/AnnouncerSavage/pool.json check:" >&2
            echo "$POOL_PROBLEMS" >&2
            FAILED=1
        fi
    fi
    if [ "$SAVAGE_COUNT" -eq 0 ]; then
        echo "FAIL: $APP_PATH has no Savage clips: the third tier would be silent." >&2
        FAILED=1
    fi
    if [ ! -f "$APP_PATH/AnnouncerSavage/captions.json" ]; then
        echo "FAIL: $APP_PATH has no AnnouncerSavage/captions.json: Share the Call would have no third-tier captions." >&2
        FAILED=1
    elif [ -f "$CAPTION_SRC/AnnouncerSpicy/captions.json" ] && [ -f "$CAPTION_SRC/AnnouncerSavage/captions.json" ]; then
        LEAKED=$(/usr/bin/python3 - "$APP_PATH/AnnouncerSavage/captions.json" "$CAPTION_SRC/AnnouncerSpicy/captions.json" "$CAPTION_SRC/AnnouncerSavage/captions.json" <<'PY'
import json, sys
built, spicy, savage = (json.load(open(p, encoding="utf-8")) for p in sys.argv[1:4])
for k in sorted(built):
    if k in spicy and built[k] == spicy[k] and savage.get(k) != spicy[k]:
        print(k)
PY
) || { echo "FAIL: could not compare AnnouncerSavage/captions.json against the 18+ captions." >&2; LEAKED=""; FAILED=1; }
        if [ -n "$LEAKED" ]; then
            echo "FAIL: $APP_PATH/AnnouncerSavage/captions.json has caption(s) identical to the 18+ text for key(s):" >&2
            echo "$LEAKED" >&2
            FAILED=1
        fi
    else
        echo "note: source caption files not found under $CAPTION_SRC, skipped the 18+ caption comparison." >&2
    fi
    SPICY_SRC="$CAPTION_SRC/AnnouncerSpicy"
    if [ -d "$SPICY_SRC" ]; then
        SPICY_SUMS=$(find "$SPICY_SRC" -name "*.mp3" -exec shasum -a 256 {} + | awk '{print $1}' | sort -u)
        MATCHES=$(find "$APP_PATH" -name "*.mp3" -exec shasum -a 256 {} + | sort | while read -r SUM FILE; do
            if echo "$SPICY_SUMS" | grep -qx "$SUM"; then echo "$FILE"; fi
        done)
        if [ -n "$MATCHES" ]; then
            echo "FAIL: $APP_PATH contains clip(s) identical to the 18+ Spicy pack:" >&2
            echo "$MATCHES" >&2
            FAILED=1
        fi
    else
        echo "note: $SPICY_SRC not found, skipped the byte-for-byte comparison." >&2
    fi
fi

if [ "$FAILED" -ne 0 ]; then
    echo "check_clean_bundle: $APP_PATH FAILED the $LEVEL check." >&2
    exit 1
fi

if [ "$LEVEL" = "all-ages" ]; then
    echo "check_clean_bundle: $APP_PATH passes all-ages: no third announcer tier in the bundle, shared clips match the manifest."
else
    echo "check_clean_bundle: $APP_PATH passes 13plus: $BASE_COUNT always-on and $EXTRA_COUNT switch-only Savage clips, no Spicy directory, no clip matching the 18+ pack, shared clips match the manifest."
fi
exit 0
