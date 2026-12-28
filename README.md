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

Lookups take the longest match and undo inflections using Yomitan's rules,
filtered by JMdict part of speech. A click, keypress or scroll closes the popup.

Selection lookup copies with `⌘C` if the app doesn't expose its selection, then
restores the clipboard. Some editors copy the whole line when nothing is
selected, so use `ctrl+§` to snip there. Hover depends on the app exposing its
text to Accessibility; where it doesn't, select or snip instead.

Snips and selection lookups are logged to `data/history.log`. No images are saved.

## Setup

### 1. Get JMdict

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

The build is ad-hoc signed, not signed with a paid Apple Developer
certificate, so these permission grants can reset after a rebuild.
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

- OCR snipping works on the main display only.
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
