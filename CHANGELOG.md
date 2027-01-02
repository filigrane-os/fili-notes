# Changelog

## 0.16.1 - 2027-01-02

- Selecting blocks with the mouse while the page scrolls: the selection follows the block under the pointer, none is missed, and the page goes on scrolling as long as the button is held at its edge.
- The "/", "[[" and "@" lists are never cut in a small window: they scroll in the room there is.
- "/code" in an empty block gives an empty block of code, no longer one filled with HTML (fili-ui kit v0.47.0).

## 0.16.0 - 2026-12-29

- Block Layout, in the menu of the blocks, the context menu and the Format menu: a named style, a background, a width (wide, full or a share of the column), the alignment of the block and of its text, padding, margin, a border, rounded corners. For any block: text, heading, list, table, picture, code.
- New Style from Block keeps a look in the properties of the note, to use it again.
- The look of a list goes around all its items, and stays when its first item changes.
- They are written as comments in the Markdown (Fili Layout), no longer shown as text above the block. The HTML and PDF exports show them (fili-ui kit v0.46.0).

## 0.15.0 - 2026-12-29

- Columns: `/2`, `/3` or `/4` in an empty block, or a block dragged to the right edge of another. Add Column and Remove Columns in the menu of the blocks; Ctrl+Shift+Up and Down take a block from a column to the next, and out. A narrow window shows them one under the other.
- They are written as comments in the Markdown (Fili Layout), other editors show the blocks one after another; the excerpts leave the comments out. The HTML and PDF exports keep the columns (fili-ui kit v0.45.0).

## 0.14.0 - 2026-12-29

- Coloured text and backgrounds: select words, then Text Colour in the bar over them, in the context menu or in the Format menu. Eight colours of the theme, or an exact one.
- Named styles: Important, Muted, Boxed, Caption, those of the note and those of a note of styles (`fili.styles`). New Style from Selection keeps a look in the properties of the note.
- They are written as comments in the Markdown (Fili Layout), which other editors do not show; the excerpts, the search, the tasks and the headings suggested leave them out. The HTML and PDF exports show them (fili-ui kit v0.44.0).

## 0.13.1 - 2026-12-29

- Clicking another note in the list while a title is being edited opens that note, and a right click its menu: the title was saved but the note clicked did not open (#31).

## 0.13.0 - 2026-12-27

- Themes may bring ornaments ([decor] of the theme file, see the noel theme): snow, a frame and figures around the window, in the sidebar, on dialogs and buttons. A window that is already open takes them, and gives them back, when the theme changes. Nothing changes under a theme without them (fili-ui kit v0.43.1).
- Its views can be opened by Disposition (`views` in the ctl catalog).

## 0.12.0 - 2026-12-21

- Tasks: the `- [ ]` items of every note in one view of the sidebar (Ctrl+2), by Overdue, Today, Upcoming, No Date and Done; ticking one there changes only its line in the note, a click opens the note on it, a right click sets its due date, shows the day in Agenda or adds a reminder.
- The metadata of the Tasks plugin of Obsidian: due `📅`, scheduled `⏳`, priority `⏫🔼🔽`, recurrence `🔁` (shown); a ticked task gets its done date `✅`, unticked it loses it.
- Due Date… (Ctrl+Shift+T, or `/` then Due Date) picks the day on a calendar; a click on the due date of a task picks another. Add Reminder from Date uses the due date of a task.
- To-do lists: a note with `type: todo` in its front matter opens in a list view instead of the block editor. Return adds a task below, Backspace on an empty task removes it, Tab / Shift+Tab indent, Ctrl+Return ticks, a grip drags a task (with its subtasks); `##` headings are sections that fold; the done tasks of each section fold under "N done"; due date and priority chips, a task menu (Due Date…, Priority, Add Reminder, Delete Task). Everything else in the file is kept byte for byte; undo works; the same list in two panes stays in sync.
- File > New List… (Ctrl+Alt+N, or the + of Lists in the sidebar) creates `<Name>.md` with `type: todo` in `Tasks/`, at the root of the vault, whatever folder is shown (a `type: todo` note anywhere else is a list all the same). View > Show as List / Text (Ctrl+Shift+K) switches to the editor and back; the choice is kept per note.
- Sidebar: a Lists section with the open count of each list; a right click shows a list in Tasks.
- The `Tasks/` folder is left out of the folders of the sidebar (the Lists section shows its lists); its notes stay in All Notes, the search and behind links.
- A Tasks entry in the launcher (Tâches in French): `fili-notes --tasks` opens Carnet, or turns the open window, on the Tasks view.
- Tasks shows the tasks of the lists by default; its filter menu picks one list or includes the checkboxes of all notes (kept).
- `fili-notes ctl tasks [--all] [--list NAME] [QUERY]` lists the tasks as JSON; `ctl toggle-task LINE FILE` ticks one; `ctl lists`, `ctl new-list NAME` and `ctl add-task LIST TEXT [--due YYYY-MM-DD]`.

## 0.11.0

- Split panes: View > Split Right (Ctrl+Shift+D) and Split Down show a note in several panes, each with its own note, history and scroll; Ctrl+click opens a note of the list in a new pane; Ctrl+Alt+arrows move between panes; Ctrl+Shift+Return zooms one.
- The pane tools (split, move, close) also show with a single pane; dragging a pane out of the window opens its note in a window of its own.
- Kit 0.42.1: selecting text with the mouse no longer makes the editor scroll by itself.

## 0.10.1

- Kit 0.42.1: selecting text with the mouse no longer makes the editor scroll by itself.

## 0.10.0

- Shift+click on another block selects whole blocks; dragging the handle of a selected block moves the whole selection.
- Sidebar: folders fold and are listed as a tree, a Favorites section lists the pinned notes, only the most used tags are
  listed (Show All / Show Fewer). Folded folders and sections are kept.
- Drag a note from the list onto a folder to move it, onto All Notes to take it out, onto Favorites to pin it (Ctrl+Z
  undoes the last drop).
- A note or a favorite dropped on the text becomes a link where it falls; files dropped from Casier are linked or embedded
  at the place under the pointer.
- A text property can span several lines (Shift+Enter), written as a YAML literal block.
- Events made from a note say which note they come from: Agenda shows Open in Carnet on their card.
- fili-ui 0.42.0.

## 0.9.1

- Fixed: a picture, video or card floated beside the text no longer sets off a binding loop when a block above the view grows (fili-ui 0.40.1).
- Opening a file that is not a Markdown note says so in the footer instead of doing nothing.

## 0.9.0

- Pictures, videos, PDF pages and cards can float left or right, with the text beside them (context menu, Edit menu of
  the bar). Written as a Fili Layout annotation above the line: `<!-- fili: float=right width=40% -->`.

## 0.8.0

- Web links: Ctrl+K, "/", the selection bar; an address pasted over words makes them a link.
- Pictures, audio, video, PDF and files: chosen, dropped or pasted, copied into the attachments folder of the vault
  (never over another file) and shown in the note as pictures or cards.
- Events, contacts and conversations of Agenda, Rolodex and Conversations, from "/" and "@".
- Embeds can be resized; PDF pages and videos have a preview, audio and videos play in the note, videos open in Cinema.
- A link alone on its line to an event, a person or a conversation is a card with its facts and picture.
- File dialogs are those of the desktop (Casier).
- "#" suggests the tags of the vault, "[[Note#" the headings of a note.

## 0.7.1

- The board and the table have a horizontal scroll bar when they are wider than the window.
- A column of the board scrolls like the other lists, and its cards stay inside it.

## 0.7.0

- Fixed: writing in a block used the processor without end.
- A bar over selected text: turn into, bold, italic, strike, highlight, code, links, case, clear formatting.
- Tables: a Markdown table of a note is a grid of cells, typed in place (Tab and Enter move on, "+" adds a row or a
  column). Select cells by dragging or Shift+click; right click or the row and column handles insert, move, sort, align
  and delete, merge cells and give them a background. New table from the "/" menu, the context menu or the bar menu.
  The file stays a plain, aligned Markdown table; merges and backgrounds go in an HTML comment above it.

## 0.6.0

- Share: the share sheet offers the applications that receive files (Facteur, Conversations) next to Bluetooth and
  LocalSend.

## 0.5.0

- A Minimize button in the header (fili-ui 0.24.0): the window is put aside in the taskbar and comes back to its place (`fili-window`).

## 0.4.0

- Views: a "Board" button next to the table and the chart shows the notes as cards in one column per status (or select)
  value; dragging a card to another column writes the new value in the note, a click opens it. Nothing is written in the
  `.base` file.

## 0.3.0

- Views: a "Chart" button next to the table shows how many notes hold each value of a property (select, status, list…), as
  bars; the property is chosen from the button on top. Nothing is written in the `.base` file.

## 0.2.0

- Trash: a row of the sidebar lists the notes and views of the vault that are in the trash and puts them back.
- `fili-notes capture --selection`: the text selected in any application, or the files chosen in Casier, proposed for
  today's note with where they come from.
- A click on a link to a mail (`message:`, copied from Facteur) opens it.
- `fili-notes capture --open TEXT`: adds the text to today's note and shows it, the cursor after it (Add to Note of
  Facteur).
- Folders: New Folder (File menu and sidebar), Move to Folder; empty folders show.
- Export a note (web page, Markdown, plain text) and share it (the Share sheet of the other applications).
- Turn Into: the kind of the selected blocks (Format menu, "/" or right click on a handle). Properties show their type.
- Views: a section of the sidebar with tables of notes, saved as `.base` files (the format of Obsidian Bases). A
  dialog chooses their folders, tags and filters on properties; cells are edited in place, a new note of a view is
  filed and filled as it asks, columns are chosen and moved, the sort is kept.
- Right click menu on the text and the blocks; Turn Into merges the selected blocks; a click on the type of a property
  changes it.
- Right click on the rows of the sidebar (folders: rename, new view, open in Casier, to the trash). The trash can be
  emptied, or one entry deleted for good, after a confirmation.
- Views: columns are moved by dragging; "Filter" on a column adds a condition to the filter bar above the table, with
  more operators (is not, does not contain, starts with, ends with); "Created At" and "Updated At" columns (the file's own dates, `file.ctime` and `file.mtime` as in Bases).
- Property types as in Notion: number, select, multi-select, status, date, checkbox, URL, e-mail, phone, person, files,
  with coloured values (kit 0.22.0). Types and colours are kept in `.carnet/properties.json`.
- Person, e-mail and phone properties are filled from Rolodex as they are typed, in the editor and in the cells of a
  view, with each contact's photo; the button on the right opens the contact (the people of a person field, from a menu
  when there are several) or makes one from an address or a number.
- Dates of properties are events of a "Carnet" calendar in Agenda (date picker with a time or a range of days).
- The first status is "To do"; an option taken out of a property is no longer offered again while notes still use it.
- Several selected blocks are deleted at once; text of several lines pasted in a callout, a quote or code stays inside
  (kit 0.21.0).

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
