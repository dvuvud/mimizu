# Mimizu

<img width="2880" height="1740" alt="Skärminspelning 2026-09-18 kl  09 20 57" src="https://github.com/user-attachments/assets/23dfdc83-25c6-4319-b4c0-28277fb528b1" />

Mimizu is a macOS popup dictionary for Japanese. It reads real text from other
apps where it can, and uses Vision OCR for text that only exists as pixels
(game UI, images, video subtitles).

## How to use it

- **Hover:** hold `shift` and point at Japanese text.
- **Select:** select text and press the hotkey (`§` by default).
- **Snip:** press `§` with nothing selected, or `ctrl+§` any time, and drag a
  box. Hover over words in the captured overlay. `Esc` closes it.

Hover reads the app's text through Accessibility. Where an app gives none (such
as Readest), it OCRs the area around the pointer instead. OCR of vertical text
needs macOS 15 or later.

Lookups take the longest match, then shorter ones, and undo inflections using
Yomitan's rules. To scroll the popup, release `shift` and move into it. A click,
keypress or scroll elsewhere closes it.

Selection lookup copies with `⌘C` if the app doesn't expose its selection, then
restores the clipboard. Some editors copy the whole line when nothing is
selected, so use `ctrl+§` to snip there.

## Hover box

Where hover has to OCR, it reads a box around the pointer. Press
`ctrl+shift+§` (or "Set Hover Box" in the menu) and drag to set its size. A tall
box is placed for vertical text, mostly below and left of the pointer; a wide
one for horizontal text, mostly to the right. Smaller is faster. Hover only
sees what is inside the box; for longer or wrapped text, select it or snip.
Sides shorter than 40 points are raised to 40.

The size is saved as `hover_region` in `data/settings.txt`.
`hover_cache_seconds` (default 5) is how long a reading is reused while `shift`
stays held.

## Dictionaries

Put Yomitan `.zip` dictionaries (don't unzip them) in `data/dictionaries/`, then
choose "Reload Settings and Dictionaries" from the menu. They're imported once
into `data/dictionaries.db`. Term, frequency and pitch accent dictionaries work;
kanji dictionaries and images don't. Definitions are ordered by filename, so
prefix files with `01-`, `02-` to choose which comes first.

[Jitendex](https://jitendex.org) is a good start: JMdict with example sentences,
usage notes and cross-references.

With no Yomitan word dictionary there, `data/dictionaries/JMdict_e.xml` is
imported instead.

## Keeping permissions across rebuilds

Create a self-signed **Code Signing** certificate named `Mimizu Dev` in Keychain
Access (Certificate Assistant). The Makefile uses it when it exists.

Snips and selection lookups are logged to `data/history.log`. No images are saved.

## Setup

### 1. Get a dictionary

See Dictionaries above. Without a Yomitan zip, fetch JMdict:

Mimizu's dictionary lookups use [JMdict](https://www.edrdg.org/jmdict/j_jmdict.html),
which is a free Japanese-English dictionary from EDRDG.
Download the English-only edition into `data/dictionaries/`:

```bash
curl -L -o data/dictionaries/JMdict_e.gz https://ftp.edrdg.org/pub/Nihongo/JMdict_e.gz
gunzip data/dictionaries/JMdict_e.gz
mv data/dictionaries/JMdict_e data/dictionaries/JMdict_e.xml
```

The file is around 40MB uncompressed and is NOT committed to the repo, see
`.gitignore`.

### 2. Build and run

```bash
make run
```

This builds `build/Mimizu.app` (a signed `.app` bundle, not a bare binary)
and launches it. Grant it Accessibility permission (to read text in other apps)
and Screen Recording permission (for capture) in System Settings, under
Privacy & Security. Look for "Mimizu" in each list.

Without your own certificate (see above) the build is ad-hoc signed, so these permission grants can reset after a rebuild.
If capture or the hotkey stops working after pulling new code and
rebuilding, remove the Mimizu app from Accessibility and Screen Recording
permissions entirely and re-add the new build instead.

Mimizu runs as a menu-bar-only background app with no Dock icon. Click its
menu bar icon to trigger a capture manually or to quit.

## Configuration

Settings live in `data/settings.txt` (menu bar icon, "Open Settings File",
then "Reload Settings"):

```
hotkey = section
snip_hotkey = ctrl+section
hover_modifier = shift
```

Modifiers: `cmd`, `ctrl`, `opt`, `shift`, joined with `+`. Keys: `a`-`z`,
`0`-`9`, `section`, `space`, `tab`, `return`, `escape`. `hover_modifier = none`
turns hover off.

Everything else tunable is in [`Config.h`](Config.h): popup size and
opacity, OCR language, dictionary path. Edit it and run `make` again to
apply (remember to reapply permissions if it stops working).

## Known limitations

- OCR snipping works on the screen with the focused window.
- Character hit-testing assumes text stays within the Basic Multilingual
  Plane, true for almost all Japanese, so rare supplementary-plane
  characters may be off by a position.

## Deinflection rules

`src/DeinflectRules.h` is generated from
[Yomitan](https://github.com/yomidevs/yomitan), which is GPL-3.0-or-later, so
distributing Mimizu with it means distributing under the GPL. To update:

```bash
node tools/gen_deinflect_rules.mjs /path/to/yomitan
```
