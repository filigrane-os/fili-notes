// What Carnet shares with the rest of Filigrane, through the commands of the other applications (docs/api.md): the people
// of Rolodex, the days and reminders of Agenda. Each is optional: without the command, the feature offers nothing.
// FILI_NOTES_CONTACT and FILI_NOTES_CAL replace the commands (tests).
use std::fmt::Write as _;
use std::process::{Command, Stdio};

pub fn program(var: &str, name: &str) -> String {
    std::env::var(var).unwrap_or_else(|_| name.to_string())
}

pub fn contact() -> String {
    program("FILI_NOTES_CONTACT", "fili-contact")
}

pub fn calendar() -> String {
    program("FILI_NOTES_CAL", "fili-cal")
}

pub fn output(program: &str, args: &[&str]) -> Option<Vec<u8>> {
    Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| o.stdout)
}

pub fn start(program: &str, args: &[&str]) {
    if let Ok(mut child) = Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    {
        std::thread::spawn(move || child.wait());
    }
}

/// The Markdown link of a person: `[@Name](mailto:…)` or `(tel:…)`, `@Name` without either
pub fn mention(name: &str, email: &str, phone: &str) -> String {
    let name: String = name
        .chars()
        .filter(|c| !matches!(c, '[' | ']') && !c.is_control())
        .collect();
    let safe = |s: &str| {
        s.replace(' ', "%20")
            .replace('(', "%28")
            .replace(')', "%29")
    };
    if !email.is_empty() {
        format!("[@{name}](mailto:{})", safe(email))
    } else if !phone.is_empty() {
        format!("[@{name}](tel:{})", phone.replace([' ', '(', ')'], ""))
    } else {
        format!("@{name}")
    }
}

/// The people of the answer of `fili-contact suggest`: [{name, hint, insert}]
fn people_of(json: &[u8]) -> Vec<serde_json::Value> {
    let rows: Vec<serde_json::Value> = serde_json::from_slice(json).unwrap_or_default();
    rows.iter()
        .filter_map(|r| {
            let first = |k: &str| r[k][0].as_str().unwrap_or("").to_string();
            let (email, phone) = (first("emails"), first("phones"));
            let name = r["name"]
                .as_str()
                .filter(|n| !n.is_empty())
                .or_else(|| r["detail"].as_str())?;
            let hint = if email.is_empty() { &phone } else { &email };
            Some(serde_json::json!({
                "name": name,
                "hint": hint,
                "insert": mention(name, &email, &phone),
            }))
        })
        .collect()
}

pub fn people(prefix: &str) -> String {
    // What starts with "-" would be read as an option
    let list = (!prefix.starts_with('-'))
        .then(|| output(&contact(), &["suggest", prefix, "--json", "--limit", "6"]))
        .flatten()
        .map(|o| people_of(&o))
        .unwrap_or_default();
    serde_json::Value::from(list).to_string()
}

/// How many people a field of type person, email or phone offers at once
const CONTACTS_LIMIT: usize = 30;

/// What a field of type person, email or phone may take from Rolodex: [{name, hint, person, photo}], `name` what the
/// field holds (the name of a person, an address, a number), `hint` whose it is (or how to reach them), `photo` the
/// path of their picture ("" none). With nothing typed, the people
/// seen lately; else the people, addresses or numbers that start like `query` (`fili-contact suggest`).
pub fn contacts(kind: &str, query: &str) -> String {
    let query = query.trim();
    // What starts with "-" would be read as an option
    let rows = if query.starts_with('-') {
        None
    } else if query.is_empty() {
        output(&contact(), &["list", "--json"])
    } else {
        let limit = CONTACTS_LIMIT.to_string();
        let mut args = vec!["suggest", query, "--json", "--limit", &limit];
        if matches!(kind, "email" | "phone") {
            args.extend(["--kind", kind]);
        }
        output(&contact(), &args)
    };
    let mut list = rows
        .map(|o| contacts_of(kind, &o, query.is_empty()))
        .unwrap_or_default();
    // A row of `suggest --kind` has no picture: the person's, from the whole book
    if list.iter().any(|c| c.get("photo").is_none()) {
        let book: Vec<serde_json::Value> = output(&contact(), &["list", "--json"])
            .and_then(|o| serde_json::from_slice(&o).ok())
            .unwrap_or_default();
        for c in list.iter_mut().filter(|c| c.get("photo").is_none()) {
            let photo = book
                .iter()
                .find(|r| r["uid"] == c["uid"])
                .and_then(|r| r["photo"].as_str())
                .filter(|p| p.starts_with('/') && std::path::Path::new(p).is_file())
                .unwrap_or("")
                .to_string();
            c["photo"] = photo.into();
        }
    }
    for c in &mut list {
        c.as_object_mut().map(|o| o.remove("uid"));
    }
    serde_json::Value::from(list).to_string()
}

/// The rows of `fili-contact list` or `suggest` as the values of a field of type `kind`; `recent`: the people seen
/// lately first (a list comes in the order of the names)
fn contacts_of(kind: &str, json: &[u8], recent: bool) -> Vec<serde_json::Value> {
    let mut rows: Vec<serde_json::Value> = serde_json::from_slice(json).unwrap_or_default();
    if recent {
        rows.sort_by_key(|r| std::cmp::Reverse(r["seen"].as_i64().unwrap_or(0)));
    }
    let text = |v: &serde_json::Value| v.as_str().unwrap_or("").trim().to_string();
    let mut out: Vec<serde_json::Value> = Vec::new();
    for r in &rows {
        let name = text(&r["name"]);
        // A row of `suggest --kind` has its address or number; a person has their lists
        let values: Vec<String> = match kind {
            "email" | "phone" => {
                let one = text(&r[kind]);
                if one.is_empty() {
                    let list = if kind == "email" { "emails" } else { "phones" };
                    r[list]
                        .as_array()
                        .map(|a| a.iter().map(text).collect())
                        .unwrap_or_default()
                } else {
                    vec![one]
                }
            }
            // A person known by a number only is not named
            _ if name.chars().any(char::is_alphabetic) => vec![name.clone()],
            _ => Vec::new(),
        };
        for value in values.into_iter().filter(|v| !v.is_empty()) {
            if out.iter().any(|o| o["name"] == value.as_str()) {
                continue;
            }
            let hint = match kind {
                "email" | "phone" if name != value => name.clone(),
                "email" | "phone" => String::new(),
                _ => {
                    let first = |k: &str| r[k][0].as_str().unwrap_or("").to_string();
                    let email = first("emails");
                    if email.is_empty() {
                        first("phones")
                    } else {
                        email
                    }
                }
            };
            // `person` the name of whom it is, for the initial of a missing picture; `photo` absent: not given here
            let mut entry =
                serde_json::json!({ "name": value, "hint": hint, "person": name, "uid": r["uid"] });
            if let Some(photo) = r["photo"].as_str() {
                let found = photo.starts_with('/') && std::path::Path::new(photo).is_file();
                entry["photo"] = if found { photo } else { "" }.into();
            }
            out.push(entry);
        }
        if out.len() >= CONTACTS_LIMIT {
            out.truncate(CONTACTS_LIMIT);
            break;
        }
    }
    out
}

/// A mention clicked: the person in Rolodex, else the address in whatever handles it
pub fn open_person(link: &str) {
    let value = link
        .split_once(':')
        .map_or(link, |(_, v)| v)
        .replace("%20", " ");
    let uid = output(&contact(), &["lookup", &value, "--json"])
        .and_then(|o| serde_json::from_slice::<serde_json::Value>(&o).ok())
        .and_then(|v| v["uid"].as_str().map(str::to_string));
    match uid {
        Some(uid) => start(&contact(), &["--show", &uid]),
        None => start("xdg-open", &[link]),
    }
}

/// A day clicked ("2026-12-03"): Agenda on it
pub fn open_day(day: &str) {
    start(&calendar(), &["--goto", day]);
}

/// A reminder in Agenda at "YYYY-MM-DD HH:MM", made from the note at `path` (absolute, "" none); the error of Agenda, or that
/// it is missing
pub fn remind(when: &str, title: &str, note: &str, path: &str) -> Result<(), String> {
    let title = title.trim_start_matches(['-', ' ']);
    if title.is_empty() {
        return Err("a reminder needs a title".into());
    }
    run_cal_from(
        &["add", title, "--at", when, "--reminder", "--note", note],
        path,
    )
    .map(|_| ())
}

/// The uid of the person of Rolodex who has this e-mail or phone number, "" when nobody (or no Rolodex)
pub fn contact_of(value: &str) -> String {
    if value.starts_with('-') {
        return String::new();
    }
    output(&contact(), &["lookup", value, "--json"])
        .and_then(|o| serde_json::from_slice::<serde_json::Value>(&o).ok())
        .and_then(|v| v["uid"].as_str().map(str::to_string))
        .unwrap_or_default()
}

/// A name for a person known by an address only: "jean.dupont@x.org" is "Jean Dupont"; a number is its own name
fn name_of(kind: &str, value: &str) -> String {
    if kind != "email" {
        return value.to_string();
    }
    let local = value.split('@').next().unwrap_or(value);
    local
        .split(['.', '_', '-', '+'])
        .filter(|w| !w.is_empty())
        .map(|w| {
            let mut c = w.chars();
            c.next()
                .map(|f| f.to_uppercase().collect::<String>() + c.as_str())
                .unwrap_or_default()
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// The uid of the person of Rolodex named `name` ("" when nobody has exactly this name, or no Rolodex)
pub fn person_of(name: &str) -> String {
    let name = name.trim();
    if name.is_empty() || name.starts_with('-') {
        return String::new();
    }
    output(&contact(), &["show", name, "--json"])
        .and_then(|o| serde_json::from_slice::<serde_json::Value>(&o).ok())
        // `show` finds by a search: only the person of this very name
        .filter(|v| {
            v["name"]
                .as_str()
                .is_some_and(|n| n.trim().to_lowercase() == name.to_lowercase())
        })
        .and_then(|v| v["uid"].as_str().map(str::to_string))
        .unwrap_or_default()
}

/// A person made of an e-mail address ("email") or a phone number ("phone"), then shown in Rolodex to be completed
pub fn create_contact(kind: &str, value: &str) -> Result<(), String> {
    let (value, name) = (value.trim(), name_of(kind, value.trim()));
    if value.is_empty() || value.starts_with('-') || name.starts_with('-') {
        return Err("a contact needs an address or a number".into());
    }
    // A person is made of a name only
    let mut args = vec!["add", name.as_str()];
    match kind {
        "email" => args.extend(["--email", value]),
        "phone" => args.extend(["--phone", value]),
        _ => {}
    }
    let Ok(out) = Command::new(contact())
        .args(&args)
        .stdin(Stdio::null())
        .output()
    else {
        return Err("Rolodex is not installed".into());
    };
    if !out.status.success() {
        return Err(String::from_utf8_lossy(&out.stderr).trim().to_string());
    }
    open_contact(&contact_of(value));
    Ok(())
}

pub fn open_contact(uid: &str) {
    if !uid.is_empty() {
        start(&contact(), &["--show", uid]);
    }
}

/// The calendar of the dates of the properties
const CALENDAR: &str = "Carnet";

fn run_cal(args: &[&str]) -> Result<String, String> {
    let Ok(out) = Command::new(calendar())
        .args(args)
        .stdin(Stdio::null())
        .output()
    else {
        return Err("Agenda is not installed".into());
    };
    if out.status.success() {
        Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
    } else {
        Err(String::from_utf8_lossy(&out.stderr).trim().to_string())
    }
}

/// The event source of an event made from a note (the contract "Event source" of the Filigrane API): Agenda shows an "Open in
/// Carnet" button that gives the path to the desktop entry of Carnet, `fili-notes %f`
fn source_of(path: &str) -> Option<String> {
    (path.starts_with('/') && !path.chars().any(char::is_control))
        .then(|| format!("fili-notes:{path}"))
}

/// `fili-cal ARGS --source fili-notes:PATH`; an Agenda older than `--source` is asked again without it
fn run_cal_from(args: &[&str], path: &str) -> Result<String, String> {
    let Some(source) = source_of(path) else {
        return run_cal(args);
    };
    let mut with = args.to_vec();
    with.extend(["--source", &source]);
    match run_cal(&with) {
        Err(e) if e.contains("unknown option: --source") => run_cal(args),
        other => other,
    }
}

fn add_event(title: &str, when: &str, end: &str, marker: &str, path: &str) -> Result<(), String> {
    let mut args = vec![
        "add",
        title,
        "--at",
        when,
        "--calendar",
        CALENDAR,
        "--note",
        marker,
    ];
    if !end.is_empty() {
        args.extend(["--end", end]);
    }
    run_cal_from(&args, path).map(|_| ())
}

/// The event of a date of a property, in the calendar "Carnet" of Agenda: made when the date is new, moved when it
/// changes, removed when it is erased. The event says in its note which note and property it comes from.
/// `when` is "YYYY-MM-DD" or "YYYY-MM-DD HH:MM" (or with a T), "" none.
pub fn sync_date(note: &str, vault: &str, key: &str, when: &str) -> Result<(), String> {
    let rel = note
        .strip_prefix(vault)
        .unwrap_or(note)
        .trim_start_matches('/');
    let marker = format!("carnet:{rel}#{key}");
    let stem = std::path::Path::new(rel)
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or(rel);
    let title = format!("{}: {key}", stem.trim_start_matches(['-', ' ']));
    // "start → end", each "YYYY-MM-DD" or "YYYY-MM-DD HH:MM"
    let (when, end) = match when.split_once('→') {
        Some((a, b)) => (a.trim().replace('T', " "), b.trim().replace('T', " ")),
        None => (when.trim().replace('T', " "), String::new()),
    };
    // The calendar is made the first time
    if run_cal(&["calendar", "list"]).is_ok_and(|l| !l.lines().any(|n| n.contains(CALENDAR))) {
        run_cal(&["calendar", "add", CALENDAR])?;
    }
    let listed = run_cal(&[
        "list",
        "--calendar",
        CALENDAR,
        "--json",
        "--from",
        "1990-01-01",
        "--to",
        "2200-01-01",
    ])
    .unwrap_or_default();
    let rows: Vec<serde_json::Value> = serde_json::from_str(&listed).unwrap_or_default();
    let known = rows
        .iter()
        .find(|r| r["note"].as_str() == Some(&marker))
        .and_then(|r| r["id"].as_str().map(str::to_string));
    match (known, when.is_empty()) {
        (Some(id), true) => run_cal(&["rm", &id]).map(|_| ()),
        // Moved: made again, so that an end that is gone does not stay
        (Some(id), false) => {
            run_cal(&["rm", &id])?;
            add_event(&title, &when, &end, &marker, note)
        }
        (None, true) => Ok(()),
        (None, false) => add_event(&title, &when, &end, &marker, note),
    }
}

/// A selection is a thought, not a book
const SELECTION_LIMIT: usize = 20_000;

pub fn file_link(path: &str) -> String {
    let name: String = path
        .trim_end_matches('/')
        .rsplit('/')
        .next()
        .unwrap_or(path)
        .chars()
        .filter(|c| !matches!(c, '[' | ']') && !c.is_control())
        .collect();
    let mut address = String::from("file://");
    for b in path.bytes() {
        if b.is_ascii_alphanumeric() || b"/-._~".contains(&b) {
            address.push(b as char);
        } else {
            let _ = write!(address, "%{b:02X}");
        }
    }
    format!("[{name}]({address})")
}

/// What "Add to Note" proposes: the files chosen in the application, else the text selected, then where it comes from.
/// `context`: the answer of `fili-context`. Empty when nothing is selected.
pub fn note_of(selected_text: &str, context: &serde_json::Value) -> String {
    let files: Vec<String> = context["selection"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|v| v.as_str())
        .filter(|p| p.starts_with('/'))
        .map(file_link)
        .collect();
    let body = if files.is_empty() {
        selected_text.trim().chars().take(SELECTION_LIMIT).collect()
    } else {
        files.join("\n")
    };
    if body.is_empty() {
        return body;
    }
    let one_line = |v: &serde_json::Value| {
        v.as_str()
            .map(|s| s.split_whitespace().collect::<Vec<_>>().join(" "))
            .filter(|s| !s.is_empty())
    };
    let app = one_line(&context["app"]).or_else(|| one_line(&context["window"]["app_id"]));
    let title = one_line(&context["window"]["title"]);
    let from: Vec<String> = [app, title].into_iter().flatten().collect();
    if from.is_empty() {
        body
    } else {
        format!("{body}\n— {}", from.join(": "))
    }
}

/// The selection of the focused application, asked before the capture window takes the focus
pub fn selection() -> String {
    let context = output(&program("FILI_NOTES_CONTEXT", "fili-context"), &[])
        .and_then(|o| serde_json::from_slice(&o).ok())
        .unwrap_or_default();
    let text = output(
        &program("FILI_NOTES_PASTE", "wl-paste"),
        &["--primary", "--no-newline", "--type", "text/plain"],
    )
    .map(|o| String::from_utf8_lossy(&o).into_owned())
    .unwrap_or_default();
    note_of(&text, &context)
}

#[cfg(test)]
mod tests {
    /// A fake Agenda that writes its arguments, one per line, and refuses `--source` when `old` (an Agenda before it)
    fn fake_cal(dir: &std::path::Path, old: bool) -> std::path::PathBuf {
        let script = dir.join("fili-cal");
        let refuse = if old {
            "case \"$*\" in *--source*) echo 'fili-cal: unknown option: --source' >&2; exit 1;; esac\n"
        } else {
            ""
        };
        std::fs::write(
            &script,
            format!(
                "#!/bin/sh\n{refuse}case \"$1\" in calendar) echo 'carnet\tCarnet\t#000';; list) echo '[]';; esac\nprintf '%s\\n' \"$@\" >> '{}'\n",
                dir.join("args").display()
            ),
        )
        .unwrap();
        std::fs::set_permissions(&script, std::os::unix::fs::PermissionsExt::from_mode(0o755))
            .unwrap();
        script
    }

    #[test]
    fn events_made_from_a_note_say_which_note_for_agenda() {
        static LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());
        let _g = LOCK
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        for old in [false, true] {
            let dir = std::env::temp_dir()
                .join(format!("fili-notes-source-{}-{old}", std::process::id()));
            let _ = std::fs::remove_dir_all(&dir);
            std::fs::create_dir_all(&dir).unwrap();
            let cal = fake_cal(&dir, old);
            // The only test that sets FILI_NOTES_CAL, under its lock
            crate::sys::set_env("FILI_NOTES_CAL", Some(cal.as_ref()));
            super::sync_date("/v/Projects/Plan.md", "/v", "due", "2026-12-24").unwrap();
            super::remind(
                "2026-12-24 10:00",
                "Call",
                "Carnet: [[Plan]]",
                "/v/Projects/Plan.md",
            )
            .unwrap();
            let args = std::fs::read_to_string(dir.join("args")).unwrap();
            let adds: Vec<&str> = args.split("\nadd\n").skip(1).collect();
            assert_eq!(adds.len(), 2, "{args}");
            for add in adds {
                // a new Agenda is told the source; an old one is asked again without it
                assert_eq!(
                    add.contains("--source\nfili-notes:/v/Projects/Plan.md"),
                    !old,
                    "{add}"
                );
            }
            assert!(args.contains("carnet:Projects/Plan.md#due"));
            crate::sys::set_env("FILI_NOTES_CAL", None);
            let _ = std::fs::remove_dir_all(&dir);
        }
        assert_eq!(super::source_of("relative.md"), None);
        assert_eq!(super::source_of(""), None);
    }

    #[test]
    fn a_field_takes_the_addresses_numbers_or_names_of_the_book() {
        let list = br#"[
            {"name":"Ann","emails":["ann@example.org","a@work.org"],"phones":["+33611"],"seen":1},
            {"name":"Bob","emails":[],"phones":["+33622"],"seen":5},
            {"name":"","emails":["nobody@x.org"],"phones":[],"seen":0},
            {"name":"+33699","emails":[],"phones":["+33699"],"seen":0}
        ]"#;
        let names = |v: Vec<serde_json::Value>| {
            v.iter()
                .map(|o| {
                    format!(
                        "{}={}",
                        o["name"].as_str().unwrap(),
                        o["hint"].as_str().unwrap()
                    )
                })
                .collect::<Vec<_>>()
                .join(",")
        };
        // Seen lately first; a person with an address and a number is offered by both fields
        assert_eq!(
            names(contacts_of("email", list, true)),
            "ann@example.org=Ann,a@work.org=Ann,nobody@x.org="
        );
        assert_eq!(
            names(contacts_of("phone", list, true)),
            "+33622=Bob,+33611=Ann,+33699="
        );
        assert_eq!(
            names(contacts_of("person", list, true)),
            "Bob=+33622,Ann=ann@example.org"
        );
        // `suggest --kind` gives one row per address
        let found = br#"[{"uid":"1","name":"Ann","email":"ann@example.org"}]"#;
        assert_eq!(
            names(contacts_of("email", found, false)),
            "ann@example.org=Ann"
        );
    }

    #[test]
    fn a_contact_is_named_after_its_address() {
        assert_eq!(name_of("email", "jean.dupont@x.org"), "Jean Dupont");
        assert_eq!(name_of("email", "ana_b-c@x.org"), "Ana B C");
        assert_eq!(name_of("phone", "+33 6 12"), "+33 6 12");
    }

    use super::*;

    #[test]
    fn a_selection_says_where_it_comes_from() {
        let web = serde_json::json!({"window": {"app_id": "chrome", "title": "A  page"}});
        assert_eq!(
            note_of(" some words \n", &web),
            "some words\n— chrome: A page"
        );
        assert_eq!(note_of("  ", &web), "");
        assert_eq!(note_of("alone", &serde_json::json!({})), "alone");
        // Files chosen win over a text selected earlier somewhere else
        let casier = serde_json::json!({"app": "Casier", "selection": ["/tmp/a [1].pdf", "not a path"], "window": {}});
        assert_eq!(
            note_of("stale", &casier),
            "[a 1.pdf](file:///tmp/a%20%5B1%5D.pdf)\n— Casier"
        );
        assert_eq!(
            note_of(&"x".repeat(30_000), &serde_json::json!({})).len(),
            SELECTION_LIMIT
        );
    }

    #[test]
    fn mentions_are_plain_markdown_links() {
        let rows = br#"[{"name":"Ann [x]","emails":["a@b.c"],"phones":["+331"]},
            {"name":"","detail":"+33 6 1","emails":[],"phones":["+33 6 1"]},{"name":"Bo","emails":[],"phones":[]}]"#;
        let out: Vec<String> = people_of(rows)
            .iter()
            .map(|p| p["insert"].as_str().unwrap().to_string())
            .collect();
        assert_eq!(
            out,
            ["[@Ann x](mailto:a@b.c)", "[@+33 6 1](tel:+3361)", "@Bo"]
        );
    }
}
