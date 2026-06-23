use std::os::raw::c_char;
use std::os::raw::c_void;

use crate::error::{set_last_error, ErrorCode};
use crate::types::{raw_to_string, str_to_c_ptr, AddDocumentRequest, SearchResult};

mod tantivy_impl {
    use std::path::Path;
    use tantivy::collector::TopDocs;
    use tantivy::query::QueryParser;
    use tantivy::schema::*;
    use tantivy::{doc, Index, IndexReader, IndexWriter, ReloadPolicy};
    use crate::types::{AddDocumentRequest, SearchHit, SearchResult};

    pub struct SearchEngine {
        index: Index,
        writer: Option<IndexWriter>,
        reader: Option<IndexReader>,
        schema: Schema,
        path: String,
    }

    impl SearchEngine {
        fn build_schema() -> Schema {
            let mut schema_builder = Schema::builder();
            schema_builder.add_text_field("id", STRING | STORED);
            schema_builder.add_text_field("title", TEXT | STORED);
            schema_builder.add_text_field("author", TEXT | STORED);
            schema_builder.add_text_field("body", TEXT);
            schema_builder.add_text_field("metadata", TEXT | STORED);
            schema_builder.build()
        }

        pub fn create(path: &str) -> Result<Self, String> {
            let schema = Self::build_schema();
            let index_path = Path::new(path);

            if index_path.exists() {
                std::fs::remove_dir_all(index_path)
                    .map_err(|e| format!("Failed to remove existing index: {}", e))?;
            }
            std::fs::create_dir_all(index_path)
                .map_err(|e| format!("Failed to create index dir: {}", e))?;

            let index = Index::create_in_dir(index_path, schema.clone())
                .map_err(|e| format!("Failed to create index: {}", e))?;

            let writer = index
                .writer(50_000_000)
                .map_err(|e| format!("Failed to create writer: {}", e))?;

            let reader = index
                .reader_builder()
                .reload_policy(ReloadPolicy::OnCommitWithDelay)
                .try_into()
                .map_err(|e| format!("Failed to create reader: {}", e))?;

            Ok(Self {
                index,
                writer: Some(writer),
                reader: Some(reader),
                schema,
                path: path.to_string(),
            })
        }

        pub fn open(path: &str) -> Result<Self, String> {
            let schema = Self::build_schema();
            let index_path = Path::new(path);

            let index = Index::open_in_dir(index_path)
                .map_err(|e| format!("Failed to open index: {}", e))?;

            let writer = index
                .writer(50_000_000)
                .map_err(|e| format!("Failed to create writer: {}", e))?;

            let reader = index
                .reader_builder()
                .reload_policy(ReloadPolicy::OnCommitWithDelay)
                .try_into()
                .map_err(|e| format!("Failed to create reader: {}", e))?;

            Ok(Self {
                index,
                writer: Some(writer),
                reader: Some(reader),
                schema,
                path: path.to_string(),
            })
        }

        pub fn add_document(&mut self, req: &AddDocumentRequest) -> Result<(), String> {
            let writer = self
                .writer
                .as_mut()
                .ok_or("Writer not available".to_string())?;

            let id_field = self.schema.get_field("id").unwrap();
            let title_field = self.schema.get_field("title").unwrap();
            let author_field = self.schema.get_field("author").unwrap();
            let body_field = self.schema.get_field("body").unwrap();
            let metadata_field = self.schema.get_field("metadata").unwrap();

            let meta_json = req.metadata_json.clone().unwrap_or_default();

            writer
                .add_document(doc!(
                    id_field => req.id.clone(),
                    title_field => req.title.clone(),
                    author_field => req.author.clone().unwrap_or_default(),
                    body_field => req.content.clone(),
                    metadata_field => meta_json,
                ))
                .map_err(|e| format!("Add document failed: {}", e))?;

            Ok(())
        }

        pub fn add_documents_batch(&mut self, docs_json: &str) -> Result<u32, String> {
            let requests: Vec<AddDocumentRequest> =
                serde_json::from_str(docs_json).map_err(|e| format!("JSON parse error: {}", e))?;

            let count = requests.len() as u32;
            for req in &requests {
                self.add_document(req)?;
            }
            self.commit()?;
            Ok(count)
        }

        pub fn commit(&mut self) -> Result<(), String> {
            if let Some(writer) = self.writer.as_mut() {
                writer.commit().map_err(|e| format!("Commit failed: {}", e))?;
            }
            Ok(())
        }

        pub fn search(
            &self,
            query_str: &str,
            limit: u32,
            offset: u32,
        ) -> Result<SearchResult, String> {
            let reader = self
                .reader
                .as_ref()
                .ok_or("Reader not available".to_string())?;

            let searcher = reader.searcher();

            let title_field = self.schema.get_field("title").unwrap();
            let author_field = self.schema.get_field("author").unwrap();
            let body_field = self.schema.get_field("body").unwrap();
            let id_field = self.schema.get_field("id").unwrap();

            let query_parser = QueryParser::for_index(&self.index, vec![title_field, body_field, author_field]);
            let query = query_parser
                .parse_query(query_str)
                .map_err(|e| format!("Query parse error: {}", e))?;

            let start = std::time::Instant::now();
            let top_docs = searcher
                .search(&query, &TopDocs::with_limit((limit + offset) as usize))
                .map_err(|e| format!("Search error: {}", e))?;

            let took_ms = start.elapsed().as_millis() as u32;
            let total_hits = top_docs.len() as u32;

            let mut hits = Vec::new();
            for (score, doc_address) in top_docs.iter().skip(offset as usize) {
                if let Ok(retrieved) = searcher.doc(*doc_address) {
                    let id = retrieved
                        .get_first(id_field)
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();
                    let title = retrieved
                        .get_first(title_field)
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string();

                    let snippet = retrieved
                        .get_first(body_field)
                        .and_then(|v| v.as_str())
                        .map(|s| {
                            if s.len() > 200 {
                                format!("{}...", &s[..200])
                            } else {
                                s.to_string()
                            }
                        })
                        .unwrap_or_default();

                    hits.push(SearchHit {
                        doc_id: id,
                        title,
                        snippet,
                        score: *score as f32,
                        page: None,
                        chapter_index: None,
                        field_name: None,
                    });
                }
            }

            Ok(SearchResult {
                total_hits,
                took_ms,
                hits,
            })
        }

        pub fn delete_document(&mut self, id: &str) -> Result<(), String> {
            let id_field = self.schema.get_field("id").unwrap();
            let term = tantivy::Term::from_field_text(id_field, id);
            if let Some(writer) = self.writer.as_mut() {
                writer
                    .delete_term(term)
                    .map_err(|e| format!("Delete failed: {}", e))?;
                writer.commit().map_err(|e| format!("Commit failed: {}", e))?;
            }
            Ok(())
        }

        pub fn compact(&mut self) -> Result<(), String> {
            if let Some(writer) = self.writer.take() {
                writer
                    .wait_merging_threads()
                    .map_err(|e| format!("Merge error: {}", e))?;

                let new_writer = self
                    .index
                    .writer(50_000_000)
                    .map_err(|e| format!("Re-create writer failed: {}", e))?;
                self.writer = Some(new_writer);
            }
            Ok(())
        }
    }
}

mod fallback_impl {
    use std::collections::HashMap;
    use crate::types::{AddDocumentRequest, SearchHit, SearchResult};

    struct IndexDoc {
        id: String,
        title: String,
        author: String,
        content: String,
        metadata_json: String,
    }

    pub struct SearchEngine {
        documents: HashMap<String, IndexDoc>,
        path: String,
    }

    impl SearchEngine {
        pub fn create(path: &str) -> Result<Self, String> {
            let path = std::path::Path::new(path);
            if let Some(parent) = path.parent() {
                std::fs::create_dir_all(parent)
                    .map_err(|e| format!("Cannot create dir: {}", e))?;
            }

            Ok(Self {
                documents: HashMap::new(),
                path: path.to_string_lossy().to_string(),
            })
        }

        pub fn open(path: &str) -> Result<Self, String> {
            Ok(Self {
                documents: HashMap::new(),
                path: path.to_string(),
            })
        }

        pub fn add_document(&mut self, req: &AddDocumentRequest) -> Result<(), String> {
            self.documents.insert(
                req.id.clone(),
                IndexDoc {
                    id: req.id.clone(),
                    title: req.title.clone(),
                    author: req.author.clone().unwrap_or_default(),
                    content: req.content.clone(),
                    metadata_json: req.metadata_json.clone().unwrap_or_default(),
                },
            );
            Ok(())
        }

        pub fn add_documents_batch(&mut self, docs_json: &str) -> Result<u32, String> {
            let requests: Vec<AddDocumentRequest> =
                serde_json::from_str(docs_json).map_err(|e| format!("JSON parse error: {}", e))?;

            let count = requests.len() as u32;
            for req in &requests {
                self.add_document(req)?;
            }
            Ok(count)
        }

        pub fn commit(&mut self) -> Result<(), String> {
            Ok(())
        }

        pub fn search(
            &self,
            query_str: &str,
            limit: u32,
            offset: u32,
        ) -> Result<SearchResult, String> {
            let query_lower = query_str.to_lowercase();
            let mut scored: Vec<(f32, &IndexDoc)> = self
                .documents
                .values()
                .filter_map(|doc| {
                    let mut score = 0.0f32;
                    let content_lower = doc.content.to_lowercase();
                    let title_lower = doc.title.to_lowercase();
                    let author_lower = doc.author.to_lowercase();

                    for term in query_lower.split_whitespace() {
                        if content_lower.contains(term) {
                            score += 1.0;
                        }
                        if title_lower.contains(term) {
                            score += 3.0;
                        }
                        if author_lower.contains(term) {
                            score += 2.0;
                        }
                    }

                    if score > 0.0 {
                        Some((score, doc))
                    } else {
                        None
                    }
                })
                .collect();

            scored.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap_or(std::cmp::Ordering::Equal));

            let total_hits = scored.len() as u32;
            let hits: Vec<SearchHit> = scored
                .iter()
                .skip(offset as usize)
                .take(limit as usize)
                .map(|(score, doc)| {
                    let snippet = if doc.content.len() > 200 {
                        let start = doc.content.to_lowercase().find(&query_lower).unwrap_or(0);
                        let begin = start.saturating_sub(40);
                        let end = (start + query_lower.len() + 160).min(doc.content.len());
                        let snip = &doc.content[begin..end];
                        if begin > 0 {
                            format!("...{}...", snip)
                        } else if end < doc.content.len() {
                            format!("{}...", snip)
                        } else {
                            snip.to_string()
                        }
                    } else {
                        doc.content.clone()
                    };

                    SearchHit {
                        doc_id: doc.id.clone(),
                        title: doc.title.clone(),
                        snippet,
                        score: *score,
                        page: None,
                        chapter_index: None,
                        field_name: None,
                    }
                })
                .collect();

            Ok(SearchResult {
                total_hits,
                took_ms: 0,
                hits,
            })
        }

        pub fn delete_document(&mut self, id: &str) -> Result<(), String> {
            self.documents.remove(id);
            Ok(())
        }

        pub fn compact(&mut self) -> Result<(), String> {
            Ok(())
        }
    }
}

#[cfg(feature = "tantivy-search")]
use tantivy_impl::SearchEngine;

#[cfg(not(feature = "tantivy-search"))]
use fallback_impl::SearchEngine;

#[no_mangle]
pub extern "C" fn nc_search_create_index(path: *const c_char) -> *mut c_void {
    if path.is_null() {
        set_last_error("path is null");
        return std::ptr::null_mut();
    }
    let path_str = unsafe { raw_to_string(path) };
    match SearchEngine::create(&path_str) {
        Ok(engine) => Box::into_raw(Box::new(engine)) as *mut c_void,
        Err(e) => {
            set_last_error(format!("Search create error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_open_index(path: *const c_char) -> *mut c_void {
    if path.is_null() {
        set_last_error("path is null");
        return std::ptr::null_mut();
    }
    let path_str = unsafe { raw_to_string(path) };
    match SearchEngine::open(&path_str) {
        Ok(engine) => Box::into_raw(Box::new(engine)) as *mut c_void,
        Err(e) => {
            set_last_error(format!("Search open error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_add_document(
    handle: *mut c_void,
    id: *const c_char,
    title: *const c_char,
    content: *const c_char,
    meta_json: *const c_char,
) -> i32 {
    if handle.is_null() || id.is_null() || title.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let req = AddDocumentRequest {
        id: unsafe { raw_to_string(id) },
        title: unsafe { raw_to_string(title) },
        author: None,
        content: if content.is_null() {
            String::new()
        } else {
            unsafe { raw_to_string(content) }
        },
        metadata_json: if meta_json.is_null() {
            None
        } else {
            Some(unsafe { raw_to_string(meta_json) })
        },
    };
    let engine = unsafe { &mut *(handle as *mut SearchEngine) };
    match engine.add_document(&req) {
        Ok(()) => {
            let _ = engine.commit();
            ErrorCode::Ok.as_i32()
        }
        Err(e) => {
            set_last_error(format!("Search add error: {}", e));
            ErrorCode::IndexError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_add_documents_batch(
    handle: *mut c_void,
    docs_json: *const c_char,
    out_count: *mut u32,
) -> i32 {
    if handle.is_null() || docs_json.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let json = unsafe { raw_to_string(docs_json) };
    let engine = unsafe { &mut *(handle as *mut SearchEngine) };
    match engine.add_documents_batch(&json) {
        Ok(count) => {
            if !out_count.is_null() {
                unsafe { *out_count = count; }
            }
            ErrorCode::Ok.as_i32()
        }
        Err(e) => {
            set_last_error(format!("Search batch add error: {}", e));
            ErrorCode::IndexError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_query(
    handle: *mut c_void,
    query: *const c_char,
    limit: u32,
    offset: u32,
) -> *mut c_char {
    if handle.is_null() || query.is_null() {
        set_last_error("null pointer argument");
        return std::ptr::null_mut();
    }
    let query_str = unsafe { raw_to_string(query) };
    let engine = unsafe { &*(handle as *const SearchEngine) };
    match engine.search(&query_str, limit, offset) {
        Ok(result) => {
            let json = serde_json::to_string(&result).unwrap_or_default();
            str_to_c_ptr(&json)
        }
        Err(e) => {
            set_last_error(format!("Search query error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_delete_document(handle: *mut c_void, id: *const c_char) -> i32 {
    if handle.is_null() || id.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let id_str = unsafe { raw_to_string(id) };
    let engine = unsafe { &mut *(handle as *mut SearchEngine) };
    match engine.delete_document(&id_str) {
        Ok(()) => ErrorCode::Ok.as_i32(),
        Err(e) => {
            set_last_error(format!("Search delete error: {}", e));
            ErrorCode::IndexError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_compact(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        set_last_error("handle is null");
        return ErrorCode::NullPointer.as_i32();
    }
    let engine = unsafe { &mut *(handle as *mut SearchEngine) };
    match engine.compact() {
        Ok(()) => ErrorCode::Ok.as_i32(),
        Err(e) => {
            set_last_error(format!("Search compact error: {}", e));
            ErrorCode::IndexError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_search_close(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Box::from_raw(handle as *mut SearchEngine);
    }
    ErrorCode::Ok.as_i32()
}