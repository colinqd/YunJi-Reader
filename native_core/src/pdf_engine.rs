use std::os::raw::c_char;
use std::os::raw::c_void;

use crate::error::{set_last_error, ErrorCode};
use crate::types::{raw_to_string, str_to_c_ptr, CBitmapInfo, PageText, PdfRenderConfig, PixelFormat};

mod pdfium_impl {
    use pdfium_render::prelude::*;

    pub struct PdfEngine {
        pdfium: Pdfium,
        document: PdfDocument,
        path: String,
    }

    impl PdfEngine {
        pub fn open(path: &str) -> Result<Self, String> {
            let pdfium = Pdfium::new(
                Pdfium::bind_to_library(Pdfium::pdfium_platform_library_name_at_path("./"))
                    .or_else(|_| Pdfium::bind_to_system_library())
                    .map_err(|e| format!("Failed to load PDFium: {}", e))?,
            );

            let document = pdfium
                .load_pdf_from_file(path, None)
                .map_err(|e| format!("Failed to open PDF: {}", e))?;

            Ok(Self {
                pdfium,
                document,
                path: path.to_string(),
            })
        }

        pub fn page_count(&self) -> u32 {
            self.document.pages().len() as u32
        }

        pub fn render_page(
            &self,
            page_index: u32,
            config: &PdfRenderConfig,
        ) -> Result<(Vec<u8>, u32, u32, u32), String> {
            let pages = self.document.pages();
            let page = pages
                .get(page_index as u16)
                .map_err(|e| format!("Page not found: {}", e))?;

            let width = page.width().value as u32;
            let height = page.height().value as u32;
            let scale = config.dpi as f32 / 72.0;
            let target_width = ((width as f32) * scale) as u32;

            let mut render_config = PdfBitmapConfig::new();
            match config.target_format {
                PixelFormat::Bgra8888 => {
                    render_config = render_config.set_format(PdfBitmapFormat::Bgra);
                }
                _ => {
                    render_config = render_config.set_format(PdfBitmapFormat::Rgba);
                }
            }
            render_config = render_config.set_target_width(target_width as u16);

            let bitmap = page
                .render_with_config(&render_config)
                .map_err(|e| format!("Render failed: {}", e))?;

            let img_width = bitmap.width() as u32;
            let img_height = bitmap.height() as u32;
            let stride = bitmap.stride() as u32;
            let data = bitmap.as_bytes().to_vec();

            Ok((data, img_width, img_height, stride))
        }

        pub fn get_page_text(&self, page_index: u32) -> Result<String, String> {
            let pages = self.document.pages();
            let page = pages
                .get(page_index as u16)
                .map_err(|e| format!("Page not found: {}", e))?;

            let text = page
                .text()
                .map_err(|e| format!("Text extraction failed: {}", e))?;

            let all_text: String = text.all().into_iter().map(|t| t).collect();

            let page_text = PageText {
                page: page_index,
                width: page.width().value,
                height: page.height().value,
                glyphs: Vec::new(),
                raw_text: all_text,
                blocks: Vec::new(),
            };

            serde_json::to_string(&page_text).map_err(|e| format!("JSON error: {}", e))
        }

        pub fn get_all_text(&self) -> Result<String, String> {
            let pages = self.document.pages();
            let mut all_pages = Vec::new();

            for i in 0..pages.len() {
                if let Ok(page) = pages.get(i) {
                    if let Ok(text) = page.text() {
                        let raw: String = text.all().into_iter().collect();
                        all_pages.push(raw);
                    }
                }
            }

            Ok(all_pages.join("\n\n"))
        }
    }
}

mod fallback_impl {
    use crate::types::{PageText, PdfRenderConfig, PixelFormat};

    pub struct PdfEngine {
        path: String,
        total_pages: u32,
    }

    impl PdfEngine {
        pub fn open(path: &str) -> Result<Self, String> {
            let data = std::fs::read(path).map_err(|e| format!("Cannot read file: {}", e))?;
            if data.len() < 8 || &data[0..5] != b"%PDF-" {
                return Err("Not a valid PDF file".to_string());
            }

            let total_pages = Self::count_pages_from_raw(&data);

            Ok(Self {
                path: path.to_string(),
                total_pages,
            })
        }

        fn count_pages_from_raw(data: &[u8]) -> u32 {
            let content = String::from_utf8_lossy(data);
            let mut count = 0u32;
            for line in content.lines() {
                let trimmed = line.trim();
                if trimmed.starts_with("/Type") && trimmed.contains("/Page") && !trimmed.contains("/Pages") {
                    count += 1;
                }
            }
            if count == 0 {
                let mut page_count = 0u32;
                for cap in content.split("/Page") {
                    if !cap.starts_with("s") {
                        page_count += 1;
                    }
                }
                if page_count > 0 {
                    count = page_count.saturating_sub(1);
                }
            }
            if count == 0 {
                count = 1;
            }
            count
        }

        pub fn page_count(&self) -> u32 {
            self.total_pages
        }

        pub fn render_page(
            &self,
            _page_index: u32,
            config: &PdfRenderConfig,
        ) -> Result<(Vec<u8>, u32, u32, u32), String> {
            let scale = config.dpi as f32 / 72.0;
            let width = (612.0 * scale) as u32;
            let height = (792.0 * scale) as u32;
            let bpp = config.target_format.bytes_per_pixel();
            let stride = width * bpp;
            let buf_size = (stride * height) as usize;
            let data = vec![0xFFu8; buf_size];
            Ok((data, width, height, stride))
        }

        pub fn get_page_text(&self, page_index: u32) -> Result<String, String> {
            let page_text = PageText {
                page: page_index,
                width: 612.0,
                height: 792.0,
                glyphs: Vec::new(),
                raw_text: format!("[Placeholder text for page {}]", page_index + 1),
                blocks: Vec::new(),
            };
            serde_json::to_string(&page_text).map_err(|e| format!("JSON error: {}", e))
        }

        pub fn get_all_text(&self) -> Result<String, String> {
            let mut all = String::new();
            for i in 0..self.total_pages {
                all.push_str(&format!("[Placeholder text for page {}]\n", i + 1));
            }
            Ok(all)
        }
    }
}

#[cfg(feature = "pdfium")]
use pdfium_impl::PdfEngine;

#[cfg(not(feature = "pdfium"))]
use fallback_impl::PdfEngine;

#[no_mangle]
pub extern "C" fn nc_pdf_open(path: *const c_char) -> *mut c_void {
    if path.is_null() {
        set_last_error("path is null");
        return std::ptr::null_mut();
    }
    let path_str = unsafe { raw_to_string(path) };
    match PdfEngine::open(&path_str) {
        Ok(engine) => Box::into_raw(Box::new(engine)) as *mut c_void,
        Err(e) => {
            set_last_error(format!("PDF open error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_pdf_page_count(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        set_last_error("handle is null");
        return ErrorCode::NullPointer.as_i32();
    }
    let engine = unsafe { &*(handle as *const PdfEngine) };
    engine.page_count() as i32
}

#[no_mangle]
pub extern "C" fn nc_pdf_get_metadata_json(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &*(handle as *const PdfEngine) };
    let meta = serde_json::json!({
        "pageCount": engine.page_count(),
        "path": engine.path,
    });
    str_to_c_ptr(&meta.to_string())
}

#[no_mangle]
pub extern "C" fn nc_pdf_render_page(
    handle: *mut c_void,
    page_index: u32,
    dpi: u32,
    render_flags: u32,
    target_format: u32,
    out_bitmap: *mut CBitmapInfo,
) -> i32 {
    if handle.is_null() || out_bitmap.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let engine = unsafe { &*(handle as *const PdfEngine) };
    let config = PdfRenderConfig {
        dpi,
        render_flags,
        target_format: PixelFormat::from_u32(target_format),
        crop_box: None,
    };
    match engine.render_page(page_index, &config) {
        Ok((data, w, h, stride)) => {
            let data_len = data.len();
            let leaked = data.leak();
            unsafe {
                (*out_bitmap).width = w;
                (*out_bitmap).height = h;
                (*out_bitmap).stride = stride;
                (*out_bitmap).pixel_format = target_format;
                (*out_bitmap).data_len = data_len as u32;
                (*out_bitmap).data_ptr = leaked.as_ptr() as u64;
            }
            ErrorCode::Ok.as_i32()
        }
        Err(e) => {
            set_last_error(format!("PDF render error: {}", e));
            ErrorCode::RenderError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_pdf_get_page_text(
    handle: *mut c_void,
    page_index: u32,
) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &*(handle as *const PdfEngine) };
    match engine.get_page_text(page_index) {
        Ok(json) => str_to_c_ptr(&json),
        Err(e) => {
            set_last_error(format!("PDF text error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_pdf_get_all_text(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &*(handle as *const PdfEngine) };
    match engine.get_all_text() {
        Ok(text) => str_to_c_ptr(&text),
        Err(e) => {
            set_last_error(format!("PDF text error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_pdf_close(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Box::from_raw(handle as *mut PdfEngine);
    }
    ErrorCode::Ok.as_i32()
}

#[no_mangle]
pub extern "C" fn nc_pdf_free_bitmap(data_ptr: *mut u8, data_len: u32) -> i32 {
    if data_ptr.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Vec::from_raw_parts(data_ptr, data_len as usize, data_len as usize);
    }
    ErrorCode::Ok.as_i32()
}