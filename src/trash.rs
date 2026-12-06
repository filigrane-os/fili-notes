// The notes of the vault that are in the trash, and putting one back. Read from the trash folders themselves (the
// freedesktop.org Trash specification): the one of the home, and the one at the top of the vault's file system.
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

use serde::Serialize;

#[derive(Debug, Serialize)]
pub struct Trashed {
    /// The `.trashinfo` file: names the entry
    pub id: String,
    pub title: String,
    /// The folder of the vault it was in, "" at its root
    pub folder: String,
    /// "YYYY-MM-DD HH:MM", local
    pub deleted: String,
    /// A view (`.base`), not a note
    pub view: bool,
    /// A folder, with what it holds
    pub directory: bool,
    #[serde(skip)]
    origin: PathBuf,
    #[serde(skip)]
    file: PathBuf,
}

/// The trash folders a file of `root` can be in, each with the folder its relative paths start from
fn bins(root: &Path) -> Vec<(PathBuf, PathBuf)> {
    let data = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| crate::vault::expand("~/.local/share"));
    let mut bins = vec![(data.join("Trash"), data)];
    // Another file system: the trash at its top
    if let Ok(device) = std::fs::metadata(root).map(|m| m.dev()) {
        let top = root
            .ancestors()
            .take_while(|p| std::fs::metadata(p).is_ok_and(|m| m.dev() == device))
            .last();
        if let Some(top) = top {
            // SAFETY: getuid cannot fail
            let uid = unsafe { libc::getuid() };
            bins.push((top.join(format!(".Trash-{uid}")), top.into()));
            bins.push((top.join(".Trash").join(uid.to_string()), top.into()));
        }
    }
    bins
}

fn decode(text: &str) -> PathBuf {
    use std::os::unix::ffi::OsStringExt;
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let hex = (bytes[i] == b'%')
            .then(|| bytes.get(i + 1..i + 3))
            .flatten()
            .and_then(|h| std::str::from_utf8(h).ok())
            .and_then(|h| u8::from_str_radix(h, 16).ok());
        match hex {
            Some(byte) => {
                out.push(byte);
                i += 3;
            }
            None => {
                out.push(bytes[i]);
                i += 1;
            }
        }
    }
    std::ffi::OsString::from_vec(out).into()
}

/// The notes and views that were in `root`, the last thrown away first. Dot folders are left out, as in the vault
pub fn list(root: &Path) -> Vec<Trashed> {
    list_in(root, bins(root))
}

fn list_in(root: &Path, bins: Vec<(PathBuf, PathBuf)>) -> Vec<Trashed> {
    let mut found = Vec::new();
    for (bin, base) in bins {
        let Ok(entries) = std::fs::read_dir(bin.join("info")) else {
            continue;
        };
        for entry in entries.flatten() {
            let info = entry.path();
            if info.extension().is_none_or(|e| e != "trashinfo") {
                continue;
            }
            let Ok(text) = std::fs::read_to_string(&info) else {
                continue;
            };
            let value = |key: &str| text.lines().find_map(|l| l.strip_prefix(key));
            let Some(path) = value("Path=") else {
                continue;
            };
            let origin = base.join(decode(path));
            let Ok(rel) = origin.strip_prefix(root) else {
                continue;
            };
            if rel
                .components()
                .any(|c| c.as_os_str().to_string_lossy().starts_with(['.']))
            {
                continue;
            }
            let Some(name) = info.file_stem() else {
                continue;
            };
            let file = bin.join("files").join(name);
            let directory = file.symlink_metadata().is_ok_and(|m| m.is_dir());
            let view = !directory && rel.extension().is_some_and(|e| e == "base");
            let note = view || rel.extension().is_some_and(|e| e == "md");
            if !(directory || (note && file.is_file())) {
                continue;
            }
            let Some(title) = (if directory {
                rel.file_name()
            } else {
                rel.file_stem()
            }) else {
                continue;
            };
            found.push(Trashed {
                id: info.to_string_lossy().into_owned(),
                title: title.to_string_lossy().into_owned(),
                folder: rel
                    .parent()
                    .map(|p| p.to_string_lossy().into_owned())
                    .unwrap_or_default(),
                deleted: value("DeletionDate=")
                    .unwrap_or_default()
                    .chars()
                    .take(16)
                    .map(|c| if c == 'T' { ' ' } else { c })
                    .collect(),
                view,
                directory,
                origin,
                file,
            });
        }
    }
    found.sort_by(|a, b| b.deleted.cmp(&a.deleted).then(a.title.cmp(&b.title)));
    found
}

/// The entry `id` put back where it was, beside a file that took its name since; the path it has now
pub fn restore(root: &Path, id: &str) -> Result<PathBuf, String> {
    restore_from(list(root), id)
}

fn restore_from(listed: Vec<Trashed>, id: &str) -> Result<PathBuf, String> {
    let entry = listed
        .into_iter()
        .find(|t| t.id == id)
        .ok_or("no longer in the trash")?;
    let folder = entry.origin.parent().ok_or("no longer in the trash")?;
    std::fs::create_dir_all(folder).map_err(|e| e.to_string())?;
    let extension = match (entry.directory, entry.view) {
        (true, _) => "",
        (_, true) => ".base",
        _ => ".md",
    };
    let mut to = entry.origin.clone();
    let mut n = 1;
    while to.symlink_metadata().is_ok() {
        n += 1;
        to = folder.join(format!("{} {n}{extension}", entry.title));
    }
    std::fs::rename(&entry.file, &to).map_err(|e| e.to_string())?;
    // The file is back: an info file left behind names nothing and is not listed
    let _ = std::fs::remove_file(&entry.id);
    Ok(to)
}

/// The entry `id` destroyed: nothing brings it back
pub fn delete(root: &Path, id: &str) -> Result<(), String> {
    let entry = list(root)
        .into_iter()
        .find(|t| t.id == id)
        .ok_or("no longer in the trash")?;
    destroy(&entry)
}

/// Every entry of this vault destroyed; what is in the trash from elsewhere stays
pub fn empty(root: &Path) -> Result<(), String> {
    let mut error = Ok(());
    for entry in list(root) {
        error = error.and(destroy(&entry));
    }
    error
}

fn destroy(entry: &Trashed) -> Result<(), String> {
    // A link is removed as a link: what it leads to is not touched
    if entry.directory {
        std::fs::remove_dir_all(&entry.file)
    } else {
        std::fs::remove_file(&entry.file)
    }
    .map_err(|e| e.to_string())?;
    let _ = std::fs::remove_file(&entry.id);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lists_and_restores_the_notes_of_the_vault() {
        let dir = std::env::temp_dir().join(format!("fili-notes-trash-{}", std::process::id()));
        let (root, bin) = (dir.join("vault"), dir.join("Trash"));
        std::fs::create_dir_all(bin.join("info")).unwrap();
        std::fs::create_dir_all(bin.join("files")).unwrap();
        std::fs::create_dir_all(&root).unwrap();
        let throw = |name: &str, path: &Path| {
            let encoded = path.to_string_lossy().replace(' ', "%20");
            let info = format!("[Trash Info]\nPath={encoded}\nDeletionDate=2026-12-05T21:30:00\n");
            std::fs::write(bin.join("info").join(format!("{name}.trashinfo")), info).unwrap();
            std::fs::write(bin.join("files").join(name), name).unwrap();
        };
        throw("a b.md", &root.join("Work/a b.md"));
        throw("out.md", &dir.join("out.md"));
        throw("photo.png", &root.join("photo.png"));
        throw("hidden.md", &root.join(".trash/hidden.md"));
        let listed = || list_in(&root, vec![(bin.clone(), dir.clone())]);
        let found = listed();
        assert_eq!(found.len(), 1);
        assert_eq!(
            (found[0].title.as_str(), found[0].folder.as_str()),
            ("a b", "Work")
        );
        assert_eq!(found[0].deleted, "2026-12-05 21:30");
        // Never over a note that took the name since
        std::fs::create_dir_all(root.join("Work")).unwrap();
        std::fs::write(root.join("Work/a b.md"), "new").unwrap();
        let to = restore_from(listed(), &found[0].id).unwrap();
        assert_eq!(to, root.join("Work/a b 2.md"));
        assert_eq!(std::fs::read_to_string(to).unwrap(), "a b.md");
        assert_eq!(
            std::fs::read_to_string(root.join("Work/a b.md")).unwrap(),
            "new"
        );
        assert!(listed().is_empty());
        assert!(restore_from(listed(), &found[0].id).is_err());
        // A folder, destroyed with what it holds and nothing else
        let info = format!(
            "[Trash Info]\nPath={}\nDeletionDate=2026-12-05T22:00:00\n",
            root.join("Old v1.2").to_string_lossy().replace(' ', "%20")
        );
        std::fs::write(bin.join("info/Old.trashinfo"), info).unwrap();
        std::fs::create_dir_all(bin.join("files/Old/deep")).unwrap();
        let found = listed();
        assert!(found[0].directory && found[0].title == "Old v1.2");
        destroy(&found[0]).unwrap();
        assert!(listed().is_empty() && !bin.join("files/Old").exists());
        assert!(bin.join("files/out.md").exists());
        assert_eq!(decode("a%20b%C3%A9%zz%"), PathBuf::from("a bé%zz%"));
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
