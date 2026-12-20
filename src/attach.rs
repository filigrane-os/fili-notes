// The files a note embeds or links: copied into the attachments folder of the vault (Obsidian's `attachmentFolderPath`
// when it is set, else `attachments/`), never over another file; a file already in the vault is only linked. And the
// way back: which file an `![[name]]` means.
use std::{
    collections::HashMap,
    fs,
    io::{self, Write},
    path::{Component, Path, PathBuf},
    process::{Command, Stdio},
    sync::Mutex,
    time::{Duration, Instant},
};

const DEFAULT_FOLDER: &str = "attachments";
/// Beyond this a folder is not a vault of notes: names are not searched further
const SEARCH_LIMIT: usize = 20_000;

/// The folder a new attachment of `note` goes to
pub fn folder(root: &Path, note: &Path) -> PathBuf {
    let set = fs::read_to_string(root.join(".obsidian/app.json"))
        .ok()
        .and_then(|t| serde_json::from_str::<serde_json::Value>(&t).ok())
        .and_then(|v| v["attachmentFolderPath"].as_str().map(str::to_string));
    let beside = note
        .parent()
        .filter(|p| p.starts_with(root))
        .unwrap_or(root);
    let (base, tail) = match set.as_deref() {
        None | Some("") => (root, DEFAULT_FOLDER),
        Some("/") => (root, ""),
        Some(s) if s == "." || s.starts_with("./") => {
            (beside, s.trim_start_matches('.').trim_start_matches('/'))
        }
        Some(s) => (root, s.trim_start_matches('/')),
    };
    // A setting that climbs out of the vault is not followed
    if Path::new(tail)
        .components()
        .any(|c| !matches!(c, Component::Normal(_)))
    {
        return root.join(DEFAULT_FOLDER);
    }
    if tail.is_empty() {
        base.to_path_buf()
    } else {
        base.join(tail)
    }
}

/// The path of a `file:` address; anything else is taken as a path
pub fn path_of(url: &str) -> PathBuf {
    let Some(rest) = url.strip_prefix("file://") else {
        return PathBuf::from(url);
    };
    let bytes = rest.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let hex = (bytes[i] == b'%')
            .then(|| rest.get(i + 1..i + 3))
            .flatten()
            .and_then(|h| u8::from_str_radix(h, 16).ok());
        match hex {
            Some(b) => {
                out.push(b);
                i += 3;
            }
            None => {
                out.push(bytes[i]);
                i += 1;
            }
        }
    }
    use std::os::unix::ffi::OsStringExt;
    PathBuf::from(std::ffi::OsString::from_vec(out))
}

/// A name a wikilink can hold
fn clean(name: &str) -> String {
    let name: String = name
        .chars()
        .map(|c| match c {
            '[' | ']' | '#' | '^' | '|' => '-',
            c if c.is_control() => '-',
            c => c,
        })
        .collect();
    let name = name.trim_start_matches('.').trim().to_string();
    if name.is_empty() { "file".into() } else { name }
}

/// Creates a new file of `dir` named after `name`, "name 2.ext", "name 3.ext"… when it is taken
fn create_free(dir: &Path, name: &str) -> io::Result<(fs::File, PathBuf)> {
    let (stem, ext) = match name.rsplit_once('.') {
        Some((s, e)) if !s.is_empty() => (s.to_string(), format!(".{e}")),
        _ => (name.to_string(), String::new()),
    };
    for n in 1..1000 {
        let path = if n == 1 {
            dir.join(name)
        } else {
            dir.join(format!("{stem} {n}{ext}"))
        };
        match fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&path)
        {
            Ok(f) => return Ok((f, path)),
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {}
            Err(e) => return Err(e),
        }
    }
    Err(io::Error::from(io::ErrorKind::AlreadyExists))
}

fn kind(path: &Path) -> &'static str {
    fili_ui::markdown::insert::kind_of(&path.to_string_lossy())
}

/// The Markdown of a file of the vault: by its name when no other file has it, else by its place in the vault
fn markdown(root: &Path, file: &Path, pdf_page: bool) -> String {
    let name = file.file_name().unwrap_or_default().to_string_lossy();
    let rel = file
        .strip_prefix(root)
        .unwrap_or(file)
        .to_string_lossy()
        .into_owned();
    let alone = named(root, &name).is_none_or(|found| found == file);
    let target = if alone { name.to_string() } else { rel };
    // Characters a wikilink cannot hold, in a file the user named: a plain link
    if target.contains(['[', ']', '#', '^', '|']) {
        return crate::links::file_link(&file.to_string_lossy());
    }
    match kind(file) {
        "pdf" if pdf_page => format!("![[{target}#page=1]]"),
        // A note is named without its extension, as Obsidian links notes
        "file" => format!("[[{}]]", target.strip_suffix(".md").unwrap_or(&target)),
        _ => format!("![[{target}]]"),
    }
}

/// The Markdown of a file listed in the vault; nothing is copied
pub fn link_of(root: &Path, file: &Path) -> String {
    markdown(root, file, false)
}

/// Puts `source` in the vault and gives the Markdown that names it. A folder is only linked where it is.
pub fn import(root: &Path, note: &Path, source: &Path, pdf_page: bool) -> io::Result<String> {
    let meta = fs::metadata(source)?;
    if meta.is_dir() {
        return Ok(crate::links::file_link(&source.to_string_lossy()));
    }
    if !meta.is_file() {
        return Err(io::Error::from(io::ErrorKind::InvalidInput));
    }
    let real_root = fs::canonicalize(root)?;
    let real = fs::canonicalize(source)?;
    if let Ok(rel) = real.strip_prefix(&real_root) {
        // Not what is hidden or in the trash of the vault: that one is copied
        let hidden = rel
            .components()
            .any(|c| c.as_os_str().to_string_lossy().starts_with('.'));
        if !hidden {
            forget();
            return Ok(markdown(root, &root.join(rel), pdf_page));
        }
    }
    let dir = folder(root, note);
    fs::create_dir_all(&dir)?;
    let name = clean(&source.file_name().unwrap_or_default().to_string_lossy());
    let mut from = fs::File::open(source)?;
    let (mut to, path) = create_free(&dir, &name)?;
    if let Err(e) = io::copy(&mut from, &mut to) {
        let _ = fs::remove_file(&path);
        return Err(e);
    }
    forget();
    Ok(markdown(root, &path, pdf_page))
}

/// The bytes as a new attachment of `note`
pub fn write(root: &Path, note: &Path, name: &str, bytes: &[u8]) -> io::Result<String> {
    let dir = folder(root, note);
    fs::create_dir_all(&dir)?;
    let (mut file, path) = create_free(&dir, &clean(name))?;
    if let Err(e) = file.write_all(bytes) {
        let _ = fs::remove_file(&path);
        return Err(e);
    }
    forget();
    Ok(markdown(root, &path, false))
}

/// The picture of the clipboard as a new attachment, named as Obsidian names it
pub fn paste_image(root: &Path, note: &Path, stamp: &str) -> Option<io::Result<String>> {
    let paste = |args: &[&str]| {
        Command::new("wl-paste")
            .args(args)
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output()
            .ok()
            .filter(|o| o.status.success())
            .map(|o| o.stdout)
    };
    let types = String::from_utf8_lossy(&paste(&["--list-types"])?).into_owned();
    let (mime, ext) = [
        ("image/png", "png"),
        ("image/jpeg", "jpg"),
        ("image/webp", "webp"),
        ("image/gif", "gif"),
    ]
    .into_iter()
    .find(|(m, _)| types.lines().any(|t| t == *m))?;
    let bytes = paste(&["--type", mime]).filter(|b| !b.is_empty())?;
    Some(write(
        root,
        note,
        &format!("Pasted image {stamp}.{ext}"),
        &bytes,
    ))
}

type Names = (Instant, PathBuf, HashMap<String, PathBuf>);
/// The files of the vault by name (lower case), kept a few seconds: a note with many embeds asks many times
static NAMES: Mutex<Option<Names>> = Mutex::new(None);

pub fn forget() {
    if let Ok(mut names) = NAMES.lock() {
        *names = None;
    }
}

/// Every file of the vault that is not a note, hidden folders left out
pub fn files(root: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut dirs = vec![root.to_path_buf()];
    while let Some(dir) = dirs.pop() {
        let Ok(entries) = fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            if entry.file_name().to_string_lossy().starts_with('.') {
                continue;
            }
            let Ok(t) = entry.file_type() else { continue };
            let path = entry.path();
            if t.is_dir() {
                dirs.push(path);
            } else if !matches!(
                path.extension().and_then(|e| e.to_str()),
                Some("md" | "base")
            ) {
                out.push(path);
                if out.len() >= SEARCH_LIMIT {
                    return out;
                }
            }
        }
    }
    out.sort();
    out
}

/// The file of this name anywhere in the vault, the one nearest to its root
fn named(root: &Path, name: &str) -> Option<PathBuf> {
    let mut cache = NAMES.lock().ok()?;
    let fresh = cache
        .as_ref()
        .is_some_and(|(at, r, _)| r == root && at.elapsed() < Duration::from_secs(5));
    if !fresh {
        let mut all = files(root);
        all.sort_by_key(|p| p.components().count());
        let mut names = HashMap::new();
        for path in all {
            let key = path
                .file_name()
                .unwrap_or_default()
                .to_string_lossy()
                .to_lowercase();
            names.entry(key).or_insert(path);
        }
        *cache = Some((Instant::now(), root.to_path_buf(), names));
    }
    cache.as_ref()?.2.get(&name.to_lowercase()).cloned()
}

/// The file an embed or a link of `note` means
pub fn resolve(root: &Path, note: &Path, target: &str) -> Option<PathBuf> {
    if target.is_empty() {
        return None;
    }
    let path = Path::new(target);
    if path.is_absolute() {
        return path.is_file().then(|| path.to_path_buf());
    }
    let beside = note.parent().unwrap_or(root);
    [
        beside.join(path),
        root.join(path),
        folder(root, note).join(path),
    ]
    .into_iter()
    .find(|p| p.is_file())
    .or_else(|| {
        (!target.contains('/'))
            .then(|| named(root, target))
            .flatten()
            .filter(|p| p.is_file())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dir(name: &str) -> PathBuf {
        let d =
            std::env::temp_dir().join(format!("fili-notes-attach-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        fs::create_dir_all(d.join("vault")).unwrap();
        d
    }

    #[test]
    fn the_folder_of_obsidian() {
        let d = dir("folder");
        let root = d.join("vault");
        let note = root.join("work/a.md");
        assert_eq!(folder(&root, &note), root.join("attachments"));
        fs::create_dir_all(root.join(".obsidian")).unwrap();
        let set = |v: &str| {
            fs::write(
                root.join(".obsidian/app.json"),
                format!("{{\"attachmentFolderPath\":\"{v}\"}}"),
            )
            .unwrap();
            folder(&root, &note)
        };
        assert_eq!(set("/"), root);
        assert_eq!(set("./"), root.join("work"));
        assert_eq!(set("./files"), root.join("work/files"));
        assert_eq!(set("Media/in"), root.join("Media/in"));
        assert_eq!(set("../out"), root.join("attachments"));
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn copies_without_overwriting_and_links_what_is_there() {
        let d = dir("copy");
        let root = d.join("vault");
        let note = root.join("a.md");
        let outside = d.join("photo [1].png");
        fs::write(&outside, "one").unwrap();
        forget();
        assert_eq!(
            import(&root, &note, &outside, false).unwrap(),
            "![[photo -1-.png]]"
        );
        fs::write(&outside, "two").unwrap();
        assert_eq!(
            import(&root, &note, &outside, false).unwrap(),
            "![[photo -1- 2.png]]"
        );
        let first = root.join("attachments/photo -1-.png");
        assert_eq!(fs::read_to_string(&first).unwrap(), "one");
        // Already in the vault: linked, not copied
        assert_eq!(
            import(&root, &note, &first, false).unwrap(),
            "![[photo -1-.png]]"
        );
        assert_eq!(fs::read_dir(root.join("attachments")).unwrap().count(), 2);
        let pdf = d.join("doc.pdf");
        fs::write(&pdf, "p").unwrap();
        assert_eq!(
            import(&root, &note, &pdf, true).unwrap(),
            "![[doc.pdf#page=1]]"
        );
        let sheet = d.join("sheet.ods");
        fs::write(&sheet, "s").unwrap();
        assert_eq!(
            import(&root, &note, &sheet, false).unwrap(),
            "[[sheet.ods]]"
        );
        // The same name elsewhere in the vault: named by its place
        fs::create_dir_all(root.join("old/deep")).unwrap();
        fs::write(root.join("old/deep/doc.pdf"), "q").unwrap();
        forget();
        assert_eq!(
            import(&root, &note, &root.join("old/deep/doc.pdf"), false).unwrap(),
            "![[old/deep/doc.pdf]]"
        );
        // A note of the vault dropped from the file manager: linked by its name, as a note
        fs::write(root.join("old/Plan.md"), "x").unwrap();
        forget();
        assert_eq!(
            import(&root, &note, &root.join("old/Plan.md"), false).unwrap(),
            "[[Plan]]"
        );
        assert!(import(&root, &note, &d.join("nothing"), false).is_err());
        assert_eq!(path_of("file:///a%20b/%C3%A9%"), PathBuf::from("/a b/é%"));
        let _ = fs::remove_dir_all(d);
    }

    #[test]
    fn finds_the_file_an_embed_means() {
        let d = dir("resolve");
        let root = d.join("vault");
        fs::create_dir_all(root.join("far/away")).unwrap();
        fs::create_dir_all(root.join(".trash")).unwrap();
        fs::write(root.join("far/away/Song.m4a"), "x").unwrap();
        fs::write(root.join(".trash/gone.png"), "x").unwrap();
        forget();
        let note = root.join("a.md");
        assert_eq!(
            resolve(&root, &note, "song.m4a"),
            Some(root.join("far/away/Song.m4a"))
        );
        assert_eq!(
            resolve(&root, &note, "far/away/Song.m4a"),
            Some(root.join("far/away/Song.m4a"))
        );
        assert_eq!(resolve(&root, &note, "gone.png"), None);
        assert_eq!(resolve(&root, &note, ""), None);
        let _ = fs::remove_dir_all(d);
    }
}
