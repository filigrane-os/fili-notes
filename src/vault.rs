// The vault: a folder of Markdown notes, as Obsidian sees it. Every `.md` file below it is a note (dot folders such as
// `.obsidian` and `.trash` are left out, links to folders are not followed). Only what the window lists is kept in memory
// (title, folder, date, tags, links, excerpt); a file is read again only when its date or size changed, and a search reads
// the files on demand: no index, no database.
pub use fili_ui::markdown::write_atomic;
use std::collections::{BTreeMap, HashMap};
use std::fmt::Write as _;
use std::path::{Component, Path, PathBuf};
use std::time::UNIX_EPOCH;

use fili_ui::markdown::{props, spans};
use serde::Serialize;

use crate::{schema, tasks, views};

#[derive(Clone, Debug, Default, Serialize, PartialEq)]
pub struct Meta {
    pub path: String,
    /// Path in the vault, with "/"
    pub rel: String,
    /// File name without ".md": the name a `[[link]]` uses
    pub title: String,
    /// Folder in the vault, "" at its root
    pub folder: String,
    /// Seconds since 1970
    pub modified: i64,
    /// Birth time of the file (seconds since 1970); the modification time where the file system has none
    pub created: i64,
    pub tags: Vec<String>,
    pub links: Vec<String>,
    pub excerpt: String,
    /// `pinned: true` in the front matter: at the top of every list
    pub pinned: bool,
    /// `type: todo` in the front matter: a to-do list, opened in the list view (TodoList.qml)
    pub list: bool,
    /// The properties of the front matter, for the views
    #[serde(skip)]
    props: Vec<props::Prop>,
    /// Its to-do items (tasks.rs)
    #[serde(skip)]
    pub tasks: Vec<tasks::Task>,
    #[serde(skip)]
    size: u64,
    #[serde(skip)]
    nanos: u128,
}

#[derive(Serialize)]
pub struct Value {
    pub text: String,
    /// The values of a list
    pub items: Vec<String>,
    /// "text", "date", "list", "check" or "raw"
    pub kind: String,
}

#[derive(Serialize)]
pub struct Row {
    pub path: String,
    pub title: String,
    pub values: BTreeMap<String, Value>,
}

// Independent switches of a table view, not a state machine
#[allow(clippy::struct_excessive_bools)]
#[derive(Serialize)]
pub struct Table {
    pub columns: Vec<String>,
    /// The columns were chosen: otherwise every property shows, those added later too
    pub ordered: bool,
    /// The kind of each property
    pub kinds: BTreeMap<String, String>,
    pub rows: Vec<Row>,
    /// The column sorted by ("" none)
    pub sort: String,
    pub descending: bool,
    /// The view asks for something that is not applied
    pub partial: bool,
    /// Its filters, columns and sort may be changed here
    pub editable: bool,
    /// The conditions on the properties, those of the bar above the table
    pub conditions: Vec<views::Cond>,
}

/// A property as the whole vault knows it
#[derive(Debug, Serialize)]
pub struct Described {
    /// The type chosen, "" none
    #[serde(rename = "type")]
    pub chosen: String,
    /// How most notes write it
    pub kind: String,
    /// The options kept, then the values in use
    pub options: Vec<schema::Choice>,
}

#[derive(Default)]
pub struct Vault {
    pub root: PathBuf,
    notes: Vec<Meta>,
    /// Every folder, the empty ones too (relative, with "/")
    dirs: Vec<String>,
    /// The views: the `.base` files (relative)
    bases: Vec<String>,
}

/// `~/x` and `$HOME/x` as paths of the user
pub fn expand(path: &str) -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_default();
    match path
        .strip_prefix("~/")
        .or_else(|| path.strip_prefix("$HOME/"))
    {
        Some(rest) => PathBuf::from(home).join(rest),
        None if path == "~" => PathBuf::from(home),
        None => PathBuf::from(path),
    }
}

fn is_tag_char(c: char) -> bool {
    c.is_alphanumeric() || matches!(c, '_' | '-' | '/')
}

fn push_tag(tags: &mut Vec<String>, raw: &str) {
    let t = raw
        .trim()
        .trim_matches(['"', '\''])
        .trim_start_matches('#')
        .trim_end_matches('/');
    if t.is_empty() || !t.chars().all(is_tag_char) || t.chars().all(|c| c.is_ascii_digit()) {
        return;
    }
    if !tags.iter().any(|x| x.eq_ignore_ascii_case(t)) {
        tags.push(t.to_string());
    }
}

/// The lines of the front matter and the rest of the note
fn split_front(text: &str) -> (Vec<&str>, Vec<&str>) {
    let lines: Vec<&str> = text.lines().collect();
    if lines.first() == Some(&"---")
        && let Some(end) = lines
            .iter()
            .skip(1)
            .position(|l| *l == "---" || *l == "...")
    {
        return (lines[1..=end].to_vec(), lines[end + 2..].to_vec());
    }
    (Vec::new(), lines)
}

/// The note `text` with the property `key` set to `value`, the front matter and the property made when missing
fn with_property(text: &str, key: &str, kind: &str, value: &str) -> Result<String, String> {
    if text.contains('\r') {
        return Err("lines ending the Windows way: change it in the note".into());
    }
    // The front matter, and what follows its closing line
    let (front, rest) = match text.strip_prefix("---\n") {
        Some(body) => {
            let mut at = 0;
            let mut found = None;
            for line in body.split_inclusive('\n') {
                if matches!(line.trim_end_matches('\n'), "---" | "...") {
                    found = Some((&body[..at], &body[at..]));
                    break;
                }
                at += line.len();
            }
            match found {
                Some((front, rest)) => (front.strip_suffix('\n').unwrap_or(front), Some(rest)),
                None => ("", None),
            }
        }
        None => ("", None),
    };
    let mut front = front.to_string();
    let find = |front: &str| props::read(front).iter().position(|p| p.key == key);
    let at = if let Some(at) = find(&front) {
        at
    } else {
        if !front.is_empty() {
            front.push('\n');
        }
        let _ = write!(front, "{key}:");
        find(&front).ok_or("not a name for a property")?
    };
    let change = match kind {
        "list" => props::Edit::Items(
            at,
            value
                .split(',')
                .map(|x| x.trim().to_string())
                .filter(|x| !x.is_empty())
                .collect(),
        ),
        "check" => props::Edit::Check(at, value == "true"),
        // A value chosen stays text, whatever it looks like
        "option" => props::Edit::Text(at, value.to_string()),
        "raw" => return Err("this value is changed in the note".into()),
        _ => props::Edit::Value(at, value.to_string()),
    };
    let front = props::edit(&front, &change);
    Ok(match rest {
        Some(rest) => format!("---\n{front}\n{rest}"),
        None if text.is_empty() => format!("---\n{front}\n---\n"),
        None => format!("---\n{front}\n---\n\n{text}"),
    })
}

/// The note `text` with the items of the list `key`, which it already has
fn with_items(text: &str, key: &str, items: &[String]) -> Result<String, String> {
    let body = text
        .strip_prefix("---\n")
        .ok_or("not a name for a property")?;
    let mut at = 0;
    for line in body.split_inclusive('\n') {
        if matches!(line.trim_end_matches('\n'), "---" | "...") {
            let front = body[..at].strip_suffix('\n').unwrap_or(&body[..at]);
            let i = props::read(front)
                .iter()
                .position(|p| p.key == key)
                .ok_or("not a name for a property")?;
            let front = props::edit(front, &props::Edit::Items(i, items.to_vec()));
            return Ok(format!("---\n{front}\n{}", &body[at..]));
        }
        at += line.len();
    }
    Err("not a name for a property".into())
}

/// Seconds since 1970 as "YYYY-MM-DD HH:MM", local
fn stamp(seconds: i64) -> String {
    let Some(tm) = crate::sys::local_tm(seconds) else {
        return String::new();
    };
    format!(
        "{:04}-{:02}-{:02} {:02}:{:02}",
        tm.tm_year + 1900,
        tm.tm_mon + 1,
        tm.tm_mday,
        tm.tm_hour,
        tm.tm_min
    )
}

/// `tags:` (or `tag:`) of the front matter: `[a, b]`, `a, b`, or a list of `- a` lines
fn front_tags(front: &[&str], tags: &mut Vec<String>) {
    let mut inside = false;
    for line in front {
        if inside {
            if let Some(item) = line.trim_start().strip_prefix("- ") {
                push_tag(tags, item);
                continue;
            }
            inside = false;
        }
        let Some(rest) = line
            .strip_prefix("tags:")
            .or_else(|| line.strip_prefix("tag:"))
        else {
            continue;
        };
        let rest = rest.trim().trim_start_matches('[').trim_end_matches(']');
        if rest.is_empty() {
            inside = true;
        } else {
            for t in rest.split([',', ' ']) {
                push_tag(tags, t);
            }
        }
    }
}

fn front_pinned(front: &[&str]) -> bool {
    front.iter().any(|l| {
        l.strip_prefix("pinned:")
            .is_some_and(|v| v.trim().eq_ignore_ascii_case("true"))
    })
}

/// The text with `pinned: true` put in or taken out of its front matter; the rest is left byte for byte
pub fn with_pin(text: &str, pinned: bool) -> String {
    let nl = if text.contains("\r\n") { "\r\n" } else { "\n" };
    let lines: Vec<&str> = text.split_inclusive('\n').collect();
    let bare = |l: &str| l.trim_end_matches(['\n', '\r']).to_string();
    let end = if lines.first().is_some_and(|l| bare(l) == "---") {
        lines
            .iter()
            .skip(1)
            .position(|l| matches!(bare(l).as_str(), "---" | "..."))
            .map(|i| i + 1)
    } else {
        None
    };
    let Some(end) = end else {
        return if pinned {
            format!("---{nl}pinned: true{nl}---{nl}{text}")
        } else {
            text.to_string()
        };
    };
    let mut front: Vec<String> = lines[1..end]
        .iter()
        .filter(|l| !l.starts_with("pinned:"))
        .map(std::string::ToString::to_string)
        .collect();
    if pinned {
        front.push(format!("pinned: true{nl}"));
    }
    let rest = lines[end + 1..].concat();
    if front.is_empty() {
        return rest;
    }
    format!("{}{}{}{rest}", lines[0], front.concat(), lines[end])
}

/// The text with each `[[link]]` that `of` knows renamed: `of(target)` gives the new target. The alias, the heading
/// and `![[embeds]]` stay; code is left alone. None when nothing changed.
pub fn relink_text(text: &str, of: &dyn Fn(&str) -> Option<String>) -> Option<String> {
    let mut out = String::with_capacity(text.len());
    let mut fence: Option<&str> = None;
    let mut changed = false;
    for line in text.split_inclusive('\n') {
        let t = line.trim_start();
        if let Some(f) = fence {
            if t.starts_with(f) {
                fence = None;
            }
            out.push_str(line);
            continue;
        }
        if t.starts_with("```") || t.starts_with("~~~") {
            fence = Some(&t[..3]);
            out.push_str(line);
            continue;
        }
        let mut code = false;
        let mut rest = line;
        while let Some(c) = rest.chars().next() {
            if c == '`' {
                code = !code;
            }
            if !code
                && let Some(after) = rest.strip_prefix("[[")
                && let Some(end) = after.find("]]")
            {
                let inside = &after[..end];
                let cut = inside.find(['|', '#']).unwrap_or(inside.len());
                // The `\` that escapes the `|` of a link in a table stays with what follows
                let target = inside[..cut].trim_end_matches('\\');
                out.push_str("[[");
                match of(target.trim()).filter(|new| new != target.trim()) {
                    Some(new) => {
                        changed = true;
                        out.push_str(&new);
                    }
                    None => out.push_str(target),
                }
                out.push_str(&inside[target.len()..]);
                out.push_str("]]");
                rest = &after[end + 2..];
                continue;
            }
            out.push(c);
            rest = &rest[c.len_utf8()..];
        }
    }
    changed.then_some(out)
}

/// `{{title}}`, `{{date}}` and `{{time}}` of a template (the names of Obsidian's Templates)
pub fn fill_template(text: &str, title: &str, day: &str, time: &str) -> String {
    text.replace("{{date}}", day)
        .replace("{{time}}", time)
        .replace("{{title}}", title)
}

/// The text with a thought added at its end as a list item "- 14:05 text", its other lines under it
pub fn with_capture(text: &str, time: &str, thought: &str) -> String {
    let mut lines = thought.trim().lines();
    let mut item = format!("- {time} {}\n", lines.next().unwrap_or("").trim_end());
    for l in lines {
        if !l.trim().is_empty() {
            let _ = writeln!(item, "  {}", l.trim_end());
        }
    }
    let body = text.trim_end();
    if body.is_empty() {
        return item;
    }
    // The item the last line belongs to: its other lines are indented
    let last = body
        .lines()
        .rev()
        .find(|l| !l.starts_with([' ', '\t']))
        .unwrap_or("");
    let listy = last.starts_with("- ");
    let gap = if listy { "\n" } else { "\n\n" };
    format!("{body}{gap}{item}")
}

/// The line without its inline code: neither a tag nor a link is read inside backticks
fn without_code(line: &str) -> String {
    let mut parts = line.split('`');
    let mut out = String::new();
    while let Some(text) = parts.next() {
        out.push_str(text);
        out.push(' ');
        parts.next();
    }
    out
}

fn inline_tags(line: &str, tags: &mut Vec<String>) {
    let mut prev = ' ';
    for (i, c) in line.char_indices() {
        if c == '#' && (prev.is_whitespace() || prev == '(') {
            let word: String = line[i + 1..]
                .chars()
                .take_while(|c| is_tag_char(*c))
                .collect();
            push_tag(tags, &word);
        }
        prev = c;
    }
}

/// The note a link names: without its alias, its heading and its block id
pub fn link_target(inside: &str) -> &str {
    let t = inside.split('|').next().unwrap_or("");
    let t = t.split('#').next().unwrap_or("");
    t.trim().trim_end_matches('\\')
}

fn wikilinks(line: &str, links: &mut Vec<String>) {
    let mut rest = line;
    while let Some(start) = rest.find("[[") {
        let after = &rest[start + 2..];
        let Some(end) = after.find("]]") else { break };
        let target = link_target(&after[..end]);
        if !target.is_empty() && !links.iter().any(|l| l == target) {
            links.push(target.to_string());
        }
        rest = &after[end + 2..];
    }
}

/// A line of Markdown as plain words, for the excerpt of the list
fn plain(line: &str) -> String {
    let line = spans::stripped(line);
    let mut t = line.trim_start();
    loop {
        let before = t;
        t = t.trim_start_matches(['#', '>']).trim_start();
        for mark in ["- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ "] {
            t = t.strip_prefix(mark).unwrap_or(t);
        }
        if t.starts_with("[!") {
            t = t
                .split_once(']')
                .map_or(t, |(_, r)| r.trim_start_matches(['-', '+']).trim_start());
        }
        if t == before {
            break;
        }
    }
    let mut out = String::new();
    let mut rest = t;
    // [[target|alias]] shows its alias, [text](url) its text
    while let Some(c) = rest.chars().next() {
        if let Some(after) = rest.strip_prefix("[[")
            && let Some(end) = after.find("]]")
        {
            let inside = &after[..end];
            out.push_str(inside.split_once('|').map_or(inside, |(_, a)| a));
            rest = &after[end + 2..];
            continue;
        }
        if c == '['
            && let Some(end) = rest.find("](")
            && let Some(close) = rest[end..].find(')')
        {
            out.push_str(&rest[1..end]);
            rest = &rest[end + close + 1..];
            continue;
        }
        if !matches!(c, '*' | '`' | '~') {
            out.push(c);
        }
        rest = &rest[c.len_utf8()..];
    }
    out.replace("__", "").replace("==", "")
}

const EXCERPT: usize = 160;

/// Tags, links and excerpt of the text of a note named `title`
fn scan_text(title: &str, text: &str) -> (Vec<String>, Vec<String>, String) {
    let (front, body) = split_front(text);
    let (mut tags, mut links, mut excerpt) = (Vec::new(), Vec::new(), String::new());
    front_tags(&front, &mut tags);
    for line in &front {
        wikilinks(line, &mut links);
    }
    let mut fence: Option<&str> = None;
    for line in body {
        let t = line.trim_start();
        if let Some(f) = fence {
            if t.starts_with(f) {
                fence = None;
            }
            continue;
        }
        if t.starts_with("```") || t.starts_with("~~~") {
            fence = Some(&t[..3]);
            continue;
        }
        // A line of Fili Layout (columns)
        if t.starts_with("<!-- fili:") && t.trim_end().ends_with("-->") {
            continue;
        }
        // The colour of a text (`#ff8800`) is no tag
        let bare = without_code(&spans::stripped(line));
        inline_tags(&bare, &mut tags);
        wikilinks(&bare, &mut links);
        if excerpt.chars().count() < EXCERPT {
            let words = plain(line);
            let words = words.trim();
            // The heading that repeats the name of the note says nothing more
            let repeats = excerpt.is_empty() && words.eq_ignore_ascii_case(title);
            if !words.is_empty() && !repeats && words != "---" {
                if !excerpt.is_empty() {
                    excerpt.push(' ');
                }
                excerpt.push_str(words);
            }
        }
    }
    (tags, links, excerpt.chars().take(EXCERPT).collect())
}

/// A name usable as the file of a note: no folder, not hidden, none of the characters a `[[link]]` cannot hold
pub fn clean_name(name: &str) -> Option<String> {
    let name: String = name
        .chars()
        .filter(|c| !c.is_control() && !matches!(c, '/' | '\\' | '[' | ']' | '#' | '|' | '^' | ':'))
        .collect();
    let name = name.trim().trim_start_matches('.').trim();
    let name: String = name.chars().take(120).collect();
    (!name.is_empty()).then_some(name)
}

/// A folder of the vault given as text: inside the vault, whatever it says
fn safe_rel(rel: &str) -> Option<PathBuf> {
    let p = Path::new(rel);
    p.components()
        .all(|c| matches!(c, Component::Normal(n) if !n.to_string_lossy().starts_with('.')))
        .then(|| p.to_path_buf())
}

fn free_path(dir: &Path, name: &str) -> PathBuf {
    let mut path = dir.join(format!("{name}.md"));
    let mut n = 1;
    while path.symlink_metadata().is_ok() {
        path = dir.join(format!("{name} {n}.md"));
        n += 1;
    }
    path
}

/// A new file, never over an existing one
fn create_new(path: &Path, text: &str) -> Result<(), String> {
    use std::io::Write;
    if let Some(dir) = path.parent() {
        std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    let mut f = std::fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(path)
        .map_err(|e| e.to_string())?;
    f.write_all(text.as_bytes()).map_err(|e| e.to_string())
}

impl Vault {
    pub fn new(root: PathBuf) -> Self {
        Vault {
            root,
            notes: Vec::new(),
            dirs: Vec::new(),
            bases: Vec::new(),
        }
    }

    pub fn notes(&self) -> &[Meta] {
        &self.notes
    }

    /// Reads the folder again; the notes that did not change are not read
    // Obsidian names its base files in lowercase .base
    #[allow(clippy::case_sensitive_file_extension_comparisons)]
    pub fn scan(&mut self) {
        let old: HashMap<String, Meta> = std::mem::take(&mut self.notes)
            .into_iter()
            .map(|m| (m.rel.clone(), m))
            .collect();
        let mut stack = vec![self.root.clone()];
        self.dirs.clear();
        self.bases.clear();
        while let Some(dir) = stack.pop() {
            let Ok(entries) = std::fs::read_dir(&dir) else {
                continue;
            };
            for entry in entries.flatten() {
                let name = entry.file_name().to_string_lossy().into_owned();
                if name.starts_with('.') {
                    continue;
                }
                let path = entry.path();
                let Ok(kind) = entry.file_type() else {
                    continue;
                };
                if kind.is_dir() {
                    if let Ok(rel) = path.strip_prefix(&self.root) {
                        self.dirs.push(rel.to_string_lossy().into_owned());
                    }
                    stack.push(path);
                    continue;
                }
                if name.ends_with(".base")
                    && let Ok(rel) = path.strip_prefix(&self.root)
                {
                    self.bases.push(rel.to_string_lossy().into_owned());
                }
                let Some(title) = name.strip_suffix(".md") else {
                    continue;
                };
                // A link to a note is a note, a link to a folder is not followed (loops)
                let Ok(info) = std::fs::metadata(&path) else {
                    continue;
                };
                if !info.is_file() {
                    continue;
                }
                let rel = path
                    .strip_prefix(&self.root)
                    .unwrap_or(&path)
                    .to_string_lossy()
                    .into_owned();
                let since = info
                    .modified()
                    .ok()
                    .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                    .unwrap_or_default();
                let created = info
                    .created()
                    .ok()
                    .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                    .map_or(since.as_secs().cast_signed(), |d| d.as_secs().cast_signed());
                if let Some(m) = old.get(&rel)
                    && m.size == info.len()
                    && m.nanos == since.as_nanos()
                {
                    self.notes.push(m.clone());
                    continue;
                }
                let text = std::fs::read(&path)
                    .map(|b| String::from_utf8_lossy(&b).into_owned())
                    .unwrap_or_default();
                let (tags, links, excerpt) = scan_text(title, &text);
                let front = split_front(&text).0;
                let pinned = front_pinned(&front);
                let list = tasks::is_list_front(&front.join("\n"));
                let props = props::read(&front.join("\n"));
                let tasks = tasks::of_text(&text);
                self.notes.push(Meta {
                    path: path.to_string_lossy().into_owned(),
                    folder: rel
                        .rsplit_once('/')
                        .map_or(String::new(), |(f, _)| f.to_string()),
                    rel,
                    title: title.to_string(),
                    modified: since.as_secs().cast_signed(),
                    created,
                    tags,
                    links,
                    excerpt,
                    pinned,
                    list,
                    props,
                    tasks,
                    size: info.len(),
                    nanos: since.as_nanos(),
                });
            }
        }
        self.notes
            .sort_by(|a, b| b.nanos.cmp(&a.nanos).then_with(|| a.rel.cmp(&b.rel)));
    }

    /// The notes of a filter ("" all, "folder:x" a folder and below, "tag:x" a tag and below) holding every word of the
    /// search, in their name or their text; the most recent first
    pub fn view(&self, query: &str, filter: &str) -> Vec<&Meta> {
        let words: Vec<String> = query.split_whitespace().map(str::to_lowercase).collect();
        let under = |value: &str, wanted: &str| {
            let (v, w) = (value.to_lowercase(), wanted.to_lowercase());
            v == w || v.strip_prefix(&w).is_some_and(|r| r.starts_with('/'))
        };
        let mut found: Vec<&Meta> = self
            .notes
            .iter()
            .filter(|m| match filter.split_once(':') {
                Some(("folder", f)) => under(&m.folder, f),
                Some(("tag", t)) => m.tags.iter().any(|x| under(x, t)),
                // The Tasks view: the notes with a task still open
                _ if filter == "tasks" => m.tasks.iter().any(|t| !t.done),
                _ => true,
            })
            .filter(|m| {
                if words.is_empty() {
                    return true;
                }
                let title = m.rel.to_lowercase();
                let missing: Vec<&String> = words
                    .iter()
                    .filter(|w| !title.contains(w.as_str()))
                    .collect();
                if missing.is_empty() {
                    return true;
                }
                let text = std::fs::read_to_string(&m.path).unwrap_or_default();
                let text = spans::stripped(&text).to_lowercase();
                missing.iter().all(|w| text.contains(w.as_str()))
            })
            .collect();
        found.sort_by_key(|m| !m.pinned);
        found
    }

    /// Folders of the vault, empty ones included, with the notes below each
    pub fn folders(&self) -> BTreeMap<String, usize> {
        let mut out: BTreeMap<String, usize> = self.dirs.iter().map(|d| (d.clone(), 0)).collect();
        for m in &self.notes {
            let mut path = String::new();
            for part in m.folder.split('/').filter(|p| !p.is_empty()) {
                if !path.is_empty() {
                    path.push('/');
                }
                path.push_str(part);
                *out.entry(path.clone()).or_insert(0) += 1;
            }
        }
        // The folder the attachments go to is not a folder of notes until one is put there
        if let Ok(files) = crate::attach::folder(&self.root, &self.root).strip_prefix(&self.root) {
            let files = files.to_string_lossy().into_owned();
            if out.get(&files) == Some(&0) {
                out.remove(&files);
            }
        }
        out
    }

    /// Tags with the number of notes that carry each
    pub fn tags(&self) -> BTreeMap<String, usize> {
        let mut names: HashMap<String, String> = HashMap::new();
        let mut out = BTreeMap::new();
        for m in &self.notes {
            for t in &m.tags {
                let name = names.entry(t.to_lowercase()).or_insert_with(|| t.clone());
                *out.entry(name.clone()).or_insert(0) += 1;
            }
        }
        out
    }

    /// The note a link names: by its path in the vault when it holds a "/", else by its name, in any folder, whatever the
    /// case (Obsidian's rule); of two notes of one name, the one nearest the root
    pub fn find(&self, target: &str) -> Option<&Meta> {
        let t = link_target(target);
        let t = t
            .strip_suffix(".md")
            .unwrap_or(t)
            .trim_start_matches('/')
            .to_lowercase();
        if t.is_empty() {
            return None;
        }
        self.notes
            .iter()
            .filter(|m| {
                if t.contains('/') {
                    let rel = m.rel.to_lowercase();
                    let rel = rel.strip_suffix(".md").unwrap_or(&rel);
                    rel == t || rel.ends_with(&format!("/{t}"))
                } else {
                    m.title.to_lowercase() == t
                }
            })
            .min_by_key(|m| (m.rel.matches('/').count(), m.rel.clone()))
    }

    /// The wikilink to the note at `path`, as Obsidian writes it: `[[Name]]` when the name leads to it, else its place in
    /// the vault without ".md". None for a file that is not a note of the vault
    pub fn link_to(&self, path: &str) -> Option<String> {
        let m = self.notes.iter().find(|m| m.path == path)?;
        let target = match self.find(&m.title) {
            Some(found) if found.path == m.path => m.title.clone(),
            _ => m.rel.strip_suffix(".md").unwrap_or(&m.rel).to_string(),
        };
        // Characters a wikilink cannot hold: a relative Markdown link
        if target.contains(['[', ']', '#', '^', '|']) {
            let address: String = m
                .rel
                .split('/')
                .map(|part| {
                    part.replace('%', "%25")
                        .replace(' ', "%20")
                        .replace('#', "%23")
                        .replace('(', "%28")
                        .replace(')', "%29")
                })
                .collect::<Vec<_>>()
                .join("/");
            return Some(format!("[{}]({address})", m.title.replace(['[', ']'], "")));
        }
        Some(format!("[[{target}]]"))
    }

    /// The notes with a link to the note at `path`
    pub fn backlinks(&self, path: &str) -> Vec<&Meta> {
        self.notes
            .iter()
            .filter(|m| m.path != path)
            .filter(|m| {
                m.links
                    .iter()
                    .any(|l| self.find(l).is_some_and(|f| f.path == path))
            })
            .collect()
    }

    /// Renames the note at `path` and every `[[link]]` that led to it: the new path, the other notes rewritten and
    /// the ones that could not be. Never over another file.
    pub fn rename_note(&mut self, path: &str, name: &str) -> Result<Renamed, String> {
        self.scan();
        // What led to the note, read before it moves
        let leads: Vec<(String, Vec<String>)> = self
            .notes
            .iter()
            .filter_map(|m| {
                let targets: Vec<String> = m
                    .links
                    .iter()
                    .filter(|l| self.find(l).is_some_and(|f| f.path == path))
                    .map(|l| l.to_lowercase())
                    .collect();
                (!targets.is_empty()).then(|| (m.path.clone(), targets))
            })
            .collect();
        let to = rename(Path::new(path), name)?;
        let mut done = Renamed {
            path: to.clone(),
            ..Default::default()
        };
        if to == Path::new(path) {
            return Ok(done);
        }
        self.scan();
        let new = to.to_string_lossy().into_owned();
        let Some((title, rel)) = self
            .notes
            .iter()
            .find(|m| m.path == new)
            .map(|m| (m.title.clone(), m.rel.trim_end_matches(".md").to_string()))
        else {
            return Ok(done);
        };
        // The bare name when it still leads here, else the path in the vault
        let short = self.find(&title).is_some_and(|m| m.path == new);
        for (source, targets) in leads {
            let own = source == path;
            let file = if own { new.clone() } else { source };
            let of = |target: &str| {
                if !targets.contains(&target.to_lowercase()) {
                    return None;
                }
                let md = target.to_lowercase().ends_with(".md");
                let name = if target.contains('/') || !short {
                    &rel
                } else {
                    &title
                };
                Some(if md {
                    format!("{name}.md")
                } else {
                    name.clone()
                })
            };
            let result = std::fs::read_to_string(&file)
                .map_err(|e| e.to_string())
                .and_then(|text| match relink_text(&text, &of) {
                    Some(t) => write_atomic(Path::new(&file), &t).map(|()| true),
                    None => Ok(false),
                });
            match result {
                Ok(true) if own => done.own = true,
                Ok(true) => done.updated += 1,
                Ok(false) => {}
                Err(_) => done.failed += 1,
            }
        }
        self.scan();
        Ok(done)
    }

    /// The notes of the templates folder, by name
    pub fn templates(&self, folder: &str) -> Vec<&Meta> {
        let mut found: Vec<&Meta> = self
            .notes
            .iter()
            .filter(|m| m.folder.eq_ignore_ascii_case(folder))
            .collect();
        found.sort_by_key(|m| m.title.to_lowercase());
        found
    }

    /// A new note "<template> <day>" in `folder` with the text of the template filled in
    // creates a note from a template of this vault, not a constructor
    #[allow(clippy::wrong_self_convention)]
    pub fn from_template(
        &self,
        template: &str,
        folder: &str,
        day: &str,
        time: &str,
    ) -> Result<PathBuf, String> {
        let m = self
            .notes
            .iter()
            .find(|m| m.path == template)
            .ok_or("not a note")?;
        let text = std::fs::read_to_string(&m.path).map_err(|e| e.to_string())?;
        let dir = self
            .root
            .join(safe_rel(folder).ok_or("not a folder of the vault")?);
        let name = clean_name(&format!("{} {day}", m.title)).ok_or("not a name for a note")?;
        let path = free_path(&dir, &name);
        let title = path.file_stem().unwrap_or_default().to_string_lossy();
        create_new(&path, &fill_template(&text, &title, day, time))?;
        Ok(path)
    }

    /// A folder made in a folder of the vault ("" the root): its name as a filter knows it. Never over a file
    pub fn create_folder(&self, parent: &str, name: &str) -> Result<String, String> {
        let parent = safe_rel(parent).ok_or("not a folder of the vault")?;
        let name = clean_name(name).ok_or("not a name for a folder")?;
        let rel = parent.join(name);
        let path = self.root.join(&rel);
        if path.symlink_metadata().is_ok() {
            return Err("a folder of this name exists".into());
        }
        std::fs::create_dir_all(path).map_err(|e| e.to_string())?;
        Ok(rel.to_string_lossy().into_owned())
    }

    /// Moves a note to another folder of the vault ("" the root), its name kept: links by name still lead to it
    pub fn move_note(&self, path: &str, folder: &str) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let from = Path::new(path);
        if !self.notes.iter().any(|m| m.path == path) {
            return Err("not a note of the vault".into());
        }
        let name = from.file_name().ok_or("not a note of the vault")?;
        let dir = self.root.join(folder);
        let to = dir.join(name);
        if to == from {
            return Ok(to);
        }
        if to.symlink_metadata().is_ok() {
            return Err("a note of this name exists".into());
        }
        std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
        std::fs::rename(from, &to).map_err(|e| e.to_string())?;
        Ok(to)
    }

    /// The views of the vault: (relative path, name), by name
    pub fn views(&self) -> Vec<(String, String)> {
        let mut out: Vec<(String, String)> = self
            .bases
            .iter()
            .map(|rel| {
                let name = rel.rsplit('/').next().unwrap_or(rel);
                (rel.clone(), name.trim_end_matches(".base").to_string())
            })
            .collect();
        out.sort_by_key(|(_, name)| name.to_lowercase());
        out
    }

    fn view_file(&self, rel: &str) -> Result<(PathBuf, views::View), String> {
        if !self.bases.iter().any(|b| b == rel) {
            return Err("not a view of the vault".into());
        }
        let path = self.root.join(rel);
        let text = std::fs::read_to_string(&path).map_err(|e| e.to_string())?;
        Ok((path, views::parse(&text)))
    }

    /// What the dialog of a view shows: its filters, and whether it may be changed here
    pub fn view_def(&self, rel: &str) -> Result<(views::Def, bool), String> {
        let (_, view) = self.view_file(rel)?;
        Ok((view.def().unwrap_or_default(), view.editable()))
    }

    /// Makes a view at the root of the vault (`rel` empty), or changes the filters and the name of one. Its relative
    /// path. Never over another file, never a view that holds what would be lost
    pub fn save_view(&self, rel: &str, name: &str, def: &views::Def) -> Result<String, String> {
        let name = clean_name(name).ok_or("not a name for a view")?;
        let (old, mut view) = if rel.is_empty() {
            (None, views::View::default())
        } else {
            let (path, view) = self.view_file(rel)?;
            if !view.editable() {
                return Err("this view was made elsewhere: change it there".into());
            }
            (Some(path), view)
        };
        view.set(def);
        let folder = rel
            .rsplit_once('/')
            .map_or(String::new(), |(f, _)| format!("{f}/"));
        let new_rel = format!("{folder}{name}.base");
        let path = self.root.join(&new_rel);
        if old.as_ref() != Some(&path) && path.symlink_metadata().is_ok() {
            return Err("a view of this name exists".into());
        }
        match old {
            None => create_new(&path, &view.render())?,
            Some(old) => {
                if old != path {
                    std::fs::rename(&old, &path).map_err(|e| e.to_string())?;
                }
                write_atomic(&path, &view.render())?;
            }
        }
        Ok(new_rel)
    }

    /// The columns and the sort of a view, written in its file
    pub fn arrange_view(
        &self,
        rel: &str,
        order: Vec<String>,
        sort: Option<(String, bool)>,
    ) -> Result<(), String> {
        let (path, mut view) = self.view_file(rel)?;
        if !view.editable() {
            return Err("this view was made elsewhere: change it there".into());
        }
        view.order = order;
        view.sort = sort;
        write_atomic(&path, &view.render())
    }

    fn notes_of<'a>(
        &'a self,
        view: &'a views::View,
        query: &str,
    ) -> impl Iterator<Item = &'a Meta> {
        self.view(query, "")
            .into_iter()
            .filter(move |m| view.holds(&m.folder, &m.title, &m.tags, &m.props))
    }

    /// How many notes filters would hold
    pub fn count(&self, def: &views::Def) -> usize {
        let mut view = views::View::default();
        view.set(def);
        self.notes_of(&view, "").count()
    }

    /// The properties of all the notes, the most used first
    pub fn properties(&self) -> Vec<String> {
        let mut found: BTreeMap<&str, usize> = BTreeMap::new();
        for p in self.notes.iter().flat_map(|m| &m.props) {
            if p.kind != "raw" {
                *found.entry(&p.key).or_insert(0) += 1;
            }
        }
        let mut out: Vec<(&str, usize)> = found.into_iter().collect();
        out.sort_by_key(|(_, n)| std::cmp::Reverse(*n));
        out.into_iter().map(|(k, _)| k.to_string()).collect()
    }

    /// The table of a view, for the notes that hold every word of the search
    pub fn table(&self, rel: &str, query: &str) -> Result<Table, String> {
        let (_, view) = self.view_file(rel)?;
        let found: Vec<&Meta> = self.notes_of(&view, query).collect();
        // The kind of a column: the one most of its notes give it, for the cells of the notes without the property
        let mut kinds: BTreeMap<String, HashMap<String, usize>> = BTreeMap::new();
        let mut first: Vec<String> = Vec::new();
        for p in found
            .iter()
            .flat_map(|m| &m.props)
            .filter(|p| p.kind != "raw")
        {
            if !kinds.contains_key(&p.key) {
                first.push(p.key.clone());
            }
            let empty = p.value.is_empty() && p.items.is_empty() && p.kind == "text";
            *kinds
                .entry(p.key.clone())
                .or_default()
                .entry(p.kind.clone())
                .or_insert(0) += usize::from(!empty);
        }
        let columns = if view.order.is_empty() {
            // The properties most notes have come first
            first.sort_by_key(|k| std::cmp::Reverse(kinds[k].values().sum::<usize>()));
            std::iter::once("file.name".to_string())
                .chain(first)
                .collect()
        } else {
            view.order.clone()
        };
        let kinds = kinds
            .into_iter()
            .map(|(key, n)| {
                let kind = n
                    .into_iter()
                    .max_by(|a, b| a.1.cmp(&b.1).then_with(|| b.0.cmp(&a.0)))
                    .map_or_else(|| "text".to_string(), |(k, _)| k);
                (key, kind)
            })
            .collect();
        let rows = found
            .iter()
            .map(|m| {
                let mut values = BTreeMap::new();
                for p in &m.props {
                    let value = match p.kind.as_str() {
                        "list" => p.items.join(", "),
                        _ => p.value.clone(),
                    };
                    // A nested value is shown, never edited here
                    let (key, value, kind) = if p.kind == "raw" {
                        let Some((key, _)) = value.split_once(':') else {
                            continue;
                        };
                        (key.to_string(), "…".to_string(), "raw")
                    } else {
                        (p.key.clone(), value, p.kind.as_str())
                    };
                    values.insert(
                        key,
                        Value {
                            text: value,
                            items: p.items.clone(),
                            kind: kind.to_string(),
                        },
                    );
                }
                for (column, seconds) in [("file.ctime", m.created), ("file.mtime", m.modified)] {
                    if columns.iter().any(|c| c == column) {
                        values.insert(
                            column.into(),
                            Value {
                                text: stamp(seconds),
                                items: Vec::new(),
                                kind: "text".into(),
                            },
                        );
                    }
                }
                Row {
                    path: m.path.clone(),
                    title: m.title.clone(),
                    values,
                }
            })
            .collect();
        Ok(Table {
            columns,
            ordered: !view.order.is_empty(),
            kinds,
            rows,
            sort: view.sort.as_ref().map(|s| s.0.clone()).unwrap_or_default(),
            descending: view.sort.as_ref().is_some_and(|s| s.1),
            partial: view.partial,
            editable: view.editable(),
            conditions: view
                .groups
                .iter()
                .filter_map(|g| match g.as_slice() {
                    [views::Atom::Cond(c)] => Some(c.clone()),
                    _ => None,
                })
                .collect(),
        })
    }

    /// The conditions of a view replaced, its folders and tags kept
    pub fn filter_view(&self, rel: &str, conditions: Vec<views::Cond>) -> Result<(), String> {
        let (path, mut view) = self.view_file(rel)?;
        if !view.editable() {
            return Err("this view was made elsewhere: change it there".into());
        }
        let mut def = view.def().unwrap_or_default();
        def.conditions = conditions;
        view.set(&def);
        write_atomic(&path, &view.render())
    }

    /// Every property of the vault: its type, and the values a list of options offers
    pub fn schema(&self) -> BTreeMap<String, Described> {
        let kept = schema::load(&self.root);
        let mut kinds: BTreeMap<&str, BTreeMap<&str, usize>> = BTreeMap::new();
        for p in self
            .notes
            .iter()
            .flat_map(|m| &m.props)
            .filter(|p| p.kind != "raw")
        {
            let empty = p.value.is_empty() && p.items.is_empty() && p.kind == "text";
            *kinds.entry(&p.key).or_default().entry(&p.kind).or_insert(0) += usize::from(!empty);
        }
        let mut out: BTreeMap<String, Described> = BTreeMap::new();
        let keys: Vec<&str> = kinds
            .keys()
            .copied()
            .chain(kept.keys().map(String::as_str))
            .collect();
        for key in keys {
            if out.contains_key(key) {
                continue;
            }
            let kind = kinds
                .get(key)
                .and_then(|n| n.iter().max_by_key(|(_, n)| **n).map(|(k, _)| *k))
                .unwrap_or("text");
            let property = kept.get(key).cloned().unwrap_or_default();
            let chosen = property.kind;
            let mut options = property.options.clone();
            let from_values = matches!(chosen.as_str(), "select" | "status" | "multi" | "person")
                || (chosen.is_empty() && kind == "list");
            if from_values {
                let mut used: Vec<&String> = Vec::new();
                for p in self
                    .notes
                    .iter()
                    .flat_map(|m| &m.props)
                    .filter(|p| p.key == key && p.kind != "raw")
                {
                    if p.kind == "list" {
                        used.extend(&p.items);
                    } else if !p.value.is_empty() {
                        used.push(&p.value);
                    }
                }
                used.sort_by_key(|v| v.to_lowercase());
                for value in used {
                    if !options.iter().any(|o| &o.name == value) && !property.hidden.contains(value)
                    {
                        options.push(schema::Choice {
                            name: value.clone(),
                            color: String::new(),
                        });
                    }
                }
            }
            out.insert(
                key.to_string(),
                Described {
                    chosen,
                    kind: kind.to_string(),
                    options,
                },
            );
        }
        out
    }

    /// The list of a property written from a table
    pub fn set_items(&self, path: &str, key: &str, items: &[String]) -> Result<(), String> {
        if !self.notes.iter().any(|m| m.path == path) {
            return Err("not a note of the vault".into());
        }
        let text = std::fs::read_to_string(path).map_err(|e| e.to_string())?;
        // The property made when missing, then its items as they are (a value may hold a comma)
        let made = with_property(&text, key, "list", "x")?;
        let new = with_items(&made, key, items)?;
        if new != text {
            write_atomic(Path::new(path), &new)?;
        }
        Ok(())
    }

    /// A folder renamed: the views that take it and the links written with its path follow. The new folder
    pub fn rename_folder(&mut self, folder: &str, name: &str) -> Result<String, String> {
        let name = clean_name(name).ok_or("not a name for a folder")?;
        if folder.is_empty() || !self.dirs.iter().any(|d| d == folder) {
            return Err("not a folder of the vault".into());
        }
        let to = match folder.rsplit_once('/') {
            Some((parent, _)) => format!("{parent}/{name}"),
            None => name,
        };
        if to == folder {
            return Ok(to);
        }
        let target = self.root.join(&to);
        if target.symlink_metadata().is_ok() {
            return Err("a folder of this name exists".into());
        }
        std::fs::rename(self.root.join(folder), &target).map_err(|e| e.to_string())?;
        self.scan();
        let moved = |f: &str| -> Option<String> {
            if f.eq_ignore_ascii_case(folder) {
                return Some(to.clone());
            }
            let head = f.get(..folder.len() + 1)?;
            head.eq_ignore_ascii_case(&format!("{folder}/"))
                .then(|| format!("{to}/{}", &f[folder.len() + 1..]))
        };
        for rel in &self.bases {
            let Ok((path, mut view)) = self.view_file(rel) else {
                continue;
            };
            let mut changed = false;
            for atom in view.groups.iter_mut().flatten() {
                if let views::Atom::Folder(f) = atom
                    && let Some(new) = moved(f)
                {
                    *f = new;
                    changed = true;
                }
            }
            if changed && view.editable() {
                write_atomic(&path, &view.render())?;
            }
        }
        for m in &self.notes {
            let Ok(text) = std::fs::read_to_string(&m.path) else {
                continue;
            };
            // A bare name is a note, even one named as the folder
            let linked = |target: &str| target.contains('/').then(|| moved(target)).flatten();
            if let Some(new) = relink_text(&text, &linked) {
                write_atomic(Path::new(&m.path), &new)?;
            }
        }
        self.scan();
        Ok(to)
    }

    /// A property of a note written from a cell of a table: only its own lines change
    pub fn set_property(
        &self,
        path: &str,
        key: &str,
        kind: &str,
        value: &str,
    ) -> Result<(), String> {
        if !self.notes.iter().any(|m| m.path == path) {
            return Err("not a note of the vault".into());
        }
        let text = std::fs::read_to_string(path).map_err(|e| e.to_string())?;
        let new = with_property(&text, key, kind, value)?;
        if new != text {
            write_atomic(Path::new(path), &new)?;
        }
        Ok(())
    }

    /// A new note that the view holds: in its first folder, with its first tag, the values its filters ask for and
    /// its columns as empty properties
    pub fn new_in_view(&self, rel: &str) -> Result<PathBuf, String> {
        let (_, view) = self.view_file(rel)?;
        let table = self.table(rel, "")?;
        let mut folder = String::new();
        let mut tags: Vec<String> = Vec::new();
        let mut set: Vec<(String, String, String)> = Vec::new();
        for group in &view.groups {
            match group.first() {
                Some(views::Atom::Folder(f)) if folder.is_empty() => folder.clone_from(f),
                Some(views::Atom::Tag(t)) => tags.push(t.clone()),
                Some(views::Atom::Cond(c))
                    if (c.op == "is" || c.op == "contains") && c.prop != "file.name" =>
                {
                    let kind = table.kinds.get(&c.prop).map_or("text", |k| k.as_str());
                    if c.prop == "tags" {
                        tags.push(c.value.clone());
                    } else {
                        set.push((c.prop.clone(), kind.to_string(), c.value.clone()));
                    }
                }
                _ => {}
            }
        }
        let mut text = String::new();
        if !tags.is_empty() {
            text = with_property(&text, "tags", "list", &tags.join(", "))?;
        }
        for (key, kind, value) in &set {
            text = with_property(&text, key, kind, value)?;
        }
        for column in table.columns.iter().filter(|c| !c.starts_with("file.")) {
            if (column == "tags" && !tags.is_empty()) || set.iter().any(|s| s.0 == *column) {
                continue;
            }
            let kind = table.kinds.get(column).map_or("text", |k| k.as_str());
            text = with_property(
                &text,
                column,
                kind,
                if kind == "check" { "false" } else { "" },
            )?;
        }
        let folder = safe_rel(&folder).ok_or("not a folder of the vault")?;
        let path = free_path(&self.root.join(folder), "Untitled");
        create_new(&path, &text)?;
        Ok(path)
    }

    /// A new empty note "Untitled" in a folder of the vault: its path
    pub fn create(&self, folder: &str, name: &str) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let dir = self.root.join(folder);
        let name = clean_name(name).ok_or("not a name for a note")?;
        let path = free_path(&dir, &name);
        create_new(&path, "")?;
        Ok(path)
    }

    /// A new to-do list `name` in `folder` (made when missing): `type: todo` and an empty task; a free name when it is
    /// taken ("Groceries 1")
    pub fn new_list(&self, folder: &str, name: &str) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let name = clean_name(name).ok_or("not a name for a note")?;
        let path = free_path(&self.root.join(folder), &name);
        create_new(&path, tasks::NEW_LIST)?;
        Ok(path)
    }

    /// The note of a day ("2026-12-03"), made when missing, in `folder`; a new one gets `template` (a link target)
    pub fn daily(
        &self,
        folder: &str,
        day: &str,
        template: &str,
        time: &str,
    ) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let name = clean_name(day).ok_or("not a day")?;
        let path = self.root.join(folder).join(format!("{name}.md"));
        if !path.exists() {
            let text = self
                .find(template)
                .and_then(|m| std::fs::read_to_string(&m.path).ok())
                .map_or(String::new(), |t| fill_template(&t, &name, day, time));
            create_new(&path, &text)?;
        }
        Ok(path)
    }

    /// Adds a thought to the note of the day, made when missing
    pub fn capture(
        &self,
        folder: &str,
        day: &str,
        template: &str,
        time: &str,
        thought: &str,
    ) -> Result<PathBuf, String> {
        if thought.trim().is_empty() {
            return Err("nothing to capture".into());
        }
        let path = self.daily(folder, day, template, time)?;
        let text = std::fs::read_to_string(&path).map_err(|e| e.to_string())?;
        write_atomic(&path, &with_capture(&text, time, thought))?;
        Ok(path)
    }

    /// The note a link names, made when missing (at the root, or in the folder the link names)
    pub fn resolve(&self, target: &str) -> Result<PathBuf, String> {
        if let Some(m) = self.find(target) {
            return Ok(PathBuf::from(&m.path));
        }
        let t = link_target(target);
        let t = t.strip_suffix(".md").unwrap_or(t);
        let (folder, name) = t.rsplit_once('/').unwrap_or(("", t));
        // A link to a picture or another file is not a note to make
        let ext = Path::new(name)
            .extension()
            .map(|e| e.to_string_lossy().to_lowercase());
        if ext.is_some_and(|e| {
            [
                "png", "jpg", "jpeg", "gif", "webp", "svg", "pdf", "mp3", "mp4",
            ]
            .contains(&e.as_str())
        }) {
            return Err("not a note".into());
        }
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let name = clean_name(name).ok_or("not a name for a note")?;
        let path = self.root.join(folder).join(format!("{name}.md"));
        if !path.exists() {
            create_new(&path, "")?;
        }
        Ok(path)
    }
}

#[derive(Debug, Default)]
pub struct Renamed {
    pub path: PathBuf,
    /// Other notes whose links were rewritten
    pub updated: usize,
    /// The note itself held links to itself, rewritten too
    pub own: bool,
    pub failed: usize,
}

/// Renames a note in its folder: the new path. Never over another file.
pub fn rename(path: &Path, name: &str) -> Result<PathBuf, String> {
    let name = clean_name(name).ok_or("not a name for a note")?;
    let to = path.with_file_name(format!("{name}.md"));
    if to == path {
        return Ok(to);
    }
    // Another case of the same name is the same note; any other existing file stays
    let same = path.file_name().map(|n| n.to_string_lossy().to_lowercase())
        == to.file_name().map(|n| n.to_string_lossy().to_lowercase());
    if !same && to.symlink_metadata().is_ok() {
        return Err("a note of this name exists".into());
    }
    std::fs::rename(path, &to).map_err(|e| e.to_string())?;
    Ok(to)
}

/// The time of day, local, as "HH:MM"
pub fn clock() -> String {
    let tm = local();
    format!("{:02}:{:02}", tm.tm_hour, tm.tm_min)
}

fn local() -> libc::tm {
    crate::sys::local_tm(now()).unwrap_or_else(crate::sys::zeroed_tm)
}

/// Seconds since 1970
fn now() -> i64 {
    let since = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default();
    i64::try_from(since.as_secs()).unwrap_or(i64::MAX)
}

/// The day `days` from today, local time, as "YYYY-MM-DD"
pub fn day_after(days: i64) -> String {
    stamp(now() + days * 86_400)[..10].to_string()
}

/// Now, local time, as "YYYYMMDDHHMMSS"
pub fn moment() -> String {
    let tm = local();
    format!(
        "{:04}{:02}{:02}{:02}{:02}{:02}",
        tm.tm_year + 1900,
        tm.tm_mon + 1,
        tm.tm_mday,
        tm.tm_hour,
        tm.tm_min,
        tm.tm_sec
    )
}

/// The headings of a note, without what a wikilink cannot hold; not the lines of a code block
pub fn headings(text: &str) -> Vec<String> {
    let mut code = false;
    let mut out = Vec::new();
    for line in text.lines() {
        if line.trim_start().starts_with("```") {
            code = !code;
        }
        let marks = line.len() - line.trim_start_matches('#').len();
        if code || !(1..=6).contains(&marks) {
            continue;
        }
        if let Some(title) = line[marks..].strip_prefix(' ') {
            let title: String = spans::stripped(title)
                .chars()
                .filter(|c| !matches!(c, '[' | ']' | '|' | '#' | '^'))
                .collect();
            if !title.trim().is_empty() {
                out.push(title.trim().to_string());
            }
        }
    }
    out
}

/// The day of today, local time, as "YYYY-MM-DD"
pub fn today() -> String {
    let tm = local();
    format!(
        "{:04}-{:02}-{:02}",
        tm.tm_year + 1900,
        tm.tm_mon + 1,
        tm.tm_mday
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colours_are_no_words() {
        let text = "One <!--fili: color=#ff8800-->two<!--/fili--> #tag\n";
        let (tags, _, excerpt) = scan_text("t", text);
        assert_eq!(tags, ["tag"]);
        assert_eq!(excerpt, "One two #tag");
        assert_eq!(headings("# A <!--fili: .late-->b<!--/fili-->"), ["A b"]);
        assert_eq!(tasks::plain("a <!--fili: .late-->b<!--/fili-->"), "a b");
        let text = "<!-- fili: begin columns=2 -->\none\n\n<!-- fili: break=column -->\ntwo\n<!-- fili: end -->\n";
        assert_eq!(scan_text("t", text).2, "one two");
    }

    #[test]
    fn headings_outside_code() {
        let text = "# One\ntext #tag\n## Two [x] | y\n```\n# not\n```\n#nospace\n### Three\n";
        assert_eq!(headings(text), ["One", "Two x  y", "Three"]);
    }

    fn vault(name: &str, files: &[(&str, &str)]) -> Vault {
        let root = std::env::temp_dir().join(format!("carnet-test-{}-{name}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).unwrap();
        for (rel, text) in files {
            let p = root.join(rel);
            std::fs::create_dir_all(p.parent().unwrap()).unwrap();
            std::fs::write(p, text).unwrap();
        }
        let mut v = Vault::new(root);
        v.scan();
        v
    }

    #[test]
    fn link_to_a_dropped_note() {
        let v = vault(
            "link-to",
            &[
                ("Plan.md", "x"),
                ("Work/Plan.md", "x"),
                ("Work/Sub/Budget 2027.md", "x"),
                ("Odd #1.md", "x"),
            ],
        );
        let link = |rel: &str| v.link_to(&v.root.join(rel).to_string_lossy());
        assert_eq!(
            link("Work/Sub/Budget 2027.md").as_deref(),
            Some("[[Budget 2027]]")
        );
        // The name leads to the one nearer the root: the other one by its place
        assert_eq!(link("Plan.md").as_deref(), Some("[[Plan]]"));
        assert_eq!(link("Work/Plan.md").as_deref(), Some("[[Work/Plan]]"));
        assert_eq!(
            link("Odd #1.md").as_deref(),
            Some("[Odd #1](Odd%20%231.md)")
        );
        assert_eq!(link("missing.md"), None);
    }

    fn titles(list: &[&Meta]) -> Vec<String> {
        let mut t: Vec<String> = list.iter().map(|m| m.title.clone()).collect();
        t.sort();
        t
    }

    #[test]
    fn tags_links_and_excerpt_of_a_note() {
        let (tags, links, excerpt) = scan_text(
            "Plan",
            "---\ntags: [work, \"#home\"]\n---\n# Plan\n\n- [ ] call **Ann** about [[Budget 2027|the budget]] #urgent/now\n`#no [[no]]`\n```\n#no [[no]]\n```\nsee [[Other#Part]] and ![[pic.png]] #2026 a#b\n",
        );
        assert_eq!(tags, ["work", "home", "urgent/now"]);
        assert_eq!(links, ["Budget 2027", "Other", "pic.png"]);
        assert!(
            excerpt.starts_with("call Ann about the budget #urgent/now"),
            "{excerpt}"
        );
        let (tags, _, _) = scan_text("x", "---\ntags:\n  - a\n  - b/c\ntitle: t\n---\n");
        assert_eq!(tags, ["a", "b/c"]);
    }

    #[test]
    fn scan_view_folders_and_tags() {
        let v = vault(
            "view",
            &[
                ("A.md", "alpha #x"),
                ("work/B.md", "beta #x/y"),
                ("work/deep/C.md", "gamma"),
                (".obsidian/D.md", "hidden"),
                ("e.txt", "not a note"),
            ],
        );
        assert_eq!(titles(&v.view("", "")), ["A", "B", "C"]);
        assert_eq!(titles(&v.view("", "folder:work")), ["B", "C"]);
        assert_eq!(titles(&v.view("", "tag:x")), ["A", "B"]);
        assert_eq!(titles(&v.view("GAMMA deep", "")), ["C"]);
        assert_eq!(titles(&v.view("nothing", "")), Vec::<String>::new());
        assert_eq!(
            v.folders().into_iter().collect::<Vec<_>>(),
            [("work".into(), 2), ("work/deep".into(), 1)]
        );
        assert_eq!(v.tags().len(), 2);
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn links_resolve_like_obsidian_and_give_backlinks() {
        let v = vault(
            "links",
            &[
                ("Target.md", ""),
                ("sub/Target.md", ""),
                ("one.md", "[[target]]"),
                ("two.md", "[[sub/Target|x]]"),
            ],
        );
        let root = v.find("TARGET").unwrap();
        assert_eq!(root.rel, "Target.md");
        assert_eq!(titles(&v.backlinks(&root.path)), ["one"]);
        let sub = v.find("sub/target").unwrap();
        assert_eq!(titles(&v.backlinks(&sub.path)), ["two"]);
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn creating_renaming_and_resolving_never_overwrite_or_leave_the_vault() {
        let mut v = vault("create", &[("Untitled.md", "keep")]);
        let new = v.create("", "Untitled").unwrap();
        assert_eq!(new, v.root.join("Untitled 1.md"));
        assert!(v.create("../x", "a").is_err());
        assert!(v.create("/etc", "a").is_err());
        assert!(v.resolve("../../outside").is_err());
        assert!(v.resolve("picture.png").is_err());
        assert!(rename(&new, "Untitled").is_err());
        assert_eq!(
            std::fs::read_to_string(v.root.join("Untitled.md")).unwrap(),
            "keep"
        );
        let renamed = rename(&new, "../.My: [note]").unwrap();
        assert_eq!(renamed, v.root.join("My note.md"));
        assert!(clean_name(" .. ").is_none());
        let made = v.resolve("Ideas/New one").unwrap();
        assert_eq!(made, v.root.join("Ideas/New one.md"));
        v.scan();
        assert_eq!(v.resolve("new ONE").unwrap(), made);
        let day = v.daily("daily", "2026-12-03", "Daily", "09:00").unwrap();
        std::fs::write(&day, "written").unwrap();
        assert_eq!(
            v.daily("daily", "2026-12-03", "Daily", "09:00").unwrap(),
            day
        );
        assert_eq!(std::fs::read_to_string(&day).unwrap(), "written");
        assert_eq!(today().len(), 10);
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn renaming_a_note_takes_its_links_with_it() {
        let mut v = vault(
            "relink",
            &[
                ("Old.md", "me: [[old#part]]\n"),
                (
                    "a.md",
                    "[[Old]] ![[old|x]] [[Old.md]] `[[Old]]` [[Older]]\r\n```\n[[Old]]\n```\n| [[Old\\|y]] |",
                ),
                ("sub/Old.md", "another"),
                ("b.md", "[[sub/Old]] stays"),
            ],
        );
        let old = v.root.join("Old.md").to_string_lossy().into_owned();
        let done = v.rename_note(&old, "New").unwrap();
        assert_eq!((done.updated, done.own, done.failed), (1, true, 0));
        let read = |n: &str| std::fs::read_to_string(v.root.join(n)).unwrap();
        assert_eq!(
            read("a.md"),
            "[[New]] ![[New|x]] [[New.md]] `[[Old]]` [[Older]]\r\n```\n[[Old]]\n```\n| [[New\\|y]] |"
        );
        assert_eq!(read("New.md"), "me: [[New#part]]\n");
        assert_eq!(read("b.md"), "[[sub/Old]] stays");
        // A name taken nearer the root: the link says the folder
        let sub = v.root.join("sub/Old.md").to_string_lossy().into_owned();
        v.rename_note(&sub, "New").unwrap();
        assert_eq!(
            std::fs::read_to_string(v.root.join("b.md")).unwrap(),
            "[[sub/New]] stays"
        );
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn pins_live_in_the_front_matter_and_lead_the_list() {
        for text in ["", "body\n", "---\ntags: [a]\n---\n\nbody\n"] {
            let pinned = with_pin(text, true);
            assert!(front_pinned(&split_front(&pinned).0), "{pinned:?}");
            assert_eq!(with_pin(&pinned, true), pinned);
            assert_eq!(with_pin(&pinned, false), text);
        }
        let v = vault(
            "pin",
            &[("a.md", "x"), ("z.md", "---\npinned: true\n---\n")],
        );
        assert_eq!(v.view("", "")[0].title, "z");
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn templates_fill_new_and_daily_notes() {
        let mut v = vault(
            "tpl",
            &[
                ("Templates/Meeting.md", "# {{title}}\n{{date}} {{time}}\n"),
                ("Templates/Daily.md", "day {{title}}\n"),
            ],
        );
        assert_eq!(v.templates("templates").len(), 2);
        let t = v.templates("Templates")[1].path.clone();
        let made = v.from_template(&t, "", "2026-12-03", "09:00").unwrap();
        assert_eq!(made, v.root.join("Meeting 2026-12-03.md"));
        assert_eq!(
            std::fs::read_to_string(&made).unwrap(),
            "# Meeting 2026-12-03\n2026-12-03 09:00\n"
        );
        v.scan();
        let day = v
            .daily("", "2026-12-04", "Templates/Daily", "08:00")
            .unwrap();
        assert_eq!(std::fs::read_to_string(day).unwrap(), "day 2026-12-04\n");
        std::fs::remove_dir_all(&v.root).unwrap();
    }

    #[test]
    fn captured_thoughts_are_added_as_list_items() {
        assert_eq!(with_capture("", "9:00", " a\nb \n"), "- 9:00 a\n  b\n");
        assert_eq!(with_capture("- x\n", "9:00", "a"), "- x\n- 9:00 a\n");
        assert_eq!(
            with_capture("- x\n  more\n", "9:00", "a"),
            "- x\n  more\n- 9:00 a\n"
        );
        assert_eq!(
            with_capture("text\n\n\n", "9:00", "a"),
            "text\n\n- 9:00 a\n"
        );
        assert_eq!(with_capture("text", "9:00", "a"), "text\n\n- 9:00 a\n");
    }

    #[test]
    fn folders_are_made_and_notes_moved_into_them() {
        let root = std::env::temp_dir().join(format!("fili-notes-folders-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).unwrap();
        std::fs::write(root.join("a.md"), "x").unwrap();
        let mut v = Vault::new(root.clone());
        v.scan();
        assert_eq!(v.create_folder("", " Work ").unwrap(), "Work");
        assert_eq!(v.create_folder("Work", "Old").unwrap(), "Work/Old");
        assert!(v.create_folder("", "Work").is_err());
        assert!(v.create_folder("..", "x").is_err());
        assert!(v.create_folder("", "..").is_err());
        v.scan();
        assert_eq!(
            v.folders().get("Work/Old"),
            Some(&0),
            "an empty folder shows"
        );
        let a = root.join("a.md").to_string_lossy().into_owned();
        assert!(v.move_note(&a, "../out").is_err());
        assert!(v.move_note("/etc/hostname", "Work").is_err());
        let moved = v.move_note(&a, "Work").unwrap();
        assert_eq!(moved, root.join("Work/a.md"));
        std::fs::write(&a, "y").unwrap();
        v.scan();
        assert!(v.move_note(&a, "Work").is_err(), "never over another note");
        assert_eq!(std::fs::read_to_string(moved).unwrap(), "x");
        std::fs::remove_dir_all(root).unwrap();
    }

    #[test]
    // one test scenario that reads top to bottom
    #[allow(clippy::too_many_lines)]
    fn a_view_is_a_table_of_the_notes_and_their_properties() {
        let root = std::env::temp_dir().join(format!("fili-notes-views-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("Books")).unwrap();
        let a = "---\nauthor: X\nread: true\ntags: [s, t]\n---\n\nbody\n";
        std::fs::write(root.join("Books/a.md"), a).unwrap();
        std::fs::write(root.join("Books/b.md"), "---\nauthor: Y\n---\n").unwrap();
        std::fs::write(root.join("c.md"), "---\nother: 1\n---\n").unwrap();
        let mut v = Vault::new(root.clone());
        v.scan();
        let mut def = views::Def {
            folders: vec!["Books".into()],
            ..views::Def::default()
        };
        assert_eq!(v.count(&def), 2);
        assert_eq!(v.save_view("", "Library", &def).unwrap(), "Library.base");
        assert!(v.save_view("", "Library", &def).is_err());
        v.scan();
        assert_eq!(
            v.views(),
            [("Library.base".to_string(), "Library".to_string())]
        );
        let t = v.table("Library.base", "").unwrap();
        assert_eq!((t.rows.len(), t.columns.len(), t.editable), (2, 4, true));
        assert_eq!(t.columns[..2], ["file.name", "author"]);
        assert_eq!(
            (t.kinds["read"].as_str(), t.kinds["tags"].as_str()),
            ("check", "list")
        );
        assert_eq!(v.table("Library.base", "body").unwrap().rows.len(), 1);
        // The dates of the files are columns like the others
        v.arrange_view(
            "Library.base",
            vec!["file.name".into(), "file.ctime".into(), "file.mtime".into()],
            None,
        )
        .unwrap();
        let t = v.table("Library.base", "").unwrap();
        assert_eq!(t.columns, ["file.name", "file.ctime", "file.mtime"]);
        assert!(
            t.rows
                .iter()
                .all(|r| r.values["file.ctime"].text.len() == 16
                    && !r.values["file.mtime"].text.is_empty())
        );
        assert!(v.table("../x.base", "").is_err());

        // A cell: the lines of its property only
        let path = root.join("Books/a.md").to_string_lossy().into_owned();
        v.set_property(&path, "author", "text", "Z").unwrap();
        assert_eq!(
            std::fs::read_to_string(&path).unwrap(),
            a.replace("author: X", "author: Z")
        );
        v.set_property(&path, "note", "list", "m, n").unwrap();
        assert!(
            std::fs::read_to_string(&path)
                .unwrap()
                .contains("tags: [s, t]\nnote: [m, n]\n---\n\nbody\n")
        );
        assert!(v.set_property("/etc/hostname", "a", "text", "b").is_err());
        assert_eq!(
            with_property("body\n", "k", "check", "true").unwrap(),
            "---\nk: true\n---\n\nbody\n"
        );

        // Filters and columns changed, the file renamed
        def.conditions = vec![views::Cond {
            prop: "author".into(),
            op: "is".into(),
            value: "Y".into(),
        }];
        def.tags = vec!["s".into()];
        assert_eq!(
            v.save_view("Library.base", "Mine", &def).unwrap(),
            "Mine.base"
        );
        v.scan();
        v.arrange_view(
            "Mine.base",
            vec!["file.name".into(), "author".into(), "read".into()],
            Some(("author".into(), true)),
        )
        .unwrap();
        let t = v.table("Mine.base", "").unwrap();
        assert_eq!(
            (t.columns.len(), t.sort.as_str(), t.descending, t.rows.len()),
            (3, "author", true, 0)
        );
        assert!(t.ordered);

        // A new note of the view is one of its rows
        let new = v.new_in_view("Mine.base").unwrap();
        assert!(new.starts_with(root.join("Books")));
        v.scan();
        let t = v.table("Mine.base", "").unwrap();
        assert_eq!(
            t.rows.len(),
            1,
            "{}",
            std::fs::read_to_string(&new).unwrap()
        );
        assert_eq!(t.rows[0].values["author"].text, "Y");

        // A view of elsewhere is read, not rewritten
        let other = "filters:\n  and:\n    - file.inFolder(\"Books\")\nviews:\n  - type: table\n    name: T\n    limit: 5\n";
        std::fs::write(root.join("O.base"), other).unwrap();
        v.scan();
        assert!(!v.table("O.base", "").unwrap().editable);
        assert!(v.arrange_view("O.base", Vec::new(), None).is_err());
        assert!(v.save_view("O.base", "O", &def).is_err());
        assert_eq!(std::fs::read_to_string(root.join("O.base")).unwrap(), other);
        std::fs::remove_dir_all(root).unwrap();
    }
}
