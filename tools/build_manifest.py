#!/usr/bin/env python3
"""Build the announcer's manifest and pool files from the corpus:

  Announcer/manifest.json         shared by every target: names, number
                                  ranges, and the surviving variant indices of
                                  tail/lead-in styles 1 and 2
  AnnouncerSavage/pool.json       13+ third tier: per kind, "base" (always on)
                                  and "extra" (behind the Settings switch)
  AnnouncerSpicy/pool.json        18+ third tier: every line is "extra"

Lines cut in a review are None in generate_announcer.py; their positions stay
empty (the position is the clip's file name), so the lists here are the
indices that still exist.

The corpus is design-time knowledge living in generate_announcer.py (single
source of truth, same trick as tools/build_captions.py): the module source is
exec'd with the API key stubbed and only manifest_dict() and pack_pool() are
called, never main(), so nothing touches ElevenLabs or the network.

Usage: python3 tools/build_manifest.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEN = os.path.join(ROOT, "tools", "generate_announcer.py")
RES = os.path.join(ROOT, "Sources", "App", "Resources")

# --- Load the corpus from the generator without running it (or the API) ---
os.environ.setdefault("ELEVENLABS_API_KEY", "manifest-build-stub")
ns = {"__name__": "manifest", "__file__": GEN}
with open(GEN) as f:
    exec(compile(f.read(), GEN, "exec"), ns)


def write(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(d, f, indent=1)


outputs = (
    (os.path.join(RES, "Announcer", "manifest.json"), ns["manifest_dict"]()),
    (os.path.join(RES, "AnnouncerSavage", "pool.json"),
     ns["pack_pool"](ns["TAILS_SAVAGE"], ns["LEADINS_SAVAGE"])),
    (os.path.join(RES, "AnnouncerSpicy", "pool.json"),
     ns["pack_pool"](ns["TAILS"][3], ns["LEADINS"][3], all_extra=True)),
)
for path, d in outputs:
    write(path, d)
    print(f"wrote {path}")
