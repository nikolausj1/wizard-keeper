#!/bin/bash
# Release guard: the 18+ Spicy announcer pack must only ever ship in
# TrashTalkKeeper. Run it against a built .app before any upload.
#
# Two levels, picked by the second argument:
#
#   all-ages  (default; OhHellKeeper)
#       No third announcer tier at all: no AnnouncerSpicy directory, no
#       AnnouncerSavage directory, and no tail_3_* / leadin_3_* clip
#       anywhere in the bundle.
#
#   13plus    (WizardKeeper)
#       Ships the mild-language Savage pack as its third tier. Passes only
#       if there is no AnnouncerSpicy directory, every tail_3_* /
#       leadin_3_* clip sits inside AnnouncerSavage/, and no clip in the
#       bundle is byte-identical to a clip in the repo's 18+ pack
#       (Sources/App/Resources/AnnouncerSpicy), in case a Spicy file was
#       ever copied into the wrong folder under a Savage name.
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
    if [ "$SAVAGE_COUNT" -eq 0 ]; then
        echo "FAIL: $APP_PATH has no Savage clips: the third tier would be silent." >&2
        FAILED=1
    fi
    SPICY_SRC="$(cd "$(dirname "$0")/.." && pwd)/Sources/App/Resources/AnnouncerSpicy"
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
    echo "check_clean_bundle: $APP_PATH passes all-ages: no third announcer tier in the bundle."
else
    echo "check_clean_bundle: $APP_PATH passes 13plus: $SAVAGE_COUNT Savage clips, no Spicy directory, no clip matching the 18+ pack."
fi
exit 0
