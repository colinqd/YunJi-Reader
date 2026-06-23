use std::collections::HashMap;
use std::io::Read;
use std::os::raw::c_char;
use std::os::raw::c_void;

use crate::error::{set_last_error, ErrorCode};
use crate::types::{
    raw_to_string, str_to_c_ptr, ChapterContent, DocumentBody, DocumentChapter, DocumentFormat,
    DocumentMetadata, UnifiedDocument,
};

pub struct DocHandle {
    format: DocumentFormat,
    document: Option<UnifiedDocument>,
    path: Option<String>,
    chapter_cache: HashMap<u32, ChapterContent>,
    raw_data: Vec<u8>,
}

impl DocHandle {
    pub fn new() -> Self {
        Self {
            format: DocumentFormat::Unknown,
            document: None,
            path: None,
            chapter_cache: HashMap::new(),
            raw_data: Vec::new(),
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_create() -> *mut c_void {
    let handle = DocHandle::new();
    Box::into_raw(Box::new(handle)) as *mut c_void
}

#[no_mangle]
pub extern "C" fn nc_doc_detect_format(
    handle: *mut c_void,
    path: *const c_char,
) -> i32 {
    if handle.is_null() || path.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let path_str = unsafe { raw_to_string(path) };
    let format = DocumentFormat::detect(&path_str);
    let handle = unsafe { &mut *(handle as *mut DocHandle) };
    handle.format = format;
    handle.path = Some(path_str);
    format as u32 as i32
}

#[no_mangle]
pub extern "C" fn nc_doc_parse(
    handle: *mut c_void,
    path: *const c_char,
) -> i32 {
    if handle.is_null() || path.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let path_str = unsafe { raw_to_string(path) };
    let format = DocumentFormat::detect(&path_str);

    let result = match format {
        DocumentFormat::Txt | DocumentFormat::Markdown => parse_text_file(&path_str, format),
        DocumentFormat::Epub => parse_epub_file(&path_str),
        DocumentFormat::Docx => parse_docx_file(&path_str),
        DocumentFormat::Html => parse_html_file(&path_str),
        _ => {
            set_last_error(format!("Unsupported format: {:?}", format));
            return ErrorCode::UnsupportedFormat.as_i32();
        }
    };

    match result {
        Ok(doc) => {
            let doc_handle = unsafe { &mut *(handle as *mut DocHandle) };
            doc_handle.format = format;
            doc_handle.document = Some(doc);
            doc_handle.path = Some(path_str);
            ErrorCode::Ok.as_i32()
        }
        Err(e) => {
            set_last_error(format!("Parse error: {}", e));
            ErrorCode::ParseError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_get_metadata_json(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let doc_handle = unsafe { &*(handle as *const DocHandle) };
    match &doc_handle.document {
        Some(doc) => {
            let json = serde_json::to_string(&doc.metadata).unwrap_or_default();
            str_to_c_ptr(&json)
        }
        None => {
            let meta = DocumentMetadata::empty(doc_handle.format);
            let json = serde_json::to_string(&meta).unwrap_or_default();
            str_to_c_ptr(&json)
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_get_chapters_json(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let doc_handle = unsafe { &*(handle as *const DocHandle) };
    match &doc_handle.document {
        Some(doc) => {
            let json = serde_json::to_string(&doc.body.chapters).unwrap_or_default();
            str_to_c_ptr(&json)
        }
        None => {
            set_last_error("document not parsed");
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_get_chapter_count(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        set_last_error("handle is null");
        return ErrorCode::NullPointer.as_i32();
    }
    let doc_handle = unsafe { &*(handle as *const DocHandle) };
    match &doc_handle.document {
        Some(doc) => doc.body.chapters.len() as i32,
        None => 0,
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_get_chapter_content_json(
    handle: *mut c_void,
    index: u32,
) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let doc_handle = unsafe { &mut *(handle as *mut DocHandle) };

    if let Some(cached) = doc_handle.chapter_cache.get(&index) {
        let json = serde_json::to_string(cached).unwrap_or_default();
        return str_to_c_ptr(&json);
    }

    let content = match &doc_handle.document {
        Some(doc) => {
            let chapters = &doc.body.chapters;
            if (index as usize) >= chapters.len() {
                set_last_error("chapter index out of range");
                return std::ptr::null_mut();
            }
            let ch = &chapters[index as usize];
            ChapterContent {
                chapter_index: index,
                title: ch.title.clone(),
                html_content: doc.body.raw_html.clone(),
                paragraphs: Vec::new(),
                word_count: 0,
            }
        }
        None => {
            set_last_error("document not parsed");
            return std::ptr::null_mut();
        }
    };

    doc_handle.chapter_cache.insert(index, content.clone());
    let json = serde_json::to_string(&content).unwrap_or_default();
    str_to_c_ptr(&json)
}

#[no_mangle]
pub extern "C" fn nc_doc_get_style_sheet(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let doc_handle = unsafe { &*(handle as *const DocHandle) };
    match &doc_handle.document {
        Some(doc) => match &doc.body.style_sheet {
            Some(css) => str_to_c_ptr(css),
            None => std::ptr::null_mut(),
        },
        None => std::ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_get_raw_html(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let doc_handle = unsafe { &*(handle as *const DocHandle) };
    match &doc_handle.document {
        Some(doc) => match &doc.body.raw_html {
            Some(html) => str_to_c_ptr(html),
            None => std::ptr::null_mut(),
        },
        None => std::ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "C" fn nc_doc_close(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Box::from_raw(handle as *mut DocHandle);
    }
    ErrorCode::Ok.as_i32()
}

fn parse_text_file(path: &str, format: DocumentFormat) -> Result<UnifiedDocument, String> {
    let raw = std::fs::read(path).map_err(|e| format!("Cannot read file: {}", e))?;
    let text = detect_and_decode(&raw)?;

    let (paragraphs, chapters) = if format == DocumentFormat::Markdown {
        parse_markdown_to_paragraphs(&text)?
    } else {
        split_into_paragraphs(&text)
    };

    let title = extract_title(&text, path);

    let body_chapters = if chapters.is_empty() {
        vec![DocumentChapter {
            index: 0,
            title: title.clone(),
            level: 0,
            href: String::new(),
            byte_offset: 0,
            paragraph_count: paragraphs.len() as u32,
            children: Vec::new(),
        }]
    } else {
        chapters
    };

    Ok(UnifiedDocument {
        metadata: DocumentMetadata {
            title,
            author: Vec::new(),
            publisher: None,
            language: None,
            isbn: None,
            description: None,
            cover_format: None,
            cover_data_ptr: 0,
            cover_data_len: 0,
            page_count: Some(1),
            word_count: Some(paragraphs.iter().map(|p| p.split_whitespace().count() as u32).sum()),
            format,
        },
        body: DocumentBody {
            chapters: body_chapters,
            raw_html: None,
            style_sheet: None,
        },
    })
}

fn detect_and_decode(raw: &[u8]) -> Result<String, String> {
    if raw.len() >= 3 && raw[0] == 0xEF && raw[1] == 0xBB && raw[2] == 0xBF {
        return String::from_utf8(raw[3..].to_vec())
            .map_err(|e| format!("UTF-8 BOM decode error: {}", e));
    }

    if raw.len() >= 2 && raw[0] == 0xFF && raw[1] == 0xFE {
        let u16_data: Vec<u16> = raw[2..]
            .chunks_exact(2)
            .map(|c| u16::from_le_bytes([c[0], c[1]]))
            .collect();
        return String::from_utf16(&u16_data)
            .map_err(|e| format!("UTF-16 LE decode error: {}", e));
    }

    if raw.len() >= 2 && raw[0] == 0xFE && raw[1] == 0xFF {
        let u16_data: Vec<u16> = raw[2..]
            .chunks_exact(2)
            .map(|c| u16::from_be_bytes([c[0], c[1]]))
            .collect();
        return String::from_utf16(&u16_data)
            .map_err(|e| format!("UTF-16 BE decode error: {}", e));
    }

    let string_from_utf8 = String::from_utf8(raw.to_vec());
    if let Ok(s) = string_from_utf8 {
        return Ok(s);
    }

    let encodings = [
        ("gbk", encoding_rs::GBK),
        ("gb18030", encoding_rs::GB18030),
        ("big5", encoding_rs::BIG5),
        ("shift_jis", encoding_rs::SHIFT_JIS),
        ("euc_kr", encoding_rs::EUC_KR),
        ("windows-1252", encoding_rs::WINDOWS_1252),
    ];

    for (_name, encoding) in &encodings {
        let (cow, _encoding_used, had_errors) = encoding.decode(raw);
        if !had_errors {
            return Ok(cow.into_owned());
        }
    }

    let (cow, _, _) = encoding_rs::WINDOWS_1252.decode(raw);
    Ok(cow.into_owned())
}

fn parse_epub_file(path: &str) -> Result<UnifiedDocument, String> {
    let file = std::fs::File::open(path).map_err(|e| format!("Cannot open: {}", e))?;
    let mut archive = zip::ZipArchive::new(file).map_err(|e| format!("ZIP error: {}", e))?;

    let mut container_xml = String::new();
    for i in 0..archive.len() {
        let mut entry = archive.by_index(i).map_err(|e| format!("ZIP read: {}", e))?;
        if entry.name() == "META-INF/container.xml" {
            entry
                .read_to_string(&mut container_xml)
                .map_err(|e| format!("Read error: {}", e))?;
            break;
        }
    }

    if container_xml.is_empty() {
        return Err("META-INF/container.xml not found in EPUB".to_string());
    }

    let opf_path = extract_opf_path(&container_xml)?;

    let mut opf_content = String::new();
    for i in 0..archive.len() {
        let mut entry = archive.by_index(i).map_err(|e| format!("ZIP read: {}", e))?;
        if entry.name() == opf_path {
            entry
                .read_to_string(&mut opf_content)
                .map_err(|e| format!("Read error: {}", e))?;
            break;
        }
    }

    let metadata = parse_opf_metadata(&opf_content);
    let manifest = parse_opf_manifest(&opf_content);
    let spine = parse_opf_spine(&opf_content);

    let opf_dir = std::path::Path::new(&opf_path)
        .parent()
        .map(|p| p.to_string_lossy().to_string())
        .unwrap_or_default();

    let mut style_sheet = String::new();
    for (_id, href) in &manifest {
        if href.ends_with(".css") {
            let full_path = if opf_dir.is_empty() {
                href.clone()
            } else {
                format!("{}/{}", opf_dir, href)
            };
            for i in 0..archive.len() {
                let mut entry = archive.by_index(i).map_err(|_| String::new())?;
                if entry.name() == full_path {
                    let mut css = String::new();
                    entry
                        .read_to_string(&mut css)
                        .map_err(|_| String::new())?;
                    style_sheet.push_str(&css);
                    style_sheet.push('\n');
                    break;
                }
            }
        }
    }

    let mut all_html = String::new();
    let mut chapters = Vec::new();
    let mut chapter_index = 0u32;

    for idref in &spine {
        if let Some(href) = manifest.get(idref) {
            let full_path = if opf_dir.is_empty() {
                href.clone()
            } else {
                format!("{}/{}", opf_dir, href)
            };
            for i in 0..archive.len() {
                let mut entry = archive.by_index(i).map_err(|_| String::new())?;
                if entry.name() == full_path {
                    let mut html = String::new();
                    entry
                        .read_to_string(&mut html)
                        .map_err(|_| String::new())?;

                    all_html.push_str(&html);
                    all_html.push('\n');

                    let title = extract_html_title(&html, chapter_index);
                    let paragraphs = extract_html_paragraphs(&html);

                    chapters.push(DocumentChapter {
                        index: chapter_index,
                        title,
                        level: 0,
                        href: href.clone(),
                        byte_offset: 0,
                        paragraph_count: paragraphs.len() as u32,
                        children: Vec::new(),
                    });

                    chapter_index += 1;
                    break;
                }
            }
        }
    }

    if chapters.is_empty() {
        chapters.push(DocumentChapter {
            index: 0,
            title: metadata.title.clone(),
            level: 0,
            href: String::new(),
            byte_offset: 0,
            paragraph_count: 0,
            children: Vec::new(),
        });
    }

    Ok(UnifiedDocument {
        metadata: DocumentMetadata {
            title: metadata.title,
            author: metadata.author,
            publisher: metadata.publisher,
            language: metadata.language,
            isbn: metadata.isbn,
            description: metadata.description,
            cover_format: None,
            cover_data_ptr: 0,
            cover_data_len: 0,
            page_count: Some(chapters.len() as u32),
            word_count: None,
            format: DocumentFormat::Epub,
        },
        body: DocumentBody {
            chapters,
            raw_html: Some(all_html),
            style_sheet: if style_sheet.is_empty() {
                None
            } else {
                Some(style_sheet)
            },
        },
    })
}

struct OpfMetadata {
    title: String,
    author: Vec<String>,
    publisher: Option<String>,
    language: Option<String>,
    isbn: Option<String>,
    description: Option<String>,
}

fn extract_opf_path(container_xml: &str) -> Result<String, String> {
    for line in container_xml.lines() {
        let trimmed = line.trim();
        if trimmed.contains("full-path=") || trimmed.contains("full-path =") {
            if let Some(start) = trimmed.find('"') {
                if let Some(end) = trimmed[start + 1..].find('"') {
                    return Ok(trimmed[start + 1..start + 1 + end].to_string());
                }
            }
        }
    }
    Err("Could not find OPF path in container.xml".to_string())
}

fn parse_opf_metadata(opf: &str) -> OpfMetadata {
    let title = extract_xml_element(opf, "dc:title");
    let creator = extract_xml_element(opf, "dc:creator");
    let publisher = extract_xml_element_opt(opf, "dc:publisher");
    let language = extract_xml_element_opt(opf, "dc:language");
    let description = extract_xml_element_opt(opf, "dc:description");

    let mut isbn = None;
    for line in opf.lines() {
        if line.contains("ISBN") || line.contains("isbn") {
            for part in line.split(&['"', '\'', '>', '<'][..]) {
                let t = part.trim();
                if t.len() >= 10 && t.chars().all(|c| c.is_ascii_digit() || c == '-') {
                    isbn = Some(t.to_string());
                    break;
                }
            }
        }
    }

    let author = if creator.is_empty() {
        Vec::new()
    } else {
        vec![creator]
    };

    OpfMetadata {
        title,
        author,
        publisher,
        language,
        isbn,
        description,
    }
}

fn parse_opf_manifest(opf: &str) -> HashMap<String, String> {
    let mut items = HashMap::new();
    let mut in_manifest = false;

    for line in opf.lines() {
        let trimmed = line.trim();
        if trimmed.contains("<manifest>") || trimmed.contains("<manifest ") {
            in_manifest = true;
            continue;
        }
        if trimmed.contains("</manifest>") {
            in_manifest = false;
            break;
        }
        if in_manifest && trimmed.contains("<item ") {
            let id = extract_attr(trimmed, "id");
            let href = extract_attr(trimmed, "href");
            if !id.is_empty() && !href.is_empty() {
                items.insert(id, href);
            }
        }
    }
    items
}

fn parse_opf_spine(opf: &str) -> Vec<String> {
    let mut spine = Vec::new();
    let mut in_spine = false;

    for line in opf.lines() {
        let trimmed = line.trim();
        if trimmed.contains("<spine>") || trimmed.contains("<spine ") {
            in_spine = true;
            continue;
        }
        if trimmed.contains("</spine>") {
            in_spine = false;
            break;
        }
        if in_spine && trimmed.contains("<itemref ") {
            let idref = extract_attr(trimmed, "idref");
            if !idref.is_empty() {
                spine.push(idref);
            }
        }
    }
    spine
}

fn extract_attr(s: &str, attr: &str) -> String {
    let patterns = [
        format!("{}=\"", attr),
        format!("{} =\"", attr),
        format!("{}=\'", attr),
        format!("{} =\'", attr),
    ];

    for pat in &patterns {
        if let Some(pos) = s.find(pat.as_str()) {
            let start = pos + pat.len();
            let quote_char = s.as_bytes()[start - 1];
            if let Some(end) = s[start..].find(quote_char as char) {
                return s[start..start + end].to_string();
            }
        }
    }
    String::new()
}

fn extract_xml_element(xml: &str, tag: &str) -> String {
    let open = format!("<{}>", tag);
    let open_attrs = format!("<{} ", tag);
    let close = format!("</{}>", tag);

    if let Some(start_pos) = xml.find(&open) {
        let content_start = start_pos + open.len();
        if let Some(end_pos) = xml[content_start..].find(&close) {
            return xml[content_start..content_start + end_pos].trim().to_string();
        }
    }

    if let Some(start_pos) = xml.find(&open_attrs) {
        if let Some(content_start) = xml[start_pos..].find('>') {
            let real_start = start_pos + content_start + 1;
            if let Some(end_pos) = xml[real_start..].find(&close) {
                return xml[real_start..real_start + end_pos].trim().to_string();
            }
        }
    }

    String::new()
}

fn extract_xml_element_opt(xml: &str, tag: &str) -> Option<String> {
    let result = extract_xml_element(xml, tag);
    if result.is_empty() {
        None
    } else {
        Some(result)
    }
}

fn parse_docx_file(path: &str) -> Result<UnifiedDocument, String> {
    let file = std::fs::File::open(path).map_err(|e| format!("Cannot open: {}", e))?;
    let mut archive = zip::ZipArchive::new(file).map_err(|e| format!("ZIP error: {}", e))?;

    let mut doc_xml = String::new();
    for i in 0..archive.len() {
        let mut entry = archive.by_index(i).map_err(|e| format!("ZIP read: {}", e))?;
        if entry.name() == "word/document.xml" {
            entry
                .read_to_string(&mut doc_xml)
                .map_err(|e| format!("Read error: {}", e))?;
            break;
        }
    }

    if doc_xml.is_empty() {
        return Err("word/document.xml not found in DOCX".to_string());
    }

    let title = extract_docx_title(&doc_xml, path);
    let paragraphs = extract_docx_paragraphs(&doc_xml);

    let word_count = paragraphs
        .iter()
        .map(|p| p.split_whitespace().count() as u32)
        .sum();

    Ok(UnifiedDocument {
        metadata: DocumentMetadata {
            title: title.clone(),
            author: Vec::new(),
            publisher: None,
            language: None,
            isbn: None,
            description: None,
            cover_format: None,
            cover_data_ptr: 0,
            cover_data_len: 0,
            page_count: None,
            word_count: Some(word_count),
            format: DocumentFormat::Docx,
        },
        body: DocumentBody {
            chapters: vec![DocumentChapter {
                index: 0,
                title,
                level: 0,
                href: String::new(),
                byte_offset: 0,
                paragraph_count: paragraphs.len() as u32,
                children: Vec::new(),
            }],
            raw_html: None,
            style_sheet: None,
        },
    })
}

fn extract_docx_title(xml: &str, path: &str) -> String {
    let title_from_xml = extract_xml_element(xml, "dc:title");
    if !title_from_xml.is_empty() {
        return title_from_xml;
    }

    let path = std::path::Path::new(path);
    path.file_stem()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_else(|| "Untitled".to_string())
}

fn extract_docx_paragraphs(xml: &str) -> Vec<String> {
    let mut paragraphs = Vec::new();
    let mut remaining = xml;

    while let Some(start) = remaining.find("<w:p>") {
        remaining = &remaining[start + 5..];
        if let Some(end) = remaining.find("</w:p>") {
            let para_xml = &remaining[..end];

            let mut text = String::new();
            let mut search_in = para_xml;
            while let Some(t_start) = search_in.find("<w:t") {
                search_in = &search_in[t_start..];
                if let Some(tag_end) = search_in.find('>') {
                    let content_start = tag_end + 1;
                    if let Some(t_close) = search_in[content_start..].find("</w:t>") {
                        let content = &search_in[content_start..content_start + t_close];
                        text.push_str(content);
                        search_in = &search_in[content_start + t_close + 6..];
                    } else {
                        search_in = &search_in[content_start..];
                    }
                } else {
                    break;
                }
            }

            let trimmed = text.trim().to_string();
            if !trimmed.is_empty() {
                paragraphs.push(trimmed);
            }
            remaining = &remaining[end + 6..];
        } else {
            break;
        }
    }
    paragraphs
}

fn parse_html_file(path: &str) -> Result<UnifiedDocument, String> {
    let html = std::fs::read_to_string(path).map_err(|e| format!("Cannot read: {}", e))?;
    let title = extract_html_title(&html, 0);
    let paragraphs = extract_html_paragraphs(&html);

    Ok(UnifiedDocument {
        metadata: DocumentMetadata {
            title: title.clone(),
            author: Vec::new(),
            publisher: None,
            language: None,
            isbn: None,
            description: None,
            cover_format: None,
            cover_data_ptr: 0,
            cover_data_len: 0,
            page_count: Some(1),
            word_count: None,
            format: DocumentFormat::Html,
        },
        body: DocumentBody {
            chapters: vec![DocumentChapter {
                index: 0,
                title,
                level: 0,
                href: String::new(),
                byte_offset: 0,
                paragraph_count: paragraphs.len() as u32,
                children: Vec::new(),
            }],
            raw_html: Some(html),
            style_sheet: None,
        },
    })
}

fn parse_markdown_to_paragraphs(text: &str) -> Result<(Vec<String>, Vec<DocumentChapter>), String> {
    let parser = pulldown_cmark::Parser::new(text);
    let mut paragraphs = Vec::new();
    let mut chapters = Vec::new();
    let mut current_heading = String::new();
    let mut current_level: u32 = 0;
    let mut chapter_index: u32 = 0;
    let mut heading_stack: Vec<(String, u32, u32)> = Vec::new();

    for event in parser {
        match event {
            pulldown_cmark::Event::Start(pulldown_cmark::Tag::Heading(level, ..)) => {
                current_level = level as u32;
                current_heading.clear();
            }
            pulldown_cmark::Event::End(pulldown_cmark::Tag::Heading(..)) => {
                let title = current_heading.trim().to_string();
                if !title.is_empty() {
                    chapters.push(DocumentChapter {
                        index: chapter_index,
                        title,
                        level: current_level,
                        href: String::new(),
                        byte_offset: 0,
                        paragraph_count: 0,
                        children: Vec::new(),
                    });
                    chapter_index += 1;
                }
                current_heading.clear();
            }
            pulldown_cmark::Event::Text(t) => {
                current_heading.push_str(&t);
            }
            pulldown_cmark::Event::Start(pulldown_cmark::Tag::Paragraph) => {
                current_heading.clear();
            }
            pulldown_cmark::Event::End(pulldown_cmark::Tag::Paragraph) => {
                let p = current_heading.trim().to_string();
                if !p.is_empty() {
                    paragraphs.push(p);
                }
                current_heading.clear();
            }
            _ => {}
        }
    }

    if chapters.is_empty() {
        paragraphs.clear();
        for line in text.lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() {
                paragraphs.push(trimmed.to_string());
            }
        }
    }

    Ok((paragraphs, chapters))
}

fn split_into_paragraphs(text: &str) -> (Vec<String>, Vec<DocumentChapter>) {
    let mut paragraphs = Vec::new();
    let mut current = String::new();

    for line in text.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            let para = current.trim().to_string();
            if !para.is_empty() {
                paragraphs.push(para);
            }
            current.clear();
        } else {
            if !current.is_empty() {
                current.push(' ');
            }
            current.push_str(trimmed);
        }
    }

    let para = current.trim().to_string();
    if !para.is_empty() {
        paragraphs.push(para);
    }

    (paragraphs, Vec::new())
}

fn extract_title(text: &str, path: &str) -> String {
    for line in text.lines().take(5) {
        let trimmed = line.trim();
        if !trimmed.is_empty() && trimmed.len() < 200 {
            return trimmed.to_string();
        }
    }

    let path = std::path::Path::new(path);
    path.file_stem()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_else(|| "Untitled".to_string())
}

fn extract_html_title(html: &str, _index: u32) -> String {
    if let Some(title) = extract_xml_element_opt(html, "title") {
        return title;
    }

    for i in 1..=4 {
        let tag = format!("h{}", i);
        if let Some(heading) = extract_xml_element_opt(html, &tag) {
            return heading;
        }
    }

    String::from("Untitled")
}

fn extract_html_paragraphs(html: &str) -> Vec<String> {
    let mut paragraphs = Vec::new();

    let tags = ["p", "div", "li", "td", "th"];
    for tag in &tags {
        let open_patterns = [format!("<{}>", tag), format!("<{} ", tag)];
        let close = format!("</{}>", tag);
        let mut remaining = html;

        while let Some(pos) = remaining.find(&open_patterns[0]).or_else(|| {
            remaining.find(&open_patterns[1]).and_then(|p| {
                remaining[p..].find('>').map(|_| p)
            })
        }) {
            let content_start = remaining[pos..]
                .find('>')
                .map(|c| pos + c + 1)
                .unwrap_or(pos + 1);
            if let Some(end) = remaining[content_start..].find(&close) {
                let content = &remaining[content_start..content_start + end];
                let text = strip_html_tags(content);
                let trimmed = text.trim().to_string();
                if !trimmed.is_empty() {
                    paragraphs.push(trimmed);
                }
                remaining = &remaining[content_start + end + close.len()..];
            } else {
                break;
            }
        }
    }

    if paragraphs.is_empty() {
        let text = strip_html_tags(html);
        for line in text.lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() {
                paragraphs.push(trimmed.to_string());
            }
        }
    }

    paragraphs
}

fn strip_html_tags(html: &str) -> String {
    let mut result = String::new();
    let mut in_tag = false;
    let mut in_entity = false;
    let mut entity_buf = String::new();

    for ch in html.chars() {
        if in_entity {
            if ch == ';' {
                let resolved = match entity_buf.as_str() {
                    "amp" => "&",
                    "lt" => "<",
                    "gt" => ">",
                    "quot" => "\"",
                    "apos" => "'",
                    "nbsp" => " ",
                    _ => {
                        if entity_buf.starts_with("#x") {
                            if let Ok(code) = u32::from_str_radix(&entity_buf[2..], 16) {
                                if let Some(c) = std::char::from_u32(code) {
                                    result.push(c);
                                }
                            }
                            ""
                        } else if entity_buf.starts_with('#') {
                            if let Ok(code) = entity_buf[1..].parse::<u32>() {
                                if let Some(c) = std::char::from_u32(code) {
                                    result.push(c);
                                }
                            }
                            ""
                        } else {
                            ""
                        }
                    }
                };
                result.push_str(resolved);
                entity_buf.clear();
                in_entity = false;
            } else {
                entity_buf.push(ch);
            }
            continue;
        }

        if ch == '&' {
            in_entity = true;
            entity_buf.clear();
            continue;
        }

        if ch == '<' {
            in_tag = true;
            continue;
        }
        if ch == '>' {
            in_tag = false;
            continue;
        }

        if !in_tag {
            result.push(ch);
        }
    }

    result
}