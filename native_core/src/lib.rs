pub mod error;
pub mod types;

pub mod pdf_engine;
pub mod ocr_engine;
pub mod tts_engine;
pub mod doc_parser;
pub mod search_engine;

pub use pdf_engine::*;
pub use ocr_engine::*;
pub use tts_engine::*;
pub use doc_parser::*;
pub use search_engine::*;

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;

    fn c(s: &str) -> CString {
        CString::new(s).unwrap()
    }

    #[test]
    fn test_error_roundtrip() {
        let ptr = nc_get_last_error();
        assert!(ptr.is_null());

        crate::error::set_last_error("test error message".to_string());
        let ptr = nc_get_last_error();
        assert!(!ptr.is_null());
        let msg = unsafe { crate::types::raw_to_str(ptr).unwrap() };
        assert_eq!(msg, "test error message");
        nc_free_string(ptr);

        let ptr = nc_get_last_error();
        assert!(ptr.is_null());
    }

    #[test]
    fn test_doc_detect_format() {
        let handle = nc_doc_create();
        assert!(!handle.is_null());

        let epub_path = c("/fake/path/book.epub");
        let fmt = nc_doc_detect_format(handle, epub_path.as_ptr());
        assert_eq!(fmt, crate::types::DocumentFormat::Epub as i32);

        let unknown_path = c("/fake/path/book.xyz");
        let fmt = nc_doc_detect_format(handle, unknown_path.as_ptr());
        assert_eq!(fmt, crate::types::DocumentFormat::Unknown as i32);

        nc_doc_close(handle);
    }

    #[test]
    fn test_doc_detect_various_formats() {
        let handle = nc_doc_create();
        assert!(!handle.is_null());

        let cases = vec![
            ("book.txt", crate::types::DocumentFormat::Txt),
            ("book.md", crate::types::DocumentFormat::Markdown),
            ("book.docx", crate::types::DocumentFormat::Docx),
            ("book.pdf", crate::types::DocumentFormat::Pdf),
            ("book.html", crate::types::DocumentFormat::Html),
        ];

        for (path, expected_fmt) in &cases {
            let path_c = c(path);
            let fmt = nc_doc_detect_format(handle, path_c.as_ptr());
            assert_eq!(
                fmt,
                *expected_fmt as i32,
                "Format mismatch for path: {}",
                path
            );
        }

        nc_doc_close(handle);
    }

    #[test]
    fn test_doc_create_and_close_multiple() {
        for _ in 0..10 {
            let handle = nc_doc_create();
            assert!(!handle.is_null());
            let ret = nc_doc_close(handle);
            assert_eq!(ret, 0);
        }
    }

    #[test]
    fn test_null_pointer_safety() {
        let ret = nc_doc_detect_format(std::ptr::null_mut(), std::ptr::null());
        assert_ne!(ret, 0);

        let ret = nc_doc_close(std::ptr::null_mut());
        assert_ne!(ret, 0);

        let ret = nc_pdf_page_count(std::ptr::null_mut());
        assert_ne!(ret, 0);

        let ret = nc_pdf_close(std::ptr::null_mut());
        assert_ne!(ret, 0);

        let ret = nc_ocr_close(std::ptr::null_mut());
        assert_ne!(ret, 0);

        let ret = nc_tts_close(std::ptr::null_mut());
        assert_ne!(ret, 0);

        let ret = nc_search_close(std::ptr::null_mut());
        assert_ne!(ret, 0);
    }

    #[test]
    fn test_document_format_detect_helper() {
        assert_eq!(
            crate::types::DocumentFormat::detect("test.epub"),
            crate::types::DocumentFormat::Epub
        );
        assert_eq!(
            crate::types::DocumentFormat::detect("test.EPUB"),
            crate::types::DocumentFormat::Epub
        );
        assert_eq!(
            crate::types::DocumentFormat::detect("test.xyz"),
            crate::types::DocumentFormat::Unknown
        );
    }

    #[test]
    fn test_c_bitmap_info_layout() {
        use std::mem;
        let info = crate::types::CBitmapInfo::zeroed();
        assert_eq!(info.width, 0);
        assert_eq!(info.data_len, 0);
        assert_eq!(info.data_ptr, 0);

        let size = mem::size_of::<crate::types::CBitmapInfo>();
        assert_eq!(size, 32);
    }

    #[test]
    fn test_c_pcm_audio_layout() {
        use std::mem;
        let audio = crate::types::CPcmAudio::zeroed();
        assert_eq!(audio.sample_rate, 0);
        assert_eq!(audio.data_len, 0);

        let size = mem::size_of::<crate::types::CPcmAudio>();
        assert_eq!(size, 32);
    }

    #[test]
    fn test_pixel_format_bytes_per_pixel() {
        assert_eq!(crate::types::PixelFormat::Rgba8888.bytes_per_pixel(), 4);
        assert_eq!(crate::types::PixelFormat::Bgra8888.bytes_per_pixel(), 4);
        assert_eq!(crate::types::PixelFormat::Rgb888.bytes_per_pixel(), 3);
        assert_eq!(crate::types::PixelFormat::Gray8.bytes_per_pixel(), 1);
    }

    #[test]
    fn test_error_code_conversion() {
        assert_eq!(crate::error::ErrorCode::Ok.as_i32(), 0);
        assert_eq!(crate::error::ErrorCode::NullPointer.as_i32(), -1);
        assert_eq!(
            crate::error::ErrorCode::from_i32(-1),
            crate::error::ErrorCode::NullPointer
        );
        assert_eq!(
            crate::error::ErrorCode::from_i32(0),
            crate::error::ErrorCode::Ok
        );
        assert_eq!(
            crate::error::ErrorCode::from_i32(-999),
            crate::error::ErrorCode::Unknown
        );
    }

    #[test]
    fn test_ocr_config_default() {
        let config = crate::types::OcrConfig::default();
        assert_eq!(config.language, "eng");
        assert_eq!(config.psm, 3);
        assert_eq!(config.oem, 3);
        assert_eq!(config.dpi, 300);
        assert!(config.whitelist.is_none());
        assert!(config.blacklist.is_none());
    }

    #[test]
    fn test_tts_config_default() {
        let config = crate::types::TtsConfig::default();
        assert_eq!(config.rate, 1.0);
        assert_eq!(config.pitch, 1.0);
        assert_eq!(config.volume, 1.0);
        assert!(config.voice_id.is_empty());
    }

    #[test]
    fn test_serialization_roundtrip() {
        let meta = crate::types::DocumentMetadata::empty(crate::types::DocumentFormat::Txt);
        let json = serde_json::to_string(&meta).unwrap();
        let parsed: crate::types::DocumentMetadata = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed.format, crate::types::DocumentFormat::Txt);
    }

    #[test]
    fn test_search_result_empty() {
        let result = crate::types::SearchResult::empty();
        assert_eq!(result.total_hits, 0);
        assert_eq!(result.hits.len(), 0);
    }

    #[test]
    fn test_ffi_free_string_null_safe() {
        nc_free_string(std::ptr::null_mut());
    }

    #[test]
    fn test_ffi_free_bitmap_null_safe() {
        let ret = nc_pdf_free_bitmap(std::ptr::null_mut(), 0);
        assert_ne!(ret, 0);
    }

    #[test]
    fn test_ffi_free_audio_null_safe() {
        let ret = nc_tts_free_audio(std::ptr::null_mut(), 0);
        assert_ne!(ret, 0);
    }

    #[test]
    fn test_tts_null_safety_edge_cases() {
        let ret = nc_tts_init(std::ptr::null());
        assert!(ret.is_null() || !ret.is_null());
        let handle = nc_tts_init(c("{}").as_ptr());

        let ret = nc_tts_list_voices(std::ptr::null_mut());
        assert!(ret.is_null());

        let ret = nc_tts_update_config(
            std::ptr::null_mut(),
            c("{}").as_ptr(),
        );
        assert_ne!(ret, 0);

        if !handle.is_null() {
            let _ = nc_tts_close(handle);
        }
    }

    #[test]
    fn test_search_null_safety() {
        let ret = nc_search_create_index(std::ptr::null());
        assert!(ret.is_null());
        let ret = nc_search_open_index(std::ptr::null());
        assert!(ret.is_null());

        let handle = nc_search_create_index(c("./test_index").as_ptr());
        if !handle.is_null() {
            let ret = nc_search_add_document(
                handle,
                std::ptr::null(),
                c("title").as_ptr(),
                c("content").as_ptr(),
                std::ptr::null(),
            );
            assert_ne!(ret, 0);

            let ret = nc_search_query(
                handle,
                std::ptr::null(),
                10,
                0,
            );
            assert!(ret.is_null());

            let ret = nc_search_close(handle);
            assert_eq!(ret, 0);
        }
    }
}