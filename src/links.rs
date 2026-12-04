// What Carnet shares with the rest of Filigrane, through the commands of the other applications (docs/api.md): the people
// of Rolodex, the days and reminders of Agenda. Each is optional: without the command, the feature offers nothing.
// FILI_NOTES_CONTACT and FILI_NOTES_CAL replace the commands (tests).
use std::process::{Command, Stdio};

fn program(var: &str, name: &str) -> String {
    std::env::var(var).unwrap_or_else(|_| name.to_string())
}

fn contact() -> String {
    program("FILI_NOTES_CONTACT", "fili-contact")
}

fn calendar() -> String {
    program("FILI_NOTES_CAL", "fili-cal")
}

fn output(program: &str, args: &[&str]) -> Option<Vec<u8>> {
    Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| o.stdout)
}

fn start(program: &str, args: &[&str]) {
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
fn mention(name: &str, email: &str, phone: &str) -> String {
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

/// A reminder in Agenda at "YYYY-MM-DD HH:MM"; the error of Agenda, or that it is missing
pub fn remind(when: &str, title: &str, note: &str) -> Result<(), String> {
    let title = title.trim_start_matches(['-', ' ']);
    if title.is_empty() {
        return Err("a reminder needs a title".into());
    }
    let Ok(out) = Command::new(calendar())
        .args(["add", title, "--at", when, "--reminder", "--note", note])
        .stdin(Stdio::null())
        .output()
    else {
        return Err("Agenda is not installed".into());
    };
    if out.status.success() {
        Ok(())
    } else {
        Err(String::from_utf8_lossy(&out.stderr).trim().to_string())
    }
}

/// A selection is a thought, not a book
const SELECTION_LIMIT: usize = 20_000;

fn file_link(path: &str) -> String {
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
            address.push_str(&format!("%{b:02X}"));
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
