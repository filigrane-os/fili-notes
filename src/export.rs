// A note written elsewhere (File > Export): a web page that stands alone (pictures inside), its Markdown as it is, or
// plain text. The page and the text are what leaves the machine (fili_ui::markdown::export): no properties, no
// `%% comments %%`, no local paths.
use std::path::Path;

fn base64(bytes: &[u8]) -> String {
    const SET: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let mut word = [0u8; 4];
        word[1..=chunk.len()].copy_from_slice(chunk);
        let n = u32::from_be_bytes(word);
        for k in 0..4 {
            if k <= chunk.len() {
                out.push(SET[(n >> (18 - 6 * k) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

fn escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

fn page(note: &Path, markdown: &str) -> String {
    let out = fili_ui::markdown::export::export(markdown, note.parent());
    let mut body = out.html;
    for a in &out.attachments {
        let kind = a
            .path
            .extension()
            .map(|e| e.to_string_lossy().to_lowercase())
            .unwrap_or_default();
        let kind = if kind == "jpg" { "jpeg" } else { &kind };
        if let Ok(bytes) = std::fs::read(&a.path) {
            body = body.replace(
                &format!("cid:{}", a.cid),
                &format!("data:image/{kind};base64,{}", base64(&bytes)),
            );
        }
    }
    let title = escape(&note.file_stem().unwrap_or_default().to_string_lossy());
    format!(
        "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n<title>{title}</title>\n\
         <style>body{{max-width:46em;margin:2em auto;padding:0 1em;font-family:sans-serif}}img{{max-width:100%}}</style>\n\
         </head>\n<body>\n<h1>{title}</h1>\n{body}\n</body>\n</html>\n"
    )
}

/// Writes the note at `note` to `dest`, in the format its name asks for (.html, .md, .txt); never over the note itself,
/// and over another file only with `replace`
pub fn export(note: &Path, dest: &Path, replace: bool) -> Result<(), String> {
    if let (Ok(a), Ok(b)) = (note.canonicalize(), dest.canonicalize())
        && a == b
    {
        return Err("this is the note itself".into());
    }
    if !replace && dest.symlink_metadata().is_ok() {
        return Err("a file of this name exists".into());
    }
    let markdown = std::fs::read_to_string(note).map_err(|e| e.to_string())?;
    let kind = dest
        .extension()
        .map(|e| e.to_string_lossy().to_lowercase())
        .unwrap_or_default();
    let content = match kind.as_str() {
        "html" | "htm" => page(note, &markdown),
        "md" => markdown,
        "txt" => fili_ui::markdown::export::export(&markdown, None).text,
        _ => return Err("name the file .html, .md or .txt".into()),
    };
    std::fs::write(dest, content).map_err(|e| e.to_string())
}

/// Opens the Print panel for the note at `note` (nothing private, local pictures embedded); the page is handed to
/// `fili-print`, which prints it and removes it.
pub fn print(note: &Path) -> Result<(), String> {
    let markdown = std::fs::read_to_string(note).map_err(|e| e.to_string())?;
    let title = note
        .file_stem()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned();
    let html = fili_ui::markdown::export::print_page(&markdown, note.parent(), &title);
    fili_ui::print::print_html("fili-notes", &title, &html)
        .map(|_| ())
        .map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn base64_of_any_length() {
        for (input, want) in [("", ""), ("f", "Zg=="), ("fo", "Zm8="), ("foo", "Zm9v")] {
            assert_eq!(base64(input.as_bytes()), want);
        }
    }

    #[test]
    fn a_note_leaves_without_what_is_private() {
        let dir = std::env::temp_dir().join(format!("fili-notes-export-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let note = dir.join("A <b>.md");
        std::fs::write(dir.join("p.png"), b"png").unwrap();
        let source = "---\nsecret: 1\n---\n\nHello **you** %% hidden %%\n\n![p](p.png)\n";
        std::fs::write(&note, source).unwrap();

        export(&note, &dir.join("out.html"), false).unwrap();
        let html = std::fs::read_to_string(dir.join("out.html")).unwrap();
        assert!(html.contains("<title>A &lt;b&gt;</title>"), "{html}");
        assert!(html.contains("data:image/png;base64,cG5n"), "{html}");
        assert!(
            !html.contains("secret") && !html.contains("hidden"),
            "{html}"
        );

        export(&note, &dir.join("copy.md"), false).unwrap();
        assert_eq!(
            std::fs::read_to_string(dir.join("copy.md")).unwrap(),
            source
        );
        export(&note, &dir.join("out.txt"), false).unwrap();
        assert!(
            !std::fs::read_to_string(dir.join("out.txt"))
                .unwrap()
                .contains("secret")
        );

        assert!(export(&note, &dir.join("copy.md"), false).is_err());
        export(&note, &dir.join("copy.md"), true).unwrap();
        assert!(export(&note, &note, true).is_err());
        assert!(export(&note, &dir.join("out.pdf"), false).is_err());
        assert_eq!(std::fs::read_to_string(&note).unwrap(), source);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn the_printed_page_is_plain_and_private() {
        let md = "---\nsecret: 1\n---\n\nHello **you** %% hidden %%\n";
        let html = fili_ui::markdown::export::print_page(md, None, "A note");
        assert!(
            html.contains("A note") && html.contains("<strong>you</strong>"),
            "{html}"
        );
        assert!(
            !html.contains("secret") && !html.contains("hidden"),
            "{html}"
        );
        assert!(!html.contains("flex") && !html.contains("grid"), "{html}");
    }
}
