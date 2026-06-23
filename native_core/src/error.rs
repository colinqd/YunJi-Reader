use std::cell::RefCell;
use std::ffi::CString;
use std::os::raw::c_char;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(i32)]
pub enum ErrorCode {
    Ok = 0,
    NullPointer = -1,
    InvalidArgument = -2,
    OutOfMemory = -3,
    IoError = -4,
    FileNotFound = -5,
    UnsupportedFormat = -6,
    ParseError = -7,
    RenderError = -8,
    OcrError = -9,
    TtsError = -10,
    IndexError = -11,
    Unknown = -99,
}

impl ErrorCode {
    pub fn as_i32(self) -> i32 {
        self as i32
    }

    pub fn from_i32(code: i32) -> Self {
        match code {
            0 => Self::Ok,
            -1 => Self::NullPointer,
            -2 => Self::InvalidArgument,
            -3 => Self::OutOfMemory,
            -4 => Self::IoError,
            -5 => Self::FileNotFound,
            -6 => Self::UnsupportedFormat,
            -7 => Self::ParseError,
            -8 => Self::RenderError,
            -9 => Self::OcrError,
            -10 => Self::TtsError,
            -11 => Self::IndexError,
            _ => Self::Unknown,
        }
    }
}

thread_local! {
    static LAST_ERROR: RefCell<Option<String>> = RefCell::new(None);
}

pub fn set_last_error(msg: impl Into<String>) {
    LAST_ERROR.with(|cell| *cell.borrow_mut() = Some(msg.into()));
}

pub fn clear_last_error() {
    LAST_ERROR.with(|cell| *cell.borrow_mut() = None);
}

pub fn take_last_error() -> Option<String> {
    LAST_ERROR.with(|cell| cell.borrow_mut().take())
}

#[no_mangle]
pub extern "C" fn nc_get_last_error() -> *mut c_char {
    match take_last_error() {
        Some(msg) => CString::new(msg).unwrap_or_default().into_raw(),
        None => std::ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "C" fn nc_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}

#[derive(Debug, thiserror::Error)]
pub enum EngineError {
    #[error("File not found: {0}")]
    FileNotFound(String),
    #[error("Parse error: {0}")]
    ParseError(String),
    #[error("PDF error: {0}")]
    PdfError(String),
    #[error("OCR error: {0}")]
    OcrError(String),
    #[error("TTS error: {0}")]
    TtsError(String),
    #[error("Search error: {0}")]
    SearchError(String),
    #[error("Invalid argument: {0}")]
    InvalidArgument(String),
    #[error("Io error: {0}")]
    Io(#[from] std::io::Error),
    #[error("Not initialized")]
    NotInitialized,
    #[error("Internal error: {0}")]
    Internal(String),
    #[error("{0}")]
    Other(String),
}

impl EngineError {
    pub fn error_code(&self) -> ErrorCode {
        match self {
            EngineError::FileNotFound(_) => ErrorCode::FileNotFound,
            EngineError::ParseError(_) => ErrorCode::ParseError,
            EngineError::PdfError(_) => ErrorCode::RenderError,
            EngineError::OcrError(_) => ErrorCode::OcrError,
            EngineError::TtsError(_) => ErrorCode::TtsError,
            EngineError::SearchError(_) => ErrorCode::IndexError,
            EngineError::InvalidArgument(_) => ErrorCode::InvalidArgument,
            EngineError::Io(_) => ErrorCode::IoError,
            EngineError::NotInitialized => ErrorCode::NullPointer,
            EngineError::Internal(_) => ErrorCode::Unknown,
            EngineError::Other(_) => ErrorCode::Unknown,
        }
    }

    pub fn from_err(err: &dyn std::error::Error) -> ErrorCode {
        if let Some(engine_err) = err.downcast_ref::<EngineError>() {
            engine_err.error_code()
        } else if let Some(io_err) = err.downcast_ref::<std::io::Error>() {
            match io_err.kind() {
                std::io::ErrorKind::NotFound => ErrorCode::FileNotFound,
                _ => ErrorCode::IoError,
            }
        } else {
            ErrorCode::Unknown
        }
    }
}

impl From<EngineError> for ErrorCode {
    fn from(e: EngineError) -> Self {
        e.error_code()
    }
}

pub fn engine_result_to_error_code<T>(result: &Result<T, EngineError>) -> Option<ErrorCode> {
    match result {
        Ok(_) => None,
        Err(e) => Some(e.error_code()),
    }
}

#[macro_export]
macro_rules! ffi_try {
    ($expr:expr) => {
        match $expr {
            Ok(val) => val,
            Err(e) => {
                let msg = format!("{}", e);
                $crate::error::set_last_error(msg);
                return $crate::error::ErrorCode::from_err(&e).as_i32();
            }
        }
    };
    ($expr:expr, $default:expr) => {
        match $expr {
            Ok(val) => val,
            Err(e) => {
                let msg = format!("{}", e);
                $crate::error::set_last_error(msg);
                return ($crate::error::ErrorCode::from_err(&e).as_i32(), $default);
            }
        }
    };
}

pub(crate) use ffi_try;