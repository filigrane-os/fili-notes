//! What the card of a link shows (a person, an event, a conversation), asked from their applications, and the pictures
//! of a PDF page or of a video. All of it runs off the interface thread.
use crate::i18n::tr;
use crate::insert::messages;
use crate::links::{calendar, contact, output, program};
use serde_json::{Value, json};
use std::hash::{Hash, Hasher};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

fn text(v: &Value) -> String {
    v.as_str().unwrap_or("").trim().to_string()
}

/// A short line out of a long text
fn first_line(s: &str) -> String {
    s.lines().next().unwrap_or("").chars().take(200).collect()
}

fn month(day: &str) -> &'static str {
    match day.get(5..7).unwrap_or("") {
        "01" => tr("Jan"),
        "02" => tr("Feb"),
        "03" => tr("Mar"),
        "04" => tr("Apr"),
        "05" => tr("May"),
        "06" => tr("Jun"),
        "07" => tr("Jul"),
        "08" => tr("Aug"),
        "09" => tr("Sep"),
        "10" => tr("Oct"),
        "11" => tr("Nov"),
        "12" => tr("Dec"),
        _ => "",
    }
}

/// The day of the week of `YYYY-MM-DD` (Sakamoto's method)
fn weekday(day: &str) -> &'static str {
    let part = |r: std::ops::Range<usize>| day.get(r).and_then(|s| s.parse::<usize>().ok());
    let (Some(mut y), Some(m @ 1..=12), Some(d)) = (part(0..4), part(5..7), part(8..10)) else {
        return "";
    };
    if m < 3 {
        y -= 1;
    }
    let shift = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4];
    match (y + y / 4 - y / 100 + y / 400 + shift[m - 1] + d) % 7 {
        0 => tr("Sunday"),
        1 => tr("Monday"),
        2 => tr("Tuesday"),
        3 => tr("Wednesday"),
        4 => tr("Thursday"),
        5 => tr("Friday"),
        _ => tr("Saturday"),
    }
}

fn event_of(listed: &[u8], day: &str, id: &str) -> Option<Value> {
    let all: Vec<Value> = serde_json::from_slice(listed).ok()?;
    let e = all.iter().find(|e| e["id"].as_str() == Some(id))?;
    let time = |v: &Value| v.as_str().and_then(|s| s.get(11..16)).map(str::to_string);
    let when = match (time(&e["start"]), time(&e["end"])) {
        _ if e["all_day"].as_bool() == Some(true) => tr("All day").to_string(),
        (Some(a), Some(b)) => format!("{a} – {b}"),
        (Some(a), None) => a,
        _ => String::new(),
    };
    let mut lines: Vec<String> = Vec::new();
    for line in [text(&e["place"]), first_line(&text(&e["note"]))] {
        if !line.is_empty() {
            lines.push(line);
        }
    }
    let date = format!(
        "{} {} {} {}",
        weekday(day),
        day.get(8..10).unwrap_or("").trim_start_matches('0'),
        month(day),
        day.get(0..4).unwrap_or("")
    );
    let subtitle = if when.is_empty() {
        date
    } else {
        format!("{date} · {when}")
    };
    Some(json!({
        "title": text(&e["title"]),
        "subtitle": subtitle,
        "lines": lines,
        "day": day.get(8..10).unwrap_or("").trim_start_matches('0'),
        "month": month(day),
        "icon": "calendar",
    }))
}

fn person_of(found: &[u8]) -> Option<Value> {
    let p: Value = serde_json::from_slice(found).ok()?;
    let name = text(&p["name"]);
    if name.is_empty() {
        return None;
    }
    let list = |key: &str| -> Vec<String> {
        p[key]
            .as_array()
            .into_iter()
            .flatten()
            .map(text)
            .filter(|s| !s.is_empty())
            .take(2)
            .collect()
    };
    let mut lines = list("emails");
    lines.extend(list("phones"));
    lines.extend([first_line(&text(&p["address"])), text(&p["birthday"])]);
    lines.retain(|l| !l.is_empty());
    let org = text(&p["org"]);
    Some(json!({
        "title": name,
        "subtitle": if org.is_empty() { text(&p["detail"]) } else { org },
        "lines": lines,
        "picture": text(&p["photo"]),
        "icon": "user",
    }))
}

fn conversation_of(chats: &[u8], id: &str) -> Option<Value> {
    let all: Vec<Value> = serde_json::from_slice(chats).ok()?;
    let c = all
        .iter()
        .find(|c| c["id"].as_i64().map(|n| n.to_string()).as_deref() == Some(id))?;
    let unread = c["unread"].as_i64().unwrap_or(0);
    Some(json!({
        "title": text(&c["title"]),
        "subtitle": if text(&c["kind"]) == "group" { tr("Group conversation") } else { tr("Conversation") },
        "lines": if unread > 0 { vec![format!("{} {unread}", tr("Unread:"))] } else { Vec::new() },
        "icon": "chat",
    }))
}

/// `%40` and the like of a link
fn decoded(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        let hex = (b[i] == b'%')
            .then(|| s.get(i + 1..i + 3))
            .flatten()
            .and_then(|h| u8::from_str_radix(h, 16).ok());
        out.push(hex.unwrap_or(b[i]));
        i += if hex.is_some() { 3 } else { 1 };
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// The card of a link, `null` when the application does not know it
pub fn card(target: &str) -> Value {
    let found = if let Some(rest) = target.strip_prefix("agenda:") {
        let (day, id) = rest.split_once('#').unwrap_or((rest, ""));
        let id = decoded(id);
        crate::insert::is_day(day)
            .then(|| {
                output(
                    &calendar(),
                    &["list", "--json", "--from", day, "--days", "1"],
                )
            })
            .flatten()
            .and_then(|o| event_of(&o, day, &id))
    } else if let Some(id) = target.strip_prefix("conversation:") {
        let card = id
            .bytes()
            .all(|b| b.is_ascii_digit())
            .then(|| output(&messages(), &["--json", "chats"]))
            .flatten()
            .and_then(|o| conversation_of(&o, id));
        card.map(|mut c| {
            if let Some(file) = output(&messages(), &["avatar", id]) {
                let file = String::from_utf8_lossy(&file).trim().to_string();
                if Path::new(&file).is_file() {
                    c["picture"] = json!(file);
                }
            }
            c
        })
    } else {
        target
            .strip_prefix("mailto:")
            .or_else(|| target.strip_prefix("tel:"))
            .map(decoded)
            .filter(|who| !who.is_empty() && !who.starts_with('-'))
            .and_then(|who| output(&contact(), &["lookup", &who, "--json"]))
            .and_then(|o| person_of(&o))
    };
    found.unwrap_or(Value::Null)
}

fn thumbs() -> Option<PathBuf> {
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))?;
    Some(cache.join("filigrane/thumbs"))
}

fn run(mut command: Command) -> bool {
    command
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success())
}

/// A picture of page `page` of a PDF, or of a video, kept in the cache (named after the file, its date and its size)
pub fn preview(path: &Path, page: u32) -> Option<PathBuf> {
    let meta = path.metadata().ok()?;
    let mut h = std::collections::hash_map::DefaultHasher::new();
    (path, meta.len(), meta.modified().ok()?, page).hash(&mut h);
    let dir = thumbs()?;
    std::fs::create_dir_all(&dir).ok()?;
    let picture = dir.join(format!("notes-{:016x}.png", h.finish()));
    if picture.is_file() {
        return Some(picture);
    }
    let pdf = path
        .extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("pdf"));
    let made = if pdf {
        let page = page.max(1).to_string();
        let mut c = Command::new(program("FILI_NOTES_PDFTOPPM", "pdftoppm"));
        c.args([
            "-png",
            "-singlefile",
            "-scale-to",
            "900",
            "-f",
            &page,
            "-l",
            &page,
            "--",
        ])
        .arg(path)
        .arg(picture.with_extension(""));
        run(c)
    } else {
        // A little way in: the first picture of a video is often black
        ["10%", "0"].iter().any(|start| {
            let mut c = Command::new(program("FILI_NOTES_MPV", "mpv"));
            c.args([
                "--no-config",
                "--load-scripts=no",
                "--ytdl=no",
                "--access-references=no",
                "--no-audio",
                "--frames=1",
                "--vf=scale=640:-2",
                "--of=image2",
                "--ovc=png",
            ])
            .arg(format!("--start={start}"))
            .arg(format!("--o={}", picture.display()))
            .arg("--")
            .arg(path);
            run(c) && picture.is_file()
        })
    };
    (made && picture.is_file()).then_some(picture)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn weekdays() {
        assert_eq!(weekday("2026-12-09"), tr("Wednesday"));
        assert_eq!(weekday("2028-02-29"), tr("Tuesday"));
        assert_eq!(weekday("nope"), "");
    }

    #[test]
    fn the_card_of_an_event() {
        let listed = br#"[{"id":"a b","title":"Review","start":"2026-12-09T10:00:00","end":"2026-12-09T11:00:00",
            "all_day":false,"place":"Room 2","note":"Bring figures\nmore"}]"#;
        let card = event_of(listed, "2026-12-09", "a b").unwrap();
        assert_eq!(card["subtitle"], "Wednesday 9 Dec 2026 · 10:00 – 11:00");
        assert_eq!(card["day"], "9");
        assert_eq!(card["lines"], json!(["Room 2", "Bring figures"]));
        assert!(event_of(listed, "2026-12-09", "other").is_none());
    }

    #[test]
    fn the_card_of_a_person_and_of_a_conversation() {
        let p = br#"{"name":"Ann","org":"Acme","emails":["ann@example.org"],"phones":[],"photo":"","address":"","birthday":""}"#;
        let card = person_of(p).unwrap();
        assert_eq!(card["subtitle"], "Acme");
        assert_eq!(card["lines"], json!(["ann@example.org"]));
        assert!(person_of(b"null").is_none());
        let chats = br#"[{"id":7,"title":"Team","kind":"group","unread":2}]"#;
        assert_eq!(conversation_of(chats, "7").unwrap()["title"], "Team");
        assert!(conversation_of(chats, "8").is_none());
        assert_eq!(decoded("a%20b%zz"), "a b%zz");
    }
}
