// Views: a table of notes, their names and their properties as columns. A view is a `.base` file of the vault, the
// format of Obsidian Bases, so the same view opens there. Only a part of that format is read: the notes of a folder
// (`file.inFolder("x")`) and of a tag (`file.hasTag("x")`), all of them together, and the order of the columns. What
// else a file asks for is not applied, and said (`partial`). A view is written once, when made: never rewritten.

#[derive(Debug, Default, PartialEq)]
pub struct View {
    pub folders: Vec<String>,
    pub tags: Vec<String>,
    /// The columns the file asks for, by property name (`file.name` the name of the note); empty: all there are
    pub order: Vec<String>,
    /// The file asks for something that is not applied here
    pub partial: bool,
}

fn call<'a>(line: &'a str, name: &str) -> Option<&'a str> {
    let inner = line
        .strip_prefix(name)?
        .strip_prefix('(')?
        .strip_suffix(')')?;
    let inner = inner.trim();
    let quote = inner.chars().next().filter(|c| matches!(c, '"' | '\''))?;
    inner.strip_prefix(quote)?.strip_suffix(quote)
}

/// A line of YAML without the quotes a whole condition may be written in
fn bare(s: &str) -> String {
    let s = s.trim();
    match s.strip_prefix('\'').and_then(|x| x.strip_suffix('\'')) {
        Some(inner) => inner.replace("''", "'"),
        None => s.to_string(),
    }
}

pub fn parse(text: &str) -> View {
    let mut v = View::default();
    // The top key we are under, and whether the lines are those of `order`
    let (mut top, mut order, mut views) = ("", false, 0);
    for line in text.lines() {
        let t = line.trim();
        if t.is_empty() || t.starts_with('#') {
            continue;
        }
        if !line.starts_with([' ', '\t', '-']) {
            top = t.split(':').next().unwrap_or("");
            order = false;
            // `filters: 'condition'` on one line, formulas and the like are not read
            if !matches!(top, "filters" | "views") || (top == "filters" && t != "filters:") {
                v.partial = true;
            }
            continue;
        }
        if top == "filters" {
            let item = t.strip_prefix("- ").map(bare);
            let item = item.as_deref();
            match item {
                Some(x) if x == "file.ext == \"md\"" => {}
                Some(x) => {
                    if let Some(f) = call(x, "file.inFolder") {
                        v.folders.push(f.trim_matches('/').to_string());
                    } else if let Some(tag) = call(x, "file.hasTag") {
                        v.tags.push(tag.trim_start_matches('#').to_string());
                    } else {
                        v.partial = true;
                    }
                }
                None if t == "and:" => {}
                None => v.partial = true,
            }
        } else if top == "views" {
            if t.starts_with("- type:") {
                views += 1;
                order = false;
                if views == 1 && t != "- type: table" {
                    v.partial = true;
                }
            } else if views > 1 {
                continue;
            } else if t == "order:" {
                order = true;
            } else if order && t.starts_with("- ") {
                let name = bare(&t[2..]);
                let name = name.trim_matches('"');
                v.order
                    .push(name.strip_prefix("note.").unwrap_or(name).to_string());
            } else {
                order = false;
                // A filter or a sort of the view itself
                if t == "filters:" {
                    v.partial = true;
                }
            }
        }
    }
    v
}

fn quoted(s: &str) -> String {
    // Inside a YAML single quoted string, holding an expression with a double quoted one
    s.replace('\\', "").replace('"', "").replace('\'', "''")
}

/// The file of a new view of a filter of the sidebar ("", "folder:x", "tag:x")
pub fn render(filter: &str) -> String {
    let mut out = String::from("filters:\n  and:\n    - 'file.ext == \"md\"'\n");
    match filter.split_once(':') {
        Some(("folder", f)) => {
            out.push_str(&format!("    - 'file.inFolder(\"{}\")'\n", quoted(f)));
        }
        Some(("tag", t)) => {
            out.push_str(&format!("    - 'file.hasTag(\"{}\")'\n", quoted(t)));
        }
        _ => {}
    }
    out.push_str("views:\n  - type: table\n    name: Table\n");
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_view_made_here_is_read_back() {
        assert_eq!(parse(&render("")), View::default());
        assert_eq!(parse(&render("folder:Work/It's")).folders, ["Work/It's"]);
        let v = parse(&render("tag:book"));
        assert_eq!(
            (v.tags.as_slice(), v.partial),
            (["book".to_string()].as_slice(), false)
        );
    }

    #[test]
    fn a_view_of_obsidian_is_read_and_what_is_not_applied_is_said() {
        let v = parse(
            "filters:\n  and:\n    - file.inFolder(\"A\")\n    - file.hasTag(\"x\")\nviews:\n  - type: table\n    name: T\n    order:\n      - file.name\n      - note.status\n      - due\n",
        );
        assert_eq!(v.folders, ["A"]);
        assert_eq!(v.order, ["file.name", "status", "due"]);
        assert!(!v.partial);
        assert!(parse("filters:\n  or:\n    - file.hasTag(\"x\")\n").partial);
        assert!(parse("filters:\n  and:\n    - price > 2\n").partial);
        assert!(parse("formulas:\n  a: b\n").partial);
        assert!(parse("views:\n  - type: cards\n").partial);
    }
}
