# Carnet (fili-notes)

The notes of Filigrane: **plain Markdown files** in a folder, edited as blocks. Rust, cxx-qt, the `fili-ui` kit, the anatomy
of every Filigrane window. No database, no daemon, no web engine.

- The folder is `~/Notes` (`vault = "..."` in `~/.config/filigrane/fili-notes.toml`); an Obsidian vault works, and the notes
  written here open in Obsidian (`[[links]]`, `#tags`, front matter, callouts, tasks).
- A block the user did not change is written back byte for byte.
- A file changed by another program is never overwritten: unsaved edits go to a "(conflict)" copy beside it.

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
