#!/usr/bin/env python3
"""Build the three captions.json files: the spoken text of every announcer
clip, keyed by basename (filename minus ".mp3"):

  Announcer/captions.json         shared pack, styles 1 and 2 (every target)
  AnnouncerSavage/captions.json   style 3, the 13+ Savage text (WizardKeeper)
  AnnouncerSpicy/captions.json    style 3, the 18+ text (TrashTalkKeeper)

Style 3 has two audio packs that share file names (tail_3_*, leadin_3_*), so
its captions live beside each pack and never in the shared file: the 18+ text
must not ship in the 13+ or all-ages bundles. ShareCall overlays whichever
pack the running target bundles. Each pack's caption keys must equal the ids
in that pack's pool.json (run tools/build_manifest.py first).

The clip TEXT is otherwise design-time-only knowledge living in
generate_announcer.py's corpus; the app needs it at runtime to caption the
"Share the Call" export video. This reads the corpus straight out of
generate_announcer.py (single source of truth, same trick as
tools/build_audit_page.py) without ever calling ElevenLabs — the API key is
stubbed and only jobs_for_voice() and savage_jobs() are walked, never main().

Silence clips (silence_200, silence_400) and anything else not produced by
jobs_for_voice() get no entry; ShareCall holds the previous caption across
those, so that's fine.

Usage: python3 tools/build_captions.py
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEN = os.path.join(ROOT, "tools", "generate_announcer.py")
RES = os.path.join(ROOT, "Sources", "App", "Resources")
OUT_BASE = os.path.join(RES, "Announcer", "captions.json")
OUT_SAVAGE = os.path.join(RES, "AnnouncerSavage", "captions.json")
OUT_SPICY = os.path.join(RES, "AnnouncerSpicy", "captions.json")
POOL_SAVAGE = os.path.join(RES, "AnnouncerSavage", "pool.json")
POOL_SPICY = os.path.join(RES, "AnnouncerSpicy", "pool.json")

# --- Load the corpus from the generator without running it (or the API) ---
os.environ.setdefault("ELEVENLABS_API_KEY", "captions-build-stub")
ns = {"__name__": "captions", "__file__": GEN}
with open(GEN) as f:
    exec(compile(f.read(), GEN, "exec"), ns)

jobs_for_voice = ns["jobs_for_voice"]
savage_jobs = ns["savage_jobs"]


def basename_of(fname):
    return fname[:-4] if fname.endswith(".mp3") else fname


def is_style3(key):
    return key.startswith("tail_3_") or key.startswith("leadin_3_")


# basename (no ".mp3") -> spoken text. Duplicate basenames across the name
# lists collapse to one entry (the text is identical either way).
base, spicy, savage = {}, {}, {}
for fname, text in jobs_for_voice():
    key = basename_of(fname)
    (spicy if is_style3(key) else base)[key] = text
for fname, text in savage_jobs():
    savage[basename_of(fname)] = text

# Fail loudly rather than ship a pack whose captions disagree with its pool.
# The two third-tier packs no longer share a shape: each pool.json (written by
# tools/build_manifest.py) lists the ids that pack ships, base plus extra.
def pool_ids(path):
    with open(path) as f:
        pool = json.load(f)
    ids = set()
    for section, prefix in (("tails", "tail_3_"), ("leadins", "leadin_3_")):
        for kind, groups in pool[section].items():
            for i in groups["base"] + groups["extra"]:
                ids.add(f"{prefix}{kind}_{i}")
    return ids


for label, d, pool_path in (("AnnouncerSavage", savage, POOL_SAVAGE), ("AnnouncerSpicy", spicy, POOL_SPICY)):
    want = pool_ids(pool_path)
    if set(d) != want:
        sys.exit(f"{label}: caption keys differ from pool.json: only in captions {sorted(set(d) - want)}, "
                 f"only in pool {sorted(want - set(d))} (run tools/build_manifest.py first)")
stray = sorted(k for k in base if is_style3(k))
if stray:
    sys.exit(f"Announcer: main captions carry third-tier key(s) {stray}")
for label, d in (("Announcer", base), ("AnnouncerSavage", savage), ("AnnouncerSpicy", spicy)):
    empty = sorted(k for k, v in d.items() if not v or not v.strip())
    if empty:
        sys.exit(f"{label}: empty caption(s) for {empty}")


def write(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(d, f, indent=1, sort_keys=True, ensure_ascii=False)


write(OUT_BASE, base)
write(OUT_SAVAGE, savage)
write(OUT_SPICY, spicy)

print(f"wrote {OUT_BASE}: {len(base)} caption entries")
print(f"wrote {OUT_SAVAGE}: {len(savage)} caption entries")
print(f"wrote {OUT_SPICY}: {len(spicy)} caption entries")
