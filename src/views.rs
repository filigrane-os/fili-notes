// Views: a table of notes, their names and their properties as columns. A view is a `.base` file of the vault, the
// format of Obsidian Bases, so the same view opens there. Only a part of that format is read and written:
//
//   filters:                          every line under `and:` must hold
//     and:
//       - 'file.ext == "md"'
//       - or:                         any of these (folders, or tags)
//           - 'file.inFolder("A")'
//           - 'file.inFolder("B")'
//       - 'file.hasTag("x", "y")'     any of these tags
//       - 'status == "open"'          a condition on a property
//   views:
//     - type: table
//       name: Table
//       order: [lines]                the columns
//       sort: [property, direction]
//
// What else filters ask for is not applied, and said (`partial`). A file that holds anything else is never rewritten
// (`foreign`): nothing of it would survive.
use fili_ui::markdown::props::Prop;
use serde::{Deserialize, Serialize};
use std::fmt::Write as _;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Cond {
    pub prop: String,
    /// "is", "not", "contains", "lacks" (does not contain), "starts", "ends", "gt", "lt", "empty", "filled"
    pub op: String,
    #[serde(default)]
    pub value: String,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Atom {
    Folder(String),
    Tag(String),
    Cond(Cond),
}

#[derive(Debug, Default, PartialEq)]
pub struct View {
    /// The `name:` of the table inside the file
    pub table: String,
    /// All of these hold; of one group, any
    pub groups: Vec<Vec<Atom>>,
    /// The columns, by property name (`file.name` the name of the note); empty: all there are
    pub order: Vec<String>,
    /// The column sorted by, and whether the largest comes first
    pub sort: Option<(String, bool)>,
    pub partial: bool,
    pub foreign: bool,
}

/// What the dialog of a view shows and gives back
#[derive(Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Def {
    pub folders: Vec<String>,
    pub tags: Vec<String>,
    pub conditions: Vec<Cond>,
}

const OPS: [(&str, &str); 4] = [("==", "is"), ("!=", "not"), (">", "gt"), ("<", "lt")];

fn under(value: &str, wanted: &str) -> bool {
    let (v, w) = (value.to_lowercase(), wanted.to_lowercase());
    v == w || v.strip_prefix(&w).is_some_and(|r| r.starts_with('/'))
}

/// The strings of `"a", "b"`
fn strings(s: &str) -> Option<Vec<String>> {
    let mut out = Vec::new();
    let mut chars = s.trim().chars().peekable();
    loop {
        let quote = chars.next().filter(|c| matches!(c, '"' | '\''))?;
        let mut item = String::new();
        loop {
            match chars.next()? {
                '\\' => item.push(chars.next()?),
                c if c == quote => break,
                c => item.push(c),
            }
        }
        out.push(item);
        while chars.peek() == Some(&' ') {
            chars.next();
        }
        match chars.next() {
            None => return Some(out),
            Some(',') => {
                while chars.peek() == Some(&' ') {
                    chars.next();
                }
            }
            Some(_) => return None,
        }
    }
}

fn call<'a>(line: &'a str, name: &str) -> Option<&'a str> {
    line.strip_prefix(name)?
        .strip_prefix('(')?
        .strip_suffix(')')
}

fn identifier(s: &str) -> bool {
    s.chars()
        .next()
        .is_some_and(|c| c.is_alphabetic() || c == '_')
        && s.chars().all(|c| c.is_alphanumeric() || c == '_')
}

/// `status`, `note.status` or `note["my property"]`; the name of the note is "file.name" here
fn property(s: &str) -> Option<String> {
    let s = s.trim();
    if s == "file.basename" {
        return Some("file.name".into());
    }
    if let Some(inner) = s.strip_prefix("note[").and_then(|x| x.strip_suffix(']')) {
        return strings(inner)?.pop();
    }
    let s = s.strip_prefix("note.").unwrap_or(s);
    identifier(s).then(|| s.to_string())
}

fn condition(x: &str) -> Option<Cond> {
    let cond = |prop: String, op: &str, value: String| {
        Some(Cond {
            prop,
            op: op.into(),
            value,
        })
    };
    if let Some(p) = x.strip_suffix(".isEmpty()") {
        return match p.strip_prefix('!') {
            Some(p) => cond(property(p)?, "filled", String::new()),
            None => cond(property(p)?, "empty", String::new()),
        };
    }
    for (method, op) in [
        (".contains(", "contains"),
        (".startsWith(", "starts"),
        (".endsWith(", "ends"),
    ] {
        let Some((p, rest)) = x.split_once(method) else {
            continue;
        };
        let value = strings(rest.strip_suffix(')')?)?.into_iter().next()?;
        return match p.strip_prefix('!') {
            Some(p) if op == "contains" => cond(property(p)?, "lacks", value),
            Some(_) => None,
            None => cond(property(p)?, op, value),
        };
    }
    let (sign, op) = OPS
        .iter()
        .find(|(sign, _)| x.contains(&format!(" {sign} ")))?;
    let (p, raw) = x.split_once(&format!(" {sign} "))?;
    let raw = raw.trim();
    let value = if let Some(date) = call(raw, "date") {
        strings(date)?.pop()?
    } else if raw.starts_with(['"', '\'']) {
        strings(raw)?.pop()?
    } else if raw == "true" || raw == "false" || raw.parse::<f64>().is_ok() {
        raw.to_string()
    } else {
        return None;
    };
    cond(property(p)?, op, value)
}

fn atoms(x: &str) -> Option<Vec<Atom>> {
    if let Some(inner) = call(x, "file.inFolder") {
        let f = strings(inner)?.pop()?;
        return Some(vec![Atom::Folder(f.trim_matches('/').to_string())]);
    }
    if let Some(inner) = call(x, "file.hasTag") {
        return Some(
            strings(inner)?
                .into_iter()
                .map(|t| Atom::Tag(t.trim_start_matches('#').to_string()))
                .collect(),
        );
    }
    if x.trim_start_matches('!').starts_with("file.")
        && !x.trim_start_matches('!').starts_with("file.basename")
    {
        return None;
    }
    condition(x).map(|c| vec![Atom::Cond(c)])
}

/// A line of YAML without the quotes a whole value may be written in
fn bare(s: &str) -> String {
    let s = s.trim();
    if let Some(inner) = s.strip_prefix('\'').and_then(|x| x.strip_suffix('\'')) {
        return inner.replace("''", "'");
    }
    match s.strip_prefix('"').and_then(|x| x.strip_suffix('"')) {
        Some(inner) => inner.replace("\\\"", "\"").replace("\\\\", "\\"),
        None => s.to_string(),
    }
}

// one linear parser of the .base format; splitting it would scatter the flow
#[allow(clippy::too_many_lines)]
pub fn parse(text: &str) -> View {
    #[derive(PartialEq)]
    enum List {
        None,
        Order,
        Sort,
    }
    let mut v = View::default();
    let (mut top, mut list, mut views) = (String::new(), List::None, 0);
    // The indentation of the `- or:` open now
    let mut any: Option<usize> = None;
    // A choice with a part that is not known: its other lines are passed over
    let mut skip: Option<usize> = None;
    for line in text.lines() {
        let t = line.trim();
        if t.is_empty() {
            continue;
        }
        if t.starts_with('#') {
            v.foreign = true;
            continue;
        }
        let indent = line.len() - line.trim_start().len();
        if skip.is_some_and(|a| indent > a) {
            continue;
        }
        skip = None;
        if indent == 0 && !t.starts_with('-') {
            top = t.split(':').next().unwrap_or("").to_string();
            list = List::None;
            any = None;
            if !matches!(t, "filters:" | "views:") {
                v.foreign = true;
                if top != "views" && top != "properties" {
                    v.partial = true;
                }
            }
        } else if top == "filters" {
            if t == "and:" && any.is_none() && v.groups.is_empty() {
                continue;
            }
            let Some(item) = t.strip_prefix("- ") else {
                v.partial = true;
                continue;
            };
            if any.is_some_and(|a| indent <= a) {
                any = None;
            }
            if item == "or:" && any.is_none() {
                any = Some(indent);
                v.groups.push(Vec::new());
                continue;
            }
            let x = bare(item);
            if x == "file.ext == \"md\"" && any.is_none() {
                continue;
            }
            match atoms(&x) {
                Some(more) if any.is_some() => {
                    if let Some(g) = v.groups.last_mut() {
                        g.extend(more);
                    }
                }
                Some(group) => v.groups.push(group),
                None => {
                    v.partial = true;
                    // A choice of which one part is not known cannot be applied at all
                    if let Some(a) = any.take() {
                        v.groups.pop();
                        skip = Some(a);
                    } else if item.ends_with(':') {
                        skip = Some(indent);
                    }
                }
            }
        } else if top == "views" {
            if let Some(kind) = t.strip_prefix("- type:") {
                views += 1;
                list = List::None;
                if views > 1 || kind.trim() != "table" {
                    v.foreign = true;
                    v.partial |= views == 1;
                }
            } else if views > 1 {
                // Past the first view: nothing more is read
            } else if let Some(name) = t.strip_prefix("name:") {
                v.table = bare(name);
                list = List::None;
            } else if t == "order:" {
                list = List::Order;
            } else if t == "sort:" {
                list = List::Sort;
            } else if list == List::Order && t.starts_with("- ") {
                let name = bare(&t[2..]);
                v.order
                    .push(name.strip_prefix("note.").unwrap_or(&name).to_string());
            } else if list == List::Sort && t.starts_with("- property:") {
                let name = bare(&t["- property:".len()..]);
                let name = name.strip_prefix("note.").unwrap_or(&name).to_string();
                if v.sort.is_some() {
                    v.foreign = true;
                } else {
                    v.sort = Some((name, false));
                }
            } else if list == List::Sort && t.starts_with("direction:") {
                if let Some(s) = v.sort.as_mut() {
                    s.1 = t.ends_with("DESC");
                }
            } else {
                v.foreign = true;
                v.partial |= t == "filters:";
                list = List::None;
            }
        } else {
            v.foreign = true;
        }
    }
    v
}

/// A value inside the double quotes of an expression
fn text_of(s: &str) -> String {
    format!(
        "\"{}\"",
        s.replace(['\n', '\r'], " ")
            .replace('\\', "\\\\")
            .replace('"', "\\\"")
    )
}

/// A YAML single quoted string
fn single(s: &str) -> String {
    format!("'{}'", s.replace('\'', "''"))
}

fn is_date(s: &str) -> bool {
    s.len() == 10
        && s.bytes().enumerate().all(|(i, b)| {
            if i == 4 || i == 7 {
                b == b'-'
            } else {
                b.is_ascii_digit()
            }
        })
}

fn expression(c: &Cond) -> String {
    let p = if c.prop == "file.name" {
        "file.basename".to_string()
    } else if identifier(&c.prop) {
        c.prop.clone()
    } else {
        format!("note[{}]", text_of(&c.prop))
    };
    let literal = || {
        if c.value == "true" || c.value == "false" || c.value.parse::<f64>().is_ok() {
            c.value.clone()
        } else {
            text_of(&c.value)
        }
    };
    let compared = || {
        if is_date(&c.value) {
            format!("date({})", text_of(&c.value))
        } else {
            literal()
        }
    };
    match c.op.as_str() {
        "empty" => format!("{p}.isEmpty()"),
        "filled" => format!("!{p}.isEmpty()"),
        "contains" => format!("{p}.contains({})", text_of(&c.value)),
        "lacks" => format!("!{p}.contains({})", text_of(&c.value)),
        "starts" => format!("{p}.startsWith({})", text_of(&c.value)),
        "ends" => format!("{p}.endsWith({})", text_of(&c.value)),
        "not" => format!("{p} != {}", literal()),
        "gt" => format!("{p} > {}", compared()),
        "lt" => format!("{p} < {}", compared()),
        _ => format!("{p} == {}", literal()),
    }
}

impl View {
    /// What the dialog can show of it; none when the filters say more than it can
    pub fn def(&self) -> Option<Def> {
        let mut def = Def::default();
        for group in &self.groups {
            match group.first()? {
                Atom::Folder(_) if def.folders.is_empty() => {
                    for a in group {
                        let Atom::Folder(f) = a else { return None };
                        def.folders.push(f.clone());
                    }
                }
                Atom::Tag(_) if def.tags.is_empty() => {
                    for a in group {
                        let Atom::Tag(t) = a else { return None };
                        def.tags.push(t.clone());
                    }
                }
                Atom::Cond(c) if group.len() == 1 => def.conditions.push(c.clone()),
                _ => return None,
            }
        }
        Some(def)
    }

    /// The file may be written again without losing anything
    pub fn editable(&self) -> bool {
        !self.partial && !self.foreign && self.def().is_some()
    }

    pub fn set(&mut self, def: &Def) {
        self.groups.clear();
        if !def.folders.is_empty() {
            self.groups
                .push(def.folders.iter().cloned().map(Atom::Folder).collect());
        }
        if !def.tags.is_empty() {
            self.groups
                .push(def.tags.iter().cloned().map(Atom::Tag).collect());
        }
        for c in def.conditions.iter().filter(|c| !c.prop.is_empty()) {
            self.groups.push(vec![Atom::Cond(c.clone())]);
        }
    }

    pub fn render(&self) -> String {
        let mut out = String::from("filters:\n  and:\n    - 'file.ext == \"md\"'\n");
        for group in &self.groups {
            let tags: Vec<String> = group
                .iter()
                .filter_map(|a| match a {
                    Atom::Tag(t) => Some(text_of(t)),
                    _ => None,
                })
                .collect();
            // Several tags in one call mean any of them
            if !tags.is_empty() && tags.len() == group.len() {
                let x = format!("file.hasTag({})", tags.join(", "));
                let _ = writeln!(out, "    - {}", single(&x));
                continue;
            }
            let lines: Vec<String> = group
                .iter()
                .map(|a| match a {
                    Atom::Folder(f) => single(&format!("file.inFolder({})", text_of(f))),
                    Atom::Tag(t) => single(&format!("file.hasTag({})", text_of(t))),
                    Atom::Cond(c) => single(&expression(c)),
                })
                .collect();
            match lines.as_slice() {
                [one] => {
                    let _ = writeln!(out, "    - {one}");
                }
                many => {
                    out.push_str("    - or:\n");
                    for l in many {
                        let _ = writeln!(out, "        - {l}");
                    }
                }
            }
        }
        let name = if self.table.is_empty() {
            "Table"
        } else {
            &self.table
        };
        let _ = write!(out, "views:\n  - type: table\n    name: {name}\n");
        if !self.order.is_empty() {
            out.push_str("    order:\n");
            for c in &self.order {
                let _ = writeln!(out, "      - {c}");
            }
        }
        if let Some((column, down)) = &self.sort {
            let way = if *down { "DESC" } else { "ASC" };
            let _ = write!(
                out,
                "    sort:\n      - property: {column}\n        direction: {way}\n"
            );
        }
        out
    }

    /// Whether a note of this folder, with this name, these tags and properties, is one of the view
    pub fn holds(&self, folder: &str, name: &str, tags: &[String], props: &[Prop]) -> bool {
        self.groups.iter().all(|group| {
            group.is_empty()
                || group.iter().any(|a| match a {
                    Atom::Folder(f) => under(folder, f),
                    Atom::Tag(t) => tags.iter().any(|x| under(x, t)),
                    Atom::Cond(c) => matches(c, name, props),
                })
        })
    }
}

// a filter compares the numbers as written: exact equality is the rule
#[allow(clippy::float_cmp)]
pub fn matches(c: &Cond, name: &str, props: &[Prop]) -> bool {
    let named = c.prop == "file.name";
    let prop = props
        .iter()
        .find(|p| !named && p.kind != "raw" && p.key == c.prop);
    let list = prop.filter(|p| p.kind == "list").map(|p| &p.items);
    let value = if named {
        name
    } else {
        prop.map_or("", |p| p.value.as_str())
    };
    let empty = list.map_or(value.is_empty(), Vec::is_empty);
    let wanted = c.value.to_lowercase();
    let numbers = || Some((value.parse::<f64>().ok()?, c.value.parse::<f64>().ok()?));
    let is = || match list {
        Some(items) => items.len() == 1 && items[0].to_lowercase() == wanted,
        None => numbers().map_or(value.to_lowercase() == wanted, |(a, b)| a == b),
    };
    let contains = || match list {
        Some(items) => items.iter().any(|x| x.to_lowercase() == wanted),
        None => !empty && value.to_lowercase().contains(&wanted),
    };
    let any = |holds: &dyn Fn(&str) -> bool| match list {
        Some(items) => items.iter().any(|x| holds(&x.to_lowercase())),
        None => !empty && holds(&value.to_lowercase()),
    };
    match c.op.as_str() {
        "empty" => empty,
        "filled" => !empty,
        "contains" => contains(),
        "lacks" => !contains(),
        "starts" => any(&|x| x.starts_with(&wanted)),
        "ends" => any(&|x| x.ends_with(&wanted)),
        "is" => is(),
        "not" => !is(),
        "gt" => !empty && numbers().map_or(value > c.value.as_str(), |(a, b)| a > b),
        "lt" => !empty && numbers().map_or(value < c.value.as_str(), |(a, b)| a < b),
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use fili_ui::markdown::props::read;

    fn cond(prop: &str, op: &str, value: &str) -> Cond {
        Cond {
            prop: prop.into(),
            op: op.into(),
            value: value.into(),
        }
    }

    #[test]
    fn a_view_made_here_is_read_back() {
        let def = Def {
            folders: vec!["Work/It's".into(), "A \"b\"".into()],
            tags: vec!["roman".into(), "essai".into()],
            conditions: vec![
                cond("status", "is", "en cours"),
                cond("my prop", "not", "3"),
                cond("due", "gt", "2026-01-01"),
                cond("author", "contains", "o'x"),
                cond("done", "empty", ""),
                cond("read", "filled", ""),
                cond("n", "lt", "5"),
                cond("file.name", "contains", "a"),
                cond("status", "lacks", "x"),
                cond("file.name", "starts", "b"),
                cond("my prop", "ends", "c"),
            ],
        };
        let mut v = View {
            table: "Table".into(),
            order: vec!["file.name".into(), "status".into()],
            sort: Some(("status".into(), true)),
            ..View::default()
        };
        v.set(&def);
        let text = v.render();
        assert!(text.contains("date(\"2026-01-01\")"), "{text}");
        let back = parse(&text);
        assert_eq!(back, v, "{text}");
        assert_eq!(back.def(), Some(def));
        assert!(back.editable());
        assert!(parse(&View::default().render()).editable());
    }

    #[test]
    fn what_is_not_read_is_not_applied_nor_rewritten() {
        let v = parse(
            "filters:\n  and:\n    - file.inFolder(\"A\")\nviews:\n  - type: table\n    name: T\n    columnSize:\n      file.name: 200\n",
        );
        assert!(!v.partial && v.foreign && !v.editable());
        assert!(parse("filters:\n  and:\n    - price + 1 > 2\n").partial);
        assert!(parse("filters:\n  not:\n    - file.hasTag(\"x\")\n").partial);
        assert!(parse("formulas:\n  a: b\n").partial);
        assert!(parse("views:\n  - type: cards\n").partial);
        // A choice with one unknown part is dropped whole, not narrowed
        let v = parse(
            "filters:\n  and:\n    - or:\n        - file.hasTag(\"x\")\n        - file.size > 1\n        - file.hasTag(\"y\")\n",
        );
        assert!(v.partial && v.holds("", "", &[], &[]), "{v:?}");
        // Two lines under `and` are both asked: shown, not editable in the dialog
        let v = parse("filters:\n  and:\n    - file.hasTag(\"x\")\n    - file.hasTag(\"y\")\n");
        assert!(!v.partial && v.def().is_none());
        assert!(!v.holds("", "", &["x".into()], &[]));
        assert!(v.holds("", "", &["x".into(), "y".into()], &[]));
    }

    #[test]
    fn conditions_on_properties() {
        let p =
            read("status: Open\nrating: 4\ndue: 2026-03-01\nwho: [ann, bob]\ndone: true\nblank:");
        let yes =
            |prop: &str, op: &str, value: &str| matches(&cond(prop, op, value), "My Note", &p);
        assert!(yes("file.name", "starts", "my") && yes("file.name", "ends", "NOTE"));
        assert!(yes("file.name", "lacks", "x") && !yes("status", "lacks", "pe"));
        assert!(yes("who", "starts", "bo") && !yes("missing", "starts", ""));
        assert!(yes("status", "is", "open") && !yes("status", "not", "open"));
        assert!(yes("rating", "is", "4.0") && yes("rating", "gt", "3"));
        assert!(!yes("rating", "lt", "3"));
        assert!(yes("due", "gt", "2026-01-01") && yes("due", "lt", "2027-01-01"));
        assert!(yes("who", "contains", "Ann") && !yes("who", "contains", "an"));
        assert!(yes("status", "contains", "pe") && yes("done", "is", "true"));
        assert!(yes("blank", "empty", "") && yes("missing", "empty", ""));
        assert!(yes("who", "filled", "") && !yes("missing", "gt", "0"));
    }
}
