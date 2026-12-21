# Carnet (`fili-notes`)

Carnet holds the notes of the user: plain Markdown files in one folder (`fili-notes vault` prints it, `~/Notes` by default),
readable by Obsidian too. The name of a note is its file name; `[[Name]]` links to it; `#tags` and the `tags:` of the front
matter sort them; the daily note is `YYYY-MM-DD.md`.
- Read and search the files directly (`rg`, `cat`), not through the window.
- Write notes as files. Keep the Obsidian conventions (front matter, `- [ ]` tasks, `> [!type]` callouts, `[[links]]`).
  Change a note the user already has with `fili-tx` (so that `fili-tx undo` takes it back) and only when asked; add a new
  note with `fili-tx made` after writing it. To the trash with `fili-tx trash`, never `rm`.
- `fili-notes ctl [--pid PID] state` says which note is shown; `ctl open /path/to/note.md` shows one; `ctl action NAME`
  runs a command of its menu (new-note, today, search WORDS, toggle-source, new-folder NAME, new-view NAME (of the list shown), export /path.html|.md|.txt,
  which never writes over a file), print (opens the Print panel for the open note; the user chooses and confirms), add-filter COLUMN, open-folder, rename-folder, trash-folder.
- Tasks are `- [ ]` items with the emoji fields of the Obsidian Tasks plugin (`📅 YYYY-MM-DD` due, `⏳` scheduled,
  `✅` done date, `⏫🔼🔽` priority, `🔁` recurrence). `ctl tasks [WORDS]` lists them as JSON across the notes (file, line,
  group overdue/today/upcoming/none/done); `ctl toggle-task LINE FILE` ticks or unticks one through the window (it adds or
  removes the done date); `ctl action show-tasks` shows the Tasks view.
- Never run empty-trash or delete-forever unless the user asks: they destroy for good and no `undo` brings it back.
- The types and colours of properties are in `.carnet/properties.json` of the vault; the values stay in the notes.
- The window reads a file changed outside when it comes back to the front; do not write a note the user is typing in.
- These are private notes: never send their content outside the machine.
