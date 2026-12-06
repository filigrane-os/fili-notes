# Changelog

## Unreleased

- Opening a file that is not a Markdown note says so in the footer instead of doing nothing.

## 0.1.1

- Theme: fili-ui 0.20.0 (the theme's colours by name, secondary and info roles).

## 0.1.0

First version: the notes of Filigrane.

- Notes are Markdown files in a folder (`~/Notes`, or an Obsidian vault), edited as blocks: handle and `+` beside the
  block, `/` menu, Markdown shortcuts, block selection, drag to move, undo over the whole note, Markdown source view.
- Sidebar (all notes, today's note, folders, tags), list, search, back and forward through the notes visited, `[[links]]` with completion, "Mentioned in".
- `@` mentions people of Rolodex and inserts dates; dates open Agenda; a reminder from a dated line (Ctrl+Shift+R);
  files dropped become links.
- Properties edited as fields (text, date, list, check box), Ctrl+; to add one.
- Renaming a note updates the `[[links]]` that led to it.
- Pinned notes (`pinned: true`), templates (`Templates` folder, one for the daily note), capture of a thought into today's
  note (`fili-notes capture`).
- A filter above the list; Help > Carnet Tour, a note that shows every feature, written into an empty folder.
- Follows the theme of Filigrane live, the named themes included.
- A file changed by another program is never overwritten: the unsaved edits go to a "(conflict)" copy.
