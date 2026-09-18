# Mimizu

<img width="2880" height="1740" alt="Skärminspelning 2026-09-18 kl  09 20 57" src="https://github.com/user-attachments/assets/23dfdc83-25c6-4319-b4c0-28277fb528b1" />

Mimizu is a macOS tool for reading Japanese text that shows up on your screen but isn't selectable.
Whether that be game UI, images, PDFs, video subtitles. Press the hotkey, drag a box around the text, 
and Mimizu uses Vision framework to OCR it and lets you hover over any word for a dictionary lookup, 
similar to rikaikun and yomichan but for pixels instead of a webpage's DOM.

All it does is the OCR and dictionary lookup. The lookup overlay runs
above every other window so you don't have to switch apps to read something.
If you want to extract the text to for example Anki, it has been made selectable 
so it's easy to copy and bring over. Capture history is also saved in `data/history.log`
for convenience.

## How to use it

1. The hotkey (`section` by default, the unlabeled key next to left shift on
   most European keyboards) opens a full-screen selection overlay on top of
   everything else.
2. Drag a box around the (Japanese) text.
3. Vision OCRs the region and an overlay of the capture replaces the live
   view of that region.
4. Then over over a given word in the overlay and a longest-match
   dictionary lookup is performed, trying inflected forms too (polite, past, negative,
   te-form, potential, passive, causative, i- and na-adjectives) and shows a
   popup with readings and meanings.
5. The recognized text is also selectable like normal text so you can click-drag to
   select, `⌘C` to copy, `⌘A` to select all. Any other input (clicking
   elsewhere, `Esc`, scrolling, any other keypress, or switching to another
   window or app) dismisses the overlay.

Each capture appends one line to `data/history.log`: the raw OCR'd text of
that region, logged once per capture, no dictionary info attached. No
screenshots or images are ever saved to disk.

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
and launches it. Grant it Accessibility permission (for the global hotkey)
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

The hotkey is read from `data/settings.txt`, created with a default the
first time Mimizu runs. Open it from the menu bar icon ("Open Settings
File"), edit it, then choose "Reload Settings" to apply the change without
restarting. Format:

```
hotkey = section
```

or with modifiers, joined by `+`:

```
hotkey = cmd+ctrl+s
```

Supported modifiers: `cmd`, `ctrl`, `opt`, `shift`. Supported keys: `a`-`z`,
`0`-`9`, `section`, `space`, `tab`, `return`, `escape`.

Everything else tunable is in [`Config.h`](Config.h): popup size and
opacity, OCR language, dictionary path. Edit it and run `make` again to
apply (remember to reapply permissions if it stops working).

## Known limitations

- Single (main) display only.
- The deinflection table covers common verb and adjective conjugations, not
  every possible form. Unusual or archaic conjugations may not resolve.
- Character hit-testing assumes text stays within the Basic Multilingual
  Plane, true for almost all Japanese, so rare supplementary-plane
  characters may be off by a position.
