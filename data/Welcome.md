---
tags: [welcome]
---

# Welcome to Carnet

Carnet keeps your notes as plain **Markdown** files, edited as *blocks*. This note shows what it can do: change it as you like, or move it to the trash. *Help > Carnet Tour* brings it back.

Your notes are in `~/Notes`. To use another folder, such as an Obsidian vault, set `vault = "..."` in `~/.config/filigrane/fili-notes.toml`.

## Blocks

Every paragraph, title or list item is a block. Hover one: the handle on its left moves it, the `+` adds a block below.

- Type `/` at the start of an empty line to pick a kind of block
- Or type `# `, `- `, `1. `, `[] `, `> `, a code fence or `---`
- Drag across several blocks to select them, or Shift+click another block, then copy, cut, delete or duplicate them (Ctrl+D). Drag the handle of one of them to move them all
  - Tab and Shift+Tab indent a list item
- Enter splits a block, Backspace at its start joins it to the one above

## Properties

The fields above a note are its properties (the front matter Obsidian reads): add one with *+ Add property* above the title of a note that has none (then under the last field), with `/property` on an empty line, or with Ctrl+;. Type its name, then its value. `true` or `false` makes a check box, `[a, b]` a list, and `tags` is always a list. A text can run over several lines: Shift+Enter starts a new one.

## Text

**Bold**, *italic*, ~~struck~~, ==highlighted==, `inline code`, a [web link](https://voidlinux.org) and a #welcome tag. In the block you are writing, the marks stay visible, greyed, and the style applies as you type. Select some text and a bar comes over it: turn the block into another kind, bold, italic, strike, highlight, code, link, change the case or clear the formatting.

## Lists and tasks

1. First
2. Second

- [ ] Tick this box
- [ ] Drag this task above the other one
- [x] Open Carnet

A to-do list is a note with `type: todo` in its properties: *File > New List…* (Ctrl+Alt+N) makes one, such as *Groceries*, in the `Tasks` folder, and *Lists*, in the sidebar, shows them all (that folder is not listed among the folders; a note anywhere with `type: todo` is a list too). Such a note opens as a list, like Reminders: Return adds a task below, Backspace on an empty task removes it, Tab and Shift+Tab make a subtask, Ctrl+Return ticks, and the grip drags a task elsewhere. `##` headings are sections, and the done tasks of a section fold under *N done*. *View > Show as List / Text* (Ctrl+Shift+K) shows the Markdown underneath, which stays plain text that Obsidian reads.

The tasks of the lists are gathered in *Tasks*, in the sidebar (Ctrl+2, or *Tasks* in the launcher): *Overdue*, *Today*, *Upcoming*, *No Date*, then *Done*. Tick one there and its note changes; click it and the note opens on it. The filter button at the top shows one list, or the checkboxes of all notes.

- A task gets a due date with *Due Date…* (Ctrl+Shift+T), or with `/` then *Due Date* on an empty line. It is written `📅 2026-12-24`, as the Tasks plugin of Obsidian does; a click on the date picks another
- A ticked task gets the day it was done, `✅ 2026-12-20`; unticked, it loses it
- `⏳` (scheduled), `⏫` `🔼` `🔽` (priority) and `🔁` (recurrence) written after a task are shown in *Tasks* too
- On a task with a due date, *Add Reminder from Date* (Ctrl+Shift+R) puts a reminder in Agenda that morning; a right click in *Tasks* also shows the day in Agenda

## Quotes, callouts, code

> A quote.

> [!tip] Obsidian
> The folder of your notes opens in Obsidian, and an Obsidian vault opens in Carnet.

```sh
fili-notes vault              # the folder of the notes
fili-notes ctl state          # the note shown
fili-notes ctl action today   # today's note
```

Select words, then *Text Colour* or *Style* in the bar over them (or in the Format menu): eight <!--fili: color=blue-->colours<!--/fili--> of the theme, a <!--fili: fill=yellow-->background<!--/fili-->, an exact colour, or a named style. *New Style from Selection* keeps the look in the properties of the note, to use it again. Other editors show the text without its colour

Tables are grids you type in: Tab and Enter move from cell to cell (at the last one they add a row), *+* at the right and at the bottom add a column and a row, right click a cell (or click the handle of a row or column) to insert, move, sort, align or delete. Drag over cells, or Shift+click, to select them, then merge them or give them a background. *Table* in the `/` menu makes a new one. The file stays plain Markdown (merges and backgrounds in a comment above the table):

| Block | Typed as |
|---|---|
| Heading | `# ` |
| To-do | `[] ` |

---

## Links, pictures and files

- Ctrl+K, `/web` or the bar over a selection makes a web link; an address pasted over words does too
- `/image`, `/audio`, `/video`, `/file` and `/pdf` choose a file. It is copied into `attachments/` (or the folder Obsidian is set to), as are the files you drop and a picture you paste
- A line that is only `![[photo.png]]` shows the picture; a video or a PDF shows a preview. Drag the corner to resize, or write the size: `![[photo.png|300]]`, `![[clip.mp4|480x270]]`
- The play button plays audio and video in the note; a click elsewhere opens them (videos in Cinema). Click beside to edit the line. `![[report.pdf#page=3]]` shows and opens that page. A picture on the web is fetched only when you click it
- Right click a picture, a video, a PDF or a card: **Float Left** or **Float Right**, and the next blocks run beside it. Drag its corner to change its width
- A link alone on its line to an event, a person or a conversation is a card
- `/event`, `/contact` and `/conversation` link a thing of Agenda, Rolodex or Conversations; after `@`, type to find events, conversations and files too
- `#` suggests the tags you already use

## Links between notes

Type two opening brackets to link a note: its name is suggested. A link to a note that does not exist yet creates it: try [[My first note]]. At the bottom of a note, **Mentioned in** lists the notes that link to it.

Add `#` after the name of a note inside the brackets to link one of its headings. Renaming a note updates the links that lead to it.

## Pins, templates, capture

- Pin a note (Ctrl+Shift+P) to keep it at the top of the lists and in the *Favorites* of the sidebar: it is `pinned: true` in its properties
- Put notes in a `Templates` folder, then *New from Template* (Ctrl+Shift+N). In a template, `{{title}}`, `{{date}}` and `{{time}}` are filled in. A note named `Daily` there starts each daily note
- *Capture a Thought* opens a small field whose text is added to today's note. From a terminal or a keyboard shortcut: `fili-notes capture`, or `fili-notes capture buy bread`

## Folders, blocks, sharing

- *New Folder* is in the File menu and at the foot of the folders of the sidebar. *Move to Folder* is in the menu of a note, or drag the note from the list onto a folder (onto *All Notes* to take it out of its folder, onto *Favorites* to pin it); Ctrl+Z undoes it
- Select blocks (drag across them, or Esc then Shift+arrows), then press `/` or right click to turn them, merged into one, into something else
- Right click the text for copy, formats, links and *Turn Into*; click the type of a property to change it
- *Views* in the sidebar are tables of notes. *New View* asks for their folders, tags and filters on properties
- In a view, click a cell to change it and a title to open the note; *New* adds a note that fits the view
- A view can also be shown as a *Board* (one column per status; drag a card to change its status) or as a *Chart* counting notes by a property
- Click a column to sort; drag its header to move it; right click it to filter, change its type, move or hide it
- *Filter* on a column adds a condition to the bar above the table, as *+ Filter* does; click a condition to change or remove it
- A property can be a select, multi-select, status, date, number, checkbox, link, e-mail, phone, person or files: the values of lists are coloured, and a click on one picks, creates or recolours them
- *Export* writes the note as a web page, Markdown or plain text, without its properties and `%% comments %%` (the Markdown copy keeps everything)
- *Share* sends the note's file as it is, properties included

## People, days, files

- Type `@` then a name to mention someone of your address book (Rolodex). A click on the mention shows them
- Type `@today`, `@tomorrow`, a weekday or `@2026-12-10` for a date. A click on a date opens Agenda
- In a line with a date (and a time, if you like), *Add Reminder from Date* (Ctrl+Shift+R) puts a reminder in Agenda
- Drag a note from the list (or from *Favorites*) onto the text of another: a `[[link]]` to it goes where you drop it
- Drop files from Casier on a note, where they should go: pictures, audio, video and PDF are copied into `attachments/` and shown, other files become links that open them
- In Facteur, *Copy Message Link* (or *Add to Note*) gives a link to a mail (*Add to Note* also shows it here, in today's note). A click on it shows the mail, wherever it was filed since

## From any application

Select some text (or files in Casier), then *Add to Note* in the application menu of the bar: the capture window proposes it with its source, and Enter keeps it in today's note.

## Finding your way

- The sidebar shows all notes, today's note, your folders and your tags; right click a row for its commands (rename a folder, new view of a tag…)
- ▾ beside a folder hides the folders inside it, and a click on the title of a section folds it; Carnet remembers both
- Only your most used tags are listed: *Show All* shows the others
- *Trash* restores what was thrown away; right click to delete for good, or *Empty Trash* (this cannot be undone)
- The field at the top of the list filters the notes shown; the search of the header reads their whole text
- The chevrons of the header go back and forward through the notes you visited
- The title at the top of a note renames its file
- The switch in the header shows the Markdown source
- A note changed by another program is never overwritten: your edits go to a "conflict" copy beside it

## Side by side

- *View > Split Right* (Ctrl+Shift+D) or *Split Down* shows the note in a second pane beside it; each pane has its own note, history and scroll
- A note chosen in the list or followed by a link opens in the active pane, the one with the accented caption. Ctrl+click or middle click a note of the list to open it in a new pane
- Ctrl+Alt+Left, Right, Up and Down move between the panes; Ctrl+Shift+Return zooms the active one to the whole window and back
- The tools at the top right of a pane split it, close it, or move it by their grip: drop it on a side of another pane, or on its middle to exchange them. Let go outside the window: the note opens in a window of its own
- Drag the line between two panes to resize them. The panes come back as you left them
- The same note in two panes stays the same in both: what you type in one shows in the other after a moment

## Shortcuts

Notes

- Ctrl+N: new note
- Ctrl+Alt+N: new to-do list
- Ctrl+Shift+K: show a to-do list as a list or as text
- Ctrl+T: today's note
- Ctrl+Shift+N: new note from a template
- Ctrl+Shift+P: pin or unpin the note
- Ctrl+;: add a property
- Ctrl+Shift+R: add a reminder from the date of the line (or the due date of the task)
- Ctrl+Shift+T: due date of the task
- F2: rename the note
- Ctrl+P: print the note
- Delete: move to the trash, when the list has the focus. *Trash*, in the sidebar, puts a note back
- Ctrl+W: close the pane, or the window with one pane

Moving around

- Ctrl+F: search all notes
- Ctrl+Shift+F: filter the list
- Alt+Left and Alt+Right: back and forward
- Alt+Up and Alt+Down: previous and next note of the list
- Ctrl+1: all notes
- Ctrl+2: tasks of the to-do lists
- F5: read the folder again

Writing

- Ctrl+B: bold. Ctrl+I: italic. Ctrl+E: inline code (again to remove it)
- Ctrl+Z: undo. Ctrl+Shift+Z: redo
- Ctrl+Shift+Up and Ctrl+Shift+Down: move the block
- Esc: select the block, then Shift+Up or Down to extend

Window

- Ctrl+B, when not writing: fold the sidebar
- Ctrl+Shift+E: Markdown source
- Ctrl+Shift+D: split right. Ctrl+Shift+Return: zoom the pane
- Ctrl+Alt+Left, Ctrl+Alt+Right, Ctrl+Alt+Up and Ctrl+Alt+Down: the pane in that direction
- Ctrl+Shift+L: debug logs
