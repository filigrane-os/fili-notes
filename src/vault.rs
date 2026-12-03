// The vault: a folder of Markdown notes, as Obsidian sees it. Every `.md` file below it is a note (dot folders such as
// `.obsidian` and `.trash` are left out, links to folders are not followed). Only what the window lists is kept in memory
// (title, folder, date, tags, links, excerpt); a file is read again only when its date or size changed, and a search reads
// the files on demand: no index, no database.
use std::collections::{BTreeMap, HashMap};
use std::path::{Component, Path, PathBuf};
use std::time::UNIX_EPOCH;

use serde::Serialize;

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
    pub tags: Vec<String>,
    pub links: Vec<String>,
    pub excerpt: String,
    #[serde(skip)]
    size: u64,
    #[serde(skip)]
    nanos: u128,
}

#[derive(Default)]
pub struct Vault {
    pub root: PathBuf,
    notes: Vec<Meta>,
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
        return (lines[1..end + 1].to_vec(), lines[end + 2..].to_vec());
    }
    (Vec::new(), lines)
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
        let bare = without_code(line);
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
        }
    }

    pub fn notes(&self) -> &[Meta] {
        &self.notes
    }

    /// Reads the folder again; the notes that did not change are not read
    pub fn scan(&mut self) {
        let old: HashMap<String, Meta> = std::mem::take(&mut self.notes)
            .into_iter()
            .map(|m| (m.rel.clone(), m))
            .collect();
        let mut stack = vec![self.root.clone()];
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
                    stack.push(path);
                    continue;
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
                self.notes.push(Meta {
                    path: path.to_string_lossy().into_owned(),
                    folder: rel
                        .rsplit_once('/')
                        .map_or(String::new(), |(f, _)| f.to_string()),
                    rel,
                    title: title.to_string(),
                    modified: since.as_secs() as i64,
                    tags,
                    links,
                    excerpt,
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
        self.notes
            .iter()
            .filter(|m| match filter.split_once(':') {
                Some(("folder", f)) => under(&m.folder, f),
                Some(("tag", t)) => m.tags.iter().any(|x| under(x, t)),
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
                let text = std::fs::read_to_string(&m.path)
                    .unwrap_or_default()
                    .to_lowercase();
                missing.iter().all(|w| text.contains(w.as_str()))
            })
            .collect()
    }

    /// Folders of the vault that hold notes, their parents included, with the notes below each
    pub fn folders(&self) -> BTreeMap<String, usize> {
        let mut out = BTreeMap::new();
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

    /// A new empty note "Untitled" in a folder of the vault: its path
    pub fn create(&self, folder: &str, name: &str) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let dir = self.root.join(folder);
        let name = clean_name(name).ok_or("not a name for a note")?;
        let path = free_path(&dir, &name);
        create_new(&path, "")?;
        Ok(path)
    }

    /// The note of a day ("2026-12-03"), made when missing, in `folder`
    pub fn daily(&self, folder: &str, day: &str) -> Result<PathBuf, String> {
        let folder = safe_rel(folder).ok_or("not a folder of the vault")?;
        let name = clean_name(day).ok_or("not a day")?;
        let path = self.root.join(folder).join(format!("{name}.md"));
        if !path.exists() {
            create_new(&path, "")?;
        }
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

/// The day of today, local time, as "YYYY-MM-DD"
pub fn today() -> String {
    // SAFETY: time and localtime_r only write the values given to them
    unsafe {
        let now = libc::time(std::ptr::null_mut());
        let mut tm: libc::tm = std::mem::zeroed();
        libc::localtime_r(&now, &mut tm);
        format!(
            "{:04}-{:02}-{:02}",
            tm.tm_year + 1900,
            tm.tm_mon + 1,
            tm.tm_mday
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
        let day = v.daily("daily", "2026-12-03").unwrap();
        std::fs::write(&day, "written").unwrap();
        assert_eq!(v.daily("daily", "2026-12-03").unwrap(), day);
        assert_eq!(std::fs::read_to_string(&day).unwrap(), "written");
        assert_eq!(today().len(), 10);
        std::fs::remove_dir_all(&v.root).unwrap();
    }
}
