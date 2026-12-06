# Carnet (fili-notes)

The notes of Filigrane: **plain Markdown files** in a folder, edited as blocks. Rust, cxx-qt, the `fili-ui` kit, the anatomy
of every Filigrane window. No database, no daemon, no web engine.

- The folder is `~/Notes` (`vault = "..."` in `~/.config/filigrane/fili-notes.toml`); an Obsidian vault works, and the notes
  written here open in Obsidian (`[[links]]`, `#tags`, front matter, callouts, tasks).
- Settings of `fili-notes.toml`, all optional: `vault`, `daily_folder`, `templates_folder` (`Templates`), `daily_template`
  (`Templates/Daily`).
- `fili-notes capture [TEXT]` adds a thought to today's note (a small floating window without TEXT).
- `fili-notes capture --selection` opens that window with what is selected in the focused application (text, or files of
  Casier) and its source: "Add to Note".
- A block the user did not change is written back byte for byte.
- A file changed by another program is never overwritten: unsaved edits go to a "(conflict)" copy beside it.

The tour a new user reads is `data/Welcome.md`: a change of feature updates it in the same commit (a test checks that it
names every shortcut of the menu).

## Build

Needs Qt 6 (Quick).

```
make                            # release binary
make dev run                    # fast build, QML read from the source folders
make check                      # formatting, tests, translations, bar menu, ctl catalog
make test-editor test-window    # the editor and the window driven by a script, without a screen
```

Plan: `docs/plan-fili-notes.md` of Filigrane. License GPL-3.0-or-later.

## Weight

Measured on each release (window with one note, resident memory, CPU idle over 20 s).

| Version | RAM (RSS) | CPU idle |
|---|---|---|
| 0.1.0 | 96 MB | 0.0 % |
| 0.2.0 | 130 MB | 0.3 % |
