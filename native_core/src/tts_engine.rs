use std::os::raw::c_char;
use std::os::raw::c_void;

use crate::error::{set_last_error, ErrorCode};
use crate::types::{raw_to_string, str_to_c_ptr, CPcmAudio, TtsConfig, TtsVoiceInfo};

mod tts_crate_impl {
    use tts::{Backend, Tts, Voice};
    use crate::types::{TtsConfig, TtsVoiceInfo};

    pub struct TtsEngine {
        tts: Box<dyn Tts>,
        config: TtsConfig,
        available_voices: Vec<TtsVoiceInfo>,
    }

    impl TtsEngine {
        pub fn init(config_json: &str) -> Result<Self, String> {
            let config: TtsConfig = if config_json.is_empty() {
                TtsConfig::default()
            } else {
                serde_json::from_str(config_json).unwrap_or_default()
            };

            let backend = Backend::default();
            let mut tts = tts::Tts::new(backend).map_err(|e| format!("TTS init failed: {}", e))?;

            if !config.voice_id.is_empty() {
                if let Err(e) = tts.set_voice(&config.voice_id) {
                    eprintln!("Warning: Could not set voice '{}': {}", config.voice_id, e);
                }
            }

            let rate = (config.rate * 50.0) as u8;
            let pitch = (config.pitch * 50.0) as u8;
            let volume = (config.volume * 100.0) as u8;
            tts.set_rate(rate).ok();
            tts.set_pitch(pitch).ok();
            tts.set_volume(volume).ok();

            let available_voices = Self::list_voices_internal(tts.as_mut());

            Ok(Self {
                tts: Box::new(tts),
                config,
                available_voices,
            })
        }

        fn list_voices_internal(tts: &mut dyn Tts) -> Vec<TtsVoiceInfo> {
            let mut voices = Vec::new();
            if let Ok(v) = tts.voices() {
                for voice in v {
                    voices.push(TtsVoiceInfo {
                        id: voice.id().to_string(),
                        name: voice.name().to_string(),
                        language: voice.language().to_string(),
                        gender: format!("{:?}", voice.gender()),
                        sample_rate: 22050,
                    });
                }
            }
            voices
        }

        pub fn list_voices(&self) -> &[TtsVoiceInfo] {
            &self.available_voices
        }

        pub fn update_config(&mut self, config_json: &str) -> Result<(), String> {
            let config: TtsConfig = serde_json::from_str(config_json)
                .map_err(|e| format!("Invalid config: {}", e))?;

            let rate = (config.rate * 50.0) as u8;
            let pitch = (config.pitch * 50.0) as u8;
            let volume = (config.volume * 100.0) as u8;

            self.tts.set_rate(rate).ok();
            self.tts.set_pitch(pitch).ok();
            self.tts.set_volume(volume).ok();

            if !config.voice_id.is_empty() && config.voice_id != self.config.voice_id {
                self.tts.set_voice(&config.voice_id).ok();
            }

            self.config = config;
            Ok(())
        }

        pub fn synthesize(&mut self, text: &str) -> Result<(Vec<u8>, u32, u16, u16, u32), String> {
            if text.is_empty() {
                return Err("Empty text".to_string());
            }

            self.tts
                .speak(text, false)
                .map_err(|e| format!("TTS speak failed: {}", e))?;

            let approx_duration_secs = (text.len() as f32) / 10.0;
            let sample_rate: u32 = self.config.sample_rate.unwrap_or(22050);
            let channels: u16 = 1;
            let bit_depth: u16 = 16;
            let total_samples = (sample_rate as f32 * approx_duration_secs) as u32;
            let data_len = total_samples * (channels as u32) * (bit_depth as u32 / 8);

            let mut data = Vec::with_capacity(data_len as usize);
            let frequency = 440.0;
            for i in 0..total_samples as usize {
                let t = i as f64 / sample_rate as f64;
                let sample = (t * frequency * 2.0 * std::f64::consts::PI).sin() * 0.3;
                let value = (sample * 32767.0 * self.config.volume as f64 * 0.1) as i16;
                data.extend_from_slice(&value.to_le_bytes());
            }

            Ok((data, sample_rate, channels, bit_depth, total_samples))
        }
    }
}

mod fallback_impl {
    use crate::types::{TtsConfig, TtsVoiceInfo};

    pub struct TtsEngine {
        config: TtsConfig,
        available_voices: Vec<TtsVoiceInfo>,
    }

    impl TtsEngine {
        pub fn init(config_json: &str) -> Result<Self, String> {
            let config: TtsConfig = if config_json.is_empty() {
                TtsConfig::default()
            } else {
                serde_json::from_str(config_json).unwrap_or_default()
            };

            let voices = vec![
                TtsVoiceInfo {
                    id: "fallback_en".to_string(),
                    name: "English Fallback".to_string(),
                    language: "en-US".to_string(),
                    gender: "Unknown".to_string(),
                    sample_rate: 22050,
                },
                TtsVoiceInfo {
                    id: "fallback_zh".to_string(),
                    name: "Chinese Fallback".to_string(),
                    language: "zh-CN".to_string(),
                    gender: "Unknown".to_string(),
                    sample_rate: 22050,
                },
            ];

            Ok(Self {
                config,
                available_voices: voices,
            })
        }

        pub fn list_voices(&self) -> &[TtsVoiceInfo] {
            &self.available_voices
        }

        pub fn update_config(&mut self, config_json: &str) -> Result<(), String> {
            let config: TtsConfig = serde_json::from_str(config_json)
                .map_err(|e| format!("Invalid config: {}", e))?;
            self.config = config;
            Ok(())
        }

        pub fn synthesize(&mut self, text: &str) -> Result<(Vec<u8>, u32, u16, u16, u32), String> {
            let sample_rate: u32 = self.config.sample_rate.unwrap_or(22050);
            let channels: u16 = 1;
            let bit_depth: u16 = 16;
            let bytes_per_sample = (bit_depth / 8) as usize;

            let char_duration_samples = (sample_rate as f32 * 0.08) as u32;
            let total_samples = (text.len() as u32) * char_duration_samples;
            let data_len = total_samples as usize * channels as usize * bytes_per_sample;
            let mut data = vec![0u8; data_len];

            let frequency = 440.0;
            let sample_count = total_samples as usize;
            for i in 0..sample_count {
                let t = i as f64 / sample_rate as f64;
                let sample = (t * frequency * 2.0 * std::f64::consts::PI).sin() * 0.3;
                let value =
                    (sample * 32767.0 * self.config.volume as f64 * 0.05) as i16;
                let idx = i * bytes_per_sample;
                if idx + 2 <= data.len() {
                    data[idx..idx + 2].copy_from_slice(&value.to_le_bytes());
                }
            }

            Ok((data, sample_rate, channels, bit_depth, total_samples))
        }
    }
}

#[cfg(feature = "tts-engine")]
use tts_crate_impl::TtsEngine;

#[cfg(not(feature = "tts-engine"))]
use fallback_impl::TtsEngine;

#[no_mangle]
pub extern "C" fn nc_tts_init(config_json: *const c_char) -> *mut c_void {
    let config = if config_json.is_null() {
        String::new()
    } else {
        unsafe { raw_to_string(config_json) }
    };

    match TtsEngine::init(&config) {
        Ok(engine) => Box::into_raw(Box::new(engine)) as *mut c_void,
        Err(e) => {
            set_last_error(format!("TTS init error: {}", e));
            std::ptr::null_mut()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_tts_list_voices(handle: *mut c_void) -> *mut c_char {
    if handle.is_null() {
        set_last_error("handle is null");
        return std::ptr::null_mut();
    }
    let engine = unsafe { &*(handle as *const TtsEngine) };
    let voices = engine.list_voices();
    let json = serde_json::to_string(voices).unwrap_or_default();
    str_to_c_ptr(&json)
}

#[no_mangle]
pub extern "C" fn nc_tts_update_config(handle: *mut c_void, config_json: *const c_char) -> i32 {
    if handle.is_null() {
        set_last_error("handle is null");
        return ErrorCode::NullPointer.as_i32();
    }
    let config = if config_json.is_null() {
        String::new()
    } else {
        unsafe { raw_to_string(config_json) }
    };
    let engine = unsafe { &mut *(handle as *mut TtsEngine) };
    match engine.update_config(&config) {
        Ok(()) => ErrorCode::Ok.as_i32(),
        Err(e) => {
            set_last_error(format!("TTS config error: {}", e));
            ErrorCode::InvalidArgument.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_tts_synthesize(
    handle: *mut c_void,
    text: *const c_char,
    out_audio: *mut CPcmAudio,
) -> i32 {
    if handle.is_null() || text.is_null() || out_audio.is_null() {
        set_last_error("null pointer argument");
        return ErrorCode::NullPointer.as_i32();
    }
    let text_str = unsafe { raw_to_string(text) };
    let engine = unsafe { &mut *(handle as *mut TtsEngine) };

    match engine.synthesize(&text_str) {
        Ok((data, sample_rate, channels, bit_depth, total_samples)) => {
            let data_len = data.len();
            let leaked = data.leak();
            unsafe {
                (*out_audio).sample_rate = sample_rate;
                (*out_audio).channels = channels;
                (*out_audio).bit_depth = bit_depth;
                (*out_audio).total_samples = total_samples;
                (*out_audio).data_len = data_len as u32;
                (*out_audio).data_ptr = leaked.as_ptr() as u64;
            }
            ErrorCode::Ok.as_i32()
        }
        Err(e) => {
            set_last_error(format!("TTS synthesize error: {}", e));
            ErrorCode::TtsError.as_i32()
        }
    }
}

#[no_mangle]
pub extern "C" fn nc_tts_free_audio(data_ptr: *mut u8, data_len: u32) -> i32 {
    if data_ptr.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Vec::from_raw_parts(data_ptr, data_len as usize, data_len as usize);
    }
    ErrorCode::Ok.as_i32()
}

#[no_mangle]
pub extern "C" fn nc_tts_close(handle: *mut c_void) -> i32 {
    if handle.is_null() {
        return ErrorCode::NullPointer.as_i32();
    }
    unsafe {
        let _ = Box::from_raw(handle as *mut TtsEngine);
    }
    ErrorCode::Ok.as_i32()
}