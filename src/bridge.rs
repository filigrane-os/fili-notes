// Objects exposed to QML (module Fili.Carnet): Fili, the environment of the window (live theme, translations, window
// management, the log, the context for the assistant), host of the Fili.UI kit; Vault, the folder of notes (vault.rs). The Markdown of a note as blocks is the kit's (FiliBlockEditor, FiliMarkdown).
#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(bool, light, READ, NOTIFY = theme_changed)]
        #[qproperty(QString, accent, READ, NOTIFY = theme_changed)]
        #[qproperty(i32, settings_rev, cxx_name = "settingsRev", READ, NOTIFY = theme_changed)]
        #[qproperty(bool, key_nav, cxx_name = "keyNav")]
        type Fili = super::FiliRust;

        #[qsignal]
        #[cxx_name = "themeChanged"]
        fn theme_changed(self: Pin<&mut Fili>);

        #[qinvokable]
        #[cxx_name = "themeJson"]
        fn theme_json(self: &Fili) -> QString;
        #[qinvokable]
        fn tr(self: &Fili, text: &QString) -> QString;
        // Command of `fili-notes ctl` (the menu of the fili-bar, the assistant, a second launch): number to reply with, verb,
        // argument; and the answer to it (Main.qml, onCommand)
        #[qsignal]
        fn command(self: Pin<&mut Fili>, id: i32, verb: &QString, arg: &QString);
        #[qinvokable]
        fn reply(self: &Fili, id: i32, answer: &QString);
        // The capture window: the thought goes to the open window of Carnet, or to the file; the error, empty when done
        #[qinvokable]
        #[cxx_name = "sendCapture"]
        fn send_capture(self: &Fili, thought: &QString) -> QString;
        // What the capture window starts with (`capture --selection`)
        #[qinvokable]
        #[cxx_name = "capturePrefill"]
        fn capture_prefill(self: &Fili) -> QString;
        // The capture window, a process of its own
        // The people of Rolodex starting with `prefix`, JSON [{name, hint, insert}]
        #[qinvokable]
        fn people(self: &Fili, prefix: &QString) -> QString;
        // What a field of type person, email or phone may take from Rolodex, JSON [{name, hint}] ("" query: the recent)
        #[qinvokable]
        fn contacts(self: &Fili, kind: &QString, query: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "openPerson"]
        fn open_person(self: &Fili, link: &QString);
        #[qinvokable]
        #[cxx_name = "openDay"]
        fn open_day(self: &Fili, day: &QString);
        // What the "/" menu offers to insert, JSON [{id, label, pick}]
        #[qinvokable]
        fn inserts(self: &Fili) -> QString;
        // The text of a task with a date field ("due", "scheduled", "done") set to `day`, or taken out when it is ""
        #[qinvokable]
        #[cxx_name = "taskWithDate"]
        fn task_with_date(self: &Fili, text: &QString, field: &QString, day: &QString) -> QString;
        // The text of a task with its priority set ("highest" … "lowest"), or taken out when it is ""
        #[qinvokable]
        #[cxx_name = "taskWithPriority"]
        fn task_with_priority(self: &Fili, text: &QString, priority: &QString) -> QString;
        // What the user wrote of the text of a task, without the fields at its end (tasks.rs head_end)
        #[qinvokable]
        #[cxx_name = "taskHead"]
        fn task_head(self: &Fili, text: &QString) -> QString;
        // `type: todo` among the lines of a front matter: the note is a to-do list
        #[qinvokable]
        #[cxx_name = "isListFront"]
        fn is_list_front(self: &Fili, front: &QString) -> bool;
        // The day of today and the day `days` from it, "YYYY-MM-DD"
        #[qinvokable]
        fn today(self: &Fili) -> QString;
        #[qinvokable]
        #[cxx_name = "dayAfter"]
        fn day_after(self: &Fili, days: i32) -> QString;
        // The metadata of the text of a task (tasks.rs Fields), JSON
        #[qinvokable]
        #[cxx_name = "taskFields"]
        fn task_fields(self: &Fili, text: &QString) -> QString;
        // The rows of a source of the editor, found aside: rowsReady(ticket, JSON [{group, label, hint, insert}])
        #[qinvokable]
        #[cxx_name = "requestRows"]
        fn request_rows(
            self: Pin<&mut Fili>,
            root: &QString,
            source: &QString,
            query: &QString,
            ticket: i32,
        );
        // The card of a link to a person, an event or a conversation: cardReady(target, JSON or "null")
        #[qinvokable]
        #[cxx_name = "requestCard"]
        fn request_card(self: Pin<&mut Fili>, target: &QString);
        #[qsignal]
        #[cxx_name = "cardReady"]
        fn card_ready(self: Pin<&mut Fili>, target: &QString, card: &QString);
        // The picture of a PDF page or of a video: previewReady(key, file or "")
        #[qinvokable]
        #[cxx_name = "requestPreview"]
        fn request_preview(self: Pin<&mut Fili>, key: &QString, path: &QString, page: i32);
        #[qsignal]
        #[cxx_name = "previewReady"]
        fn preview_ready(self: Pin<&mut Fili>, key: &QString, file: &QString);
        #[qsignal]
        #[cxx_name = "rowsReady"]
        fn rows_ready(self: Pin<&mut Fili>, ticket: i32, rows: &QString);
        // Copies files (JSON of file: addresses), or the picture of the clipboard when there is none, beside the notes:
        // attached(ticket, Markdown, error). `page`: a PDF is embedded at a page
        #[qinvokable]
        fn attach(
            self: Pin<&mut Fili>,
            root: &QString,
            note: &QString,
            urls: &QString,
            page: bool,
            ticket: i32,
        );
        #[qsignal]
        fn attached(self: Pin<&mut Fili>, ticket: i32, markdown: &QString, error: &QString);
        // The file an embed or a link of the note means, "" when there is none
        #[qinvokable]
        #[cxx_name = "fileOf"]
        fn file_of(self: &Fili, root: &QString, note: &QString, target: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "openFile"]
        fn open_file(self: &Fili, path: &QString, page: i32);
        // `agenda:` and `conversation:` links; false when it is neither
        #[qinvokable]
        #[cxx_name = "openAppLink"]
        fn open_app_link(self: &Fili, target: &QString) -> bool;
        // A reminder in Agenda; the error, empty when done
        #[qinvokable]
        #[cxx_name = "addReminder"]
        fn add_reminder(
            self: &Fili,
            when: &QString,
            title: &QString,
            note: &QString,
            path: &QString,
        ) -> QString;
        // The uid of the person of Rolodex with this address or number ("" none)
        #[qinvokable]
        #[cxx_name = "contactOf"]
        fn contact_of(self: &Fili, value: &QString) -> QString;
        // A person made of an address ("email") or a number ("phone"); the error, empty when done
        // The uid of the person of Rolodex with this name ("" none)
        #[qinvokable]
        #[cxx_name = "personOf"]
        fn person_of(self: &Fili, name: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "createContact"]
        fn create_contact(self: &Fili, kind: &QString, value: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "openContact"]
        fn open_contact(self: &Fili, uid: &QString);
        // The event of a date of a property in the calendar "Carnet"; the error, empty when done
        #[qinvokable]
        #[cxx_name = "syncDate"]
        fn sync_date(self: &Fili, note: &QString, key: &QString, when: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "openCapture"]
        fn open_capture(self: &Fili);

        #[qinvokable]
        #[cxx_name = "windowControl"]
        fn window_control(self: &Fili) -> bool;
        #[qinvokable]
        #[cxx_name = "windowState"]
        fn window_state(self: &Fili) -> QString;
        #[qinvokable]
        #[cxx_name = "windowAction"]
        fn window_action(self: &Fili, name: &QString) -> bool;
        #[qinvokable]
        fn header(self: &Fili) -> bool;
        #[qinvokable]
        fn footer(self: &Fili) -> bool;
        #[qinvokable]
        fn attention(self: &Fili) -> bool;
        #[qinvokable]
        #[cxx_name = "windowButtons"]
        fn window_buttons(self: &Fili) -> bool;
        #[qinvokable]
        #[cxx_name = "setWindowButtons"]
        fn set_window_buttons(self: &Fili, on: bool);
        // Small interface state kept between two launches, value as text, empty when absent
        #[qinvokable]
        #[cxx_name = "uiState"]
        fn ui_state(self: &Fili, key: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "setUiState"]
        fn set_ui_state(self: &Fili, key: &QString, value: &QString);
        // About card: rows [[label, value]] as JSON
        #[qinvokable]
        #[cxx_name = "aboutRows"]
        fn about_rows(self: &Fili) -> QString;
        // Debug panel (src/logs.rs) and "Ask Lia"
        #[qinvokable]
        fn logs(self: &Fili, since: i32) -> QString;
        #[qinvokable]
        #[cxx_name = "logFile"]
        fn log_file(self: &Fili) -> QString;
        #[qinvokable]
        #[cxx_name = "clearLogs"]
        fn clear_logs(self: &Fili);
        #[qinvokable]
        #[cxx_name = "openPath"]
        fn open_path(self: &Fili, path: &QString);
        #[qinvokable]
        #[cxx_name = "askLia"]
        fn ask_lia(self: &Fili);
        #[qinvokable]
        #[cxx_name = "liaAvailable"]
        fn lia_available(self: &Fili) -> bool;
        #[qinvokable]
        #[cxx_name = "reportProblem"]
        fn report_problem(self: &Fili, text: &QString) -> QString;
        // Opens the options file in the default editor (written with its comments the first time)
        #[qinvokable]
        #[cxx_name = "openSettings"]
        fn open_settings(self: &Fili);
        // The note given on the command line, "" when none
        #[qinvokable]
        #[cxx_name = "startFile"]
        fn start_file(self: &Fili) -> QString;
        // A window of its own on a note (a pane taken out of the window), and whether this one is such a window
        #[qinvokable]
        #[cxx_name = "openInNewWindow"]
        fn open_in_new_window(self: &Fili, path: &QString);
        #[qinvokable]
        #[cxx_name = "isNewWindow"]
        fn is_new_window(self: &Fili) -> bool;
        // The note written to another file (.html, .md, .txt): the error, empty when done. `replace`: the user chose to
        // write over an existing one (the file dialog asked)
        #[qinvokable]
        #[cxx_name = "exportNote"]
        fn export_note(self: &Fili, note: &QString, dest: &QString, replace: bool) -> QString;
        // The note in the Print panel (fili-print): the error, empty when done
        #[qinvokable]
        #[cxx_name = "printNote"]
        fn print_note(self: &Fili, note: &QString) -> QString;
        // Share sheet of the kit (FiliShareSheet): fili-share, off the interface thread
        #[qinvokable]
        #[cxx_name = "shareProtocols"]
        fn share_protocols(self: Pin<&mut Fili>);
        #[qsignal]
        #[cxx_name = "shareProtocolsReady"]
        fn share_protocols_ready(self: Pin<&mut Fili>, json: &QString);
        #[qinvokable]
        #[cxx_name = "sharePeers"]
        fn share_peers(self: Pin<&mut Fili>, proto: &QString, tag: &QString);
        #[qsignal]
        #[cxx_name = "sharePeersReady"]
        fn share_peers_ready(self: Pin<&mut Fili>, proto: &QString, tag: &QString, json: &QString);
        #[qinvokable]
        #[cxx_name = "shareSend"]
        fn share_send(self: &Fili, proto: &QString, id: &QString, name: &QString, paths: &QString);
        // `--end FILE`: the window opens with the cursor at the end of the note
        #[qinvokable]
        #[cxx_name = "startAtEnd"]
        fn start_at_end(self: &Fili) -> bool;
        // The context of the window for the assistant ($XDG_RUNTIME_DIR/fili/context/<pid>.json); "" removes it
        #[qinvokable]
        #[cxx_name = "publishContext"]
        fn publish_context(self: &Fili, json: &QString);
        #[qinvokable]
        #[cxx_name = "copyText"]
        fn copy_text(self: &Fili, text: &QString);
        // Plain text of the clipboard (wl-paste), empty when there is none
        #[qinvokable]
        #[cxx_name = "clipboardText"]
        fn clipboard_text(self: &Fili) -> QString;
    }

    extern "RustQt" {
        // The vault (vault.rs) as the window shows it
        #[qobject]
        #[qml_element]
        type Vault = super::VaultRust;

        // Reads the folder again (the files that changed)
        #[qinvokable]
        fn refresh(self: Pin<&mut Vault>);
        // The folder of the notes
        #[qinvokable]
        fn root(self: &Vault) -> QString;
        // The notes of a search and a filter ("", "folder:x", "tag:x"): JSON of Meta (vault.rs)
        #[qinvokable]
        fn view(self: &Vault, query: &QString, filter: &QString) -> QString;
        #[qinvokable]
        fn total(self: &Vault) -> i32;
        // JSON [{name, count}]
        #[qinvokable]
        fn folders(self: &Vault) -> QString;
        #[qinvokable]
        fn tags(self: &Vault) -> QString;
        // The rows of the completion of "#" and "[[Note#" (query "Note#typed"): [{label, hint, insert}]
        #[qinvokable]
        #[cxx_name = "insertRows"]
        fn insert_rows(self: &Vault, trigger: &QString, query: &QString) -> QString;
        // The names of the notes, for the completion of `[[`: JSON, no doubles
        #[qinvokable]
        fn titles(self: &Vault) -> QString;
        // The notes with a link to this one: JSON of Meta
        #[qinvokable]
        fn backlinks(self: &Vault, path: &QString) -> QString;
        // The tasks that match a search, by group then date: JSON [Task + {path, rel, note, group, list}] (tasks.rs).
        // Those of the to-do lists (`type: todo`), or of every note when `all`; `list` the path of one list ("" all)
        #[qinvokable]
        fn tasks(self: &Vault, query: &QString, list: &QString, all: bool) -> QString;
        // The to-do lists of the vault, by name: JSON [{path, rel, title, folder, open, done}]
        #[qinvokable]
        fn lists(self: &Vault) -> QString;
        // A new to-do list `name` in `folder` (made when missing): JSON {"path"} or {"error"}
        #[qinvokable]
        #[cxx_name = "newList"]
        fn new_list(self: Pin<&mut Vault>, folder: &QString, name: &QString) -> QString;
        // A task added at the end of a note that no editor has open: the error, empty when done
        #[qinvokable]
        #[cxx_name = "appendTask"]
        fn append_task(
            self: Pin<&mut Vault>,
            path: &QString,
            text: &QString,
            due: &QString,
        ) -> QString;
        // A task of a note that no editor has open, ticked or unticked in its file (its done date with it), if its
        // block still has this text: the error, empty when done
        #[qinvokable]
        #[cxx_name = "toggleTask"]
        fn toggle_task(
            self: Pin<&mut Vault>,
            path: &QString,
            block: i32,
            text: &QString,
            done: bool,
        ) -> QString;
        // A new note, the note of today, the note a link names (made when missing): JSON {"path"} or {"error"}
        #[qinvokable]
        fn create(self: Pin<&mut Vault>, folder: &QString) -> QString;
        #[qinvokable]
        fn daily(self: Pin<&mut Vault>) -> QString;
        // The tour of Carnet (Welcome.md), written again if it is gone; never over a note of the user
        #[qinvokable]
        fn tour(self: Pin<&mut Vault>) -> QString;
        // `pinned: true` of the front matter; the error, empty when done
        #[qinvokable]
        #[cxx_name = "setPinned"]
        fn set_pinned(self: Pin<&mut Vault>, path: &QString, pinned: bool) -> QString;
        // The notes of the templates folder, JSON [{path, title}]
        #[qinvokable]
        fn templates(self: &Vault) -> QString;
        // The templates folder, as the user named it
        #[qinvokable]
        #[cxx_name = "templatesFolder"]
        fn templates_folder(self: &Vault) -> QString;
        // The folder New List puts the to-do lists in (hidden from the folders of the sidebar)
        #[qinvokable]
        #[cxx_name = "tasksFolder"]
        fn tasks_folder(self: &Vault) -> QString;
        #[qinvokable]
        #[cxx_name = "fromTemplate"]
        fn from_template(self: Pin<&mut Vault>, source: &QString, folder: &QString) -> QString;
        // A thought added to the note of the day
        #[qinvokable]
        fn capture(self: Pin<&mut Vault>, thought: &QString) -> QString;
        #[qinvokable]
        fn resolve(self: Pin<&mut Vault>, target: &QString) -> QString;
        // The link to a note of the vault (a note dropped on the text), "" for anything else
        #[qinvokable]
        #[cxx_name = "linkTo"]
        fn link_to(self: &Vault, path: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "renameNote"]
        fn rename_note(self: Pin<&mut Vault>, path: &QString, name: &QString) -> QString;
        // A folder made in `parent`: JSON {"folder"} or {"error"}; a note moved to a folder: {"path"} or {"error"}
        #[qinvokable]
        #[cxx_name = "createFolder"]
        fn create_folder(self: Pin<&mut Vault>, parent: &QString, name: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "moveNote"]
        fn move_note(self: Pin<&mut Vault>, path: &QString, folder: &QString) -> QString;
        // The views: JSON [{rel, name}]; the table of one: JSON of Table (vault.rs) or {error}
        #[qinvokable]
        fn views(self: &Vault) -> QString;
        #[qinvokable]
        fn table(self: &Vault, rel: &QString, query: &QString) -> QString;
        // The filters of a view: JSON {def: {folders, tags, conditions}, editable}; the number of notes filters hold;
        // the properties of all notes
        #[qinvokable]
        #[cxx_name = "viewDef"]
        fn view_def(self: &Vault, rel: &QString) -> QString;
        #[qinvokable]
        fn count(self: &Vault, def: &QString) -> i32;
        #[qinvokable]
        fn properties(self: &Vault) -> QString;
        // A view made (`rel` empty) or changed: {"view": rel} or {"error"}; its columns and sort: the error
        #[qinvokable]
        #[cxx_name = "saveView"]
        fn save_view(
            self: Pin<&mut Vault>,
            rel: &QString,
            name: &QString,
            def: &QString,
        ) -> QString;
        #[qinvokable]
        #[cxx_name = "arrangeView"]
        fn arrange_view(
            self: &Vault,
            rel: &QString,
            order: &QString,
            sort: &QString,
            descending: bool,
        ) -> QString;
        // A property of a note written from a table: the error. A new note of a view: {"path"} or {"error"}
        #[qinvokable]
        #[cxx_name = "setProperty"]
        fn set_property(
            self: Pin<&mut Vault>,
            path: &QString,
            key: &QString,
            kind: &QString,
            value: &QString,
        ) -> QString;
        #[qinvokable]
        #[cxx_name = "newInView"]
        fn new_in_view(self: Pin<&mut Vault>, rel: &QString) -> QString;
        // To the trash (`gio trash`); the error, empty when done
        #[qinvokable]
        #[cxx_name = "trashNote"]
        fn trash_note(self: Pin<&mut Vault>, path: &QString) -> QString;
        // The notes of the vault in the trash, JSON of [Trashed] (trash.rs); one put back: {"path"} or {"error"}
        #[qinvokable]
        fn trashed(self: &Vault) -> QString;
        #[qinvokable]
        fn restore(self: Pin<&mut Vault>, id: &QString) -> QString;
        // One entry of the trash, or all those of this vault, destroyed: the error
        #[qinvokable]
        #[cxx_name = "deleteTrashed"]
        fn delete_trashed(self: &Vault, id: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "emptyTrash"]
        fn empty_trash(self: &Vault) -> QString;
        // A folder renamed: JSON {"folder"} or {"error"}
        #[qinvokable]
        #[cxx_name = "renameFolder"]
        fn rename_folder(self: Pin<&mut Vault>, folder: &QString, name: &QString) -> QString;
        // The conditions of a view (JSON of [Cond]): the error
        #[qinvokable]
        #[cxx_name = "filterView"]
        fn filter_view(self: &Vault, rel: &QString, conditions: &QString) -> QString;
        // Every property: JSON {key: {type, kind, options: [{name, color}]}}
        #[qinvokable]
        fn schema(self: &Vault) -> QString;
        // The type of a property, an option made or coloured, one forgotten: the error
        #[qinvokable]
        #[cxx_name = "setType"]
        fn set_type(self: &Vault, key: &QString, kind: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "setOption"]
        fn set_option(self: &Vault, key: &QString, name: &QString, color: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "removeOption"]
        fn remove_option(self: &Vault, key: &QString, name: &QString) -> QString;
        // The list of a property of a note (JSON of strings): the error
        #[qinvokable]
        #[cxx_name = "setItems"]
        fn set_items(
            self: Pin<&mut Vault>,
            path: &QString,
            key: &QString,
            items: &QString,
        ) -> QString;
    }

    extern "RustQt" {}

    impl cxx_qt::Threading for Fili {}
    impl cxx_qt::Initialize for Fili {}
}

use std::os::unix::process::CommandExt;
use std::{
    io::Write,
    path::PathBuf,
    pin::Pin,
    process::{Command, Stdio},
};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::{attach, i18n, insert, links, logs, schema, state, tasks, theme, trash, vault, window};

const ABOUT: &str = "Carnet (fili-notes) keeps the notes of the user as Markdown files in `vault`. `note` is the note shown, `filter` the list of the sidebar, `query` the search";

const SETTINGS_TEMPLATE: &str = "# Carnet (fili-notes): settings. The theme keys of theme.toml ([theme], [theme.dark], [theme.light]) can be set here
# too, for Carnet only. These two keys stay above any [section].

# The folder of the notes (an Obsidian vault works)
# vault = \"~/Notes\"
# The folder of the daily notes, in the vault (default: its root)
# daily_folder = \"Daily\"

[debug]
# A crash or a QML error becomes an incident (a notification, then Lia): \"off\" stops it
# incidents = \"on\"
";

fn read_light() -> bool {
    std::fs::read_to_string(state::filigrane_dir().join("theme")).is_ok_and(|t| t.trim() == "light")
}

fn read_accent() -> String {
    std::fs::read_to_string(state::filigrane_dir().join("accent"))
        .map_or_else(|_| "default".into(), |t| t.trim().to_string())
}

/// Waits for changes in a directory (inotify, blocked on read) and calls `then` until it returns false
fn watch_dir(dir: PathBuf, then: impl Fn() -> bool + Send + 'static) {
    std::thread::spawn(move || {
        // The descriptor is owned by the returned file: closed when the thread ends, also when add_watch failed
        let Some(mut events) = crate::sys::inotify(
            &dir,
            libc::IN_CLOSE_WRITE | libc::IN_MOVED_TO | libc::IN_CREATE,
        ) else {
            return;
        };
        let mut buf = [0u8; 4096];
        while matches!(std::io::Read::read(&mut events, &mut buf), Ok(n) if n > 0) && then() {}
    });
}

pub fn args() -> Vec<String> {
    std::env::args().skip(1).collect()
}

/// The note given on the command line: the first argument that is not an option, as an absolute path
pub fn start_file_of(args: &[String]) -> String {
    args.iter()
        .enumerate()
        .find(|(i, a)| !a.starts_with("--") && (*i == 0 || args[i - 1] != "--shot"))
        .map(|(_, a)| a)
        .map(|f| {
            std::path::absolute(f)
                .unwrap_or_else(|_| PathBuf::from(f))
                .to_string_lossy()
                .into_owned()
        })
        .unwrap_or_default()
}

/// The folder of the notes: `vault` of fili-notes.toml, else ~/Notes (`FILI_NOTES_VAULT` for the tests)
pub fn vault_root() -> PathBuf {
    std::env::var("FILI_NOTES_VAULT")
        .ok()
        .filter(|v| !v.is_empty())
        .or_else(|| theme::setting("vault"))
        .map_or_else(|| vault::expand("~/Notes"), |v| vault::expand(&v))
}

fn quiet(c: &mut Command) -> &mut Command {
    c.stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
}

fn program_exists(name: &str) -> bool {
    std::env::var_os("PATH")
        .is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(name).is_file()))
}

#[derive(Default)]
pub struct FiliRust {
    light: bool,
    accent: QString,
    settings_rev: i32,
    key_nav: bool,
}

impl cxx_qt::Initialize for qobject::Fili {
    fn initialize(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().light = read_light();
        self.as_mut().rust_mut().accent = QString::from(&read_accent());
        // The settings folder and the theme folders (a named theme edited in place)
        for dir in theme::watch_dirs() {
            let qt = self.qt_thread();
            watch_dir(dir, move || {
                qt.queue(|mut f| {
                    let rev = f.settings_rev.wrapping_add(1);
                    f.as_mut().rust_mut().settings_rev = rev;
                    f.as_mut().theme_changed();
                })
                .is_ok()
            });
        }
        let qt = self.qt_thread();
        watch_dir(state::filigrane_dir(), move || {
            let (light, accent) = (read_light(), read_accent());
            qt.queue(move |mut f| {
                if f.light != light || f.accent.to_string() != accent {
                    f.as_mut().rust_mut().light = light;
                    f.as_mut().rust_mut().accent = QString::from(&accent);
                    f.as_mut().theme_changed();
                }
            })
            .is_ok()
        });
        // Commands from `fili-notes ctl`; the capture window is not a window of notes and takes none
        if args().get(1).is_some_and(|a| a == "capture") {
            return;
        }
        let qt = self.qt_thread();
        crate::ctl::serve(move |id, verb, arg| {
            let _ = qt.queue(move |mut f| {
                f.as_mut()
                    .command(id, &QString::from(&verb), &QString::from(&arg));
            });
        });
    }
}

// The tour of Carnet, written into an empty vault and by Help > Carnet Tour. A feature that changes updates it (a test of
// main.rs checks the shortcuts of the menu).
const WELCOME: &str = include_str!("../data/Welcome.md");

fn write_tour(root: &std::path::Path) -> Result<PathBuf, String> {
    use std::io::Write;
    let path = root.join("Welcome.md");
    match std::fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&path)
    {
        Ok(mut file) => file
            .write_all(WELCOME.as_bytes())
            .map_err(|e| e.to_string())?,
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {}
        Err(e) => return Err(e.to_string()),
    }
    Ok(path)
}

// Invokables called from QML: some only read global state, but cxx-qt needs the receiver
#[expect(clippy::unused_self)]
impl qobject::Fili {
    pub fn theme_json(&self) -> QString {
        QString::from(&theme::theme_json())
    }

    pub fn tr(&self, text: &QString) -> QString {
        QString::from(i18n::tr(&text.to_string()))
    }

    pub fn capture_prefill(&self) -> QString {
        QString::from(PREFILL.get().map_or("", String::as_str))
    }

    pub fn send_capture(&self, thought: &QString) -> QString {
        QString::from(
            &deliver_capture(&thought.to_string())
                .err()
                .unwrap_or_default(),
        )
    }

    pub fn people(&self, prefix: &QString) -> QString {
        QString::from(&links::people(&prefix.to_string()))
    }

    pub fn contacts(&self, kind: &QString, query: &QString) -> QString {
        QString::from(&links::contacts(&kind.to_string(), &query.to_string()))
    }

    pub fn open_person(&self, link: &QString) {
        links::open_person(&link.to_string());
    }

    pub fn open_day(&self, day: &QString) {
        links::open_day(&day.to_string());
    }

    pub fn inserts(&self) -> QString {
        QString::from(&insert::entries().to_string())
    }

    pub fn task_with_date(&self, text: &QString, field: &QString, day: &QString) -> QString {
        let marker = match field.to_string().as_str() {
            "scheduled" => tasks::SCHEDULED,
            "start" => tasks::START,
            "done" => tasks::DONE,
            _ => tasks::DUE,
        };
        QString::from(&tasks::with_date(
            &text.to_string(),
            marker,
            &day.to_string(),
        ))
    }

    pub fn task_with_priority(&self, text: &QString, priority: &QString) -> QString {
        QString::from(&tasks::with_priority(
            &text.to_string(),
            &priority.to_string(),
        ))
    }

    pub fn task_head(&self, text: &QString) -> QString {
        let text = text.to_string();
        QString::from(&text[..tasks::head_end(&text)])
    }

    pub fn is_list_front(&self, front: &QString) -> bool {
        tasks::is_list_front(&front.to_string())
    }

    pub fn today(&self) -> QString {
        QString::from(&vault::today())
    }

    pub fn day_after(&self, days: i32) -> QString {
        QString::from(&vault::day_after(i64::from(days)))
    }

    pub fn task_fields(&self, text: &QString) -> QString {
        QString::from(&serde_json::to_string(&tasks::fields(&text.to_string())).unwrap_or_default())
    }

    pub fn request_card(self: Pin<&mut Self>, target: &QString) {
        let target = target.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let card = crate::cards::card(&target).to_string();
            let _ = qt.queue(move |f| f.card_ready(&QString::from(&target), &QString::from(&card)));
        });
    }

    pub fn request_preview(self: Pin<&mut Self>, key: &QString, path: &QString, page: i32) {
        let (key, path) = (key.to_string(), PathBuf::from(path.to_string()));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let file = crate::cards::preview(&path, page.max(0).cast_unsigned())
                .map(|p| p.to_string_lossy().into_owned())
                .unwrap_or_default();
            let _ = qt.queue(move |f| f.preview_ready(&QString::from(&key), &QString::from(&file)));
        });
    }

    pub fn request_rows(
        self: Pin<&mut Self>,
        root: &QString,
        source: &QString,
        query: &QString,
        ticket: i32,
    ) {
        let root = PathBuf::from(root.to_string());
        let (source, query) = (source.to_string(), query.to_string());
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let rows = insert::rows(&root, &source, &query).to_string();
            let _ = qt.queue(move |f| f.rows_ready(ticket, &QString::from(&rows)));
        });
    }

    pub fn attach(
        self: Pin<&mut Self>,
        root: &QString,
        note: &QString,
        urls: &QString,
        page: bool,
        ticket: i32,
    ) {
        let (root, note) = (
            PathBuf::from(root.to_string()),
            PathBuf::from(note.to_string()),
        );
        let urls: Vec<String> = serde_json::from_str(&urls.to_string()).unwrap_or_default();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let mut lines = Vec::new();
            let mut error = None;
            if urls.is_empty() {
                match attach::paste_image(&root, &note, &vault::moment()) {
                    Some(Ok(line)) => lines.push(line),
                    Some(Err(e)) => error = Some(e.to_string()),
                    None => {}
                }
            }
            for url in &urls {
                match attach::import(&root, &note, &attach::path_of(url), page) {
                    Ok(line) => lines.push(line),
                    Err(e) => error = Some(e.to_string()),
                }
            }
            let error = error
                .map(|e| format!("{}: {e}", i18n::tr("The file could not be added")))
                .unwrap_or_default();
            let lines = lines.join("\n");
            let _ = qt
                .queue(move |f| f.attached(ticket, &QString::from(&lines), &QString::from(&error)));
        });
    }

    pub fn file_of(&self, root: &QString, note: &QString, target: &QString) -> QString {
        let found = attach::resolve(
            &PathBuf::from(root.to_string()),
            &PathBuf::from(note.to_string()),
            &target.to_string(),
        );
        QString::from(
            &found
                .map(|p| p.to_string_lossy().into_owned())
                .unwrap_or_default(),
        )
    }

    pub fn open_file(&self, path: &QString, page: i32) {
        insert::open_file(&path.to_string(), page.max(0).cast_unsigned());
    }

    pub fn open_app_link(&self, target: &QString) -> bool {
        insert::open_link(&target.to_string())
    }

    pub fn add_reminder(
        &self,
        when: &QString,
        title: &QString,
        note: &QString,
        path: &QString,
    ) -> QString {
        let result = links::remind(
            &when.to_string(),
            &title.to_string(),
            &note.to_string(),
            &path.to_string(),
        );
        QString::from(
            &result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default(),
        )
    }

    pub fn contact_of(&self, value: &QString) -> QString {
        QString::from(&links::contact_of(&value.to_string()))
    }

    pub fn person_of(&self, name: &QString) -> QString {
        QString::from(&links::person_of(&name.to_string()))
    }

    pub fn create_contact(&self, kind: &QString, value: &QString) -> QString {
        let result = links::create_contact(&kind.to_string(), &value.to_string());
        QString::from(
            &result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default(),
        )
    }

    pub fn open_contact(&self, uid: &QString) {
        links::open_contact(&uid.to_string());
    }

    pub fn sync_date(&self, note: &QString, key: &QString, when: &QString) -> QString {
        let vault = vault_root().display().to_string();
        let result = links::sync_date(
            &note.to_string(),
            &vault,
            &key.to_string(),
            &when.to_string(),
        );
        QString::from(
            &result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default(),
        )
    }

    pub fn export_note(&self, note: &QString, dest: &QString, replace: bool) -> QString {
        let (note, dest) = (note.to_string(), dest.to_string());
        let result = crate::export::export(note.as_ref(), dest.as_ref(), replace);
        QString::from(
            &result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default(),
        )
    }

    pub fn print_note(&self, note: &QString) -> QString {
        let result = crate::export::print(note.to_string().as_ref());
        QString::from(
            &result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default(),
        )
    }

    pub fn share_protocols(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let json = share_list(&["protocols", "--apps"]);
            let _ = qt.queue(move |mut f| f.as_mut().share_protocols_ready(&QString::from(&json)));
        });
    }

    pub fn share_peers(self: Pin<&mut Self>, proto: &QString, tag: &QString) {
        let (proto, tag) = (proto.to_string(), tag.to_string());
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let json = share_list(&["peers", &proto]);
            let _ = qt.queue(move |mut f| {
                f.as_mut().share_peers_ready(
                    &QString::from(&proto),
                    &QString::from(&tag),
                    &QString::from(&json),
                );
            });
        });
    }

    pub fn share_send(&self, proto: &QString, id: &QString, name: &QString, paths: &QString) {
        let mut command = Command::new("fili-share");
        command.args([
            "send-files",
            &proto.to_string(),
            &id.to_string(),
            &name.to_string(),
        ]);
        command.args(paths.to_string().lines());
        spawn_and_wait(command.process_group(0));
    }

    pub fn open_capture(&self) {
        if let Ok(exe) = std::env::current_exe() {
            spawn_and_wait(Command::new(exe).arg("capture"));
        }
    }

    pub fn reply(&self, id: i32, answer: &QString) {
        crate::ctl::reply(id, &answer.to_string());
    }

    pub fn window_control(&self) -> bool {
        window::available()
    }

    pub fn window_state(&self) -> QString {
        QString::from(&window::state())
    }

    pub fn window_action(&self, name: &QString) -> bool {
        window::run(&name.to_string())
    }

    pub fn header(&self) -> bool {
        theme::window_part("header", &args())
    }

    pub fn footer(&self) -> bool {
        theme::window_part("footer", &args())
    }

    pub fn attention(&self) -> bool {
        theme::window_part("attention", &args())
    }

    pub fn window_buttons(&self) -> bool {
        state::ui("window_buttons") != "0"
    }

    pub fn set_window_buttons(&self, on: bool) {
        state::set_ui("window_buttons", if on { "1" } else { "0" });
    }

    pub fn ui_state(&self, key: &QString) -> QString {
        QString::from(&state::ui(&key.to_string()))
    }

    pub fn set_ui_state(&self, key: &QString, value: &QString) {
        state::set_ui(&key.to_string(), &value.to_string());
    }

    pub fn about_rows(&self) -> QString {
        let version = option_env!("FILI_NOTES_GIT")
            .unwrap_or(env!("CARGO_PKG_VERSION"))
            .to_string();
        let home = std::env::var("HOME").unwrap_or_default();
        let rows = [
            [i18n::tr("Also known as"), "fili-notes"],
            [i18n::tr("Part of"), "Filigrane"],
            [i18n::tr("Version"), &version],
            [
                i18n::tr("Notes"),
                &vault_root().display().to_string().replace(&home, "~"),
            ],
            [i18n::tr("Settings"), "~/.config/filigrane/fili-notes.toml"],
            [i18n::tr("License"), "GPL-3.0-or-later"],
        ];
        QString::from(&serde_json::to_string(&rows).unwrap_or_default())
    }

    pub fn logs(&self, since: i32) -> QString {
        let (seq, entries) = logs::since(u64::from(since.max(0).cast_unsigned()));
        QString::from(&serde_json::json!({ "seq": seq, "entries": entries }).to_string())
    }

    pub fn log_file(&self) -> QString {
        QString::from(&logs::path().display().to_string())
    }

    pub fn clear_logs(&self) {
        logs::clear();
    }

    pub fn open_path(&self, path: &QString) {
        spawn_and_wait(Command::new("xdg-open").arg(path.to_string()));
    }

    pub fn ask_lia(&self) {
        spawn_and_wait(Command::new("fili-ai").arg("here"));
    }

    pub fn lia_available(&self) -> bool {
        program_exists("fili-ai-daemon")
    }

    pub fn report_problem(&self, text: &QString) -> QString {
        let said = text.to_string();
        let message = if said.trim().is_empty() {
            "Problem reported from the Debug panel".to_string()
        } else {
            said
        };
        QString::from(&logs::incident("manual", &message, true).unwrap_or_default())
    }

    pub fn open_settings(&self) {
        let path = theme::path();
        if !path.exists() {
            if let Some(dir) = path.parent() {
                let _ = std::fs::create_dir_all(dir);
            }
            let _ = std::fs::write(&path, SETTINGS_TEMPLATE);
        }
        spawn_and_wait(Command::new("xdg-open").arg(path));
    }

    pub fn start_at_end(&self) -> bool {
        args().iter().any(|a| a == "--end")
    }

    pub fn is_new_window(&self) -> bool {
        args().iter().any(|a| a == "--new-window")
    }

    pub fn open_in_new_window(&self, path: &QString) {
        let Ok(exe) = std::env::current_exe() else {
            return;
        };
        // A process group of its own: the window outlives this one
        let _ = quiet(
            Command::new(exe)
                .arg("--new-window")
                .arg(path.to_string())
                .process_group(0),
        )
        .spawn();
    }

    pub fn start_file(&self) -> QString {
        QString::from(&start_file_of(&args()))
    }

    pub fn publish_context(&self, json: &QString) {
        let Some(dir) =
            std::env::var_os("XDG_RUNTIME_DIR").map(|d| PathBuf::from(d).join("fili/context"))
        else {
            return;
        };
        let file = dir.join(format!("{}.json", std::process::id()));
        let own = json.to_string();
        if own.trim().is_empty() {
            let _ = std::fs::remove_file(file);
            return;
        }
        let _ = std::fs::create_dir_all(&dir);
        let mut v: serde_json::Value =
            serde_json::from_str(&own).unwrap_or_else(|_| serde_json::json!({}));
        let Some(o) = v.as_object_mut() else { return };
        o.insert("app".into(), "Carnet".into());
        o.insert("pid".into(), std::process::id().into());
        o.insert("vault".into(), vault_root().display().to_string().into());
        o.insert("about".into(), ABOUT.into());
        let tmp = file.with_extension("json.tmp");
        if std::fs::write(&tmp, v.to_string() + "\n").is_ok() {
            let _ = std::fs::rename(tmp, file);
        }
    }

    pub fn copy_text(&self, text: &QString) {
        if let Ok(mut child) = Command::new("wl-copy")
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .spawn()
        {
            if let Some(mut stdin) = child.stdin.take() {
                let _ = stdin.write_all(text.to_string().as_bytes());
            }
            // wl-copy forks to serve the clipboard: the parent ends at once
            let _ = child.wait();
        }
    }

    pub fn clipboard_text(&self) -> QString {
        Command::new("wl-paste")
            .args(["--no-newline", "--type", "text/plain"])
            .stderr(Stdio::null())
            .output()
            .ok()
            .filter(|o| o.status.success())
            .map(|o| QString::from(&String::from_utf8_lossy(&o.stdout).into_owned()))
            .unwrap_or_default()
    }
}

/// Where New List puts the to-do lists, at the root of the vault: an English name like `Templates` and `attachments`,
/// the same on disk whatever the language. A `type: todo` note anywhere else is a list all the same.
pub const TASKS_FOLDER: &str = "Tasks";

fn templates_folder() -> String {
    theme::setting("templates_folder").unwrap_or_else(|| "Templates".into())
}

/// (`daily_folder`, the template of a new daily note)
fn daily_settings() -> (String, String) {
    (
        theme::setting("daily_folder").unwrap_or_default(),
        theme::setting("daily_template").unwrap_or_else(|| format!("{}/Daily", templates_folder())),
    )
}

pub static PREFILL: std::sync::OnceLock<String> = std::sync::OnceLock::new();

fn capture_into(vault: &vault::Vault, thought: &str) -> Result<PathBuf, String> {
    let (folder, template) = daily_settings();
    vault.capture(
        &folder,
        &vault::today(),
        &template,
        &vault::clock(),
        thought,
    )
}

/// A thought from outside a window (`fili-notes capture`): to the open window of Carnet, which writes what it holds
/// first, or straight to the note of the day
pub fn deliver_capture(thought: &str) -> Result<(), String> {
    if thought.trim().is_empty() {
        return Err(i18n::tr("nothing to capture").to_string());
    }
    if let Some(pid) = crate::ctl::windows().first() {
        let line = serde_json::to_string(thought).map_err(|e| e.to_string())?;
        let answer =
            crate::ctl::client(&["--pid".into(), pid.to_string(), "capture".into(), line])?;
        let v: serde_json::Value = serde_json::from_str(&answer).map_err(|e| e.to_string())?;
        return match v["ok"].as_bool() {
            Some(true) => Ok(()),
            _ => Err(v["error"].as_str().unwrap_or(&answer).to_string()),
        };
    }
    let mut vault = vault::Vault::new(vault_root());
    vault.scan();
    capture_into(&vault, thought)
        .map(|_| ())
        .map_err(|e| i18n::tr(&e).to_string())
}

/// A capture the user then sees: the open window shows the note of the day and takes the focus, else a new window opens on
/// it. Either way the cursor is after what was added, and this returns at once (the caller may be waiting).
pub fn capture_and_show(thought: &str) -> Result<(), String> {
    if let Some(pid) = crate::ctl::windows().first().copied() {
        deliver_capture(thought)?;
        crate::ctl::client(&[
            "--pid".into(),
            pid.to_string(),
            "action".into(),
            "today".into(),
        ])?;
        crate::window::focus_pid(pid);
        return Ok(());
    }
    if thought.trim().is_empty() {
        return Err(i18n::tr("nothing to capture").to_string());
    }
    let mut vault = vault::Vault::new(vault_root());
    vault.scan();
    let path = capture_into(&vault, thought).map_err(|e| i18n::tr(&e).to_string())?;
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    // A process group of its own: the window outlives who asked for it
    quiet(Command::new(exe).arg("--end").arg(path).process_group(0))
        .spawn()
        .map(drop)
        .map_err(|e| e.to_string())
}

/// The error of a command, translated; empty when done
fn error_text(result: Result<(), String>) -> QString {
    QString::from(
        &result
            .err()
            .map(|e| i18n::tr(&e).to_string())
            .unwrap_or_default(),
    )
}

/// A list `fili-share` answers with, empty without it
fn share_list(args: &[&str]) -> String {
    Command::new("fili-share")
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map_or_else(
            || "[]".to_string(),
            |o| String::from_utf8_lossy(&o.stdout).into_owned(),
        )
}

/// A program started and left to itself, reaped when it ends
fn spawn_and_wait(c: &mut Command) {
    if let Ok(mut child) = quiet(c).spawn() {
        std::thread::spawn(move || child.wait());
    }
}

pub struct VaultRust {
    vault: vault::Vault,
}

impl Default for VaultRust {
    /// The folder of the notes as it is at the opening of the window; a folder without any note gets a first one
    fn default() -> Self {
        let mut vault = vault::Vault::new(vault_root());
        let _ = std::fs::create_dir_all(&vault.root);
        vault.scan();
        if vault.notes().is_empty() {
            let welcome = vault.root.join("Welcome.md");
            if !welcome.exists() && std::fs::write(&welcome, WELCOME).is_ok() {
                vault.scan();
            }
        }
        VaultRust { vault }
    }
}

fn path_answer(result: Result<PathBuf, String>) -> QString {
    let v = match result {
        Ok(p) => serde_json::json!({ "path": p.to_string_lossy() }),
        Err(e) => serde_json::json!({ "error": i18n::tr(&e) }),
    };
    QString::from(&v.to_string())
}

fn counts(map: std::collections::BTreeMap<String, usize>) -> QString {
    let list: Vec<serde_json::Value> = map
        .into_iter()
        .map(|(name, count)| serde_json::json!({ "name": name, "count": count }))
        .collect();
    QString::from(&serde_json::Value::from(list).to_string())
}

// Invokables called from QML: some only read global state, but cxx-qt needs the receiver
#[expect(clippy::unused_self)]
impl qobject::Vault {
    /// After a change made here: the folder is read again
    fn changed(mut self: Pin<&mut Self>, result: Result<PathBuf, String>) -> QString {
        self.as_mut().rust_mut().vault.scan();
        path_answer(result)
    }

    pub fn refresh(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().vault.scan();
    }

    pub fn root(&self) -> QString {
        QString::from(&self.vault.root.to_string_lossy().into_owned())
    }

    pub fn view(&self, query: &QString, filter: &QString) -> QString {
        let list = self.vault.view(&query.to_string(), &filter.to_string());
        QString::from(&serde_json::to_string(&list).unwrap_or_default())
    }

    pub fn total(&self) -> i32 {
        i32::try_from(self.vault.notes().len()).unwrap_or(i32::MAX)
    }

    pub fn folders(&self) -> QString {
        counts(self.vault.folders())
    }

    pub fn tags(&self) -> QString {
        counts(self.vault.tags())
    }

    pub fn insert_rows(&self, trigger: &QString, query: &QString) -> QString {
        let (trigger, query) = (trigger.to_string(), query.to_string());
        let rows: Vec<serde_json::Value> = match trigger.as_str() {
            "#" => {
                let typed = query.to_lowercase();
                let mut tags: Vec<(String, usize)> = self
                    .vault
                    .tags()
                    .into_iter()
                    .filter(|(t, _)| t.to_lowercase().contains(&typed))
                    .collect();
                // The most used first, those that start with what is typed before the others
                tags.sort_by_key(|(t, n)| (!t.to_lowercase().starts_with(&typed), usize::MAX - n));
                tags.into_iter()
                    .take(12)
                    .map(|(t, n)| {
                        serde_json::json!({ "label": format!("#{t}"), "hint": n.to_string(), "insert": format!("#{t}") })
                    })
                    .collect()
            }
            "heading" => {
                let (note, typed) = query.split_once('#').unwrap_or((&query, ""));
                let typed = typed.to_lowercase();
                self.vault
                    .find(note)
                    .and_then(|m| std::fs::read_to_string(self.vault.root.join(&m.path)).ok())
                    .map(|text| vault::headings(&text))
                    .unwrap_or_default()
                    .into_iter()
                    .filter(|h| h.to_lowercase().contains(&typed))
                    .take(30)
                    .map(|h| serde_json::json!({ "label": h, "insert": h }))
                    .collect()
            }
            _ => Vec::new(),
        };
        QString::from(&serde_json::Value::from(rows).to_string())
    }

    pub fn titles(&self) -> QString {
        let mut titles: Vec<&str> = self
            .vault
            .notes()
            .iter()
            .map(|m| m.title.as_str())
            .collect();
        let mut seen = std::collections::HashSet::new();
        titles.retain(|t| seen.insert(t.to_lowercase()));
        QString::from(&serde_json::to_string(&titles).unwrap_or_default())
    }

    pub fn backlinks(&self, path: &QString) -> QString {
        let list = self.vault.backlinks(&path.to_string());
        QString::from(&serde_json::to_string(&list).unwrap_or_default())
    }

    pub fn tasks(&self, query: &QString, list: &QString, all: bool) -> QString {
        QString::from(
            &tasks_json(&self.vault, &query.to_string(), &list.to_string(), all).to_string(),
        )
    }

    pub fn lists(&self) -> QString {
        QString::from(&lists_json(&self.vault).to_string())
    }

    pub fn new_list(self: Pin<&mut Self>, folder: &QString, name: &QString) -> QString {
        let result = self.vault.new_list(&folder.to_string(), &name.to_string());
        self.changed(result)
    }

    pub fn append_task(
        mut self: Pin<&mut Self>,
        path: &QString,
        text: &QString,
        due: &QString,
    ) -> QString {
        let path = path.to_string();
        let result = if self.vault.notes().iter().any(|m| m.path == path) {
            tasks::append(&PathBuf::from(&path), &text.to_string(), &due.to_string())
        } else {
            Err("not a note of the vault".into())
        };
        self.as_mut().rust_mut().vault.scan();
        QString::from(
            result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default()
                .as_str(),
        )
    }

    pub fn toggle_task(
        mut self: Pin<&mut Self>,
        path: &QString,
        block: i32,
        text: &QString,
        done: bool,
    ) -> QString {
        let result = tasks::toggle(
            &PathBuf::from(path.to_string()),
            usize::try_from(block).unwrap_or(0),
            &text.to_string(),
            done,
            &vault::today(),
        );
        self.as_mut().rust_mut().vault.scan();
        QString::from(
            result
                .err()
                .map(|e| i18n::tr(&e).to_string())
                .unwrap_or_default()
                .as_str(),
        )
    }

    pub fn create(self: Pin<&mut Self>, folder: &QString) -> QString {
        let result = self.vault.create(&folder.to_string(), i18n::tr("Untitled"));
        self.changed(result)
    }

    pub fn daily(self: Pin<&mut Self>) -> QString {
        let (folder, template) = daily_settings();
        let result = self
            .vault
            .daily(&folder, &vault::today(), &template, &vault::clock());
        self.changed(result)
    }

    pub fn templates(&self) -> QString {
        let list: Vec<serde_json::Value> = self
            .vault
            .templates(&templates_folder())
            .into_iter()
            .map(|m| serde_json::json!({ "path": m.path, "title": m.title }))
            .collect();
        QString::from(&serde_json::Value::from(list).to_string())
    }

    pub fn templates_folder(&self) -> QString {
        QString::from(&templates_folder())
    }

    pub fn tasks_folder(&self) -> QString {
        QString::from(TASKS_FOLDER)
    }

    pub fn from_template(self: Pin<&mut Self>, source: &QString, folder: &QString) -> QString {
        let result = self.vault.from_template(
            &source.to_string(),
            &folder.to_string(),
            &vault::today(),
            &vault::clock(),
        );
        self.changed(result)
    }

    pub fn capture(self: Pin<&mut Self>, thought: &QString) -> QString {
        let result = capture_into(&self.vault, &thought.to_string());
        self.changed(result)
    }

    pub fn set_pinned(mut self: Pin<&mut Self>, path: &QString, pinned: bool) -> QString {
        let path = PathBuf::from(path.to_string());
        let result = std::fs::read_to_string(&path)
            .map_err(|e| e.to_string())
            .and_then(|t| vault::write_atomic(&path, &vault::with_pin(&t, pinned)));
        self.as_mut().rust_mut().vault.scan();
        QString::from(&result.err().unwrap_or_default())
    }

    pub fn tour(self: Pin<&mut Self>) -> QString {
        let result = write_tour(&vault_root());
        self.changed(result)
    }

    pub fn resolve(mut self: Pin<&mut Self>, target: &QString) -> QString {
        self.as_mut().rust_mut().vault.scan();
        let result = self.vault.resolve(&target.to_string());
        self.changed(result)
    }

    pub fn link_to(&self, path: &QString) -> QString {
        QString::from(&self.vault.link_to(&path.to_string()).unwrap_or_default())
    }

    pub fn rename_note(mut self: Pin<&mut Self>, path: &QString, name: &QString) -> QString {
        let (path, name) = (path.to_string(), name.to_string());
        let result = self.as_mut().rust_mut().vault.rename_note(&path, &name);
        match result {
            Ok(r) => QString::from(
                &serde_json::json!({
                    "path": r.path.to_string_lossy(),
                    "updated": r.updated,
                    "own": r.own,
                    "failed": r.failed,
                })
                .to_string(),
            ),
            Err(e) => path_answer(Err(e)),
        }
    }

    pub fn create_folder(mut self: Pin<&mut Self>, parent: &QString, name: &QString) -> QString {
        let result = self
            .vault
            .create_folder(&parent.to_string(), &name.to_string());
        self.as_mut().rust_mut().vault.scan();
        let v = match result {
            Ok(folder) => serde_json::json!({ "folder": folder }),
            Err(e) => serde_json::json!({ "error": i18n::tr(&e) }),
        };
        QString::from(&v.to_string())
    }

    pub fn move_note(self: Pin<&mut Self>, path: &QString, folder: &QString) -> QString {
        let result = self.vault.move_note(&path.to_string(), &folder.to_string());
        self.changed(result)
    }

    pub fn views(&self) -> QString {
        let list: Vec<serde_json::Value> = self
            .vault
            .views()
            .into_iter()
            .map(|(rel, name)| serde_json::json!({ "rel": rel, "name": name }))
            .collect();
        QString::from(&serde_json::Value::from(list).to_string())
    }

    pub fn table(&self, rel: &QString, query: &QString) -> QString {
        let out = match self.vault.table(&rel.to_string(), &query.to_string()) {
            Ok(t) => serde_json::to_string(&t).unwrap_or_default(),
            Err(e) => serde_json::json!({ "error": i18n::tr(&e) }).to_string(),
        };
        QString::from(&out)
    }

    pub fn view_def(&self, rel: &QString) -> QString {
        let out = match self.vault.view_def(&rel.to_string()) {
            Ok((def, editable)) => serde_json::json!({ "def": def, "editable": editable }),
            Err(e) => serde_json::json!({ "error": i18n::tr(&e) }),
        };
        QString::from(&out.to_string())
    }

    pub fn count(&self, def: &QString) -> i32 {
        let def = serde_json::from_str(&def.to_string()).unwrap_or_default();
        i32::try_from(self.vault.count(&def)).unwrap_or(i32::MAX)
    }

    pub fn properties(&self) -> QString {
        QString::from(&serde_json::to_string(&self.vault.properties()).unwrap_or_default())
    }

    pub fn save_view(
        mut self: Pin<&mut Self>,
        rel: &QString,
        name: &QString,
        def: &QString,
    ) -> QString {
        let result = serde_json::from_str(&def.to_string())
            .map_err(|e| e.to_string())
            .and_then(|def| {
                self.vault
                    .save_view(&rel.to_string(), &name.to_string(), &def)
            });
        self.as_mut().rust_mut().vault.scan();
        let v = match result {
            Ok(view) => serde_json::json!({ "view": view }),
            Err(e) => serde_json::json!({ "error": i18n::tr(&e) }),
        };
        QString::from(&v.to_string())
    }

    pub fn arrange_view(
        &self,
        rel: &QString,
        order: &QString,
        sort: &QString,
        descending: bool,
    ) -> QString {
        let order = serde_json::from_str(&order.to_string()).unwrap_or_default();
        let sort = sort.to_string();
        let sort = (!sort.is_empty()).then_some((sort, descending));
        let result = self.vault.arrange_view(&rel.to_string(), order, sort);
        error_text(result)
    }

    pub fn set_property(
        mut self: Pin<&mut Self>,
        path: &QString,
        key: &QString,
        kind: &QString,
        value: &QString,
    ) -> QString {
        let result = self.vault.set_property(
            &path.to_string(),
            &key.to_string(),
            &kind.to_string(),
            &value.to_string(),
        );
        self.as_mut().rust_mut().vault.scan();
        error_text(result)
    }

    pub fn new_in_view(self: Pin<&mut Self>, rel: &QString) -> QString {
        let result = self.vault.new_in_view(&rel.to_string());
        self.changed(result)
    }

    pub fn trashed(&self) -> QString {
        let list = trash::list(&self.vault.root);
        QString::from(&serde_json::to_string(&list).unwrap_or_else(|_| "[]".into()))
    }

    pub fn restore(self: Pin<&mut Self>, id: &QString) -> QString {
        let result = trash::restore(&self.vault.root, &id.to_string());
        self.changed(result)
    }

    pub fn delete_trashed(&self, id: &QString) -> QString {
        error_text(trash::delete(&self.vault.root, &id.to_string()))
    }

    pub fn empty_trash(&self) -> QString {
        error_text(trash::empty(&self.vault.root))
    }

    pub fn rename_folder(mut self: Pin<&mut Self>, folder: &QString, name: &QString) -> QString {
        let (folder, name) = (folder.to_string(), name.to_string());
        let v = match self.as_mut().rust_mut().vault.rename_folder(&folder, &name) {
            Ok(folder) => serde_json::json!({ "folder": folder }),
            Err(e) => serde_json::json!({ "error": i18n::tr(&e) }),
        };
        QString::from(&v.to_string())
    }

    pub fn filter_view(&self, rel: &QString, conditions: &QString) -> QString {
        let result = serde_json::from_str(&conditions.to_string())
            .map_err(|e| e.to_string())
            .and_then(|c| self.vault.filter_view(&rel.to_string(), c));
        error_text(result)
    }

    pub fn schema(&self) -> QString {
        QString::from(&serde_json::to_string(&self.vault.schema()).unwrap_or_else(|_| "{}".into()))
    }

    pub fn set_type(&self, key: &QString, kind: &QString) -> QString {
        error_text(schema::set_type(
            &self.vault.root,
            &key.to_string(),
            &kind.to_string(),
        ))
    }

    pub fn set_option(&self, key: &QString, name: &QString, color: &QString) -> QString {
        error_text(schema::set_option(
            &self.vault.root,
            &key.to_string(),
            &name.to_string(),
            &color.to_string(),
        ))
    }

    pub fn remove_option(&self, key: &QString, name: &QString) -> QString {
        error_text(schema::remove_option(
            &self.vault.root,
            &key.to_string(),
            &name.to_string(),
        ))
    }

    pub fn set_items(
        mut self: Pin<&mut Self>,
        path: &QString,
        key: &QString,
        items: &QString,
    ) -> QString {
        let result = serde_json::from_str::<Vec<String>>(&items.to_string())
            .map_err(|e| e.to_string())
            .and_then(|items| {
                self.vault
                    .set_items(&path.to_string(), &key.to_string(), &items)
            });
        self.as_mut().rust_mut().vault.scan();
        error_text(result)
    }

    pub fn trash_note(mut self: Pin<&mut Self>, path: &QString) -> QString {
        let out = Command::new("gio")
            .args(["trash", "--"])
            .arg(path.to_string())
            .output();
        self.as_mut().rust_mut().vault.scan();
        let error = match out {
            Ok(o) if o.status.success() => String::new(),
            Ok(o) => String::from_utf8_lossy(&o.stderr).trim().to_string(),
            Err(e) => e.to_string(),
        };
        QString::from(&error)
    }
}

/// The to-do lists of the vault (`type: todo`, the templates aside), by name, with their open and done tasks counted
pub fn lists_json(vault: &vault::Vault) -> serde_json::Value {
    let templates = templates_folder();
    let mut lists: Vec<&vault::Meta> = vault
        .notes()
        .iter()
        .filter(|m| m.list && (templates.is_empty() || !m.folder.eq_ignore_ascii_case(&templates)))
        .collect();
    lists.sort_by(|a, b| {
        a.title
            .to_lowercase()
            .cmp(&b.title.to_lowercase())
            .then(a.rel.cmp(&b.rel))
    });
    lists
        .into_iter()
        .map(|m| {
            let done = m.tasks.iter().filter(|t| t.done).count();
            serde_json::json!({ "path": m.path, "rel": m.rel, "title": m.title, "folder": m.folder,
                                "open": m.tasks.len() - done, "done": done })
        })
        .collect::<Vec<_>>()
        .into()
}

/// The tasks of the vault for the Tasks view and `ctl tasks`: the open ones by group (overdue, today, upcoming, no date)
/// then day, priority and note, the done ones last, the most recently done first. A search keeps the tasks whose
/// text or note name has all its words. The notes of the templates folder are left out.
pub fn tasks_json(vault: &vault::Vault, query: &str, list: &str, all: bool) -> serde_json::Value {
    let today = vault::today();
    let templates = templates_folder();
    let words: Vec<String> = query.split_whitespace().map(str::to_lowercase).collect();
    let order = |g: &str| {
        ["overdue", "today", "upcoming", "none", "done"]
            .iter()
            .position(|x| *x == g)
            .unwrap_or(5)
    };
    let mut rows: Vec<(&vault::Meta, &tasks::Task, &'static str)> = vault
        .notes()
        .iter()
        .filter(|m| templates.is_empty() || !m.folder.eq_ignore_ascii_case(&templates))
        .filter(|m| (all || m.list) && (list.is_empty() || m.path == list))
        .flat_map(|m| m.tasks.iter().map(move |t| (m, t)))
        .filter(|(m, t)| {
            let text = format!("{} {}", t.text, m.title).to_lowercase();
            words.iter().all(|w| text.contains(w.as_str()))
        })
        .map(|(m, t)| (m, t, tasks::group(t, &today)))
        .collect();
    rows.sort_by(|a, b| {
        let (ga, gb) = (order(a.2), order(b.2));
        ga.cmp(&gb).then_with(|| {
            if a.2 == "done" {
                b.1.fields.done_date.cmp(&a.1.fields.done_date)
            } else {
                tasks::when(a.1)
                    .cmp(tasks::when(b.1))
                    .then(tasks::rank(&a.1.fields.priority).cmp(&tasks::rank(&b.1.fields.priority)))
            }
            .then_with(|| a.0.title.to_lowercase().cmp(&b.0.title.to_lowercase()))
            .then(a.1.line.cmp(&b.1.line))
        })
    });
    rows.into_iter()
        .map(|(m, t, g)| {
            let mut v = serde_json::to_value(t).unwrap_or_default();
            if let Some(o) = v.as_object_mut() {
                o.insert("path".into(), m.path.clone().into());
                o.insert("rel".into(), m.rel.clone().into());
                o.insert("note".into(), m.title.clone().into());
                o.insert("group".into(), g.into());
                o.insert("list".into(), m.list.into());
            }
            v
        })
        .collect::<Vec<_>>()
        .into()
}
