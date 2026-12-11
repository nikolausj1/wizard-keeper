#!/usr/bin/env python3
"""Build _review/commentary-review/index.html: a listening and feedback page
for every English commentary line (Classic, Cheeky, Savage, plus the shared
short phrases). Names and number fragments are left out.

The text comes straight from the corpus inside tools/generate_announcer.py,
which is loaded with exec and a stub API key. The generator is NOT run, so
no API call is made. Audio is referenced by relative path, never copied.

The build fails loudly if a referenced mp3 is missing, if a line has no text,
or if an mp3 of a covered kind exists on disk with no text.

Usage: python3 tools/build_commentary_page.py
"""
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEN = os.path.join(ROOT, "tools", "generate_announcer.py")
OUT_DIR = os.path.join(ROOT, "_review", "commentary-review")
OUT = os.path.join(OUT_DIR, "index.html")
RES = os.path.join(ROOT, "Sources", "App", "Resources")
MAIN_DIR = os.path.join(RES, "Announcer", "charlie")
SAVAGE_DIR = os.path.join(RES, "AnnouncerSavage", "charlie")
CAPTIONS = os.path.join(RES, "Announcer", "captions.json")
# Page lives in _review/commentary-review/, so audio is two levels up.
REL = {MAIN_DIR: "../../Sources/App/Resources/Announcer/charlie/",
       SAVAGE_DIR: "../../Sources/App/Resources/AnnouncerSavage/charlie/"}

# --- Load the corpus without running the generator ----------------------
os.environ.setdefault("ELEVENLABS_API_KEY", "commentary-page-stub")
ns = {"__name__": "commentary_page", "__file__": GEN}
with open(GEN) as f:
    exec(compile(f.read(), GEN, "exec"), ns)
TAILS, LEADINS = ns["TAILS"], ns["LEADINS"]
TAILS_SAVAGE, LEADINS_SAVAGE = ns["TAILS_SAVAGE"], ns["LEADINS_SAVAGE"]
WORDS, POINTS = ns["WORDS"], ns["POINTS"]
caster_int = ns["caster_int"]

EM = chr(0x2014)
EN = chr(0x2013)


def clean(text):
    """The page never shows a dash used as punctuation: swap it for a comma."""
    t = text.replace(" " + EM + " ", ", ").replace(EM, ", ").replace(EN, "-")
    return t


TAIL_LABELS = {
    "leadChange": "Lead change",
    "nosedive": "Nosedive (big drop in one round)",
    "everybodyHit": "Everybody hit their bid",
    "carnage": "Carnage (almost nobody hit)",
    "tightRace": "Tight race at the top",
    "kickoff": "Kickoff (round one)",
    "chasing": "Chasing the leader",
    "trailing": "Trailing (last place, mid-game)",
    "leading": "Leading",
    "reigningChamp": "Reigning champion at the table",
    "freshGame": "Fresh game",
    "perfect": "Perfect record",
    "hotStreak": "Hot streak",
    "coldStreak": "Cold streak",
    "bigRound": "Big round",
    "zeroSpecialist": "Zero specialist",
    "boldestBidder": "Boldest bidder",
    "winner": "Winner (game over)",
    "lastPlace": "Last place (game over)",
}
LEADIN_LABELS = {
    "leaderTotal": "Leader's total",
    "leadGrew": "Lead grew",
    "leadShrank": "Lead shrank",
    "leadNew": "New leader",
    "chase": "Second place, chasing",
    "bottomDeeper": "Last place sinks deeper",
    "bottomClimb": "Last place climbs",
    "bigRound": "Big round (points gained)",
    "nosedive": "Nosedive (points lost)",
    "tiedAt": "Tied",
    "mover": "Biggest mover this round",
    "winnerBy": "Winner's margin (game over)",
    "leadStatic": "Lead unchanged",
    "bottomStatic": "Last place unchanged",
    "earlyGame": "Early in the game",
    "lateGame": "Late in the game",
}

STYLES = [  # key, label, tier number in file names, folder, tails, leadins
    ("classic", "Classic", 1, MAIN_DIR, TAILS[1], LEADINS[1]),
    ("cheeky", "Cheeky", 2, MAIN_DIR, TAILS[2], LEADINS[2]),
    ("savage", "Savage", 3, SAVAGE_DIR, TAILS_SAVAGE, LEADINS_SAVAGE),
]

errors = []
clips = []  # every clip, in page order
seen_files = {MAIN_DIR: set(), SAVAGE_DIR: set()}


def add_clip(style, kind, situation, clip_id, text, folder):
    if not text or not text.strip():
        errors.append(f"no text for {clip_id}")
        return
    path = os.path.join(folder, clip_id + ".mp3")
    if not os.path.isfile(path) or os.path.getsize(path) == 0:
        errors.append(f"missing or empty audio: {os.path.relpath(path, ROOT)}")
        return
    seen_files[folder].add(clip_id + ".mp3")
    clips.append({"id": clip_id, "style": style, "kind": kind, "situation": situation,
                  "text": clean(text), "src": REL[folder] + clip_id + ".mp3"})


for key, label, tier, folder, tails, leadins in STYLES:
    for kind, variants in leadins.items():
        for i, line in enumerate(variants):
            if line is None:  # cut in review; the position stays empty
                continue
            add_clip(key, "Opening lines", LEADIN_LABELS.get(kind, kind), f"leadin_{tier}_{kind}_{i}", line, folder)
    for kind, variants in tails.items():
        for i, line in enumerate(variants):
            if line is None:  # cut in review; the position stays empty
                continue
            add_clip(key, "Punchlines", TAIL_LABELS.get(kind, kind), f"tail_{tier}_{kind}_{i}", line, folder)

# Shared short phrases. Texts mirror jobs_for_voice() in the generator.
SHARED = [
    ("Round stamps", [(f"round_{n}", f"Round {caster_int(n).lower()}.") for n in ns["ROUND_RANGE"]]),
    ("Points", [(f"points_{p}", f"{w} points!") for p, w in POINTS.items()]),
    ("In a row", [(f"inarow_{n}", f"{WORDS[n]} in a row!") for n in range(2, 21)]),
    ("Perfect", [(f"perfect_{n}", f"{WORDS[n]} for {WORDS[n].lower()} {EM} PERFECT!") for n in range(3, 21)]),
    ("Perfect zeros", [(f"zeros_{n}", f"{WORDS[n]} perfect zeros!") for n in range(3, 11)]),
    ("In the basement", [(f"basement_{n}", f"In the basement since round {WORDS[n].lower()}!") for n in ns["BASEMENT_RANGE"]]),
    ("Straight rounds on top", [(f"ontop_{n}", f"{WORDS[n]} straight rounds on top!") for n in ns["ONTOP_RANGE"]]),
]
for group, items in SHARED:
    for clip_id, text in items:
        add_clip("shared", "Shared", group, clip_id, text, MAIN_DIR)

# Orphans: files of a covered kind on disk with no text on the page.
covered = re.compile(r"^(tail_|leadin_|round_|points_|inarow_|perfect_|zeros_|basement_|ontop_)")
for folder in (MAIN_DIR, SAVAGE_DIR):
    for fn in sorted(os.listdir(folder)):
        if fn.endswith(".mp3") and covered.match(fn) and fn not in seen_files[folder]:
            # The main folder holds no tier-3 files in practice; flag any that appear.
            errors.append(f"audio with no text on the page: {os.path.relpath(os.path.join(folder, fn), ROOT)}")

# Cross-check against the shipped captions for the main pack (informational).
caption_diffs = []
if os.path.isfile(CAPTIONS):
    with open(CAPTIONS) as f:
        caps = json.load(f)
    for c in clips:
        if c["style"] != "savage" and c["id"] in caps and clean(caps[c["id"]]) != c["text"]:
            caption_diffs.append((c["id"], caps[c["id"]], c["text"]))

ids = [c["id"] + "|" + c["style"] for c in clips]
if len(ids) != len(set(ids)):
    errors.append("duplicate clip ids in the corpus")

if errors:
    print("BUILD FAILED:", file=sys.stderr)
    for e in errors:
        print("  " + e, file=sys.stderr)
    sys.exit(1)

# --- HTML ---------------------------------------------------------------
def esc(s):
    return html.escape(s, quote=True)


SECTION_TITLES = {"classic": "Classic", "cheeky": "Cheeky", "savage": "Savage", "shared": "Shared phrases"}
SECTION_BLURBS = {
    "classic": "Warm, straight play-by-play. Family friendly.",
    "cheeky": "Dry Australian banter in sporting idiom. Clean.",
    "savage": "Harder roasts with mild language. Used by the 13+ apps.",
    "shared": "Short phrases every style uses, whatever the announcer's mood.",
}


def row_html(c):
    cid = esc(c["id"])
    return (
        f'<article class="clip" id="c-{cid}" data-id="{cid}" data-style="{c["style"]}" '
        f'data-q="{esc(c["text"].lower())}" data-src="{esc(c["src"])}">'
        f'<button class="play" type="button" aria-label="Play: {esc(c["text"])}">Play</button>'
        f'<div class="say"><p class="txt">{esc(c["text"])}</p>'
        f'<p class="meta"><span>{esc(c["situation"])}</span><span class="cid">{cid}</span>'
        f'<span class="heard-tag">Heard</span></p></div>'
        f'<div class="fb"><div class="checks">'
        f'<label class="ck rm-ck"><input type="checkbox" class="rm"> Remove</label>'
        f'<label class="ck alt-ck"><input type="checkbox" class="alt"> Alternate needed</label></div>'
        f'<textarea class="note" rows="1" aria-label="Comment for {cid}" placeholder="Comment"></textarea></div>'
        f'</article>')


body = []
counts = {}
for key in ("classic", "cheeky", "savage", "shared"):
    sec = [c for c in clips if c["style"] == key]
    counts[key] = len(sec)
    body.append(f'<section class="sec" id="sec-{key}" data-style="{key}">')
    body.append(f'<div class="sec-head"><h2>{SECTION_TITLES[key]}</h2>'
                f'<span class="count">{len(sec)} lines</span></div>'
                f'<p class="blurb">{SECTION_BLURBS[key]}</p>')
    kinds = ["Opening lines", "Punchlines"] if key != "shared" else ["Shared"]
    for kind in kinds:
        kc = [c for c in sec if c["kind"] == kind]
        if key != "shared":
            body.append(f'<div class="kind"><h3>{kind} <span class="count">{len(kc)}</span></h3>')
        else:
            body.append('<div class="kind">')
        order = []
        for c in kc:
            if c["situation"] not in order:
                order.append(c["situation"])
        for sit in order:
            rows = [c for c in kc if c["situation"] == sit]
            body.append(f'<div class="sit"><h4>{esc(sit)} <span class="count">{len(rows)}</span></h4>')
            body.extend(row_html(c) for c in rows)
            body.append('</div>')
        body.append('</div>')
    body.append('</section>')

total = len(clips)
per_style_n = counts["classic"]
n_leadin = sum(1 for c in clips if c["style"] == "classic" and c["kind"] == "Opening lines")
n_tail = sum(1 for c in clips if c["style"] == "classic" and c["kind"] == "Punchlines")
data_json = json.dumps([{"id": c["id"], "style": c["style"], "text": c["text"]} for c in clips],
                       ensure_ascii=False).replace("</", "<\\/")

TEMPLATE = r'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Wizard Keeper commentary review</title>
<meta name="claude:search" content="A listening and feedback page for every English announcer line in Wizard Keeper. Point at a line to hear it. Each line has a Remove box, an Alternate needed box and a comment box. Feedback saves in the browser and can be copied or downloaded.">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,600;12..96,700&family=IBM+Plex+Sans:wght@400;500;600&display=swap" rel="stylesheet">
<style>
:root {
  /* Layout: a sticky bar (status, filters, buttons), then one section per style. Each line is a row: play button, spoken text, tick boxes and a comment box. */
  --bg: #ecefeb;
  --surface: #ffffff;
  --ink: #18211d;
  --muted: #58645e;
  --line: #d0d8d2;
  --accent: #2b5d49;
  --accent-ink: #ffffff;
  --note: #9a5f0b;
  --note-bg: #fbf0d9;
  --remove: #a03a2c;
  --remove-bg: #f8e7e3;
  --playing-bg: #e3efe8;
  --font-display: "Bricolage Grotesque", "Avenir Next", "Segoe UI", sans-serif;
  --font-body: "IBM Plex Sans", "Helvetica Neue", Arial, sans-serif;
  --font-mono: ui-monospace, "SF Mono", Menlo, monospace;
  color-scheme: light;
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --bg: #121715;
    --surface: #1c2320;
    --ink: #e8eeea;
    --muted: #9caaa2;
    --line: #303b36;
    --accent: #8acfae;
    --accent-ink: #0e1914;
    --note: #e8b55d;
    --note-bg: #33291a;
    --remove: #e59a8e;
    --remove-bg: #3a211d;
    --playing-bg: #1f3329;
    color-scheme: dark;
  }
}
:root[data-theme="dark"] {
  --bg: #121715;
  --surface: #1c2320;
  --ink: #e8eeea;
  --muted: #9caaa2;
  --line: #303b36;
  --accent: #8acfae;
  --accent-ink: #0e1914;
  --note: #e8b55d;
  --note-bg: #33291a;
  --remove: #e59a8e;
  --remove-bg: #3a211d;
  --playing-bg: #1f3329;
  color-scheme: dark;
}
* { box-sizing: border-box; }
[hidden] { display: none !important; }
html { scroll-padding-top: 150px; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 400 16px/1.5 var(--font-body); -webkit-text-size-adjust: 100%; }
h1, h2, h3, h4 { font-family: var(--font-display); margin: 0; letter-spacing: -0.01em; text-wrap: balance; }
h1 { font-size: 2rem; line-height: 1.1; font-weight: 700; }
h2 { font-size: 1.375rem; line-height: 1.2; font-weight: 600; }
h3 { font-size: 1.0625rem; font-weight: 600; }
h4 { font: 600 0.9375rem/1.3 var(--font-body); }
p { margin: 0; }
a { color: var(--accent); }
button { font: inherit; }
:focus-visible { outline: 3px solid var(--accent); outline-offset: 2px; }

.bar { position: sticky; top: 0; z-index: 5; background: var(--bg); border-bottom: 1px solid var(--line); }
.bar-in { max-width: 1320px; margin: 0 auto; padding: 10px 20px; display: flex; flex-wrap: wrap; align-items: center; gap: 8px 16px; }
.bar-title { font: 600 1rem/1.2 var(--font-display); margin-right: auto; }
.status { color: var(--muted); font-size: 0.875rem; font-variant-numeric: tabular-nums; }
.status b { color: var(--ink); font-weight: 600; }
.btn { border: 1px solid var(--line); background: var(--surface); color: var(--ink); border-radius: 8px; padding: 8px 14px; font-weight: 500; font-size: 0.9375rem; cursor: pointer; }
.btn.primary { background: var(--accent); color: var(--accent-ink); border-color: var(--accent); font-weight: 600; }
.filters { flex-basis: 100%; display: flex; flex-wrap: wrap; align-items: center; gap: 8px 16px; }
.filters label { font-size: 0.875rem; display: inline-flex; align-items: center; gap: 6px; cursor: pointer; }
select, input[type="search"] { font: inherit; font-size: 0.9375rem; color: var(--ink); background: var(--surface); border: 1px solid var(--line); border-radius: 8px; padding: 6px 10px; }
input[type="search"] { min-width: 200px; flex: 1 1 200px; max-width: 360px; }
input[type="checkbox"] { width: 16px; height: 16px; accent-color: var(--accent); margin: 0; }
.banner { flex-basis: 100%; border-left: 3px solid var(--accent); background: var(--playing-bg); padding: 8px 12px; border-radius: 0 8px 8px 0; font-size: 0.9375rem; font-weight: 500; }
.banner.warn { border-left-color: var(--note); background: var(--note-bg); color: var(--ink); }

main { max-width: 1320px; margin: 0 auto; padding: 28px 20px 64px; display: flex; flex-direction: column; gap: 44px; }
.intro { display: flex; flex-direction: column; gap: 10px; max-width: 72ch; }
.intro .lead { font-size: 1.0625rem; }
.intro .fine { color: var(--muted); font-size: 0.9375rem; }
.jump { display: flex; flex-wrap: wrap; gap: 6px 8px; margin-top: 4px; }
.jump a { text-decoration: none; font-size: 0.875rem; font-weight: 500; border: 1px solid var(--line); background: var(--surface); color: var(--ink); border-radius: 999px; padding: 4px 12px; }

.sec { display: flex; flex-direction: column; gap: 6px; }
.sec-head { display: flex; align-items: baseline; gap: 12px; border-top: 2px solid var(--ink); padding-top: 12px; }
.count { color: var(--muted); font-size: 0.875rem; font-weight: 400; font-family: var(--font-body); font-variant-numeric: tabular-nums; }
.blurb { color: var(--muted); max-width: 68ch; }
.kind { display: flex; flex-direction: column; gap: 14px; margin-top: 14px; }
.sit { display: flex; flex-direction: column; gap: 6px; }
.sit h4 { color: var(--muted); padding: 6px 0 0; }

.clip { display: grid; grid-template-columns: auto minmax(0, 1fr) minmax(240px, 360px); gap: 8px 14px; align-items: start; background: var(--surface); border: 1px solid var(--line); border-left: 4px solid var(--line); border-radius: 10px; padding: 10px 12px; }
.play { border: 1px solid var(--line); background: var(--bg); color: var(--ink); border-radius: 8px; padding: 6px 12px; font-weight: 500; font-size: 0.875rem; cursor: pointer; min-width: 64px; }
.say { padding: 2px 4px; margin: -2px -4px; border-radius: 8px; cursor: default; min-width: 0; }
.txt { font-size: 1.1875rem; line-height: 1.35; font-weight: 500; overflow-wrap: anywhere; }
.meta { margin-top: 4px; display: flex; flex-wrap: wrap; gap: 2px 12px; align-items: baseline; font-size: 0.8125rem; color: var(--muted); }
.cid { font-family: var(--font-mono); font-size: 0.75rem; opacity: 0.85; }
.heard-tag { display: none; font-size: 0.75rem; font-weight: 600; color: var(--accent); }
.fb { display: flex; flex-direction: column; gap: 6px; min-width: 0; }
.checks { display: flex; flex-wrap: wrap; gap: 4px 16px; }
.ck { display: inline-flex; align-items: center; gap: 6px; font-size: 0.875rem; cursor: pointer; }
textarea.note { width: 100%; resize: vertical; min-height: 36px; font: 400 0.9375rem/1.4 var(--font-body); color: var(--ink); background: var(--bg); border: 1px solid var(--line); border-radius: 8px; padding: 6px 10px; }
textarea.note::placeholder { color: var(--muted); opacity: 0.8; }

.clip.heard { border-left-color: color-mix(in srgb, var(--accent) 45%, var(--line)); }
.clip.heard .heard-tag { display: inline; }
.clip.playing { border-left-color: var(--accent); background: var(--playing-bg); }
.clip.playing .play { background: var(--accent); color: var(--accent-ink); border-color: var(--accent); }
.clip.is-alt { border-color: var(--note); border-left-color: var(--note); background: var(--note-bg); }
.clip.is-alt textarea.note { border-color: var(--note); }
.clip.is-remove { border-color: var(--remove); border-left-color: var(--remove); background: var(--remove-bg); }
.clip.is-remove .txt { text-decoration: line-through; text-decoration-thickness: 1px; opacity: 0.75; }
.clip.is-remove.is-alt { border-left-color: var(--remove); }
.clip.playing.is-alt, .clip.playing.is-remove { outline: 2px solid var(--accent); outline-offset: -2px; }

.wrapup { display: flex; flex-direction: column; gap: 8px; border-top: 2px solid var(--ink); padding-top: 12px; }
.wrapup p { color: var(--muted); font-size: 0.9375rem; }
#out { width: 100%; min-height: 220px; font-family: var(--font-mono); font-size: 0.8125rem; line-height: 1.5; color: var(--ink); background: var(--surface); border: 1px solid var(--line); border-radius: 10px; padding: 10px 12px; resize: vertical; }
.row { display: flex; flex-wrap: wrap; gap: 8px; }
.empty { color: var(--muted); padding: 16px 0; }

@media (max-width: 760px) {
  .clip { grid-template-columns: auto minmax(0, 1fr); }
  .fb { grid-column: 1 / -1; }
  h1 { font-size: 1.625rem; }
  .bar-in { padding: 8px 12px; }
  main { padding: 20px 12px 48px; }
}
</style>
</head>
<body>
<div class="bar" id="bar">
  <div class="bar-in">
    <span class="bar-title">Commentary review</span>
    <span class="status" id="st-heard">Heard <b>0</b> of __TOTAL__</span>
    <span class="status" id="st-flag">Flagged <b>0</b> (0 remove, 0 alternate), 0 comments</span>
    <button class="btn primary" id="copy" type="button">Copy feedback</button>
    <button class="btn" id="download" type="button">Download feedback</button>
    <div class="filters">
      <label>Show <select id="f-style" aria-label="Style">
        <option value="all">All</option><option value="classic">Classic</option><option value="cheeky">Cheeky</option>
        <option value="savage">Savage</option><option value="shared">Shared phrases</option></select></label>
      <label><input type="checkbox" id="f-flag"> Only flagged</label>
      <label><input type="checkbox" id="f-unheard"> Not heard yet</label>
      <input type="search" id="f-q" placeholder="Search the spoken text" aria-label="Search the spoken text">
      <label><input type="checkbox" id="hover-on" checked> Play when I point at a line</label>
      <span class="status" id="st-show"></span>
    </div>
    <div class="banner" id="sound-banner" role="status">Click anywhere once to switch the sound on.</div>
    <div class="banner warn" id="save-banner" role="status" hidden></div>
  </div>
</div>
<main>
  <header class="intro">
    <h1>Wizard Keeper commentary review</h1>
    <p class="lead">Point at a line to hear it. Tick Remove if it should go, tick Alternate needed if it should be rewritten, and add a comment if you like. Everything saves in this browser as you go.</p>
    <p class="fine">How a call is built: the round, the leader's name, an opening line, a number, then one punchline about the most interesting thing that happened. Names and numbers are separate clips, so each line below is only one piece of the sentence.</p>
    <p class="fine"><b>Left out:</b> __LEFTOUT__.</p>
    <p class="fine">The Play button always works. A line counts as heard once it has played all the way through.</p>
    <nav class="jump" aria-label="Sections">
      <a href="#sec-classic">Classic (__N_classic__)</a><a href="#sec-cheeky">Cheeky (__N_cheeky__)</a>
      <a href="#sec-savage">Savage (__N_savage__)</a><a href="#sec-shared">Shared phrases (__N_shared__)</a>
      <a href="#wrapup">Feedback text</a>
    </nav>
  </header>
__BODY__
  <p class="empty" id="empty" hidden>No lines match these filters.</p>
  <section class="wrapup" id="wrapup">
    <h2>Feedback text</h2>
    <p>This is what Copy feedback and Download feedback produce. It lists only lines with a box ticked or a comment. You can also select it here and copy it by hand.</p>
    <div class="row"><button class="btn primary" id="copy2" type="button">Copy feedback</button><button class="btn" id="download2" type="button">Download feedback</button><button class="btn" id="reset" type="button">Clear all feedback</button></div>
    <textarea id="out" readonly aria-label="Feedback text"></textarea>
  </section>
</main>
<script>
(function () {
  "use strict";
  var CLIPS = __DATA__;
  var KEY = "wk-commentary-review-v1";
  var STYLE_NAMES = { classic: "Classic", cheeky: "Cheeky", savage: "Savage", shared: "Shared phrases" };
  var state = {};
  var storageOK = true;

  function $(id) { return document.getElementById(id); }
  function showSaveWarn(msg) { var b = $("save-banner"); b.textContent = msg; b.hidden = !msg; }

  function load() {
    try {
      var raw = window.localStorage.getItem(KEY);
      state = raw ? JSON.parse(raw) : {};
      if (!state || typeof state !== "object") state = {};
    } catch (e) {
      storageOK = false; state = {};
      showSaveWarn("Your browser is not letting this page save, so feedback will be lost when you close it. Use Copy feedback or Download feedback before you leave.");
    }
  }
  function save() {
    try {
      window.localStorage.setItem(KEY, JSON.stringify(state));
      if (!storageOK) { storageOK = true; showSaveWarn(""); }
    } catch (e) {
      storageOK = false;
      showSaveWarn("Saving failed, so recent changes may be lost when you close this page. Use Copy feedback or Download feedback now.");
    }
  }
  function rec(id) { return state[id] || (state[id] = { remove: false, alt: false, note: "", heard: false }); }
  function prune(id) {
    var r = state[id];
    if (r && !r.remove && !r.alt && !r.note && !r.heard) delete state[id];
  }

  var rows = Array.prototype.slice.call(document.querySelectorAll(".clip"));
  var byId = {};
  rows.forEach(function (r) { byId[r.dataset.id] = r; });
  var textOf = {}, styleOf = {};
  CLIPS.forEach(function (c) { textOf[c.id + "|" + c.style] = c.text; });

  function paintRow(row) {
    var r = state[row.dataset.id] || {};
    row.classList.toggle("is-remove", !!r.remove);
    row.classList.toggle("is-alt", !!r.alt);
    row.classList.toggle("heard", !!r.heard);
    row.querySelector(".rm").checked = !!r.remove;
    row.querySelector(".alt").checked = !!r.alt;
    var ta = row.querySelector(".note");
    if (ta.value !== (r.note || "")) ta.value = r.note || "";
  }

  var outTimer = null;
  function buildMarkdown() {
    var lines = ["# Wizard Keeper commentary review", ""];
    var d = new Date();
    lines.push("Saved " + d.toLocaleDateString(undefined, { year: "numeric", month: "long", day: "numeric" }) + ". Only lines with a box ticked or a comment are listed.", "");
    var any = false;
    ["classic", "cheeky", "savage", "shared"].forEach(function (s) {
      var items = rows.filter(function (row) {
        if (row.dataset.style !== s) return false;
        var r = state[row.dataset.id];
        return r && (r.remove || r.alt || (r.note && r.note.trim()));
      });
      if (!items.length) return;
      any = true;
      lines.push("## " + STYLE_NAMES[s], "");
      items.forEach(function (row) {
        var r = state[row.dataset.id], marks = [];
        if (r.remove) marks.push("Remove");
        if (r.alt) marks.push("Alternate needed");
        var text = row.querySelector(".txt").textContent;
        lines.push("- `" + row.dataset.id + "`: \"" + text + "\"" + (marks.length ? " [" + marks.join(", ") + "]" : ""));
        if (r.note && r.note.trim()) lines.push("  Comment: " + r.note.trim().replace(/\r?\n/g, "\n  "));
      });
      lines.push("");
    });
    if (!any) lines.push("No feedback yet.", "");
    return lines.join("\n");
  }

  function refresh() {
    var heard = 0, rm = 0, alt = 0, flagged = 0, notes = 0;
    rows.forEach(function (row) {
      var r = state[row.dataset.id];
      if (!r) return;
      if (r.heard) heard++;
      if (r.remove) rm++;
      if (r.alt) alt++;
      if (r.remove || r.alt) flagged++;
      if (r.note && r.note.trim()) notes++;
    });
    $("st-heard").innerHTML = "Heard <b>" + heard + "</b> of " + rows.length;
    $("st-flag").innerHTML = "Flagged <b>" + flagged + "</b> (" + rm + " remove, " + alt + " alternate), " + notes + " with comments";
    clearTimeout(outTimer);
    outTimer = setTimeout(function () { $("out").value = buildMarkdown(); }, 150);
  }

  function hasFlag(r) { return r && (r.remove || r.alt || (r.note && r.note.trim())); }
  function applyFilters() {
    var st = $("f-style").value, onlyFlag = $("f-flag").checked, unheard = $("f-unheard").checked;
    var q = $("f-q").value.trim().toLowerCase(), shown = 0;
    rows.forEach(function (row) {
      var r = state[row.dataset.id];
      var ok = (st === "all" || row.dataset.style === st) &&
        (!onlyFlag || hasFlag(r)) && (!unheard || !(r && r.heard)) &&
        (!q || row.dataset.q.indexOf(q) !== -1);
      row.hidden = !ok;
      if (ok) shown++;
    });
    document.querySelectorAll(".sit, .kind, .sec").forEach(function (el) {
      el.hidden = !el.querySelector(".clip:not([hidden])");
    });
    $("empty").hidden = shown > 0;
    $("st-show").textContent = shown === rows.length ? "" : "Showing " + shown + " of " + rows.length;
  }

  // ---- Feedback inputs ----
  rows.forEach(function (row) {
    var id = row.dataset.id;
    row.querySelector(".rm").addEventListener("change", function (e) {
      rec(id).remove = e.target.checked; prune(id); save(); paintRow(row); refresh(); applyFilters();
    });
    row.querySelector(".alt").addEventListener("change", function (e) {
      rec(id).alt = e.target.checked; prune(id); save(); paintRow(row); refresh(); applyFilters();
    });
    row.querySelector(".note").addEventListener("input", function (e) {
      rec(id).note = e.target.value; prune(id); save(); refresh();
    });
    row.querySelector(".note").addEventListener("change", applyFilters);
  });

  // ---- Audio: one shared element ----
  var audio = new Audio();
  audio.preload = "auto";
  var unlocked = false, currentId = null, hoverTimer = null, hoverOn = true;

  function setBanner() { $("sound-banner").hidden = unlocked; }
  function unlock() { if (!unlocked) { unlocked = true; setBanner(); } }
  document.addEventListener("pointerdown", unlock, true);
  document.addEventListener("keydown", unlock, true);

  function clearPlaying() {
    var p = document.querySelector(".clip.playing");
    if (p) p.classList.remove("playing");
  }
  function typing() {
    var a = document.activeElement;
    return a && (a.tagName === "TEXTAREA" || (a.tagName === "INPUT" && a.type === "search"));
  }
  function playClip(row, restart) {
    var id = row.dataset.id;
    if (!restart && currentId === id && !audio.paused && !audio.ended) return;
    clearPlaying();
    currentId = id;
    row.classList.add("playing");
    audio.src = row.dataset.src;
    audio.currentTime = 0;
    var pr = audio.play();
    if (pr && pr.catch) pr.catch(function (err) {
      row.classList.remove("playing");
      if (err && err.name === "NotAllowedError") {
        unlocked = false;
        $("sound-banner").textContent = "Click anywhere once to switch the sound on.";
        setBanner();
      } else if (err && err.name !== "AbortError") {
        $("sound-banner").textContent = "That clip would not play (" + id + "). Check the audio folder is in place.";
        $("sound-banner").hidden = false;
      }
    });
  }
  audio.addEventListener("ended", function () {
    var row = byId[currentId];
    if (row) {
      row.classList.remove("playing");
      rec(currentId).heard = true; save(); paintRow(row); refresh();
      if ($("f-unheard").checked) applyFilters();
    }
  });
  audio.addEventListener("error", function () {
    var row = byId[currentId];
    if (row) row.classList.remove("playing");
    if (currentId && audio.src) {
      $("sound-banner").textContent = "That clip could not be loaded (" + currentId + "). Open this page from its folder in the project.";
      $("sound-banner").hidden = false;
    }
  });

  rows.forEach(function (row) {
    row.querySelector(".play").addEventListener("click", function () {
      unlock();
      if (currentId === row.dataset.id && !audio.paused && !audio.ended) {
        audio.pause(); row.classList.remove("playing"); return;
      }
      playClip(row, true);
    });
    var say = row.querySelector(".say");
    say.addEventListener("mouseenter", function () {
      clearTimeout(hoverTimer);
      if (!hoverOn) return;
      hoverTimer = setTimeout(function () {
        if (!hoverOn || typing()) return;
        playClip(row, false);
      }, 150);
    });
    say.addEventListener("mouseleave", function () { clearTimeout(hoverTimer); });
  });
  $("hover-on").addEventListener("change", function (e) { hoverOn = e.target.checked; clearTimeout(hoverTimer); });

  // ---- Copy and download ----
  function say(msg) {
    var b = $("save-banner");
    if (!storageOK) return;
    b.className = "banner"; b.textContent = msg; b.hidden = false;
    setTimeout(function () { if (b.textContent === msg) { b.hidden = true; b.className = "banner warn"; } }, 2500);
  }
  function copyText() {
    var text = buildMarkdown();
    $("out").value = text;
    function fallback() {
      var o = $("out"); o.focus(); o.select();
      var ok = false;
      try { ok = document.execCommand("copy"); } catch (e) {}
      say(ok ? "Feedback copied." : "Could not copy automatically. The text is selected at the bottom of the page, press Command or Control and C.");
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { say("Feedback copied."); }, fallback);
    } else { fallback(); }
  }
  function downloadText() {
    var text = buildMarkdown();
    var blob = new Blob([text], { type: "text/markdown" });
    var a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = "wizard-keeper-commentary-feedback.md";
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(a.href); }, 1000);
    say("Feedback downloaded.");
  }
  $("copy").addEventListener("click", copyText);
  $("copy2").addEventListener("click", copyText);
  $("download").addEventListener("click", downloadText);
  $("download2").addEventListener("click", downloadText);
  $("reset").addEventListener("click", function () {
    if (!window.confirm("Clear every tick, comment and heard mark in this browser?")) return;
    state = {}; save();
    rows.forEach(paintRow); refresh(); applyFilters();
  });

  ["f-style", "f-flag", "f-unheard"].forEach(function (id) { $(id).addEventListener("change", applyFilters); });
  $("f-q").addEventListener("input", applyFilters);

  load();
  rows.forEach(paintRow);
  refresh();
  applyFilters();
  setBanner();
})();
</script>
</body>
</html>
'''

left_out = ("first names (920) and number fragments (the number, margin and \"back\" clips), "
            "because they are not commentary lines. Counts: __NAMES__ names, __NUMS__ number fragments")

def count_prefix(folder, prefixes):
    return sum(1 for fn in os.listdir(folder) if fn.endswith(".mp3") and fn.startswith(prefixes))

n_names = count_prefix(MAIN_DIR, ("name_",))
n_nums = count_prefix(MAIN_DIR, ("num_", "num1_", "numx_", "back_", "back1_", "backx_"))
left_out = left_out.replace("__NAMES__", str(n_names)).replace("__NUMS__", str(n_nums))

page = (TEMPLATE
        .replace("__BODY__", "\n".join(body))
        .replace("__DATA__", data_json)
        .replace("__LEFTOUT__", esc(left_out).replace("&quot;", '"'))
        .replace("__TOTAL__", str(total)))
for k, v in counts.items():
    page = page.replace(f"__N_{k}__", str(v))

if EM in page or "&mdash;" in page:
    print("BUILD FAILED: an em dash reached the page", file=sys.stderr)
    sys.exit(1)

os.makedirs(OUT_DIR, exist_ok=True)
with open(OUT, "w", encoding="utf-8") as f:
    f.write(page)

print(f"wrote {os.path.relpath(OUT, ROOT)} ({len(page) // 1024} KB)")
print(f"classic {counts['classic']} ({n_leadin} opening + {n_tail} punchlines), "
      f"cheeky {counts['cheeky']}, savage {counts['savage']}, shared {counts['shared']}, total {total}")
print(f"left out: {n_names} names, {n_nums} number fragments")
if caption_diffs:
    print(f"note: {len(caption_diffs)} lines differ from captions.json after dash cleanup:")
    for cid, a, b in caption_diffs:
        print(f"  {cid}: captions={a!r} page={b!r}")
