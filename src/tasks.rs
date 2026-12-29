// Tasks: the to-do items of the notes (`- [ ]`, `- [x]`), with the metadata of the Tasks plugin of Obsidian written after
// them as emoji: 📅 due, ⏳ scheduled, 🛫 start, ➕ created, ✅ done, ❌ cancelled, 🔁 recurrence, 🔺⏫🔼🔽⏬ priority (also
// 🆔, ⛔ and 🏁, read and left alone). The note is read as the editor reads it (the blocks of the kit, fili_ui::markdown::doc),
// so that a task is known by the index of its block, and a task ticked here is written back by the same model: only its
// block is rendered again, every other byte of the file stays as it was.
use std::fmt::Write as _;
use std::path::Path;

use fili_ui::markdown::{doc, write_atomic};
use serde::Serialize;

pub const DUE: &str = "📅";
pub const SCHEDULED: &str = "⏳";
pub const START: &str = "🛫";
pub const CREATED: &str = "➕";
pub const DONE: &str = "✅";
pub const CANCELLED: &str = "❌";
pub const RECURRENCE: &str = "🔁";
const ID: &str = "🆔";
const DEPENDS: &str = "⛔";
const ON_COMPLETION: &str = "🏁";
/// The priorities, highest first, and their names
const PRIORITIES: [(&str, &str); 5] = [
    ("🔺", "highest"),
    ("⏫", "high"),
    ("🔼", "medium"),
    ("🔽", "low"),
    ("⏬", "lowest"),
];
const DATES: [&str; 6] = [DUE, SCHEDULED, START, CREATED, DONE, CANCELLED];
/// The variation selector an emoji may be followed by (Tasks writes none, other programs do)
const VS16: char = '\u{FE0F}';

/// What the metadata of a task says; "" when absent
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Fields {
    pub due: String,
    pub scheduled: String,
    pub start: String,
    pub created: String,
    #[serde(rename = "doneDate")]
    pub done_date: String,
    pub cancelled: String,
    pub recurrence: String,
    /// "highest", "high", "medium", "low", "lowest"
    pub priority: String,
    /// The text without the metadata (the tags at the end stay)
    pub description: String,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Task {
    /// Index of its block in the note, as the editor counts them
    pub block: usize,
    /// Its first line in the file, from 1
    pub line: usize,
    pub depth: u32,
    pub done: bool,
    /// The text of the block as written, metadata included
    pub text: String,
    /// What to show: the description, its Markdown marks and link brackets taken out
    pub title: String,
    #[serde(flatten)]
    pub fields: Fields,
}

fn is_day(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 10
        && b.iter().enumerate().all(|(i, c)| {
            if i == 4 || i == 7 {
                *c == b'-'
            } else {
                c.is_ascii_digit()
            }
        })
        && (1..=12).contains(&s[5..7].parse::<u32>().unwrap_or(0))
        && (1..=31).contains(&s[8..10].parse::<u32>().unwrap_or(0))
}

/// `^block-id` at the end of the text: (text before it, the id with its space)
fn split_block_link(text: &str) -> (&str, &str) {
    let t = text.trim_end();
    if let Some(at) = t.rfind(" ^") {
        let id = &t[at + 2..];
        if !id.is_empty() && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
            return (&t[..at], &text[at..]);
        }
    }
    (text, "")
}

/// The last word of `s` when it is a #tag
fn trailing_tag(s: &str) -> Option<usize> {
    let at = s.rfind(char::is_whitespace).map_or(0, |i| i + 1);
    let word = &s[at..];
    (word.len() > 1
        && word.starts_with('#')
        && !word[1..].chars().all(|c| c.is_ascii_digit())
        && word[1..]
            .chars()
            .all(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '/')))
    .then_some(at)
}

/// The value after the marker at `at` (the marker and its variation selector skipped), trimmed
fn value_after<'a>(s: &'a str, at: usize, marker: &str) -> &'a str {
    let rest = &s[at + marker.len()..];
    rest.strip_prefix(VS16).unwrap_or(rest).trim()
}

fn valid(marker: &str, value: &str) -> bool {
    if DATES.contains(&marker) {
        return is_day(value);
    }
    if PRIORITIES.iter().any(|(p, _)| *p == marker) {
        return value.is_empty();
    }
    match marker {
        RECURRENCE => {
            !value.is_empty()
                && value
                    .chars()
                    .all(|c| c.is_alphanumeric() || matches!(c, ' ' | ',' | '!'))
        }
        ID => {
            !value.is_empty()
                && value
                    .chars()
                    .all(|c| c.is_alphanumeric() || matches!(c, '-' | '_'))
        }
        DEPENDS => {
            !value.is_empty()
                && value
                    .chars()
                    .all(|c| c.is_alphanumeric() || matches!(c, '-' | '_' | ',' | ' '))
        }
        ON_COMPLETION => matches!(value, "keep" | "delete"),
        _ => false,
    }
}

fn markers() -> impl Iterator<Item = &'static str> {
    DATES
        .into_iter()
        .chain(PRIORITIES.iter().map(|(p, _)| *p))
        .chain([RECURRENCE, ID, DEPENDS, ON_COMPLETION])
}

/// The metadata of the text of a task, read from its end as the Tasks plugin does (tags may come between the fields and
/// after them, a block link `^id` last)
pub fn fields(text: &str) -> Fields {
    let mut f = Fields::default();
    let (mut s, _) = split_block_link(text);
    s = s.trim_end();
    let mut tags: Vec<&str> = Vec::new();
    loop {
        while let Some(at) = trailing_tag(s) {
            tags.push(&s[at..]);
            s = s[..at].trim_end();
        }
        // The marker nearest to the end, which must be followed only by its value
        let Some((at, marker)) = markers()
            .filter_map(|m| s.rfind(m).map(|at| (at, m)))
            .max_by_key(|(at, _)| *at)
        else {
            break;
        };
        let value = value_after(s, at, marker);
        if !valid(marker, value) {
            break;
        }
        let slot = match marker {
            DUE => Some(&mut f.due),
            SCHEDULED => Some(&mut f.scheduled),
            START => Some(&mut f.start),
            CREATED => Some(&mut f.created),
            DONE => Some(&mut f.done_date),
            CANCELLED => Some(&mut f.cancelled),
            RECURRENCE => Some(&mut f.recurrence),
            ID | DEPENDS | ON_COMPLETION => None,
            p => {
                if f.priority.is_empty() {
                    f.priority = PRIORITIES
                        .iter()
                        .find(|(m, _)| *m == p)
                        .map_or("", |(_, n)| n)
                        .to_string();
                }
                None
            }
        };
        if let Some(slot) = slot
            && slot.is_empty()
        {
            *slot = value.to_string();
        }
        s = s[..at].trim_end();
    }
    let mut description = s.to_string();
    for tag in tags.iter().rev() {
        description.push(' ');
        description.push_str(tag);
    }
    f.description = description.trim().to_string();
    f
}

/// Where the metadata at the end of the text of a task starts (its byte offset): the text before it is what the user
/// wrote, the rest (fields, the tags among them, the block link) is kept as it is. The length of the text, its trailing
/// spaces and block link aside, when it has no field.
pub fn head_end(text: &str) -> usize {
    let (body, _) = split_block_link(text);
    let mut s = body.trim_end();
    let mut cut = s.len();
    loop {
        let mut t = s;
        while let Some(at) = trailing_tag(t) {
            t = t[..at].trim_end();
        }
        let Some((at, marker)) = markers()
            .filter_map(|m| t.rfind(m).map(|at| (at, m)))
            .max_by_key(|(at, _)| *at)
        else {
            break;
        };
        if !valid(marker, value_after(t, at, marker)) {
            break;
        }
        s = t[..at].trim_end();
        cut = s.len();
    }
    cut
}

/// The text with its priority set ("highest" … "lowest"), or taken out when `name` is ""
pub fn with_priority(text: &str, name: &str) -> String {
    let cut = head_end(text);
    let (head, tail) = text.split_at(cut);
    let mut tail = tail.to_string();
    for (marker, _) in PRIORITIES {
        while let Some(at) = tail.find(marker) {
            let mut end = at + marker.len();
            if tail[end..].starts_with(VS16) {
                end += VS16.len_utf8();
            }
            let start = at - (tail[..at].len() - tail[..at].trim_end_matches(' ').len());
            tail.replace_range(start..end, "");
        }
    }
    let mut out = format!("{head}{tail}");
    if let Some((marker, _)) = PRIORITIES.iter().find(|(_, n)| *n == name) {
        // Before the dates, as the Tasks plugin writes it
        let at = DATES
            .iter()
            .chain([RECURRENCE].iter())
            .filter_map(|m| field_start(&out, cut, m))
            .min()
            .unwrap_or_else(|| insert_point(&out));
        let field = if at == 0 {
            marker.to_string()
        } else {
            format!(" {marker}")
        };
        out.insert_str(at, &field);
    }
    out
}

/// Where the field `marker` starts after byte `from` (the spaces before it included), when there is one
fn field_start(text: &str, from: usize, marker: &str) -> Option<usize> {
    let at = from + text.get(from..)?.find(marker)?;
    Some(at - (text[..at].len() - text[..at].trim_end_matches(' ').len()))
}

/// The note is a to-do list: `type: todo` in its front matter (the lines between the `---`)
pub fn is_list_front(front: &str) -> bool {
    front.lines().any(|l| {
        let Some((key, value)) = l.split_once(':') else {
            return false;
        };
        key.trim().eq_ignore_ascii_case("type")
            && value
                .trim()
                .trim_matches(|c| c == '"' || c == '\'')
                .eq_ignore_ascii_case("todo")
    })
}

/// A new to-do list: its front matter, and one empty task to write in
pub const NEW_LIST: &str = "---\ntype: todo\n---\n\n- [ ] \n";

/// A task added at the end of the note at `path` (one that no editor has open): a line `- [ ] text 📅 due`, right
/// under the last item when the note ends with a list (blank lines after it dropped), else after a blank line. The rest
/// of the file stays as it was.
pub fn append(path: &Path, text: &str, due: &str) -> Result<(), String> {
    let text = text.trim();
    if text.is_empty() || text.contains('\n') {
        return Err("A task is one line of text".into());
    }
    if !due.is_empty() && !is_day(due) {
        return Err("A due date is written YYYY-MM-DD".into());
    }
    let mut body = std::fs::read_to_string(path).map_err(|e| e.to_string())?;
    let line = if due.is_empty() {
        text.to_string()
    } else {
        with_date(text, DUE, due)
    };
    if !body.is_empty() && !body.ends_with('\n') {
        body.push('\n');
    }
    let last = body.trim_end().lines().last().unwrap_or("");
    let listy = {
        let l = last.trim_start();
        l.starts_with("- ")
            || l.starts_with("* ")
            || l.starts_with("+ ")
            || l == "-"
            || l.starts_with("- [")
    };
    if !body.trim().is_empty() && !listy {
        if !body.ends_with("\n\n") {
            body.push('\n');
        }
    } else if listy {
        // Blank lines after the last item go: the new one follows it
        let keep = body.trim_end().len();
        body.truncate(keep);
        body.push('\n');
    }
    let _ = writeln!(body, "- [ ] {line}");
    write_atomic(path, &body)
}

/// What a line of Markdown says, as plain words: `[[a|b]]` is b, `[x](y)` is x, the marks of emphasis go
pub fn plain(text: &str) -> String {
    let text = fili_ui::markdown::spans::stripped(text);
    let mut out = String::with_capacity(text.len());
    let mut rest = &*text;
    while !rest.is_empty() {
        if let Some(inner) = rest.strip_prefix("[[")
            && let Some(end) = inner.find("]]")
        {
            let link = &inner[..end];
            out.push_str(
                link.rsplit('|')
                    .next()
                    .unwrap_or(link)
                    .split('#')
                    .next()
                    .unwrap_or(link),
            );
            rest = &inner[end + 2..];
            continue;
        }
        if let Some(inner) = rest.strip_prefix('[')
            && let Some(end) = inner.find("](")
            && let Some(close) = inner[end..].find(')')
        {
            out.push_str(inner[..end].trim_start_matches('@'));
            rest = &inner[end + close + 1..];
            continue;
        }
        let c = rest.chars().next().unwrap_or(' ');
        if !matches!(c, '*' | '_' | '`' | '~' | '=') {
            out.push(c);
        }
        rest = &rest[c.len_utf8()..];
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// The tasks of a note
pub fn of_text(text: &str) -> Vec<Task> {
    if !text.contains("[ ]") && !text.contains("[x]") && !text.contains("[X]") {
        return Vec::new();
    }
    let d = doc::parse(text);
    let mut line = 1 + d.lead.lines().count();
    let mut out = Vec::new();
    for (block, b) in d.blocks.iter().enumerate() {
        if b.kind == "todo" {
            let fields = fields(&b.text);
            out.push(Task {
                block,
                line,
                depth: b.depth,
                done: b.checked,
                text: b.text.clone(),
                title: plain(&fields.description),
                fields,
            });
        }
        let source = if b.raw.is_empty() {
            doc::render(b)
        } else {
            b.raw.clone()
        };
        line += source.split('\n').count() + usize::try_from(b.blanks).unwrap_or(0);
    }
    out
}

/// The byte range of the field `marker` with its value and the space before it, when the text has one
fn field_range(text: &str, marker: &str) -> Option<(usize, usize)> {
    let mut from = 0;
    while let Some(i) = text[from..].find(marker) {
        let at = from + i;
        let mut end = at + marker.len();
        if text[end..].starts_with(VS16) {
            end += VS16.len_utf8();
        }
        let gap = text[end..].len() - text[end..].trim_start_matches(' ').len();
        let value_end = end + gap + 10;
        if text.get(end + gap..value_end).is_some_and(is_day) {
            let start = at - (text[..at].len() - text[..at].trim_end_matches(' ').len());
            return Some((start, value_end));
        }
        from = end;
    }
    None
}

/// Where a new field goes: at the end, before the done date, the cancelled date and the block link
fn insert_point(text: &str) -> usize {
    let (body, _) = split_block_link(text);
    let mut at = body.trim_end().len();
    for m in [DONE, CANCELLED] {
        if let Some((start, _)) = field_range(text, m) {
            at = at.min(start);
        }
    }
    at
}

/// The text with the date field `marker` set to `day`, or taken out when `day` is ""
pub fn with_date(text: &str, marker: &str, day: &str) -> String {
    let mut out = text.to_string();
    if let Some((start, end)) = field_range(text, marker) {
        out.replace_range(start..end, "");
    }
    if day.is_empty() {
        return out;
    }
    let at = if marker == DONE {
        split_block_link(&out).0.trim_end().len()
    } else {
        insert_point(&out)
    };
    let field = if at == 0 {
        format!("{marker} {day}")
    } else {
        format!(" {marker} {day}")
    };
    out.insert_str(at, &field);
    out
}

/// The text of a task ticked (✅ and the day, unless it has one) or unticked (its done date taken out)
pub fn with_done(text: &str, done: bool, today: &str) -> String {
    match (done, field_range(text, DONE).is_some()) {
        (true, false) => with_date(text, DONE, today),
        (false, true) => with_date(text, DONE, ""),
        _ => text.to_string(),
    }
}

/// Ticks or unticks the task of block `block` of the note at `path`, if its text is still `expect`: the same model as the
/// editor writes it (only that block changes). The new text of the block.
pub fn toggle(
    path: &Path,
    block: usize,
    expect: &str,
    done: bool,
    today: &str,
) -> Result<String, String> {
    let text = std::fs::read_to_string(path).map_err(|e| e.to_string())?;
    let mut d = doc::parse(&text);
    let b = d
        .blocks
        .get_mut(block)
        .filter(|b| b.kind == "todo" && b.text == expect)
        .ok_or("This task changed since it was listed")?;
    b.checked = done;
    b.text = with_done(&b.text, done, today);
    b.dirty = true;
    let new = b.text.clone();
    write_atomic(path, &doc::write(&d))?;
    Ok(new)
}

/// When a task is to be done: its due date, else its scheduled date ("" none)
pub fn when(t: &Task) -> &str {
    if t.fields.due.is_empty() {
        &t.fields.scheduled
    } else {
        &t.fields.due
    }
}

/// The group of an open task: "overdue", "today", "upcoming", "none"; a done one is "done"
pub fn group(t: &Task, today: &str) -> &'static str {
    let day = when(t);
    if t.done {
        "done"
    } else if day.is_empty() {
        "none"
    } else if day < today {
        "overdue"
    } else if day == today {
        "today"
    } else {
        "upcoming"
    }
}

/// Rank of a priority, highest first
pub fn rank(priority: &str) -> usize {
    match priority {
        "highest" => 0,
        "high" => 1,
        "medium" => 2,
        "" => 3,
        "low" => 4,
        _ => 5,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_fields_from_the_end() {
        let f = fields(
            "Pay the rent #home ⏫ 🔁 every month 📅 2026-12-31 ⏳ 2026-12-28 ✅ 2026-12-29 ^rent",
        );
        assert_eq!(f.due, "2026-12-31");
        assert_eq!(f.scheduled, "2026-12-28");
        assert_eq!(f.done_date, "2026-12-29");
        assert_eq!(f.recurrence, "every month");
        assert_eq!(f.priority, "high");
        assert_eq!(f.description, "Pay the rent #home");
        // Tags after the fields stay in the description, a variation selector is accepted
        let f = fields("Call 🛫\u{FE0F} 2026-01-02 #work");
        assert_eq!(f.start, "2026-01-02");
        assert_eq!(f.description, "Call #work");
        // A date in the text is not a field
        let f = fields("Meeting 📅 2026-12-10 notes about it");
        assert_eq!(f.due, "");
        assert_eq!(f.description, "Meeting 📅 2026-12-10 notes about it");
        assert_eq!(fields("bad 📅 2026-13-01").due, "");
    }

    #[test]
    fn lists_the_tasks_with_their_block_and_line() {
        let text = "---\ntags: [a]\n---\n\n# Title\n\n- [ ] one 📅 2026-12-20\n- [x] **two** [[Other|it]]\n  - [ ] nested\n\ntext - [ ] not\n\n```\n- [ ] code\n```\n";
        let t = of_text(text);
        assert_eq!(t.len(), 3);
        assert_eq!((t[0].block, t[0].line, t[0].done), (2, 7, false));
        assert_eq!(t[0].fields.due, "2026-12-20");
        assert_eq!(t[0].title, "one");
        assert_eq!(
            (t[1].line, t[1].done, t[1].title.as_str()),
            (8, true, "two it")
        );
        assert_eq!((t[2].line, t[2].depth), (9, 1));
    }

    #[test]
    fn sets_and_removes_dates() {
        assert_eq!(
            with_date("Buy bread", DUE, "2026-12-21"),
            "Buy bread 📅 2026-12-21"
        );
        assert_eq!(
            with_date("Buy 📅 2026-12-21 #x", DUE, "2026-12-24"),
            "Buy #x 📅 2026-12-24"
        );
        assert_eq!(with_date("Buy 📅 2026-12-21", DUE, ""), "Buy");
        assert_eq!(with_date("", DUE, "2026-12-21"), "📅 2026-12-21");
        assert_eq!(
            with_date("Buy ✅ 2026-12-20 ^b1", DUE, "2026-12-21"),
            "Buy 📅 2026-12-21 ✅ 2026-12-20 ^b1"
        );
        assert_eq!(
            with_done("Buy ^b1", true, "2026-12-20"),
            "Buy ✅ 2026-12-20 ^b1"
        );
        assert_eq!(
            with_done("Buy ✅ 2026-12-01", true, "2026-12-20"),
            "Buy ✅ 2026-12-01"
        );
        assert_eq!(with_done("Buy ✅ 2026-12-01", false, "2026-12-20"), "Buy");
    }

    #[test]
    fn ticks_in_the_file_and_leaves_the_rest_alone() {
        let dir = std::env::temp_dir().join(format!("carnet-tasks-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("n.md");
        let before = "Intro  with  odd   spacing\n\n*  [ ]  loose item\n- [ ] Buy bread 📅 2026-12-21\n- [ ] other\n\n\n| a |b|\n|-|-|\n";
        std::fs::write(&path, before).unwrap();
        let t = of_text(before);
        let bread = t.iter().find(|t| t.title == "Buy bread").unwrap();
        assert!(toggle(&path, bread.block, "stale", true, "2026-12-20").is_err());
        toggle(&path, bread.block, &bread.text, true, "2026-12-20").unwrap();
        let after = std::fs::read_to_string(&path).unwrap();
        assert_eq!(
            after,
            before.replace(
                "- [ ] Buy bread 📅 2026-12-21",
                "- [x] Buy bread 📅 2026-12-21 ✅ 2026-12-20"
            )
        );
        let t = of_text(&after);
        let bread = t.iter().find(|t| t.title == "Buy bread").unwrap();
        toggle(&path, bread.block, &bread.text, false, "2026-12-20").unwrap();
        assert_eq!(std::fs::read_to_string(&path).unwrap(), before);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn splits_what_was_written_from_the_fields() {
        let t = "Pay the rent #home ⏫ 🔁 every month 📅 2026-12-31 ✅ 2026-12-29 ^rent";
        assert_eq!(&t[..head_end(t)], "Pay the rent #home");
        assert_eq!(head_end("Buy bread  "), "Buy bread".len());
        assert_eq!(
            head_end("Meeting 📅 2026-12-10 notes"),
            "Meeting 📅 2026-12-10 notes".len()
        );
        assert_eq!(head_end("📅 2026-12-10"), 0);
        assert_eq!(head_end("Call ^b1"), 4);
    }

    #[test]
    fn sets_the_priority() {
        assert_eq!(with_priority("Buy", "high"), "Buy ⏫");
        assert_eq!(
            with_priority("Buy 📅 2026-12-21", "low"),
            "Buy 🔽 📅 2026-12-21"
        );
        assert_eq!(
            with_priority("Buy ⏫ 📅 2026-12-21", "highest"),
            "Buy 🔺 📅 2026-12-21"
        );
        assert_eq!(
            with_priority("Buy ⏫ 📅 2026-12-21", ""),
            "Buy 📅 2026-12-21"
        );
        assert_eq!(
            with_priority("Buy ✅ 2026-12-20 ^b", "medium"),
            "Buy 🔼 ✅ 2026-12-20 ^b"
        );
        // A priority emoji in the words stays
        assert_eq!(with_priority("Read ⏫ later", "low"), "Read ⏫ later 🔽");
        assert_eq!(
            fields(&with_priority("x 📅 2026-12-21", "lowest")).priority,
            "lowest"
        );
    }

    #[test]
    fn knows_a_list_by_its_front_matter() {
        assert!(is_list_front("type: todo"));
        assert!(is_list_front("tags: [a]\nType: \"Todo\""));
        assert!(!is_list_front("type: note"));
        assert!(!is_list_front("kind: todo"));
        let d = doc::parse(NEW_LIST);
        assert_eq!(
            d.blocks.iter().map(|b| b.kind.as_str()).collect::<Vec<_>>(),
            ["front", "todo"]
        );
        assert_eq!(doc::write(&d), NEW_LIST);
    }

    #[test]
    fn appends_a_task() {
        let dir = std::env::temp_dir().join(format!("carnet-append-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("l.md");
        std::fs::write(&path, "---\ntype: todo\n---\n\n- [ ] one\n\n").unwrap();
        append(&path, "two", "2026-12-24").unwrap();
        assert_eq!(
            std::fs::read_to_string(&path).unwrap(),
            "---\ntype: todo\n---\n\n- [ ] one\n- [ ] two 📅 2026-12-24\n"
        );
        std::fs::write(&path, "Intro").unwrap();
        append(&path, "x", "").unwrap();
        assert_eq!(
            std::fs::read_to_string(&path).unwrap(),
            "Intro\n\n- [ ] x\n"
        );
        assert!(append(&path, "a\nb", "").is_err());
        assert!(append(&path, "a", "24/12").is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn groups_by_day() {
        let t = |due: &str, scheduled: &str, done: bool| Task {
            done,
            fields: Fields {
                due: due.into(),
                scheduled: scheduled.into(),
                ..Fields::default()
            },
            ..Task::default()
        };
        let today = "2026-12-20";
        assert_eq!(group(&t("2026-12-19", "", false), today), "overdue");
        assert_eq!(group(&t("2026-12-20", "", false), today), "today");
        assert_eq!(group(&t("", "2026-12-20", false), today), "today");
        assert_eq!(
            group(&t("2027-01-01", "2026-12-01", false), today),
            "upcoming"
        );
        assert_eq!(group(&t("", "", false), today), "none");
        assert_eq!(group(&t("2026-12-01", "", true), today), "done");
    }
}
