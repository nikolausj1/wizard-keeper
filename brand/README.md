---
title: "Brand Assets - Wizard Keeper"
created: 2026-12-11
modified: 2026-12-11
version: 1.0
author: Claude Opus 5.5 (claude-opus-5-5)
tags:
---

# Wizard Keeper brand assets

The SVG files are the masters. The PNGs are exports of them: transparent backgrounds, 2400 px wide, except `icon-1024.png`, which has no transparency.

## Files

| File | What it is | Use it on |
|---|---|---|
| `icon.svg`, `icon-1024.png` | The app icon: hat, card and speech bubble on teal. The PNG is the same file as `Sources/App/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png`. | Anywhere the app icon appears |
| `mark.svg`, `mark.png` | The same drawing with no background. The card keeps its own teal fill, so it works on any dark color. | Teal or dark backgrounds only. The cream hat disappears on light ones. |
| `lockup-horizontal-light` | App-icon tile plus "Wizard Keeper" in teal | Light backgrounds: the website, press, documents |
| `lockup-horizontal-dark` | Bare mark plus "Wizard Keeper" in cream | Teal or dark backgrounds |
| `lockup-stacked-light` | Tile above the name, teal | Light backgrounds, square spaces |
| `lockup-stacked-dark` | Bare mark above the name, cream | Teal or dark backgrounds, square spaces |
| `wordmark-teal`, `wordmark-cream` | The name alone | When the icon is already nearby |

## Colors

| Name | Hex | Where |
|---|---|---|
| Teal | `#024856` | Icon background, card, light-version wordmark |
| Gold | `#FEB701` | Speech bubble |
| Star yellow | `#FFCC54` | The two stars on the card |
| Cream | `#FBF1E0` | Hat, the W, dark-version wordmark |
| Tan | `#EAD2A8` | Underside of the brim |

## Type

The wordmark is Fraunces Bold (weight 700, optical size 144, Soft 100, Wonky off), converted to outlines, so the files need no font. Fraunces is licensed under the SIL Open Font License 1.1, which allows use in a logo.

## Rules

- Keep clear space around a lockup at least the height of the capital W in the wordmark.
- Do not recolor the mark, stretch it, or reset the name in another font.
- On light backgrounds use the tile versions; on teal or dark use the bare-mark versions.

## Where the drawing came from

Justin supplied the final icon as a 1254 px PNG on 2026-12-11. `icon.svg` is a trace of it. Each color layer was traced separately, the two card stars were redrawn as exact four-point stars, and the faint shadows where the card meets the brim were left out. Rendered back at full size, it is within an average of 1.5 levels of 255 of the original PNG.
