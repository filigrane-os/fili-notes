// What the editor offers to insert from the rest of Filigrane: rows {group, label, hint, insert} for the events of
// Agenda, the people of Rolodex, the conversations of Conversations and the files of the vault. Each source is optional:
// without its command it gives nothing. These run commands: never on the thread of the interface.
// FILI_NOTES_CONTACT, _CAL, _IM, _PREVIEW and _OPEN replace the commands (tests).
use serde_json::{Value, json};
use std::fmt::Write as _;
use std::path::Path;

use crate::{
    attach,
    i18n::tr,
    links::{calendar, contact, mention, output, program, start},
};

const LIMIT: usize = 12;
/// In "@", where the sources share the menu
const FEW: usize = 5;

pub fn messages() -> String {
    program("FILI_NOTES_IM", "fili-im")
}

fn installed(program: &str) -> bool {
    if program.contains('/') {
        return Path::new(program).is_file();
    }
    std::env::var_os("PATH")
        .is_some_and(|p| std::env::split_paths(&p).any(|d| d.join(program).is_file()))
}

/// The entries of the "/" menu: [{id, label, hint, pick}]
pub fn entries() -> Value {
    let mut out: Vec<Value> = [
        ("image", tr("Image")),
        ("audio", tr("Audio")),
        ("video", tr("Video")),
        ("file", tr("File")),
        ("pdf", tr("PDF")),
    ]
    .into_iter()
    .map(|(id, label)| json!({ "id": id, "label": label, "pick": false }))
    .collect();
    for (id, label, command) in [
        ("event", tr("Event"), calendar()),
        ("contact", tr("Contact"), contact()),
        ("conversation", tr("Conversation"), messages()),
    ] {
        if installed(&command) {
            out.push(json!({ "id": id, "label": label, "pick": true }));
        }
    }
    // A task with a due date, chosen on a calendar (the window does it)
    out.push(
        json!({ "id": "due", "label": tr("Due Date"), "hint": "Ctrl+Shift+T", "pick": false }),
    );
    out.into()
}

fn row(group: &str, label: &str, hint: &str, insert: String) -> Value {
    let mut row = json!({ "group": group, "label": label, "hint": hint });
    // Moved in: json! would copy the text
    row["insert"] = Value::String(insert);
    row
}

fn title_of(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '[' => '(',
            ']' => ')',
            c if c.is_control() => ' ',
            c => c,
        })
        .collect::<String>()
        .trim()
        .to_string()
}

fn escaped(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~@".contains(&b) {
            out.push(b as char);
        } else {
            let _ = write!(out, "%{b:02X}");
        }
    }
    out
}

pub fn is_day(s: &str) -> bool {
    s.len() == 10
        && s.bytes().enumerate().all(|(i, b)| {
            if i == 4 || i == 7 {
                b == b'-'
            } else {
                b.is_ascii_digit()
            }
        })
}

/// The events of `fili-cal list --json` that hold the query; `today`: the coming ones first, then the past, latest first
fn events_of(json: &[u8], query: &str, today: &str, limit: usize) -> Vec<Value> {
    let all: Vec<Value> = serde_json::from_slice(json).unwrap_or_default();
    let query = query.to_lowercase();
    let day = |e: &Value| {
        e["start"]
            .as_str()
            .and_then(|s| s.get(..10))
            .map(str::to_string)
    };
    let found = all.iter().filter(|e| {
        day(e).is_some_and(|d| is_day(&d))
            && e["title"]
                .as_str()
                .is_some_and(|t| t.to_lowercase().contains(&query))
    });
    let (mut past, mut coming): (Vec<&Value>, Vec<&Value>) =
        found.partition(|e| day(e).unwrap_or_default().as_str() < today);
    coming.sort_by_key(|e| e["start"].as_str().unwrap_or("").to_string());
    past.sort_by_key(|e| e["start"].as_str().unwrap_or("").to_string());
    past.reverse();
    let group = tr("Events");
    coming
        .into_iter()
        .chain(past)
        .take(limit)
        .map(|e| {
            let title = title_of(e["title"].as_str().unwrap_or(""));
            let day = day(e).unwrap_or_default();
            let time = e["start"]
                .as_str()
                .and_then(|s| s.get(11..16))
                .unwrap_or("");
            let hint = if e["all_day"].as_bool() == Some(true) || time.is_empty() {
                day.clone()
            } else {
                format!("{day} {time}")
            };
            let id = escaped(e["id"].as_str().unwrap_or(""));
            row(
                group,
                &title,
                &hint,
                format!("[{title}, {day}](agenda:{day}#{id})"),
            )
        })
        .collect()
}

fn events(query: &str, limit: usize) -> Vec<Value> {
    let from = crate::vault::day_after(-30);
    output(
        &calendar(),
        &["list", "--json", "--from", &from, "--days", "210"],
    )
    .map(|o| events_of(&o, query, &crate::vault::today(), limit))
    .unwrap_or_default()
}

fn conversations_of(json: &[u8], limit: usize) -> Vec<Value> {
    let all: Vec<Value> = serde_json::from_slice(json).unwrap_or_default();
    let group = tr("Conversations");
    all.iter()
        .filter_map(|c| {
            let id = c["id"].as_i64()?;
            let title = title_of(c["title"].as_str()?);
            (!title.is_empty())
                .then(|| row(group, &title, "", format!("[{title}](conversation:{id})")))
        })
        .take(limit)
        .collect()
}

fn conversations(query: &str, limit: usize) -> Vec<Value> {
    let count = limit.to_string();
    let find = format!("--find={query}");
    let mut args = vec!["--json", "chats", "--limit", &count];
    if !query.is_empty() {
        args.push(&find);
    }
    output(&messages(), &args)
        .map(|o| conversations_of(&o, limit))
        .unwrap_or_default()
}

/// A person gives their mention, then each address and number
fn person_rows(p: &Value) -> Vec<Value> {
    let name = title_of(p["name"].as_str().unwrap_or(""));
    if name.is_empty() {
        return Vec::new();
    }
    let list = |k: &str| -> Vec<String> {
        p[k].as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|v| v.as_str())
                    .map(title_of)
                    .filter(|v| !v.is_empty())
                    .collect()
            })
            .unwrap_or_default()
    };
    let (emails, phones) = (list("emails"), list("phones"));
    let first = |l: &[String]| l.first().cloned().unwrap_or_default();
    let mut out = vec![row(
        &name,
        &name,
        tr("Mention"),
        mention(&name, &first(&emails), &first(&phones)),
    )];
    for e in &emails {
        let link = fili_ui::markdown::insert::link(e, &format!("mailto:{e}"));
        out.push(row(&name, e, tr("E-mail"), link));
    }
    for n in &phones {
        let link = format!("[{n}](tel:{})", n.replace([' ', '(', ')'], ""));
        out.push(row(&name, n, tr("Phone"), link));
    }
    let address = p["address"]
        .as_str()
        .filter(|a| !a.trim().is_empty())
        .or_else(|| p["mine"]["address"].as_str())
        .unwrap_or("");
    let address = address
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .collect::<Vec<_>>()
        .join(", ");
    if !address.is_empty() {
        out.push(row(&name, &address, tr("Address"), address.clone()));
    }
    out
}

fn people(query: &str) -> Vec<Value> {
    // What starts with "-" would be read as an option
    if query.starts_with('-') {
        return Vec::new();
    }
    let rows = if query.is_empty() {
        output(&contact(), &["list", "--json"])
    } else {
        output(&contact(), &["suggest", query, "--json", "--limit", "6"])
    };
    let mut list: Vec<Value> = rows
        .and_then(|o| serde_json::from_slice(&o).ok())
        .unwrap_or_default();
    if query.is_empty() {
        list.sort_by_key(|r| std::cmp::Reverse(r["seen"].as_i64().unwrap_or(0)));
        list.truncate(6);
    }
    // The first ones with their whole card (the postal address is only there)
    for p in list.iter_mut().take(3) {
        let Some(uid) = p["uid"].as_str().filter(|u| !u.starts_with('-')) else {
            continue;
        };
        if let Some(card) = output(&contact(), &["show", uid, "--json"])
            .and_then(|o| serde_json::from_slice::<Value>(&o).ok())
            .filter(Value::is_object)
        {
            *p = card;
        }
    }
    list.iter().flat_map(person_rows).collect()
}

fn vault_files(root: &Path, query: &str, limit: usize) -> Vec<Value> {
    let query = query.to_lowercase();
    let group = tr("Files");
    let name = |p: &Path| {
        p.file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .into_owned()
    };
    attach::files(root)
        .iter()
        .filter(|p| name(p).to_lowercase().contains(&query))
        .take(limit)
        .map(|p| {
            let folder = p
                .parent()
                .and_then(|d| d.strip_prefix(root).ok())
                .map(|d| d.to_string_lossy().into_owned())
                .unwrap_or_default();
            row(group, &name(p), &folder, attach::link_of(root, p))
        })
        .collect()
}

/// The rows of a source: "@" (events, conversations, files), "event", "contact", "conversation"
pub fn rows(root: &Path, source: &str, query: &str) -> Value {
    let query = query.trim();
    match source {
        "@" if !query.is_empty() => {
            let mut out = events(query, FEW);
            out.extend(conversations(query, FEW));
            out.extend(vault_files(root, query, FEW));
            out
        }
        "event" => events(query, LIMIT),
        "contact" => people(query),
        "conversation" => conversations(query, LIMIT),
        _ => Vec::new(),
    }
    .into()
}

/// Opens a file of the vault, a PDF on its page in Épreuve
pub fn open_file(path: &str, page: u32) {
    // A desktop entry would run a command
    if path.ends_with(".desktop") {
        return;
    }
    let preview = program("FILI_NOTES_PREVIEW", "fili-preview");
    if page > 1 && installed(&preview) {
        start(&preview, &[path]);
        let page = page.to_string();
        // The window takes the order once it is there and has read the file
        std::thread::spawn(move || {
            for _ in 0..20 {
                std::thread::sleep(std::time::Duration::from_millis(300));
                if output(&preview, &["ctl", "page", &page]).is_some() {
                    break;
                }
            }
        });
        return;
    }
    // Videos in Cinema, whatever the session opens them with
    let cinema = program("FILI_NOTES_VIDEO", "fili-video");
    if fili_ui::markdown::insert::kind_of(path) == "video" && installed(&cinema) {
        start(&cinema, &[path]);
        return;
    }
    start(&program("FILI_NOTES_OPEN", "xdg-open"), &[path]);
}

/// A link of another application: `agenda:DAY#id`, `conversation:ID`. False when it is neither
pub fn open_link(target: &str) -> bool {
    if let Some(rest) = target.strip_prefix("agenda:") {
        let day = rest.split('#').next().unwrap_or("");
        if is_day(day) {
            start(&calendar(), &["--goto", day]);
        }
        return true;
    }
    if let Some(id) = target.strip_prefix("conversation:") {
        if !id.is_empty() && id.bytes().all(|b| b.is_ascii_digit()) {
            start(&messages(), &["open", id]);
        }
        return true;
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn events_coming_then_past() {
        let json =
            br#"[{"id":"a b","title":"Review [Q4]","start":"2026-12-09T10:00","all_day":false},
            {"id":"p","title":"review old","start":"2026-11-01T00:00","all_day":true},
            {"id":"x","title":"Other","start":"2026-12-08T09:00"},
            {"id":"y","title":"Review bad","start":"nope"}]"#;
        let rows = events_of(json, "review", "2026-12-07", 10);
        assert_eq!(rows.len(), 2);
        assert_eq!(
            rows[0]["insert"],
            "[Review (Q4), 2026-12-09](agenda:2026-12-09#a%20b)"
        );
        assert_eq!(rows[0]["hint"], "2026-12-09 10:00");
        assert_eq!(rows[1]["hint"], "2026-11-01");
        assert!(events_of(b"not json", "", "2026-12-07", 10).is_empty());
    }

    #[test]
    fn conversations_and_people() {
        let rows = conversations_of(br#"[{"id":7,"title":"Team"},{"title":"no id"}]"#, 10);
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0]["insert"], "[Team](conversation:7)");
        let p = json!({"name": "Ann", "emails": ["ann@example.org"], "phones": ["+33 6 11"],
            "mine": {"address": "1 Street\nTown"}});
        let rows = person_rows(&p);
        let inserts: Vec<&str> = rows.iter().filter_map(|r| r["insert"].as_str()).collect();
        assert_eq!(
            inserts,
            [
                "[@Ann](mailto:ann@example.org)",
                "[ann@example.org](mailto:ann@example.org)",
                "[+33 6 11](tel:+33611)",
                "1 Street, Town"
            ]
        );
    }

    #[test]
    fn links_of_other_applications() {
        assert!(!open_link("Some note"));
        // Handled, but nothing is run for what is not a day or a number
        assert!(open_link("conversation:--help"));
        assert!(open_link("agenda:--help"));
    }
}
