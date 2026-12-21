//! Audio and video played inside a note: libmpv renders in software into pictures that a QML Image shows (the
//! session renders Qt Quick in software, where Qt's own `VideoOutput` shows nothing). libmpv is loaded on the first play:
//! Carnet neither links it nor holds it in memory before that.
use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::sync::OnceLock;

#[repr(C)]
struct Param {
    kind: c_int,
    data: *mut c_void,
}

const API_TYPE: c_int = 1;
const SW_SIZE: c_int = 17;
const SW_FORMAT: c_int = 18;
const SW_STRIDE: c_int = 19;
const SW_POINTER: c_int = 20;
const UPDATE_FRAME: u64 = 1;

struct Api {
    create: unsafe extern "C" fn() -> *mut c_void,
    initialize: unsafe extern "C" fn(*mut c_void) -> c_int,
    option: unsafe extern "C" fn(*mut c_void, *const c_char, *const c_char) -> c_int,
    set: unsafe extern "C" fn(*mut c_void, *const c_char, *const c_char) -> c_int,
    get: unsafe extern "C" fn(*mut c_void, *const c_char) -> *mut c_char,
    command: unsafe extern "C" fn(*mut c_void, *const *const c_char) -> c_int,
    free: unsafe extern "C" fn(*mut c_void),
    destroy: unsafe extern "C" fn(*mut c_void),
    render_create: unsafe extern "C" fn(*mut *mut c_void, *mut c_void, *mut Param) -> c_int,
    render_update: unsafe extern "C" fn(*mut c_void) -> u64,
    render: unsafe extern "C" fn(*mut c_void, *mut Param) -> c_int,
    render_free: unsafe extern "C" fn(*mut c_void),
}

// each symbol takes the type of the Api field it fills
#[allow(clippy::missing_transmute_annotations)]
fn api() -> Option<&'static Api> {
    static API: OnceLock<Option<Api>> = OnceLock::new();
    API.get_or_init(|| {
        // SAFETY: the symbols are those of mpv's client.h and render.h, with these signatures; the library stays loaded
        unsafe {
            let lib = libc::dlopen(c"libmpv.so.2".as_ptr(), libc::RTLD_NOW | libc::RTLD_LOCAL);
            if lib.is_null() {
                return None;
            }
            macro_rules! symbol {
                ($name:literal) => {{
                    let p = libc::dlsym(lib, $name.as_ptr());
                    if p.is_null() {
                        return None;
                    }
                    std::mem::transmute::<*mut c_void, _>(p)
                }};
            }
            Some(Api {
                create: symbol!(c"mpv_create"),
                initialize: symbol!(c"mpv_initialize"),
                option: symbol!(c"mpv_set_option_string"),
                set: symbol!(c"mpv_set_property_string"),
                get: symbol!(c"mpv_get_property_string"),
                command: symbol!(c"mpv_command"),
                free: symbol!(c"mpv_free"),
                destroy: symbol!(c"mpv_terminate_destroy"),
                render_create: symbol!(c"mpv_render_context_create"),
                render_update: symbol!(c"mpv_render_context_update"),
                render: symbol!(c"mpv_render_context_render"),
                render_free: symbol!(c"mpv_render_context_free"),
            })
        }
    })
    .as_ref()
}

/// One file being played
pub struct Mpv {
    api: &'static Api,
    handle: *mut c_void,
    video: *mut c_void,
}

impl Mpv {
    pub fn open(path: &str, video: bool) -> Option<Mpv> {
        let api = api()?;
        // SAFETY: handle and render context are used from the interface thread only, and freed once in drop
        unsafe {
            // libmpv refuses to start with a locale that writes decimals with a comma
            libc::setlocale(libc::LC_NUMERIC, c"C".as_ptr());
            let handle = (api.create)();
            if handle.is_null() {
                return None;
            }
            let mut mpv = Mpv {
                api,
                handle,
                video: std::ptr::null_mut(),
            };
            let quiet = std::env::var("FILI_NOTES_AO").unwrap_or_default();
            let mut options = vec![
                ("config", "no"),
                ("load-scripts", "no"),
                ("ytdl", "no"),
                ("access-references", "no"),
                ("terminal", "no"),
                ("input-default-bindings", "no"),
                ("keep-open", "yes"),
                ("hwdec", "no"),
                ("audio-display", "no"),
                ("vo", "libmpv"),
                ("audio-client-name", "fili-notes"),
            ];
            if !video {
                options.push(("vid", "no"));
            }
            if !quiet.is_empty() {
                options.push(("ao", &quiet));
            }
            for (name, value) in options {
                let (name, value) = (CString::new(name).ok()?, CString::new(value).ok()?);
                (api.option)(handle, name.as_ptr(), value.as_ptr());
            }
            if (api.initialize)(handle) < 0 {
                return None;
            }
            if video {
                let mut params = [
                    Param {
                        kind: API_TYPE,
                        data: c"sw".as_ptr() as *mut c_void,
                    },
                    Param {
                        kind: 0,
                        data: std::ptr::null_mut(),
                    },
                ];
                if (api.render_create)(&raw mut mpv.video, handle, params.as_mut_ptr()) < 0 {
                    return None;
                }
            }
            mpv.command(&["loadfile", path]);
            Some(mpv)
        }
    }

    pub fn command(&self, args: &[&str]) {
        let owned: Vec<CString> = args.iter().filter_map(|a| CString::new(*a).ok()).collect();
        if owned.len() != args.len() {
            return;
        }
        let mut pointers: Vec<*const c_char> = owned.iter().map(|a| a.as_ptr()).collect();
        pointers.push(std::ptr::null());
        // SAFETY: a null-terminated list of C strings that outlive the call
        unsafe { (self.api.command)(self.handle, pointers.as_ptr()) };
    }

    pub fn set(&self, name: &CStr, value: &CStr) {
        // SAFETY: two C strings
        unsafe { (self.api.set)(self.handle, name.as_ptr(), value.as_ptr()) };
    }

    pub fn get(&self, name: &CStr) -> String {
        // SAFETY: mpv returns a string to free with mpv_free, or null
        unsafe {
            let p = (self.api.get)(self.handle, name.as_ptr());
            if p.is_null() {
                return String::new();
            }
            let value = CStr::from_ptr(p).to_string_lossy().into_owned();
            (self.api.free)(p.cast());
            value
        }
    }

    /// The new picture at this size (4 bytes a pixel: blue, green, red, nothing), if there is one
    pub fn frame(&self, width: i32, height: i32, redraw: bool) -> Option<Vec<u8>> {
        if self.video.is_null() || width < 2 || height < 2 {
            return None;
        }
        // SAFETY: the buffer is stride * height bytes, as the parameters say
        unsafe {
            if (self.api.render_update)(self.video) & UPDATE_FRAME == 0 && !redraw {
                return None;
            }
            let mut size = [width as c_int, height as c_int];
            let mut stride = usize::try_from(width).unwrap_or(0) * 4;
            let mut pixels = vec![0u8; stride * usize::try_from(height).unwrap_or(0)];
            let param = |kind, data| Param { kind, data };
            let mut params = [
                param(SW_SIZE, size.as_mut_ptr().cast()),
                param(SW_FORMAT, c"bgr0".as_ptr() as *mut c_void),
                param(SW_STRIDE, std::ptr::addr_of_mut!(stride).cast()),
                param(SW_POINTER, pixels.as_mut_ptr().cast()),
                param(0, std::ptr::null_mut()),
            ];
            if (self.api.render)(self.video, params.as_mut_ptr()) < 0 {
                return None;
            }
            Some(pixels)
        }
    }
}

impl Drop for Mpv {
    fn drop(&mut self) {
        // SAFETY: freed once, the render context before its player
        unsafe {
            if !self.video.is_null() {
                (self.api.render_free)(self.video);
            }
            (self.api.destroy)(self.handle);
        }
    }
}

/// A 32-bit BMP of these pixels, top row first: the cheapest picture to write and to read
pub fn bmp(width: i32, height: i32, pixels: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(54 + pixels.len());
    out.extend(b"BM");
    out.extend(
        u32::try_from(54 + pixels.len())
            .unwrap_or(u32::MAX)
            .to_le_bytes(),
    );
    out.extend([0; 4]);
    out.extend(54u32.to_le_bytes());
    out.extend(40u32.to_le_bytes());
    out.extend(width.to_le_bytes());
    out.extend((-height).to_le_bytes());
    out.extend(1u16.to_le_bytes());
    out.extend(32u16.to_le_bytes());
    out.extend([0; 24]);
    out.extend(pixels);
    out
}
