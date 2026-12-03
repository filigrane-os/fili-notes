// The properties of a note (its front matter) as fields. A YAML subset, on purpose: `key: text`, `key: [a, b]` or a list
// of `- a` lines, `key: true`. Anything else (nested values, comments, block text) is kept as it is and shown as source.
// An edit rewrites the lines of its own property; the others stay byte for byte.
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Default, Serialize, PartialEq)]
pub struct Prop {
    pub key: String,
    /// "text", "date", "list", "check" or "raw"
    pub kind: String,
    pub value: String,
    pub items: Vec<String>,
    /// The lines it was read from
    #[serde(skip)]
    pub source: Vec<String>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Edit {
    /// A new property, named "property" (then "property 2"...)
    #[default]
    Add,
    Value(usize, String),
    Items(usize, Vec<String>),
    Check(usize, bool),
    Name(usize, String),
    Remove(usize),
}

fn unquote(s: &str) -> String {
    let s = s.trim();
    if s.len() >= 2 && s.starts_with('"') && s.ends_with('"') {
        let mut out = String::new();
        let mut chars = s[1..s.len() - 1].chars();
        while let Some(c) = chars.next() {
            match c {
                '\\' => out.extend(chars.next()),
                c => out.push(c),
            }
        }
        out
    } else if s.len() >= 2 && s.starts_with('\'') && s.ends_with('\'') {
        s[1..s.len() - 1].replace("''", "'")
    } else {
        s.to_string()
    }
}

/// A value as YAML writes it: quoted only when it would be read as something else
fn quote(s: &str, in_list: bool) -> String {
    let needs = s != s.trim()
        || s.starts_with([
            '[', ']', '{', '}', '#', '&', '*', '!', '|', '>', '\'', '"', '%', '@', '`', ',',
        ])
        || s.starts_with("- ")
        || s.starts_with("? ")
        || s.contains(": ")
        || s.ends_with(':')
        || s.contains(" #")
        || (in_list && s.contains([',', '[', ']']));
    if needs {
        format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\""))
    } else {
        s.to_string()
    }
}

/// The items of `[a, "b, c"]`, without the brackets
fn split_flow(s: &str) -> Vec<String> {
    let (mut out, mut item, mut quoted, mut escaped) = (Vec::new(), String::new(), None, false);
    for c in s.chars() {
        if escaped {
            escaped = false;
        } else if c == '\\' && quoted == Some('"') {
            escaped = true;
        } else if quoted == Some(c) {
            quoted = None;
        } else if quoted.is_none() && (c == '"' || c == '\'') && item.trim().is_empty() {
            quoted = Some(c);
        } else if quoted.is_none() && c == ',' {
            out.push(unquote(&item));
            item.clear();
            continue;
        }
        item.push(c);
    }
    if !item.trim().is_empty() {
        out.push(unquote(&item));
    }
    out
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

/// `key: rest` of a line that starts a property
fn key_line(l: &str) -> Option<(&str, &str)> {
    if l.starts_with([' ', '\t', '#', '-', '[', '{', '"', '\'']) {
        return None;
    }
    let (key, rest) = l.split_once(':')?;
    (!key.trim().is_empty() && (rest.is_empty() || rest.starts_with([' ', '\t'])))
        .then(|| (key.trim_end(), rest.trim()))
}

fn read_one(lines: &[&str]) -> Prop {
    let mut p = Prop {
        kind: "raw".into(),
        value: lines.join("\n"),
        source: lines.iter().map(|l| l.to_string()).collect(),
        ..Prop::default()
    };
    let Some((key, rest)) = key_line(lines[0]) else {
        return p;
    };
    let below = &lines[1..];
    let (kind, value, items) = if !below.is_empty() {
        let items: Option<Vec<String>> = below
            .iter()
            .map(|l| {
                let item = l.trim_start().strip_prefix("- ")?.trim();
                // A nested value or a comment is not a plain item
                let plain = item.starts_with(['"', '\''])
                    || (!item.starts_with(['[', '{'])
                        && !item.contains(": ")
                        && !item.contains(" #"));
                plain.then(|| unquote(item))
            })
            .collect();
        match items {
            Some(items) if rest.is_empty() => ("list", String::new(), items),
            _ => return p,
        }
    } else if rest.starts_with('[') && rest.ends_with(']') && !rest.starts_with("[[") {
        ("list", String::new(), split_flow(&rest[1..rest.len() - 1]))
    } else if rest == "true" || rest == "false" {
        ("check", rest.to_string(), Vec::new())
    } else if rest.starts_with(['{', '|', '>', '&', '*', '['])
        || (!rest.starts_with(['"', '\'']) && rest.contains(" #"))
    {
        return p;
    } else if rest.is_empty() && matches!(key, "tags" | "aliases") {
        ("list", String::new(), Vec::new())
    } else {
        let v = unquote(rest);
        (if is_date(&v) { "date" } else { "text" }, v, Vec::new())
    };
    p.key = key.to_string();
    p.kind = kind.to_string();
    p.value = value;
    p.items = items;
    p
}

/// The properties of the lines of a front matter
pub fn read(text: &str) -> Vec<Prop> {
    let lines: Vec<&str> = text.split('\n').collect();
    let mut out = Vec::new();
    let mut i = 0;
    while i < lines.len() {
        let mut end = i + 1;
        if key_line(lines[i]).is_some() {
            while end < lines.len()
                && (lines[end].starts_with([' ', '\t'])
                    || lines[end].starts_with("- ")
                    || lines[end] == "-")
            {
                end += 1;
            }
        }
        if !(end == i + 1 && lines[i].trim().is_empty() && text.is_empty()) {
            out.push(read_one(&lines[i..end]));
        }
        i = end;
    }
    out
}

fn list_lines(p: &Prop, items: &[String]) -> Vec<String> {
    // A list written line by line stays so
    if p.source.len() > 1 && !items.is_empty() {
        let indent: String = p.source[1]
            .chars()
            .take_while(|c| c.is_whitespace())
            .collect();
        let mut out = vec![format!("{}:", p.key)];
        out.extend(
            items
                .iter()
                .map(|x| format!("{indent}- {}", quote(x, false))),
        );
        return out;
    }
    let inner: Vec<String> = items.iter().map(|x| quote(x, true)).collect();
    vec![format!("{}: [{}]", p.key, inner.join(", "))]
}

fn value_line(key: &str, value: &str) -> String {
    if value.is_empty() {
        format!("{key}:")
    } else {
        format!("{key}: {}", quote(value, false))
    }
}

/// A name a property can have
fn clean_key(name: &str) -> String {
    name.chars()
        .filter(|c| !c.is_control() && *c != ':')
        .collect::<String>()
        .trim()
        .trim_start_matches(['#', '-', '[', '{', '"', '\''])
        .trim()
        .to_string()
}

/// The front matter after an edit; empty when the last property is gone
pub fn edit(text: &str, change: &Edit) -> String {
    let mut props = read(text);
    let taken = |props: &[Prop], name: &str, but: Option<usize>| {
        props
            .iter()
            .enumerate()
            .any(|(i, p)| Some(i) != but && p.key.eq_ignore_ascii_case(name))
    };
    match change {
        Edit::Add => {
            let mut name = "property".to_string();
            let mut n = 1;
            while taken(&props, &name, None) {
                n += 1;
                name = format!("property {n}");
            }
            props.push(Prop {
                source: vec![format!("{name}:")],
                key: name,
                kind: "text".into(),
                ..Prop::default()
            });
        }
        Edit::Remove(i) => {
            if *i < props.len() {
                props.remove(*i);
            }
        }
        Edit::Name(i, name) => {
            let name = clean_key(name);
            if !name.is_empty()
                && !taken(&props, &name, Some(*i))
                && let Some(p) = props.get_mut(*i).filter(|p| p.kind != "raw")
            {
                if let Some(rest) = p.source[0].split_once(':').map(|(_, r)| r.to_string()) {
                    p.source[0] = format!("{name}:{rest}");
                }
                p.key = name;
                // The names Obsidian reads as lists
                if matches!(p.key.as_str(), "tags" | "aliases") && p.value.is_empty() {
                    p.kind = "list".into();
                }
            }
        }
        Edit::Value(i, value) => {
            if let Some(p) = props.get_mut(*i).filter(|p| p.kind != "raw") {
                let value = value.replace(['\n', '\r'], " ");
                // Typed as a list: it becomes one
                p.source =
                    if value.starts_with('[') && value.ends_with(']') && !value.starts_with("[[") {
                        vec![format!("{}: {value}", p.key)]
                    } else if value == "true" || value == "false" {
                        vec![format!("{}: {value}", p.key)]
                    } else {
                        vec![value_line(&p.key, &value)]
                    };
            }
        }
        Edit::Items(i, items) => {
            if let Some(p) = props.get_mut(*i).filter(|p| p.kind != "raw") {
                p.source = list_lines(p, items);
            }
        }
        Edit::Check(i, on) => {
            if let Some(p) = props.get_mut(*i).filter(|p| p.kind != "raw") {
                p.source = vec![format!("{}: {on}", p.key)];
            }
        }
    }
    props
        .iter()
        .flat_map(|p| p.source.iter().map(String::as_str))
        .collect::<Vec<_>>()
        .join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    const FRONT: &str = "tags: [a, \"b, c\"]\naliases:\n  - X\n# a comment\ndone: false\ndue: 2026-12-04\ntitle: \"a: b\"\nnested:\n  k: v\nnote: x # why";

    #[test]
    fn properties_are_read_and_the_rest_stays_source() {
        let p = read(FRONT);
        let kinds: Vec<&str> = p.iter().map(|p| p.kind.as_str()).collect();
        assert_eq!(
            kinds,
            ["list", "list", "raw", "check", "date", "text", "raw", "raw"]
        );
        assert_eq!(p[0].items, ["a", "b, c"]);
        assert_eq!(p[1].items, ["X"]);
        assert_eq!(p[5].value, "a: b");
        assert!(read("").is_empty());
    }

    #[test]
    fn an_edit_rewrites_its_property_only() {
        // Nothing changed: the same text
        assert_eq!(edit(FRONT, &Edit::Remove(99)), FRONT);
        let t = edit(FRONT, &Edit::Check(3, true));
        assert_eq!(t, FRONT.replace("done: false", "done: true"));
        let t = edit(FRONT, &Edit::Items(1, vec!["X".into(), "Y".into()]));
        assert_eq!(t, FRONT.replace("  - X", "  - X\n  - Y"));
        let t = edit(FRONT, &Edit::Items(0, vec!["a".into()]));
        assert_eq!(t, FRONT.replace("[a, \"b, c\"]", "[a]"));
        let t = edit(FRONT, &Edit::Value(5, "c: d \"e\"".into()));
        assert_eq!(read(&t)[5].value, "c: d \"e\"");
        let t = edit(FRONT, &Edit::Name(4, "when".into()));
        assert_eq!(t, FRONT.replace("due:", "when:"));
        // A name already taken, or a source entry, is not touched
        assert_eq!(edit(FRONT, &Edit::Name(4, "Tags".into())), FRONT);
        assert_eq!(edit(FRONT, &Edit::Value(6, "x".into())), FRONT);
    }

    #[test]
    fn properties_are_added_and_removed() {
        let t = edit("", &Edit::Add);
        assert_eq!(t, "property:");
        let t = edit(&t, &Edit::Add);
        assert_eq!(t, "property:\nproperty 2:");
        let t = edit(&t, &Edit::Name(0, "tags".into()));
        assert_eq!(read(&t)[0].kind, "list");
        let t = edit(&t, &Edit::Items(0, vec!["x".into()]));
        assert_eq!(t, "tags: [x]\nproperty 2:");
        let t = edit(&edit(&t, &Edit::Remove(1)), &Edit::Remove(0));
        assert_eq!(t, "");
    }
}
