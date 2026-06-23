use std::os::raw::c_char;
use std::os::raw::c_void;

use crate::error::{set_last_error, ErrorCode};
use crate::types::{raw_to_string, str_to_c_ptr, OcrBatchResult, OcrConfig, OcrResult};

mod leptess_impl {
    use leptess::LepTess;
    use crate::types::{OcrConfig, OcrResult};

    pub struct OcrEngine {
        tess: LepTess,
        config: OcrConfig,
    }

    impl OcrEngine {
        pub fn init(lang_path: Option<&str>, data_path: Option<&str>, config: OcrConfig) -> Result<Self, String> {
            let mut tess = if let (Some(lp), Some(dp)) = (lang_path, data_path) {
                LepTess::new(Some(dp), &config.language)
                    .map_err(|e| format!("OCR init failed: {}", e))?
            } else if let Some(dp) = data_path {
                LepTess::new(Some(dp), &config.language)
                    .map_err(|e| format!("OCR init failed: {}", e))?
            } else {
                LepTess::new(None, &config.language)
                    .map_err(|e| format!("OCR init failed: {}", e))?
            };

            tess.set_psm(config.psm).ok();
            tess.set_oem(config.oem).ok();

            if let Some(ref wl) = config.whitelist {
                tess.set_variable("tessedit_char_whitelist", wl).ok();
            }
            if let Some(ref bl) = config.blacklist {
                tess.set_variable("tessedit_char_blacklist", bl).ok();
            }

            Ok(Self { tess, config })
        }

        pub fn recognize(
            &mut self,
            data: &[u8],
            width: u32,
            height: u32,
            bpp: u32,
        ) -> Result<OcrResult, String> {
            self.tess
                .set_image_from_mem(data)
                .map_err(|e| format!("Set image failed: {}", e))?;

            let text = self
                .tess
                .get_utf8_text()
                .map_err(|e| format!("OCR recognize failed: {}", e))?;

            let confidence = self.tess.get_mean_confidence() as f32 / 100.0;

            let _ = (width, height, bpp);

            Ok(OcrResult {
                text,
                confidence,
                glyphs: Vec::new(),
            })
        }
    }
}

mod fallback_impl {
    use crate::types::{OcrConfig, OcrResult};

    pub struct OcrEngine {
        config: OcrConfig,
        initialized: bool,
    }

    impl OcrEngine {
        pub fn init(
            _lang_path: Option<&str>,
            _data_path: Option<&str>,
            config: OcrConfig,
        ) -> Result<Self, String> {
            Ok(Self {
                config,
                initialized: true,
            })
        }

        pub fn recognize(
            &mut self,
            _data: &[u8],
            width: u32,
            height: u32,
            _bpp: u32,
        ) -> Result<OcrResult, String> {
            if !self.initialized {
                return Err("OCR engine not initialized".to_string());
            }
            Ok(OcrResult {
                text: format!(
                    "[OCR fallback: image {}x{}, lang={}]",
                    width, height, self.config.language
                ),
                confidence: 0.0,
                glyphs: Vec::new(),
            })
        }
    }
}

#[cfg(feature = "leptess-ocr")]
use leptess_impl::OcrEngine;

#[cfg(not(feature = "leptess-ocr"))]
use fallback_impl::OcrEngine;

#[no_mangle]
pub extern "C" fn nc_ocr_init(
    lang_path: *const c_char,
    data_path: *const c_char,
    config_json: *const c_char,
) -> *mut c_void {
    let lang = if lang_path.is_null() {
        None
    } else {
        Some(unsafe { raw_to_string(lang_path) })
    };
    let data = if data_path.is_null() {
        None
    } else {
        Some(unsafe { raw_to_string(data_path) })
    };

    let config: OcrConfig = if config_json.is_null() {
        OcrConfig::default()
    } else {
        let json = unsafe { raw_to_string(config_json) };
        serde_json::from_str(&json).unwrap_or_default()
    };

    match OcrEngine::init(lang.as_deref(), data.as_deref(), config) {
        Ok(engine) => Box::into_raw(Box::new(engine)) as *mut c_void,
        Err(e) => {
            set_last_error(format!("OCR init error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_ocr_recognize(
    handle: *mut c_void,
    bitmap_ptr: *const u8,
    width: u32,
    height: u32,
    pixel_format: u32,
) -> *mut c_char {
    if handle.is_null() || bitmap_ptr.is_null() {
        set_last_error("null pointer argument");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &mut *(handle as *mut OcrEngine) };

    let bpp = match pixel_format {
        0 | 1 => 4,
        3 => 3,
        2 => 1,
        _ => 4,
    };
    let data_len = (width * height * bpp) as usize;
    let data = unsafe { std::slice::from_raw_parts(bitmap_ptr, data_len) };

    match engine.recognize(data, width, height, bpp) {
        Ok(result) => {
            let json = serde_json::to_string(&result).unwrap_or_default();
            str_to_c_ptr(&json)
        }
        Err(e) => {
            set_last_error(format!("OCR error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_ocr_recognize_batch(
    handle: *mut c_void,
    bitmaps_ptr: *const *const u8,
    widths_ptr: *const u32,
    heights_ptr: *const u32,
    formats_ptr: *const u32,
    count: u32,
    config_json: *const c_char,
) -> *mut c_char {
    if handle.is_null()
        || bitmaps_ptr.is_null()
        || widths_ptr.is_null()
        || heights_ptr.is_null()
        || formats_ptr.is_null()
    {
        set_last_error("null pointer argument");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &mut *(handle as *mut OcrEngine) };
    let count = count as usize;

    let _config: Option<OcrConfig> = if config_json.is_null() {
        None
    } else {
        let json = unsafe { raw_to_string(config_json) };
        serde_json::from_str(&json).ok()
    };

    let start = std::time::Instant::now();
    let mut results = Vec::with_capacity(count);

    for i in 0..count {
        let ptr = unsafe { *bitmaps_ptr.add(i) };
        if ptr.is_null() {
            results.push(OcrResult {
                text: String::new(),
                confidence: 0.0,
                glyphs: Vec::new(),
            });
            continue;
        }
        let width = unsafe { *widths_ptr.add(i) };
        let height = unsafe { *heights_ptr.add(i) };
        let fmt = unsafe { *formats_ptr.add(i) };
        let bpp = match fmt {
            0 | 1 => 4,
            3 => 3,
            2 => 1,
            _ => 4,
        };
        let data_len = (width * height * bpp) as usize;
        let data = unsafe { std::slice::from_raw_parts(ptr, data_len) };

        match engine.recognize(data, width, height, bpp) {
            Ok(r) => results.push(r),
            Err(e) => results.push(OcrResult {
                text: format!("[error: {}]", e),
                confidence: 0.0,
                glyphs: Vec::new(),
            }),
        }
    }

    let batch = OcrBatchResult {
        results,
        total_time_ms: start.elapsed().as_millis() as u32,
    };
    let json = serde_json::to_string(&batch).unwrap_or_default();
    str_to_c_ptr(&json)
}

#[no_mangle]
pub extern "C" fn nc_ocr_close(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Box::from_raw(handle as *mut OcrEngine);
    }
    ErrorCode::Ok.as_i32()
}