use serde::{Deserialize, Serialize};
use std::os::raw::c_char;

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct CBitmapInfo {
    pub width: u32,
    pub height: u32,
    pub stride: u32,
    pub pixel_format: u32,
    pub data_len: u32,
    pub _padding: u32,
    pub data_ptr: u64,
}

impl CBitmapInfo {
    pub fn zeroed() -> Self {
        Self {
            width: 0,
            height: 0,
            stride: 0,
            pixel_format: 0,
            data_len: 0,
            _padding: 0,
            data_ptr: 0,
        }
    }
}

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct CPcmAudio {
    pub sample_rate: u32,
    pub channels: u16,
    pub bit_depth: u16,
    pub total_samples: u32,
    pub data_len: u32,
    pub _padding: u64,
    pub data_ptr: u64,
}

impl CPcmAudio {
    pub fn zeroed() -> Self {
        Self {
            sample_rate: 0,
            channels: 0,
            bit_depth: 0,
            total_samples: 0,
            data_len: 0,
            _padding: 0,
            data_ptr: 0,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BitmapInfo {
    pub width: u32,
    pub height: u32,
    pub stride: u32,
    pub pixel_format: PixelFormat,
    pub data_ptr: u64,
    pub data_len: u32,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
#[repr(u32)]
pub enum PixelFormat {
    Rgba8888 = 0,
    Bgra8888 = 1,
    Gray8 = 2,
    Rgb888 = 3,
}

impl PixelFormat {
    pub fn from_u32(v: u32) -> Self {
        match v {
            0 => Self::Rgba8888,
            1 => Self::Bgra8888,
            2 => Self::Gray8,
            3 => Self::Rgb888,
            _ => Self::Rgba8888,
        }
    }

    pub fn bytes_per_pixel(self) -> u32 {
        match self {
            Self::Rgba8888 | Self::Bgra8888 => 4,
            Self::Rgb888 => 3,
            Self::Gray8 => 1,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct GlyphInfo {
    pub char_code: u32,
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
    pub page: u32,
    pub font_size: f32,
    pub text: Option<String>,
    pub font_name: Option<String>,
    pub is_bold: bool,
    pub is_italic: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PageText {
    pub page: u32,
    pub width: f32,
    pub height: f32,
    pub glyphs: Vec<GlyphInfo>,
    pub raw_text: String,
    pub blocks: Vec<TextBlock>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TextBlock {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
    pub text: String,
    pub block_type: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PcmAudio {
    pub sample_rate: u32,
    pub channels: u16,
    pub bit_depth: u16,
    pub total_samples: u32,
    pub data_ptr: u64,
    pub data_len: u32,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[repr(u32)]
pub enum DocumentFormat {
    Epub = 0,
    Mobi = 1,
    Azw3 = 2,
    Fb2 = 3,
    Docx = 4,
    Txt = 5,
    Markdown = 6,
    Pdf = 7,
    Html = 8,
    Unknown = 99,
}

impl DocumentFormat {
    pub fn detect(path: &str) -> Self {
        let lower = path.to_lowercase();
        if lower.ends_with(".epub") {
            Self::Epub
        } else if lower.ends_with(".mobi") || lower.ends_with(".azw") {
            Self::Mobi
        } else if lower.ends_with(".azw3") {
            Self::Azw3
        } else if lower.ends_with(".fb2") {
            Self::Fb2
        } else if lower.ends_with(".docx") {
            Self::Docx
        } else if lower.ends_with(".txt") {
            Self::Txt
        } else if lower.ends_with(".md") || lower.ends_with(".markdown") {
            Self::Markdown
        } else if lower.ends_with(".pdf") {
            Self::Pdf
        } else if lower.ends_with(".html") || lower.ends_with(".htm") || lower.ends_with(".xhtml") {
            Self::Html
        } else {
            Self::Unknown
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DocumentMetadata {
    pub title: String,
    pub author: Vec<String>,
    pub publisher: Option<String>,
    pub language: Option<String>,
    pub isbn: Option<String>,
    pub description: Option<String>,
    pub cover_format: Option<String>,
    pub cover_data_ptr: u64,
    pub cover_data_len: u32,
    pub page_count: Option<u32>,
    pub word_count: Option<u32>,
    pub format: DocumentFormat,
}

impl DocumentMetadata {
    pub fn empty(format: DocumentFormat) -> Self {
        Self {
            title: String::new(),
            author: Vec::new(),
            publisher: None,
            language: None,
            isbn: None,
            description: None,
            cover_format: None,
            cover_data_ptr: 0,
            cover_data_len: 0,
            page_count: None,
            word_count: None,
            format,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DocumentChapter {
    pub index: u32,
    pub title: String,
    pub level: u32,
    pub href: String,
    pub byte_offset: u64,
    pub paragraph_count: u32,
    pub children: Vec<DocumentChapter>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DocumentBody {
    pub chapters: Vec<DocumentChapter>,
    pub raw_html: Option<String>,
    pub style_sheet: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UnifiedDocument {
    pub metadata: DocumentMetadata,
    pub body: DocumentBody,
}

impl UnifiedDocument {
    pub fn to_json(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }

    pub fn from_json(json: &str) -> Result<Self, serde_json::Error> {
        serde_json::from_str(json)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ChapterContent {
    pub chapter_index: u32,
    pub title: String,
    pub html_content: Option<String>,
    pub paragraphs: Vec<String>,
    pub word_count: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SearchHit {
    pub doc_id: String,
    pub title: String,
    pub snippet: String,
    pub score: f32,
    pub page: Option<u32>,
    pub chapter_index: Option<u32>,
    pub field_name: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SearchResult {
    pub total_hits: u32,
    pub took_ms: u32,
    pub hits: Vec<SearchHit>,
}

impl SearchResult {
    pub fn empty() -> Self {
        Self {
            total_hits: 0,
            took_ms: 0,
            hits: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TtsVoiceInfo {
    pub id: String,
    pub name: String,
    pub language: String,
    pub gender: String,
    pub sample_rate: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OcrConfig {
    pub language: String,
    pub psm: i32,
    pub oem: i32,
    pub dpi: u32,
    pub whitelist: Option<String>,
    pub blacklist: Option<String>,
}

impl Default for OcrConfig {
    fn default() -> Self {
        Self {
            language: "eng".to_string(),
            psm: 3,
            oem: 3,
            dpi: 300,
            whitelist: None,
            blacklist: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OcrResult {
    pub text: String,
    pub confidence: f32,
    pub glyphs: Vec<GlyphInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct OcrBatchResult {
    pub results: Vec<OcrResult>,
    pub total_time_ms: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TtsConfig {
    pub voice_id: String,
    pub rate: f32,
    pub pitch: f32,
    pub volume: f32,
    pub sample_rate: Option<u32>,
}

impl Default for TtsConfig {
    fn default() -> Self {
        Self {
            voice_id: String::new(),
            rate: 1.0,
            pitch: 1.0,
            volume: 1.0,
            sample_rate: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AddDocumentRequest {
    pub id: String,
    pub title: String,
    pub author: Option<String>,
    pub content: String,
    pub metadata_json: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PdfRenderConfig {
    pub dpi: u32,
    pub render_flags: u32,
    pub target_format: PixelFormat,
    pub crop_box: Option<[f32; 4]>,
}

impl Default for PdfRenderConfig {
    fn default() -> Self {
        Self {
            dpi: 150,
            render_flags: 0,
            target_format: PixelFormat::Rgba8888,
            crop_box: None,
        }
    }
}

pub unsafe fn raw_to_str<'a>(ptr: *const c_char) -> Option<&'a str> {
    if ptr.is_null() {
        return None;
    }
    std::ffi::CStr::from_ptr(ptr).to_str().ok()
}

pub unsafe fn raw_to_string(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    std::ffi::CStr::from_ptr(ptr).to_string_lossy().into_owned()
}

pub fn str_to_c_ptr(s: &str) -> *mut c_char {
    std::ffi::CString::new(s).unwrap_or_default().into_raw()
}

pub fn str_to_json<T: Serialize>(value: &T) -> *mut c_char {
    let json = serde_json::to_string(value).unwrap_or_default();
    str_to_c_ptr(&json)
}

pub unsafe fn free_json(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = std::ffi::CString::from_raw(ptr);
    }
}

pub fn create_out_bitmap() -> CBitmapInfo {
    CBitmapInfo::zeroed()
}

pub fn create_out_audio() -> CPcmAudio {
    CPcmAudio::zeroed()
}

pub fn to_ffi_bitmap(info: &BitmapInfo, data: &[u8]) -> CBitmapInfo {
    CBitmapInfo {
        width: info.width,
        height: info.height,
        stride: info.stride,
        pixel_format: info.pixel_format as u32,
        data_len: data.len() as u32,
        _padding: 0,
        data_ptr: data.as_ptr() as u64,
    }
}

pub fn to_ffi_audio(info: &PcmAudio, data: &[u8]) -> CPcmAudio {
    CPcmAudio {
        sample_rate: info.sample_rate,
        channels: info.channels,
        bit_depth: info.bit_depth,
        total_samples: info.total_samples,
        data_len: data.len() as u32,
        _padding: 0,
        data_ptr: data.as_ptr() as u64,
    }
}