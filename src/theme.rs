// Theme and settings of Carnet: the shared reader of the fili-ui kit (fili_ui::theme), the same for every Filigrane
// application. Layers: ~/.config/filigrane/fili-notes.toml > ~/.config/filigrane/theme.toml > the named theme in use
// ([theme] base) > the kit's themes/filigrane.toml (embedded). Plain settings (vault, [debug]...) live in fili-notes.toml.
use fili_ui::theme as kit;
use std::path::PathBuf;

const APP: &str = "fili-notes";

pub fn path() -> PathBuf {
    kit::app_path(APP)
}

/// A key of fili-notes.toml outside any section (`vault`, `daily_folder`), absent or empty: None
pub fn setting(key: &str) -> Option<String> {
    kit::setting(APP, "", key).filter(|v| !v.is_empty())
}

// `[window] header|footer|attention` of fili-notes.toml, then of theme.toml; the flags --no-header / --header win
pub fn window_part(key: &str, args: &[String]) -> bool {
    kit::window_part(APP, key, args)
}

// Incidents (src/logs.rs): a crash or a QML error is recorded and reported to the user, unless `[debug] incidents = "off"`
pub fn incidents_on() -> bool {
    kit::setting(APP, "debug", "incidents").as_deref() != Some("off")
}

pub fn theme_json() -> String {
    kit::theme_json(Some(APP))
}

// Folders to watch to follow the theme live: the settings folder (fili-notes.toml, theme.toml, where [theme] base
// changes) and the theme folders that exist (a theme edited in place; the watcher would create a missing one)
pub fn watch_dirs() -> Vec<PathBuf> {
    let mut dirs = vec![kit::config_dir()];
    dirs.extend(kit::theme_dirs().into_iter().take(2).filter(|d| d.is_dir()));
    dirs
}
