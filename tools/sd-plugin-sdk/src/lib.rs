//! SmartDesktop pure-std micro-SDK for bidirectional NDJSON-RPC v2 Rust plugins.

#[cfg(target_arch = "wasm32")]
use std::alloc::{self, Layout};
use std::collections::{BTreeMap, HashSet};
#[cfg(not(target_arch = "wasm32"))]
use std::env;
use std::error::Error;
use std::fmt;
use std::io;
#[cfg(not(target_arch = "wasm32"))]
use std::io::{BufRead, BufReader, ErrorKind, Write};
use std::panic::{self, AssertUnwindSafe};
#[cfg(not(target_arch = "wasm32"))]
use std::process::{self, Command};
#[cfg(target_arch = "wasm32")]
use std::slice;
#[cfg(not(target_arch = "wasm32"))]
use std::sync::mpsc::{self, RecvTimeoutError};
use std::sync::{Arc, Mutex};
#[cfg(not(target_arch = "wasm32"))]
use std::thread;
#[cfg(not(target_arch = "wasm32"))]
use std::time::{Duration, Instant};
use std::time::{SystemTime, UNIX_EPOCH};

const PROTOCOL_VERSION: i64 = 2;
const DEFAULT_INTERVAL_MS: u64 = 3_000;
const MIN_INTERVAL_MS: u64 = 500;
const MAX_JSON_DEPTH: usize = 32;
const MAX_LINE_BYTES: usize = 65_536;
const MAX_JSON_PARSE_BYTES: usize = 524_288;
#[cfg(not(target_arch = "wasm32"))]
const MAX_CMD_OUTPUT_BYTES: usize = 524_288;
#[cfg(not(target_arch = "wasm32"))]
const INIT_WAIT_MS: u64 = 500;

/// Represents a dynamically typed RFC 8259 JSON value.
#[derive(Debug, Clone, PartialEq)]
pub enum JsonValue {
    Null,
    Bool(bool),
    Int(i64),
    Float(f64),
    Str(String),
    Array(Vec<JsonValue>),
    Object(BTreeMap<String, JsonValue>),
}

impl JsonValue {
    /// Returns true when the value is JSON null.
    pub fn is_null(&self) -> bool { matches!(self, Self::Null) }
    /// Returns the inner boolean if this value is a Bool.
    pub fn as_bool(&self) -> Option<bool> { match self { Self::Bool(v) => Some(*v), _ => None } }
    /// Returns the inner 64-bit integer if this value is an Int.
    pub fn as_i64(&self) -> Option<i64> { match self { Self::Int(v) => Some(*v), _ => None } }
    /// Returns the numeric value as f64 for Int or Float variants.
    pub fn as_f64(&self) -> Option<f64> {
        match self { Self::Int(v) => Some(*v as f64), Self::Float(v) => Some(*v), _ => None }
    }
    /// Returns the string slice if this value is a Str.
    pub fn as_str(&self) -> Option<&str> { match self { Self::Str(s) => Some(s.as_str()), _ => None } }
    /// Returns the array slice if this value is an Array.
    pub fn as_array(&self) -> Option<&[JsonValue]> { match self { Self::Array(a) => Some(a.as_slice()), _ => None } }
    /// Returns the map reference if this value is an Object.
    pub fn as_object(&self) -> Option<&BTreeMap<String, JsonValue>> { match self { Self::Object(m) => Some(m), _ => None } }
    /// Looks up a field by key when this value is a JSON object.
    pub fn get(&self, key: &str) -> Option<&JsonValue> { self.as_object().and_then(|m| m.get(key)) }
    /// Looks up a boolean field by key on a JSON object.
    pub fn get_bool(&self, key: &str) -> Option<bool> { self.get(key).and_then(Self::as_bool) }
    /// Looks up an i64 field by key on a JSON object.
    pub fn get_i64(&self, key: &str) -> Option<i64> { self.get(key).and_then(Self::as_i64) }
    /// Looks up an f64 field by key on a JSON object.
    pub fn get_f64(&self, key: &str) -> Option<f64> { self.get(key).and_then(Self::as_f64) }
    /// Looks up a string slice field by key on a JSON object.
    pub fn get_str(&self, key: &str) -> Option<&str> { self.get(key).and_then(Self::as_str) }

    /// Parses an RFC 8259 JSON string with 32-level depth and 512KB byte guards.
    pub fn parse(input: &str) -> Result<Self, String> {
        if input.len() > MAX_JSON_PARSE_BYTES {
            return Err("JSON input exceeds 512KB limit".to_string());
        }
        let mut parser = JsonParser { bytes: input.as_bytes(), pos: 0 };
        let value = parser.parse_value(0)?;
        parser.skip_ws();
        if parser.pos != parser.bytes.len() {
            return Err("Unexpected trailing characters in JSON".to_string());
        }
        Ok(value)
    }

    /// Serializes this value to a compact RFC 8259 JSON string.
    pub fn to_json_string(&self) -> String {
        let mut out = String::new();
        self.write_json(&mut out, 0);
        out
    }

    /// Recursively formats JSON while degrading non-finite floats and excessive depth to null.
    fn write_json(&self, out: &mut String, depth: usize) {
        if depth > MAX_JSON_DEPTH {
            out.push_str("null");
            return;
        }
        match self {
            Self::Null => out.push_str("null"),
            Self::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
            Self::Int(n) => out.push_str(&n.to_string()),
            Self::Float(f) => out.push_str(&if f.is_finite() { f.to_string() } else { "null".to_string() }),
            Self::Str(s) => write_escaped_str(out, s),
            Self::Array(items) => {
                out.push('[');
                for (i, item) in items.iter().enumerate() {
                    if i > 0 { out.push(','); }
                    item.write_json(out, depth + 1);
                }
                out.push(']');
            }
            Self::Object(map) => {
                out.push('{');
                for (i, (k, v)) in map.iter().enumerate() {
                    if i > 0 { out.push(','); }
                    write_escaped_str(out, k);
                    out.push(':');
                    v.write_json(out, depth + 1);
                }
                out.push('}');
            }
        }
    }
}

impl fmt::Display for JsonValue {
    /// Formats the JSON value as compact JSON text.
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result { f.write_str(&self.to_json_string()) }
}

impl From<bool> for JsonValue { fn from(v: bool) -> Self { Self::Bool(v) } }
impl From<i32> for JsonValue { fn from(v: i32) -> Self { Self::Int(i64::from(v)) } }
impl From<i64> for JsonValue { fn from(v: i64) -> Self { Self::Int(v) } }
impl From<u32> for JsonValue { fn from(v: u32) -> Self { Self::Int(i64::from(v)) } }
impl From<u64> for JsonValue { fn from(v: u64) -> Self { Self::Int(v as i64) } }
impl From<usize> for JsonValue { fn from(v: usize) -> Self { Self::Int(v as i64) } }
impl From<f64> for JsonValue { fn from(v: f64) -> Self { if v.is_finite() { Self::Float(v) } else { Self::Null } } }
impl From<f32> for JsonValue { fn from(v: f32) -> Self { Self::from(f64::from(v)) } }
impl From<&str> for JsonValue { fn from(v: &str) -> Self { Self::Str(v.to_string()) } }
impl From<String> for JsonValue { fn from(v: String) -> Self { Self::Str(v) } }
impl<T: Into<JsonValue>> From<Vec<T>> for JsonValue {
    fn from(v: Vec<T>) -> Self { Self::Array(v.into_iter().map(Into::into).collect()) }
}
impl From<BTreeMap<String, JsonValue>> for JsonValue { fn from(v: BTreeMap<String, JsonValue>) -> Self { Self::Object(v) } }
impl<T: Into<JsonValue>> From<Option<T>> for JsonValue {
    fn from(v: Option<T>) -> Self { match v { Some(x) => x.into(), None => Self::Null } }
}

/// Writes a quoted and RFC 8259 escaped string into the output buffer.
fn write_escaped_str(out: &mut String, s: &str) {
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\u{08}' => out.push_str("\\b"),
            '\u{0C}' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
}

/// Lightweight recursive-descent RFC 8259 JSON parser with bounded recursion depth.
struct JsonParser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonParser<'a> {
    /// Advances past JSON whitespace bytes.
    fn skip_ws(&mut self) {
        while matches!(self.bytes.get(self.pos), Some(b' ' | b'\t' | b'\r' | b'\n')) {
            self.pos += 1;
        }
    }

    /// Peeks the current byte if not at end of input.
    fn peek(&self) -> Option<u8> { self.bytes.get(self.pos).copied() }

    /// Parses a single JSON value while enforcing the 32-level nesting guard.
    fn parse_value(&mut self, depth: usize) -> Result<JsonValue, String> {
        if depth > MAX_JSON_DEPTH {
            return Err("JSON nesting depth exceeds 32".to_string());
        }
        self.skip_ws();
        match self.peek() {
            Some(b'n') => self.parse_literal(b"null", JsonValue::Null),
            Some(b't') => self.parse_literal(b"true", JsonValue::Bool(true)),
            Some(b'f') => self.parse_literal(b"false", JsonValue::Bool(false)),
            Some(b'"') => self.parse_string().map(JsonValue::Str),
            Some(b'[') => self.parse_array(depth + 1),
            Some(b'{') => self.parse_object(depth + 1),
            Some(b'-' | b'0'..=b'9') => self.parse_number(),
            _ => Err("Unexpected token in JSON".to_string()),
        }
    }

    /// Matches a fixed ASCII keyword literal and returns the associated value.
    fn parse_literal(&mut self, expected: &[u8], val: JsonValue) -> Result<JsonValue, String> {
        if self.bytes.get(self.pos..self.pos + expected.len()) == Some(expected) {
            self.pos += expected.len();
            Ok(val)
        } else {
            Err("Invalid JSON literal".to_string())
        }
    }

    /// Parses a JSON array value.
    fn parse_array(&mut self, depth: usize) -> Result<JsonValue, String> {
        self.pos += 1;
        let mut items = Vec::new();
        self.skip_ws();
        if self.peek() == Some(b']') { self.pos += 1; return Ok(JsonValue::Array(items)); }
        loop {
            items.push(self.parse_value(depth)?);
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b']') => { self.pos += 1; return Ok(JsonValue::Array(items)); }
                _ => return Err("Expected ',' or ']' in JSON array".to_string()),
            }
        }
    }

    /// Parses a JSON object value into an ordered BTreeMap.
    fn parse_object(&mut self, depth: usize) -> Result<JsonValue, String> {
        self.pos += 1;
        let mut map = BTreeMap::new();
        self.skip_ws();
        if self.peek() == Some(b'}') { self.pos += 1; return Ok(JsonValue::Object(map)); }
        loop {
            self.skip_ws();
            let key = self.parse_string()?;
            self.skip_ws();
            if self.peek() != Some(b':') { return Err("Expected ':' after object key".to_string()); }
            self.pos += 1;
            map.insert(key, self.parse_value(depth)?);
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b'}') => { self.pos += 1; return Ok(JsonValue::Object(map)); }
                _ => return Err("Expected ',' or '}' in JSON object".to_string()),
            }
        }
    }

    /// Parses a quoted JSON string including escape sequences and UTF-16 surrogates.
    fn parse_string(&mut self) -> Result<String, String> {
        if self.peek() != Some(b'"') { return Err("Expected '\"' to start JSON string".to_string()); }
        self.pos += 1;
        let mut out = String::new();
        while self.pos < self.bytes.len() {
            let b = self.bytes[self.pos];
            if b == b'"' { self.pos += 1; return Ok(out); }
            if b == b'\\' { self.pos += 1; self.parse_escape(&mut out)?; }
            else if b < 0x20 { return Err("Unescaped control character in JSON string".to_string()); }
            else {
                let rest = std::str::from_utf8(&self.bytes[self.pos..]).map_err(|_| "Invalid UTF-8".to_string())?;
                let ch = rest.chars().next().ok_or_else(|| "Unexpected EOF".to_string())?;
                out.push(ch);
                self.pos += ch.len_utf8();
            }
        }
        Err("Unterminated JSON string".to_string())
    }

    /// Decodes a single JSON backslash escape sequence into the output string.
    fn parse_escape(&mut self, out: &mut String) -> Result<(), String> {
        let esc = self.peek().ok_or_else(|| "Unexpected EOF in escape".to_string())?;
        self.pos += 1;
        match esc {
            b'"' => out.push('"'),
            b'\\' => out.push('\\'),
            b'/' => out.push('/'),
            b'b' => out.push('\u{08}'),
            b'f' => out.push('\u{0C}'),
            b'n' => out.push('\n'),
            b'r' => out.push('\r'),
            b't' => out.push('\t'),
            b'u' => {
                let code = self.parse_hex4()?;
                let ch = if (0xD800..=0xDBFF).contains(&code) {
                    if self.bytes.get(self.pos..self.pos + 2) != Some(b"\\u") {
                        return Err("Missing low surrogate escape".to_string());
                    }
                    self.pos += 2;
                    let low = self.parse_hex4()?;
                    if !(0xDC00..=0xDFFF).contains(&low) { return Err("Invalid low surrogate".to_string()); }
                    let cp = 0x10000 + (((u32::from(code) - 0xD800) << 10) | (u32::from(low) - 0xDC00));
                    char::from_u32(cp).ok_or_else(|| "Invalid surrogate scalar".to_string())?
                } else {
                    char::from_u32(u32::from(code)).ok_or_else(|| "Invalid unicode escape".to_string())?
                };
                out.push(ch);
            }
            _ => return Err("Invalid escape character".to_string()),
        }
        Ok(())
    }

    /// Parses four hexadecimal digits for a \uXXXX escape sequence.
    fn parse_hex4(&mut self) -> Result<u16, String> {
        let slice = self.bytes.get(self.pos..self.pos + 4).ok_or_else(|| "Truncated unicode escape".to_string())?;
        let text = std::str::from_utf8(slice).map_err(|_| "Invalid hex escape".to_string())?;
        let val = u16::from_str_radix(text, 16).map_err(|_| "Invalid hex digits".to_string())?;
        self.pos += 4;
        Ok(val)
    }

    /// Parses an integer or floating-point JSON number.
    fn parse_number(&mut self) -> Result<JsonValue, String> {
        let start = self.pos;
        if self.peek() == Some(b'-') { self.pos += 1; }
        let mut is_float = false;
        while matches!(self.peek(), Some(b'0'..=b'9')) { self.pos += 1; }
        if self.peek() == Some(b'.') {
            is_float = true;
            self.pos += 1;
            while matches!(self.peek(), Some(b'0'..=b'9')) { self.pos += 1; }
        }
        if matches!(self.peek(), Some(b'e' | b'E')) {
            is_float = true;
            self.pos += 1;
            if matches!(self.peek(), Some(b'+' | b'-')) { self.pos += 1; }
            while matches!(self.peek(), Some(b'0'..=b'9')) { self.pos += 1; }
        }
        let raw = std::str::from_utf8(&self.bytes[start..self.pos]).map_err(|_| "Invalid number".to_string())?;
        if !is_float {
            if let Ok(i) = raw.parse::<i64>() { return Ok(JsonValue::Int(i)); }
        }
        let f = raw.parse::<f64>().map_err(|_| "Invalid JSON number".to_string())?;
        Ok(if f.is_finite() { JsonValue::Float(f) } else { JsonValue::Null })
    }
}

/// Declarative macro for ergonomic JsonValue construction with nested objects and arrays.
#[macro_export]
macro_rules! json {
    (null) => { $crate::JsonValue::Null };
    (true) => { $crate::JsonValue::Bool(true) };
    (false) => { $crate::JsonValue::Bool(false) };
    ([ $($tt:tt)* ]) => { $crate::json!(@array [] $($tt)*) };
    ({ $($tt:tt)* }) => { $crate::json!(@object {} $($tt)*) };
    (@array [ $($elems:expr,)* ]) => { $crate::JsonValue::Array(::std::vec![$($elems),*]) };
    (@array [ $($elems:expr,)* ] null $(, $($rest:tt)*)?) => {
        $crate::json!(@array [ $($elems,)* $crate::JsonValue::Null, ] $($($rest)*)?)
    };
    (@array [ $($elems:expr,)* ] [ $($inner:tt)* ] $(, $($rest:tt)*)?) => {
        $crate::json!(@array [ $($elems,)* $crate::json!([ $($inner)* ]), ] $($($rest)*)?)
    };
    (@array [ $($elems:expr,)* ] { $($inner:tt)* } $(, $($rest:tt)*)?) => {
        $crate::json!(@array [ $($elems,)* $crate::json!({ $($inner)* }), ] $($($rest)*)?)
    };
    (@array [ $($elems:expr,)* ] $e:expr $(, $($rest:tt)*)?) => {
        $crate::json!(@array [ $($elems,)* $crate::JsonValue::from($e), ] $($($rest)*)?)
    };
    (@object { $(($k:expr, $v:expr),)* }) => {{
        let mut _m = ::std::collections::BTreeMap::new();
        $( _m.insert(::std::string::String::from($k), $v); )*
        $crate::JsonValue::Object(_m)
    }};
    (@object { $(($k:expr, $v:expr),)* } $key:tt : null $(, $($rest:tt)*)?) => {
        $crate::json!(@object { $(($k, $v),)* ($key, $crate::JsonValue::Null), } $($($rest)*)?)
    };
    (@object { $(($k:expr, $v:expr),)* } $key:tt : [ $($inner:tt)* ] $(, $($rest:tt)*)?) => {
        $crate::json!(@object { $(($k, $v),)* ($key, $crate::json!([ $($inner)* ])), } $($($rest)*)?)
    };
    (@object { $(($k:expr, $v:expr),)* } $key:tt : { $($inner:tt)* } $(, $($rest:tt)*)?) => {
        $crate::json!(@object { $(($k, $v),)* ($key, $crate::json!({ $($inner)* })), } $($($rest)*)?)
    };
    (@object { $(($k:expr, $v:expr),)* } $key:tt : $val:expr $(, $($rest:tt)*)?) => {
        $crate::json!(@object { $(($k, $v),)* ($key, $crate::JsonValue::from($val)), } $($($rest)*)?)
    };
    ($other:expr) => { $crate::JsonValue::from($other) };
}

/// Structured error returned by plugin lifecycle and command callbacks.
#[derive(Debug, Clone)]
pub struct PluginError {
    pub code: String,
    pub message: String,
}

impl PluginError {
    /// Creates a plugin error with a machine-readable code and message.
    pub fn new(code: impl Into<String>, message: impl Into<String>) -> Self {
        Self { code: code.into(), message: message.into() }
    }
    /// Creates a standard unknown-command error for unhandled command names.
    pub fn unknown_command(cmd: &str) -> Self { Self::new("UNKNOWN_COMMAND", format!("Unknown command '{}'", cmd)) }
    /// Creates a standard invalid-params error for command validation failures.
    pub fn invalid_params(msg: impl Into<String>) -> Self { Self::new("INVALID_PARAMS", msg) }
    /// Creates a general runtime error.
    pub fn runtime(msg: impl Into<String>) -> Self { Self::new("PLUGIN_RUNTIME_ERROR", msg) }
}

impl fmt::Display for PluginError {
    /// Formats the plugin error for logging and diagnostics.
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result { write!(f, "{}: {}", self.code, self.message) }
}
impl Error for PluginError {}
impl From<io::Error> for PluginError { fn from(err: io::Error) -> Self { Self::runtime(err.to_string()) } }
impl From<String> for PluginError { fn from(msg: String) -> Self { Self::runtime(msg) } }
impl From<&str> for PluginError { fn from(msg: &str) -> Self { Self::runtime(msg) } }

/// Log severity levels emitted through host-managed rotating plugin logs.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogLevel { Debug, Info, Warn, Error }

impl LogLevel {
    /// Returns the wire-protocol lowercase string for this log level.
    pub fn as_str(&self) -> &'static str {
        match self { Self::Debug => "debug", Self::Info => "info", Self::Warn => "warn", Self::Error => "error" }
    }
}

/// Trait implemented by SmartDesktop native Rust plugins.
pub trait Plugin: Sized {
    /// Initializes plugin state from the host-provided Context and configuration.
    fn init(ctx: &mut Context) -> Result<Self, PluginError>;
    /// Executes on each scheduled sampling tick to emit telemetry signals.
    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError>;
    /// Handles an interactive command dispatched from a desktop widget.
    fn on_command(&mut self, cmd: &str, _params: &JsonValue, _ctx: &mut Context) -> Result<JsonValue, PluginError> {
        Err(PluginError::unknown_command(cmd))
    }
    /// Handles hot configuration updates pushed by the host without restart.
    fn on_config_change(&mut self, _cfg: &JsonValue, _ctx: &mut Context) -> Result<(), PluginError> { Ok(()) }
    /// Runs before graceful shutdown to flush final state if needed.
    fn on_shutdown(&mut self, _ctx: &mut Context) {}
}

/// Runtime context exposing config, KV, NDJSON emission, logging, cancellation, and readonly CLI.
pub struct Context {
    plugin_id: String,
    config: JsonValue,
    kv: BTreeMap<String, JsonValue>,
    cancelled: Arc<Mutex<HashSet<String>>>,
    should_exit: bool,
    #[cfg(not(target_arch = "wasm32"))]
    test_sink: Option<testing::TestSink>,
    #[cfg(target_arch = "wasm32")]
    output_buf: Vec<u8>,
}

impl Context {
    /// Returns the unique plugin identifier assigned by the host.
    pub fn plugin_id(&self) -> &str { &self.plugin_id }
    /// Returns the current JSON configuration object for this plugin.
    pub fn config(&self) -> &JsonValue { &self.config }

    /// Returns the current Unix epoch timestamp in milliseconds.
    pub fn now_ms(&self) -> i64 {
        #[cfg(not(target_arch = "wasm32"))]
        if let Some(ts) = self.test_sink.as_ref().and_then(|s| s.fixed_now_ms) {
            return ts;
        }
        SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as i64).unwrap_or(0)
    }

    /// Emits a v2 NDJSON signal frame, auto-expanding short metric names to plugin.<id>.<metric>.
    pub fn emit(&mut self, topic: &str, value: JsonValue) -> Result<(), PluginError> {
        let full_topic = if topic.starts_with("plugin.") {
            topic.to_string()
        } else {
            format!("plugin.{}.{}", self.plugin_id, topic)
        };
        let data = match value {
            JsonValue::Object(_) => value,
            other => { let mut m = BTreeMap::new(); m.insert("value".to_string(), other); JsonValue::Object(m) }
        };
        let frame = json!({ "v": PROTOCOL_VERSION, "type": "signal", "topic": full_topic, "data": data, "ts": self.now_ms() });
        self.write_frame(&frame)
    }

    /// Reads a value from the host-synchronized in-memory KV store.
    pub fn kv_get(&self, key: &str) -> Option<&JsonValue> { self.kv.get(key) }

    /// Updates the in-memory KV store and emits a host kv.set frame.
    pub fn kv_set(&mut self, key: &str, val: JsonValue) -> Result<(), PluginError> {
        self.kv.insert(key.to_string(), val.clone());
        let frame = json!({ "v": PROTOCOL_VERSION, "type": "kv.set", "key": key, "value": val });
        self.write_frame(&frame)
    }

    /// Reads a versioned ADR-0014 PluginKVEnvelope and returns its data payload when schemaVersion matches.
    pub fn kv_get_envelope(&self, key: &str, expected_version: u32) -> Option<&JsonValue> {
        let raw = self.kv_get(key)?;
        if raw.get_i64("schemaVersion") == Some(i64::from(expected_version)) {
            raw.get("data")
        } else {
            None
        }
    }

    /// Writes a versioned ADR-0014 PluginKVEnvelope into the host-synchronized KV store.
    pub fn kv_set_envelope(&mut self, key: &str, schema_version: u32, data: JsonValue) -> Result<(), PluginError> {
        let envelope = json!({
            "schemaVersion": i64::from(schema_version.max(1)),
            "data": data,
            "updatedAt": self.now_ms()
        });
        self.kv_set(key, envelope)
    }

    /// Builds a standard ADR-0014 PluginCommandSuccessEnvelope wrapping non-object data values automatically.
    pub fn ok_response(&self, data: Option<JsonValue>) -> JsonValue {
        let ts = self.now_ms();
        match data {
            Some(val) => {
                let payload = match val {
                    JsonValue::Object(_) => val,
                    other => {
                        let mut m = BTreeMap::new();
                        m.insert("value".to_string(), other);
                        JsonValue::Object(m)
                    }
                };
                json!({ "ok": true, "data": payload, "updatedAt": ts })
            }
            None => json!({ "ok": true, "updatedAt": ts }),
        }
    }

    /// Builds a pure acknowledgement PluginCommandSuccessEnvelope without a data field.
    pub fn ok_ack(&self) -> JsonValue { self.ok_response(None) }

    /// Deletes a key from the in-memory KV store and emits a host kv.delete frame.
    pub fn kv_delete(&mut self, key: &str) -> Result<(), PluginError> {
        self.kv.remove(key);
        let frame = json!({ "v": PROTOCOL_VERSION, "type": "kv.delete", "key": key });
        self.write_frame(&frame)
    }

    /// Emits a structured log frame written by the host into rotating plugin logs.
    pub fn log(&mut self, level: LogLevel, msg: &str) {
        let frame = json!({ "v": PROTOCOL_VERSION, "type": "log", "level": level.as_str(), "message": msg, "ts": self.now_ms() });
        let _ = self.write_frame(&frame);
    }

    /// Checks whether the host has requested cooperative cancellation for a command request ID.
    pub fn is_cancelled(&self, req_id: &str) -> bool {
        self.cancelled.lock().map(|set| set.contains(req_id)).unwrap_or(false)
    }

    /// Executes a read-only external command without a shell, returning lossy UTF-8 capped at 512KB.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn run_cmd_readonly(&self, bin: &str, args: &[&str]) -> Result<String, PluginError> {
        if let Some(sink) = self.test_sink.as_ref() {
            return sink.resolve_mock_cmd(bin, args);
        }
        let output = Command::new(bin).args(args).output()?;
        if !output.status.success() {
            let err_text = String::from_utf8_lossy(&output.stderr);
            return Err(PluginError::runtime(format!("Command '{}' exited with {}: {}", bin, output.status, truncate_utf8(&err_text, 512))));
        }
        let slice = if output.stdout.len() > MAX_CMD_OUTPUT_BYTES { &output.stdout[..MAX_CMD_OUTPUT_BYTES] } else { &output.stdout[..] };
        Ok(String::from_utf8_lossy(slice).into_owned())
    }

    /// Rejects subprocess execution deterministically when running inside the WASM sandbox.
    #[cfg(target_arch = "wasm32")]
    pub fn run_cmd_readonly(&self, _bin: &str, _args: &[&str]) -> Result<String, PluginError> {
        Err(PluginError::runtime("Subprocess execution is disabled in WASM sandbox"))
    }

    /// Writes a single NDJSON frame to stdout with 64KB guard and graceful BrokenPipe handling.
    #[cfg(not(target_arch = "wasm32"))]
    fn write_frame(&mut self, frame: &JsonValue) -> Result<(), PluginError> {
        let serialized = frame.to_json_string();
        if serialized.len() >= MAX_LINE_BYTES {
            return Err(PluginError::runtime("NDJSON frame exceeds 64KB limit"));
        }
        if let Some(sink) = self.test_sink.as_mut() {
            sink.capture_frame(frame);
            return Ok(());
        }
        let stdout = io::stdout();
        let mut handle = stdout.lock();
        match handle.write_all(serialized.as_bytes()).and_then(|_| handle.write_all(b"\n")).and_then(|_| handle.flush()) {
            Ok(()) => Ok(()),
            Err(err) if err.kind() == ErrorKind::BrokenPipe => { self.should_exit = true; Ok(()) }
            Err(err) => Err(PluginError::from(err)),
        }
    }

    /// Buffers a single NDJSON frame into the WASM reactor step output buffer with 64KB guard.
    #[cfg(target_arch = "wasm32")]
    fn write_frame(&mut self, frame: &JsonValue) -> Result<(), PluginError> {
        let serialized = frame.to_json_string();
        if serialized.len() >= MAX_LINE_BYTES {
            return Err(PluginError::runtime("NDJSON frame exceeds 64KB limit"));
        }
        self.output_buf.extend_from_slice(serialized.as_bytes());
        self.output_buf.push(b'\n');
        Ok(())
    }
}

/// Truncates a string safely on a UTF-8 character boundary within max_bytes.
#[cfg(not(target_arch = "wasm32"))]
fn truncate_utf8(text: &str, max_bytes: usize) -> &str {
    if text.len() <= max_bytes { return text; }
    let mut end = max_bytes;
    while end > 0 && !text.is_char_boundary(end) { end -= 1; }
    &text[..end]
}

/// Internal message routed from the dedicated stdin reader thread to the main loop.
#[cfg(not(target_arch = "wasm32"))]
enum HostMsg {
    Init { plugin_id: Option<String>, interval_ms: Option<u64>, config: Option<JsonValue>, kv: Option<BTreeMap<String, JsonValue>> },
    Command { req_id: String, command: String, params: JsonValue },
    ConfigUpdated { config: JsonValue, interval_ms: Option<u64> },
    Ping { seq: i64 },
    Shutdown,
    Eof,
}

/// Spawns a background thread that reads host NDJSON frames from stdin and updates cancellations.
#[cfg(not(target_arch = "wasm32"))]
fn spawn_stdin_reader(tx: mpsc::Sender<HostMsg>, cancelled: Arc<Mutex<HashSet<String>>>) {
    thread::spawn(move || {
        let stdin = io::stdin();
        let mut reader = BufReader::new(stdin.lock());
        let mut line = String::new();
        loop {
            line.clear();
            match reader.read_line(&mut line) {
                Ok(0) | Err(_) => { let _ = tx.send(HostMsg::Eof); break; }
                Ok(_) => {
                    let trimmed = line.trim();
                    if trimmed.is_empty() || trimmed.len() > MAX_LINE_BYTES { continue; }
                    if let Ok(parsed) = JsonValue::parse(trimmed) {
                        if let Some(msg) = decode_host_msg(&parsed, &cancelled) {
                            let is_shutdown = matches!(msg, HostMsg::Shutdown);
                            if tx.send(msg).is_err() || is_shutdown { break; }
                        }
                    }
                }
            }
        }
    });
}

/// Decodes a parsed JSON object from stdin into a typed HostMsg variant.
#[cfg(not(target_arch = "wasm32"))]
fn decode_host_msg(parsed: &JsonValue, cancelled: &Arc<Mutex<HashSet<String>>>) -> Option<HostMsg> {
    match parsed.get_str("type")? {
        "init" => Some(HostMsg::Init {
            plugin_id: parsed.get_str("pluginId").map(String::from),
            interval_ms: parsed.get_i64("intervalMs").map(|v| v.max(0) as u64),
            config: parsed.get("config").cloned(),
            kv: parsed.get("kv").and_then(JsonValue::as_object).cloned(),
        }),
        "command" => Some(HostMsg::Command {
            req_id: parsed.get_str("reqId")?.to_string(),
            command: parsed.get_str("command")?.to_string(),
            params: parsed.get("params").cloned().unwrap_or_else(|| JsonValue::Object(BTreeMap::new())),
        }),
        "cancel" => {
            if let Some(req_id) = parsed.get_str("reqId") {
                if let Ok(mut set) = cancelled.lock() { set.insert(req_id.to_string()); }
            }
            None
        }
        "config.updated" => Some(HostMsg::ConfigUpdated {
            config: parsed.get("config").cloned().unwrap_or_else(|| JsonValue::Object(BTreeMap::new())),
            interval_ms: parsed.get_i64("intervalMs").map(|v| v.max(0) as u64),
        }),
        "ping" => Some(HostMsg::Ping { seq: parsed.get_i64("seq").unwrap_or(0) }),
        "shutdown" => Some(HostMsg::Shutdown),
        _ => None,
    }
}

/// Extracts a readable panic payload message from a caught unwind error.
fn panic_message(payload: Box<dyn std::any::Any + Send>) -> String {
    if let Some(s) = payload.downcast_ref::<&str>() { (*s).to_string() }
    else if let Some(s) = payload.downcast_ref::<String>() { s.clone() }
    else { "Plugin callback panicked".to_string() }
}

/// Applies host init payload fields onto the context and sampling interval.
fn apply_init_msg(
    ctx: &mut Context,
    interval_ms: &mut u64,
    plugin_id: Option<String>,
    init_interval: Option<u64>,
    config: Option<JsonValue>,
    kv: Option<BTreeMap<String, JsonValue>>,
) {
    if let Some(id) = plugin_id { if !id.is_empty() { ctx.plugin_id = id; } }
    if let Some(ms) = init_interval { *interval_ms = ms.max(MIN_INTERVAL_MS); }
    if let Some(cfg) = config { ctx.config = cfg; }
    if let Some(map) = kv { ctx.kv = map; }
}

/// Runs the main single-threaded plugin event loop with panic isolation and graceful shutdown.
#[cfg(not(target_arch = "wasm32"))]
pub fn run_plugin<P: Plugin>() -> ! {
    let host_v2 = env::var("SD_PROTOCOL_VERSION").ok().as_deref() == Some("2");
    let default_id = env::var("SD_PLUGIN_ID").unwrap_or_else(|_| "plugin".to_string());
    let cancelled = Arc::new(Mutex::new(HashSet::new()));
    let (tx, rx) = mpsc::channel();
    spawn_stdin_reader(tx, Arc::clone(&cancelled));

    let mut ctx = Context { plugin_id: default_id, config: JsonValue::Object(BTreeMap::new()), kv: BTreeMap::new(), cancelled: Arc::clone(&cancelled), should_exit: false, test_sink: None };
    let mut interval_ms = DEFAULT_INTERVAL_MS;
    let mut host_stdin_active = host_v2;
    let mut deferred_msgs: Vec<HostMsg> = Vec::new();

    if host_v2 {
        match rx.recv_timeout(Duration::from_millis(INIT_WAIT_MS)) {
            Ok(HostMsg::Init { plugin_id, interval_ms: ms, config, kv }) => apply_init_msg(&mut ctx, &mut interval_ms, plugin_id, ms, config, kv),
            Ok(HostMsg::Shutdown | HostMsg::Eof) => process::exit(0),
            Ok(other) => deferred_msgs.push(other),
            Err(_) => {}
        }
    }

    let mut plugin = match panic::catch_unwind(AssertUnwindSafe(|| P::init(&mut ctx))) {
        Ok(Ok(p)) => p,
        Ok(Err(err)) => { ctx.log(LogLevel::Error, &format!("init failed: {}", err)); process::exit(1); }
        Err(p) => { ctx.log(LogLevel::Error, &format!("init panic: {}", panic_message(p))); process::exit(1); }
    };

    if host_v2 {
        let ready = json!({ "v": PROTOCOL_VERSION, "type": "ready", "protocolVersion": PROTOCOL_VERSION, "capabilities": ["signals", "commands", "config", "kv", "logs"] });
        let _ = ctx.write_frame(&ready);
    }

    for msg in deferred_msgs {
        if handle_host_msg(&mut plugin, &mut ctx, &mut interval_ms, &mut host_stdin_active, msg) {
            finish_shutdown(&mut plugin, &mut ctx);
        }
    }

    run_tick_safely(&mut plugin, &mut ctx);
    let mut next_tick = Instant::now() + Duration::from_millis(interval_ms);

    while !ctx.should_exit {
        let remaining = next_tick.saturating_duration_since(Instant::now());
        match rx.recv_timeout(remaining) {
            Ok(msg) => if handle_host_msg(&mut plugin, &mut ctx, &mut interval_ms, &mut host_stdin_active, msg) { break; },
            Err(RecvTimeoutError::Timeout) => {
                run_tick_safely(&mut plugin, &mut ctx);
                next_tick = Instant::now() + Duration::from_millis(interval_ms);
            }
            Err(RecvTimeoutError::Disconnected) => {
                if host_stdin_active { break; }
                thread::sleep(Duration::from_millis(interval_ms));
                run_tick_safely(&mut plugin, &mut ctx);
                next_tick = Instant::now() + Duration::from_millis(interval_ms);
            }
        }
    }

    finish_shutdown(&mut plugin, &mut ctx);
}

/// Dispatches a single host message and returns true when the plugin should terminate.
#[cfg(not(target_arch = "wasm32"))]
fn handle_host_msg<P: Plugin>(
    plugin: &mut P,
    ctx: &mut Context,
    interval_ms: &mut u64,
    host_stdin_active: &mut bool,
    msg: HostMsg,
) -> bool {
    match msg {
        HostMsg::Init { plugin_id, interval_ms: ms, config, kv } => {
            *host_stdin_active = true;
            apply_init_msg(ctx, interval_ms, plugin_id, ms, config, kv);
            false
        }
        HostMsg::Command { req_id, command, params } => {
            *host_stdin_active = true;
            run_command_safely(plugin, ctx, &req_id, &command, &params);
            false
        }
        HostMsg::ConfigUpdated { config, interval_ms: ms } => {
            *host_stdin_active = true;
            ctx.config = config.clone();
            if let Some(new_ms) = ms { *interval_ms = new_ms.max(MIN_INTERVAL_MS); }
            match panic::catch_unwind(AssertUnwindSafe(|| plugin.on_config_change(&config, ctx))) {
                Ok(Ok(())) => {}
                Ok(Err(err)) => ctx.log(LogLevel::Error, &format!("on_config_change failed: {}", err)),
                Err(p) => ctx.log(LogLevel::Error, &format!("on_config_change panic: {}", panic_message(p))),
            }
            false
        }
        HostMsg::Ping { seq } => {
            *host_stdin_active = true;
            let pong = json!({ "v": PROTOCOL_VERSION, "type": "pong", "seq": seq, "ts": ctx.now_ms() });
            let _ = ctx.write_frame(&pong);
            false
        }
        HostMsg::Shutdown => true,
        HostMsg::Eof => *host_stdin_active,
    }
}

/// Runs on_tick inside catch_unwind so a transient tick panic does not crash the plugin.
fn run_tick_safely<P: Plugin>(plugin: &mut P, ctx: &mut Context) {
    match panic::catch_unwind(AssertUnwindSafe(|| plugin.on_tick(ctx))) {
        Ok(Ok(())) => {}
        Ok(Err(err)) => ctx.log(LogLevel::Warn, &format!("on_tick error: {}", err)),
        Err(p) => ctx.log(LogLevel::Error, &format!("on_tick panic: {}", panic_message(p))),
    }
}

/// Runs on_command inside catch_unwind and writes the matching v2 response frame.
fn run_command_safely<P: Plugin>(
    plugin: &mut P,
    ctx: &mut Context,
    req_id: &str,
    command: &str,
    params: &JsonValue,
) {
    let res = panic::catch_unwind(AssertUnwindSafe(|| plugin.on_command(command, params, ctx)));
    if let Ok(mut set) = ctx.cancelled.lock() { set.remove(req_id); }
    let response = match res {
        Ok(Ok(data)) => json!({ "v": PROTOCOL_VERSION, "type": "response", "reqId": req_id, "ok": true, "data": data }),
        Ok(Err(err)) => json!({ "v": PROTOCOL_VERSION, "type": "response", "reqId": req_id, "ok": false, "error": { "code": err.code, "message": err.message } }),
        Err(payload) => {
            let msg = panic_message(payload);
            ctx.log(LogLevel::Error, &format!("on_command '{}' panic: {}", command, msg));
            json!({ "v": PROTOCOL_VERSION, "type": "response", "reqId": req_id, "ok": false, "error": { "code": "PLUGIN_PANIC", "message": msg } })
        }
    };
    let _ = ctx.write_frame(&response);
}

/// Invokes on_shutdown inside catch_unwind, flushes stdout, and exits cleanly.
#[cfg(not(target_arch = "wasm32"))]
fn finish_shutdown<P: Plugin>(plugin: &mut P, ctx: &mut Context) -> ! {
    let _ = panic::catch_unwind(AssertUnwindSafe(|| plugin.on_shutdown(ctx)));
    let _ = io::stdout().flush();
    process::exit(0);
}

/// Allocates a linear-memory byte buffer for WASM host-to-guest NDJSON frame transfer.
#[cfg(target_arch = "wasm32")]
pub fn wasm_alloc(len: usize) -> *mut u8 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    match Layout::from_size_align(len, 1) {
        Ok(layout) => unsafe { alloc::alloc(layout) },
        Err(_) => std::ptr::null_mut(),
    }
}

/// Frees a linear-memory byte buffer previously allocated by wasm_alloc.
#[cfg(target_arch = "wasm32")]
pub fn wasm_dealloc(ptr: *mut u8, len: usize) {
    if ptr.is_null() || len == 0 {
        return;
    }
    if let Ok(layout) = Layout::from_size_align(len, 1) {
        unsafe { alloc::dealloc(ptr, layout) };
    }
}

/// Copies an output byte buffer into guest memory and packs (ptr << 32) | len for the host.
#[cfg(target_arch = "wasm32")]
fn wasm_pack_output(bytes: Vec<u8>) -> u64 {
    if bytes.is_empty() {
        return 0;
    }
    let len = bytes.len();
    let ptr = wasm_alloc(len);
    if ptr.is_null() {
        return 0;
    }
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), ptr, len);
    }
    ((ptr as u32 as u64) << 32) | (len as u32 as u64)
}

/// Single-threaded threadless WASM Reactor state holding a Plugin instance and Context.
#[cfg(target_arch = "wasm32")]
pub struct WasmReactor<P: Plugin> {
    plugin: Option<P>,
    ctx: Context,
    interval_ms: u64,
}

#[cfg(target_arch = "wasm32")]
impl<P: Plugin> WasmReactor<P> {
    /// Creates a new uninitialized WASM Reactor ready to accept its init step frame.
    pub fn new() -> Self {
        Self {
            plugin: None,
            ctx: Context {
                plugin_id: "plugin".to_string(),
                config: JsonValue::Object(BTreeMap::new()),
                kv: BTreeMap::new(),
                cancelled: Arc::new(Mutex::new(HashSet::new())),
                should_exit: false,
                output_buf: Vec::new(),
            },
            interval_ms: DEFAULT_INTERVAL_MS,
        }
    }

    /// Processes a raw linear-memory UTF-8 NDJSON frame and returns packed output (ptr << 32) | len.
    pub fn step_raw(&mut self, in_ptr: *const u8, in_len: usize) -> u64 {
        if in_ptr.is_null() || in_len == 0 || in_len > MAX_LINE_BYTES {
            return 0;
        }
        let raw_bytes = unsafe { slice::from_raw_parts(in_ptr, in_len) };
        let Ok(text) = std::str::from_utf8(raw_bytes) else {
            return 0;
        };
        let out = self.step(text.trim());
        wasm_pack_output(out)
    }

    /// Parses and dispatches a single NDJSON step frame and drains the buffered output lines.
    fn step(&mut self, input: &str) -> Vec<u8> {
        self.ctx.output_buf.clear();
        if input.is_empty() || input.len() > MAX_LINE_BYTES {
            return Vec::new();
        }
        if let Ok(parsed) = JsonValue::parse(input) {
            self.handle_step_msg(&parsed);
        }
        std::mem::take(&mut self.ctx.output_buf)
    }

    /// Dispatches a parsed host frame inside the synchronous WASM Reactor.
    fn handle_step_msg(&mut self, parsed: &JsonValue) {
        let Some(frame_type) = parsed.get_str("type") else {
            return;
        };
        match frame_type {
            "init" => self.handle_init_step(parsed),
            "tick" => {
                if let Some(plugin) = self.plugin.as_mut() {
                    run_tick_safely(plugin, &mut self.ctx);
                }
            }
            "command" => self.handle_command_step(parsed),
            "cancel" => {
                if let Some(req_id) = parsed.get_str("reqId") {
                    if let Ok(mut set) = self.ctx.cancelled.lock() {
                        set.insert(req_id.to_string());
                    }
                }
            }
            "config.updated" => self.handle_config_step(parsed),
            "ping" => {
                let seq = parsed.get_i64("seq").unwrap_or(0);
                let pong = json!({ "v": PROTOCOL_VERSION, "type": "pong", "seq": seq, "ts": self.ctx.now_ms() });
                let _ = self.ctx.write_frame(&pong);
            }
            "shutdown" => {
                if let Some(mut plugin) = self.plugin.take() {
                    let _ = panic::catch_unwind(AssertUnwindSafe(|| plugin.on_shutdown(&mut self.ctx)));
                }
                self.ctx.should_exit = true;
            }
            _ => {}
        }
    }

    /// Applies init configuration and initializes the plugin instance, emitting ready on success.
    fn handle_init_step(&mut self, parsed: &JsonValue) {
        apply_init_msg(
            &mut self.ctx,
            &mut self.interval_ms,
            parsed.get_str("pluginId").map(String::from),
            parsed.get_i64("intervalMs").map(|v| v.max(0) as u64),
            parsed.get("config").cloned(),
            parsed.get("kv").and_then(JsonValue::as_object).cloned(),
        );
        if self.plugin.is_some() {
            return;
        }
        match panic::catch_unwind(AssertUnwindSafe(|| P::init(&mut self.ctx))) {
            Ok(Ok(p)) => {
                self.plugin = Some(p);
                let ready = json!({ "v": PROTOCOL_VERSION, "type": "ready", "protocolVersion": PROTOCOL_VERSION, "capabilities": ["signals", "commands", "config", "kv", "logs"] });
                let _ = self.ctx.write_frame(&ready);
            }
            Ok(Err(err)) => {
                self.ctx.log(LogLevel::Error, &format!("init failed: {}", err));
            }
            Err(payload) => {
                self.ctx.log(LogLevel::Error, &format!("init panic: {}", panic_message(payload)));
            }
        }
    }

    /// Dispatches a command step frame to the initialized plugin or emits an error response.
    fn handle_command_step(&mut self, parsed: &JsonValue) {
        let (Some(req_id), Some(command)) = (parsed.get_str("reqId"), parsed.get_str("command")) else {
            return;
        };
        let params = parsed.get("params").cloned().unwrap_or_else(|| JsonValue::Object(BTreeMap::new()));
        if let Some(plugin) = self.plugin.as_mut() {
            run_command_safely(plugin, &mut self.ctx, req_id, command, &params);
        } else {
            let err_frame = json!({
                "v": PROTOCOL_VERSION,
                "type": "response",
                "reqId": req_id,
                "ok": false,
                "error": { "code": "PLUGIN_NOT_INITIALIZED", "message": "Plugin is not initialized" }
            });
            let _ = self.ctx.write_frame(&err_frame);
        }
    }

    /// Applies hot config and interval updates and notifies the initialized plugin.
    fn handle_config_step(&mut self, parsed: &JsonValue) {
        let config = parsed.get("config").cloned().unwrap_or_else(|| JsonValue::Object(BTreeMap::new()));
        self.ctx.config = config.clone();
        if let Some(new_ms) = parsed.get_i64("intervalMs") {
            self.interval_ms = (new_ms.max(0) as u64).max(MIN_INTERVAL_MS);
        }
        if let Some(plugin) = self.plugin.as_mut() {
            match panic::catch_unwind(AssertUnwindSafe(|| plugin.on_config_change(&config, &mut self.ctx))) {
                Ok(Ok(())) => {}
                Ok(Err(err)) => self.ctx.log(LogLevel::Error, &format!("on_config_change failed: {}", err)),
                Err(payload) => self.ctx.log(LogLevel::Error, &format!("on_config_change panic: {}", panic_message(payload))),
            }
        }
    }
}

#[cfg(target_arch = "wasm32")]
impl<P: Plugin> Default for WasmReactor<P> {
    /// Returns a fresh default uninitialized WASM Reactor instance.
    fn default() -> Self { Self::new() }
}

/// Generates native main() or wasm32-wasip1 Reactor C ABI entrypoints that boot a Plugin implementation.
#[macro_export]
macro_rules! run {
    ($plugin:ty) => {
        #[cfg(not(target_arch = "wasm32"))]
        fn main() {
            $crate::run_plugin::<$plugin>();
        }

        #[cfg(target_arch = "wasm32")]
        ::std::thread_local! {
            static __SD_WASM_REACTOR: ::std::cell::RefCell<$crate::WasmReactor<$plugin>> =
                ::std::cell::RefCell::new($crate::WasmReactor::<$plugin>::new());
        }

        #[cfg(target_arch = "wasm32")]
        #[no_mangle]
        pub extern "C" fn sd_wasm_alloc(len: usize) -> *mut u8 {
            $crate::wasm_alloc(len)
        }

        #[cfg(target_arch = "wasm32")]
        #[no_mangle]
        pub extern "C" fn sd_wasm_dealloc(ptr: *mut u8, len: usize) {
            $crate::wasm_dealloc(ptr, len);
        }

        #[cfg(target_arch = "wasm32")]
        #[no_mangle]
        pub extern "C" fn sd_wasm_free_output(ptr: *mut u8, len: usize) {
            $crate::wasm_dealloc(ptr, len);
        }

        #[cfg(target_arch = "wasm32")]
        #[no_mangle]
        pub extern "C" fn sd_wasm_step(in_ptr: *const u8, in_len: usize) -> u64 {
            __SD_WASM_REACTOR.with(|cell| cell.borrow_mut().step_raw(in_ptr, in_len))
        }
    };
}

/// Deterministic in-memory testing harness for native Rust plugins without stdio or subprocesses.
#[cfg(not(target_arch = "wasm32"))]
pub mod testing {
    use super::{Context, JsonValue, PluginError};
    use std::collections::{BTreeMap, HashSet};
    use std::ops::{Deref, DerefMut};
    use std::sync::{Arc, Mutex};

    /// Recorded signal frame emitted via Context::emit inside a TestContext.
    #[derive(Debug, Clone, PartialEq)]
    pub struct EmittedSignal {
        pub topic: String,
        pub data: JsonValue,
        pub ts: i64,
    }

    /// Recorded structured log frame emitted via Context::log inside a TestContext.
    #[derive(Debug, Clone, PartialEq)]
    pub struct EmittedLog {
        pub level: String,
        pub message: String,
        pub ts: i64,
    }

    /// Internal test interception sink stored inside Context only under TestContext.
    pub(crate) struct TestSink {
        pub(crate) fixed_now_ms: Option<i64>,
        pub(crate) emitted_signals: Vec<EmittedSignal>,
        pub(crate) emitted_logs: Vec<EmittedLog>,
        pub(crate) mock_cmds: BTreeMap<(String, Vec<String>), Result<String, String>>,
    }

    impl TestSink {
        /// Creates an empty test interception sink with real wall-clock fallback.
        fn new() -> Self {
            Self {
                fixed_now_ms: None,
                emitted_signals: Vec::new(),
                emitted_logs: Vec::new(),
                mock_cmds: BTreeMap::new(),
            }
        }

        /// Captures outgoing signal and log NDJSON frames while suppressing stdout writes.
        pub(crate) fn capture_frame(&mut self, frame: &JsonValue) {
            match frame.get_str("type") {
                Some("signal") => {
                    self.emitted_signals.push(EmittedSignal {
                        topic: frame.get_str("topic").unwrap_or_default().to_string(),
                        data: frame.get("data").cloned().unwrap_or(JsonValue::Null),
                        ts: frame.get_i64("ts").unwrap_or(0),
                    });
                }
                Some("log") => {
                    self.emitted_logs.push(EmittedLog {
                        level: frame.get_str("level").unwrap_or_default().to_string(),
                        message: frame.get_str("message").unwrap_or_default().to_string(),
                        ts: frame.get_i64("ts").unwrap_or(0),
                    });
                }
                _ => {}
            }
        }

        /// Resolves a deterministic mocked command response without spawning a real subprocess.
        pub(crate) fn resolve_mock_cmd(&self, bin: &str, args: &[&str]) -> Result<String, PluginError> {
            let key = (bin.to_string(), args.iter().map(|s| (*s).to_string()).collect());
            match self.mock_cmds.get(&key) {
                Some(Ok(out)) => Ok(out.clone()),
                Some(Err(err)) => Err(PluginError::runtime(err.clone())),
                None => Err(PluginError::runtime(format!(
                    "No mock command output registered for '{}' {:?}",
                    bin, args
                ))),
            }
        }
    }

    /// Fluent wrapper around Context enabling deterministic unit tests via Deref/DerefMut.
    pub struct TestContext {
        ctx: Context,
    }

    impl TestContext {
        /// Creates a new deterministic TestContext bound to the given plugin identifier.
        pub fn new(plugin_id: &str) -> Self {
            Self {
                ctx: Context {
                    plugin_id: plugin_id.to_string(),
                    config: JsonValue::Object(BTreeMap::new()),
                    kv: BTreeMap::new(),
                    cancelled: Arc::new(Mutex::new(HashSet::new())),
                    should_exit: false,
                    test_sink: Some(TestSink::new()),
                },
            }
        }

        /// Replaces the initial plugin JSON configuration on this TestContext.
        pub fn with_config(mut self, config: JsonValue) -> Self {
            self.ctx.config = config;
            self
        }

        /// Pre-populates a raw KV entry on this TestContext.
        pub fn with_kv(mut self, key: &str, value: JsonValue) -> Self {
            self.ctx.kv.insert(key.to_string(), value);
            self
        }

        /// Pre-populates a versioned ADR-0014 PluginKVEnvelope entry on this TestContext.
        pub fn with_kv_envelope(mut self, key: &str, schema_version: u32, data: JsonValue) -> Self {
            let envelope = crate::json!({
                "schemaVersion": i64::from(schema_version.max(1)),
                "data": data,
                "updatedAt": self.ctx.now_ms()
            });
            self.ctx.kv.insert(key.to_string(), envelope);
            self
        }

        /// Fixes Context::now_ms() to return a deterministic Unix millisecond timestamp.
        pub fn with_now_ms(mut self, ts: i64) -> Self {
            if let Some(sink) = self.ctx.test_sink.as_mut() {
                sink.fixed_now_ms = Some(ts);
            }
            self
        }

        /// Registers a deterministic mock output for Context::run_cmd_readonly(bin, args).
        pub fn with_cmd_output(mut self, bin: &str, args: &[&str], output: Result<&str, &str>) -> Self {
            if let Some(sink) = self.ctx.test_sink.as_mut() {
                let key = (bin.to_string(), args.iter().map(|s| (*s).to_string()).collect());
                let mapped = match output {
                    Ok(out) => Ok(out.to_string()),
                    Err(err) => Err(err.to_string()),
                };
                sink.mock_cmds.insert(key, mapped);
            }
            self
        }

        /// Returns all signal frames captured so far in emission order.
        pub fn emitted_signals(&self) -> &[EmittedSignal] {
            self.ctx.test_sink.as_ref().map(|s| s.emitted_signals.as_slice()).unwrap_or(&[])
        }

        /// Returns all log frames captured so far in emission order.
        pub fn emitted_logs(&self) -> &[EmittedLog] {
            self.ctx.test_sink.as_ref().map(|s| s.emitted_logs.as_slice()).unwrap_or(&[])
        }

        /// Clears previously captured signal and log frames.
        pub fn clear_emitted(&mut self) {
            if let Some(sink) = self.ctx.test_sink.as_mut() {
                sink.emitted_signals.clear();
                sink.emitted_logs.clear();
            }
        }
    }

    impl Deref for TestContext {
        type Target = Context;

        /// Exposes the underlying Context reference for direct plugin callback invocation.
        fn deref(&self) -> &Self::Target { &self.ctx }
    }

    impl DerefMut for TestContext {
        /// Exposes the underlying mutable Context reference for direct plugin callback invocation.
        fn deref_mut(&mut self) -> &mut Self::Target { &mut self.ctx }
    }

    /// Asserts that data is a JSON object whose top-level keys are all valid camelCase identifiers.
    pub fn assert_camel_case_keys(data: &JsonValue) {
        let map = data.as_object().expect("assert_camel_case_keys expected a JSON object");
        for key in map.keys() {
            let mut chars = key.chars();
            let valid_first = chars.next().map(|c| c.is_ascii_lowercase()).unwrap_or(false);
            let valid_rest = chars.all(|c| c.is_ascii_alphanumeric());
            assert!(
                valid_first && valid_rest && key.len() <= 64,
                "Expected camelCase JSON key, found '{}'",
                key
            );
        }
    }

    /// Asserts that res satisfies the ADR-0014 PluginCommandSuccessEnvelope contract.
    pub fn assert_command_ok_envelope(res: &JsonValue) {
        let map = res.as_object().expect("assert_command_ok_envelope expected a JSON object");
        assert_eq!(res.get_bool("ok"), Some(true), "Command success envelope must have ok == true");
        let ts = res
            .get_i64("updatedAt")
            .expect("Command success envelope must include integer updatedAt");
        assert!(ts >= 0, "Command success envelope updatedAt must be non-negative, got {}", ts);
        if let Some(data) = res.get("data") {
            assert!(data.as_object().is_some(), "Command success envelope 'data' field must be a JSON object");
        }
        for key in map.keys() {
            assert!(
                matches!(key.as_str(), "ok" | "updatedAt" | "data"),
                "Unexpected extra key '{}' in PluginCommandSuccessEnvelope",
                key
            );
        }
    }
}
