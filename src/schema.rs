// What the front matter of a note cannot say: the type of a property (select, status...) and the colours of its values.
// Kept in the vault, in `.carnet/properties.json` (a dot folder: neither Carnet nor Obsidian lists it), so that it
// travels with the notes. The notes stay plain Markdown without it.
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Choice {
    pub name: String,
    /// A hue of the theme, "" the one that follows from the name
    #[serde(default)]
    pub color: String,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Property {
    /// "text", "number", "select", "multi", "status"..., "" none chosen
    #[serde(default, rename = "type")]
    pub kind: String,
    #[serde(default)]
    pub options: Vec<Choice>,
    /// Values still in use in notes that were taken out of the options: not offered again until chosen anew
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub hidden: Vec<String>,
}

pub type Schema = BTreeMap<String, Property>;

/// A status starts with these
const STATUS: [(&str, &str); 3] = [
    ("To do", "gray"),
    ("In progress", "blue"),
    ("Done", "green"),
];

fn file(root: &Path) -> PathBuf {
    root.join(".carnet/properties.json")
}

fn read(root: &Path) -> Result<Schema, String> {
    match std::fs::read_to_string(file(root)) {
        Ok(text) => serde_json::from_str(&text)
            .ok()
            .ok_or("the properties file cannot be read".into()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Schema::new()),
        Err(e) => Err(e.to_string()),
    }
}

pub fn load(root: &Path) -> Schema {
    read(root).unwrap_or_default()
}

/// A change written; a file that cannot be read is never written over
fn change(root: &Path, apply: impl FnOnce(&mut Schema)) -> Result<(), String> {
    let mut schema = read(root)?;
    apply(&mut schema);
    let path = file(root);
    std::fs::create_dir_all(root.join(".carnet")).map_err(|e| e.to_string())?;
    let text = serde_json::to_string_pretty(&schema).map_err(|e| e.to_string())?;
    crate::vault::write_atomic(&path, &(text + "\n"))
}

pub fn set_type(root: &Path, key: &str, kind: &str) -> Result<(), String> {
    change(root, |s| {
        let p = s.entry(key.to_string()).or_default();
        p.kind = kind.to_string();
        if kind == "status" && p.options.is_empty() {
            p.options = STATUS
                .iter()
                .map(|(name, color)| Choice {
                    name: name.to_string(),
                    color: color.to_string(),
                })
                .collect();
        }
    })
}

/// An option made, or coloured
pub fn set_option(root: &Path, key: &str, name: &str, color: &str) -> Result<(), String> {
    change(root, |s| {
        let p = s.entry(key.to_string()).or_default();
        p.hidden.retain(|h| h != name);
        match p.options.iter_mut().find(|o| o.name == name) {
            Some(o) if !color.is_empty() => o.color = color.to_string(),
            Some(_) => {}
            None => p.options.push(Choice {
                name: name.to_string(),
                color: color.to_string(),
            }),
        }
    })
}

pub fn remove_option(root: &Path, key: &str, name: &str) -> Result<(), String> {
    change(root, |s| {
        if let Some(p) = s.get_mut(key) {
            p.options.retain(|o| o.name != name);
            if !p.hidden.iter().any(|h| h == name) {
                p.hidden.push(name.to_string());
            }
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn types_and_colours_are_kept_in_the_vault() {
        let root = std::env::temp_dir().join(format!("fili-notes-schema-{}", std::process::id()));
        std::fs::create_dir_all(&root).unwrap();
        assert!(load(&root).is_empty());
        set_type(&root, "state", "status").unwrap();
        set_option(&root, "state", "Done", "red").unwrap();
        set_option(&root, "state", "Later", "").unwrap();
        remove_option(&root, "state", "To do").unwrap();
        let p = &load(&root)["state"];
        assert_eq!(p.kind, "status");
        let names: Vec<(&str, &str)> = p
            .options
            .iter()
            .map(|o| (o.name.as_str(), o.color.as_str()))
            .collect();
        assert_eq!(
            names,
            [("In progress", "blue"), ("Done", "red"), ("Later", "")]
        );
        // A value in use that was taken out of the options stays out until it is made again
        remove_option(&root, "state", "Later").unwrap();
        assert_eq!(load(&root)["state"].hidden, ["To do", "Later"]);
        set_option(&root, "state", "Later", "").unwrap();
        assert_eq!(load(&root)["state"].hidden, ["To do"]);
        // A file made by hand and broken stays as it is
        std::fs::write(file(&root), "{ not json").unwrap();
        assert!(set_type(&root, "x", "text").is_err());
        assert_eq!(std::fs::read_to_string(file(&root)).unwrap(), "{ not json");
        std::fs::remove_dir_all(&root).unwrap();
    }
}
