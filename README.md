# Carnet (fili-notes)

<p align="center"><img src="docs/screenshot.png" alt="Carnet: a note with a picture and a checklist" width="820"></p>

The notes of Filigrane: **plain Markdown files** in a folder, edited as blocks. Rust, cxx-qt, the `fili-ui` kit, the anatomy
of every Filigrane window. No database, no daemon, no web engine.

## Features

**Files**
- The folder is `~/Notes` (or `vault = "..."`); an Obsidian vault works, and the notes written here open in Obsidian
  (`[[links]]`, `#tags`, front matter, callouts, tasks).
- A block you did not change is written back byte for byte. A file changed by another program is never overwritten: unsaved
  edits go to a "(conflict)" copy.

**Editor**
- Blocks with a handle and `+`, `/` menu, Markdown shortcuts, block selection, drag to move, move up and down, duplicate,
  undo over the whole note, Markdown source view.
- Text, three headings, bulleted, numbered and to-do lists, quote, callout, code; Turn Into (also merges selected blocks).
- A bar over selected text: bold, italic, strike, highlight, code, colours, styles, links, case, clear formatting. Context
  menus.
- Coloured text, backgrounds and named styles, kept in comments of the Markdown (Fili Layout) that other editors do not show.
- Two to four columns: `/2` in an empty block, or a block dragged beside another.
- Web links (Ctrl+K, or paste an address over words).
- Tables typed in place: select cells, insert, move, sort, align, delete, merge, background; the file stays Markdown.
- Pictures, audio, video, PDF and files chosen, dropped or pasted into the attachments folder; resized, previewed, played in
  the note; videos open in Cinema. Pictures, videos, PDF pages and cards can float left or right with the text beside them.
  Any block can have a style, a background, a width, a border and an alignment (Block Layout).

**Links between things**
- `[[links]]` with completion, `[[Note#` suggests headings, `#` suggests tags, "Mentioned in"; renaming a note updates the
  links.
- `@` mentions people and dates; events, contacts and conversations of Agenda, Rolodex and Conversations, shown as cards.
- A reminder from a dated line (Ctrl+Shift+R); links to mails of Facteur open them.
- To-do lists: a note with `type: todo` opens as a list, like Reminders (Return, Tab, drag, sections, done tasks folded);
  File > New List… (Ctrl+Alt+N) in `Tasks/` (hidden from the folders of the sidebar), Show as List / Text
  (Ctrl+Shift+K). The file stays plain Markdown.
- Tasks of the lists in one view (Overdue, Today, Upcoming, No Date, Done), filtered by list or widened to every note,
  ticked in place; due dates on a calendar, done dates, priorities and recurrences written as the Tasks plugin of Obsidian
  does.
- A Tasks entry in the launcher (`fili-notes --tasks`) opens Carnet, or the window already open, on that view.

**Properties and views**
- Typed properties (text, number, select, multi-select, status, date, checkbox, URL, e-mail, phone, person, files) with
  coloured values; people, addresses and numbers filled from Rolodex; dates appear in a "Carnet" calendar of Agenda.
- Views saved as `.base` files (Obsidian Bases): table with cells edited in place, columns chosen and moved, sort, filters,
  created and updated dates; **Board** by status (dragging a card writes the value); **Chart** of a property.

**Organising**
- All notes, today's note, folders (new, rename, move to, open in Casier, trash), tags, pinned notes, search, filter, back
  and forward.
- Templates, including one for the daily note.
- Trash inside the application: restore, delete permanently, empty.

**Capture, export, share**
- `fili-notes capture [TEXT]` adds a thought to today's note (a small floating window without TEXT); `--selection` proposes
  what is selected in the focused application (text, or files of Casier) with its source; `--open` shows the note.
- Export as web page, Markdown or plain text; Print; Share.
- Help > Carnet Tour, a note that shows every feature.

Settings of `fili-notes.toml`, all optional: `vault`, `daily_folder`, `templates_folder` (`Templates`), `daily_template`
(`Templates/Daily`).

## On the Filigrane desktop

- The whole menu of the window, shortcuts included, in the global menu of the fili-bar.
- **`ctl`**: `fili-notes ctl …` drives the open window with named commands, listed in `shell/ctl/` (`fili-api show fili-notes`) and
  checked against the code by the CI. Scripts and the assistant call a command by its name instead of reading screenshots or
  simulating keystrokes: faster, more reliable, and far fewer tokens.
- **Lia** (optional): the button of the header, "Ask Lia…" in the menu or Mod+Ctrl+Y opens a session scoped to this
  application, which already knows its commands.
- Named themes, light, dark and accent followed live; header and status bar can be hidden; window buttons, window actions
  panel and Minimize.
- Debug panel (Ctrl+Shift+L) and log; a real bug becomes an incident (nothing is reported without your agreement).
- About card, French translation, optional settings in `~/.config/filigrane/fili-notes.toml`.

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

Measured on each release: the release build in a real window of the desktop with one note open, CPU idle over 20 s,
memory from `/proc/PID/smaps_rollup`: RSS counts the shared Qt libraries in full, PSS (from 0.12.0) their share only.

| Version | RAM (RSS) | RAM (PSS) | CPU idle |
|---|---|---|---|
| 0.1.0 | 96 MB | | 0.0 % |
| 0.2.0 | 130 MB | | 0.3 % |
| 0.10.1 | 190 MB | | 0.3 % |
| 0.12.0 | 187 MB | 86 MB | 0.0 % |
