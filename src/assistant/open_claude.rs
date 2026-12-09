//! "Claude" button for the Android AI tab.
//!
//! Without a routine set up, it opens the Claude app (or claude.ai in the
//! browser if the app isn't installed) in a new chat, prefilled with the script
//! you were last editing. The full prompt is also copied to the clipboard, in
//! case the link can't carry all of it.
//!
//! With a Claude Code routine's Fire URL and token saved in the AI tab
//! settings, it starts that routine instead, sending the script plus whatever
//! is typed in the chat box, and opens the new session in the Claude app.
//! See <https://platform.claude.com/docs/en/api/claude-code/routines-fire>.
//! Both paths use the person's own Claude plan.

use rbx_dom_weak::types::Variant;

use crate::app::Editor;
use crate::mcp::tree;

/// Claude truncates prefilled prompt text at roughly 14,000 characters, so we
/// keep what goes into the link comfortably below that.
pub const MAX_LINK_PROMPT_CHARS: usize = 12_000;

const NEW_CHAT_URL: &str = "https://claude.ai/new";

/// The routine fire endpoint accepts at most this many characters of `text`.
pub const MAX_ROUTINE_TEXT_CHARS: usize = 65_536;

/// Per-routine tokens from claude.ai/code/routines start with this prefix.
pub const ROUTINE_TOKEN_PREFIX: &str = "sk-ant-oat01-";

/// Status of the last routine start, shown under the AI tab header.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RoutineStatus {
    Starting,
    Started { session_url: String },
    Failed(String),
}

static ROUTINE_STATUS: std::sync::Mutex<Option<RoutineStatus>> = std::sync::Mutex::new(None);

/// A session link waiting to be opened on the UI thread.
static PENDING_OPEN: std::sync::Mutex<Option<String>> = std::sync::Mutex::new(None);

/// Opens a session link queued by the background request. Call once per frame.
pub fn open_pending_session() {
    let url = PENDING_OPEN.lock().ok().and_then(|mut p| p.take());
    if let Some(url) = url {
        crate::android_bridge::open_url(&url);
    }
}

pub fn routine_status() -> Option<RoutineStatus> {
    ROUTINE_STATUS.lock().ok().and_then(|s| s.clone())
}

pub fn set_routine_status(status: Option<RoutineStatus>) {
    if let Ok(mut s) = ROUTINE_STATUS.lock() {
        *s = status;
    }
}

/// Checks the saved Fire URL; returns a reason it's unusable, if any.
pub fn validate_fire_url(url: &str) -> Result<(), &'static str> {
    let url = url.trim();
    let Some(rest) = url.strip_prefix("https://api.anthropic.com/v1/claude_code/routines/") else {
        return Err("Fire URL should start with https://api.anthropic.com/v1/claude_code/routines/");
    };
    let Some(id) = rest.strip_suffix("/fire") else {
        return Err("Fire URL should end with /fire");
    };
    if id.is_empty() || id.contains('/') {
        return Err("Fire URL is missing the routine ID");
    }
    Ok(())
}

/// Checks the saved routine token; returns a reason it's unusable, if any.
pub fn validate_routine_token(token: &str) -> Result<(), &'static str> {
    let token = token.trim();
    if !token.starts_with(ROUTINE_TOKEN_PREFIX) {
        return Err("Routine token should start with sk-ant-oat01-");
    }
    if token.len() <= ROUTINE_TOKEN_PREFIX.len() || token.chars().any(char::is_whitespace) {
        return Err("Routine token looks incomplete; copy it again");
    }
    Ok(())
}

/// Text sent to the routine: the script prompt plus the person's request.
pub fn routine_text(script: Option<&ScriptContext>, request: &str) -> String {
    let mut text = build_prompt(script);
    let request = request.trim();
    if request.is_empty() {
        text.push_str("(no specific request: review it and suggest improvements)");
    } else {
        text.push_str(request);
    }
    if text.chars().count() > MAX_ROUTINE_TEXT_CHARS {
        // Keep the request (at the end) and trim the script in the middle.
        let tail: String = format!("\n…(script cut off)\n```\n\nHelp me with this script: {request}");
        let keep = MAX_ROUTINE_TEXT_CHARS.saturating_sub(tail.chars().count());
        text = text.chars().take(keep).collect::<String>() + &tail;
    }
    text
}

/// Reads the session URL out of a successful fire response.
pub fn parse_fire_response(body: &str) -> Result<String, String> {
    let v: serde_json::Value =
        serde_json::from_str(body).map_err(|_| "Unexpected response from Claude".to_string())?;
    v.get("claude_code_session_url")
        .and_then(|u| u.as_str())
        .map(str::to_string)
        .ok_or_else(|| "Claude didn't return a session link".to_string())
}

/// Turns an error response into a short, plain message.
pub fn describe_fire_error(status: u16, body: &str) -> String {
    let api_msg = serde_json::from_str::<serde_json::Value>(body)
        .ok()
        .and_then(|v| v.pointer("/error/message").and_then(|m| m.as_str()).map(str::to_string));
    let hint = match status {
        401 => "The routine token was rejected. Generate a new one for this routine and paste it again.",
        403 => "Your account can't use routines. Check that Claude Code on the web is turned on.",
        404 => "That routine wasn't found. Check the Fire URL.",
        429 => "Too many runs this hour. Try again later.",
        400 => "The routine refused the request (it may be paused).",
        _ => "Claude couldn't start the routine. Try again in a moment.",
    };
    match api_msg {
        Some(m) if !m.is_empty() => format!("{hint} ({status}: {m})"),
        _ => format!("{hint} ({status})"),
    }
}

/// Starts the routine in the background and opens the new session when it's ready.
fn fire_routine(ctx: egui::Context, url: String, token: String, text: String) {
    set_routine_status(Some(RoutineStatus::Starting));
    #[cfg(not(target_arch = "wasm32"))]
    std::thread::spawn(move || {
        let agent = ureq::Agent::config_builder()
            .timeout_global(Some(std::time::Duration::from_secs(60)))
            .http_status_as_error(false)
            .build()
            .new_agent();
        let body = serde_json::json!({ "text": text }).to_string();
        let result = agent
            .post(url.trim())
            .header("Authorization", format!("Bearer {}", token.trim()).as_str())
            .header("anthropic-version", "2023-06-01")
            .header("Content-Type", "application/json")
            .send(body.as_bytes())
            .map_err(|e| format!("Couldn't reach Claude: {e}"))
            .and_then(|resp| {
                let status = resp.status().as_u16();
                let body = resp.into_body().read_to_string().unwrap_or_default();
                if (200..300).contains(&status) {
                    parse_fire_response(&body)
                } else {
                    Err(describe_fire_error(status, &body))
                }
            });
        match result {
            Ok(session_url) => {
                if let Ok(mut p) = PENDING_OPEN.lock() {
                    *p = Some(session_url.clone());
                }
                set_routine_status(Some(RoutineStatus::Started { session_url }));
            }
            Err(e) => set_routine_status(Some(RoutineStatus::Failed(e))),
        }
        ctx.request_repaint();
    });
    #[cfg(target_arch = "wasm32")]
    {
        let _ = (ctx, url, token, text);
        set_routine_status(Some(RoutineStatus::Failed(
            "Routines can only be started from the app, not the browser.".into(),
        )));
    }
}

/// A script to hand to Claude.
pub struct ScriptContext {
    pub path: String,
    pub class: String,
    pub source: String,
}

/// Picks the script to send: the one last focused in the script editor,
/// otherwise the first script in the current selection.
pub fn current_script(ed: &Editor) -> Option<ScriptContext> {
    let doc = &ed.game.doc;
    let is_script = |class: &str| matches!(class, "Script" | "LocalScript" | "ModuleScript");

    let candidates = ed
        .scripts
        .last_focused
        .into_iter()
        .chain(doc.selection.iter().copied());

    for r in candidates {
        let Some(inst) = doc.dom.get_by_ref(r) else { continue };
        let class = inst.class.as_str().to_string();
        if !is_script(&class) {
            continue;
        }
        let source = match doc.prop(r, "Source") {
            Some(Variant::String(s)) => s,
            _ => String::new(),
        };
        return Some(ScriptContext { path: tree::path(doc, r), class, source });
    }
    None
}

/// Builds the prompt that Claude opens with.
pub fn build_prompt(script: Option<&ScriptContext>) -> String {
    match script {
        Some(s) => format!(
            "I'm working on a Roblox game in rustudio. Here is my {class} `{path}` (Luau):\n\n```lua\n{src}\n```\n\nHelp me with this script: ",
            class = s.class,
            path = s.path,
            src = s.source.trim_end(),
        ),
        None => "I'm working on a Roblox game in rustudio (Luau). Help me with: ".to_string(),
    }
}

/// Shortens a prompt for the link, keeping whole characters and noting the cut.
pub fn shorten_for_link(prompt: &str, max_chars: usize) -> String {
    if prompt.chars().count() <= max_chars {
        return prompt.to_string();
    }
    const NOTE: &str = "\n…(script cut off here; the full text is on my clipboard)\n```\n\nHelp me with this script: ";
    let keep = max_chars.saturating_sub(NOTE.chars().count());
    let mut out: String = prompt.chars().take(keep).collect();
    out.push_str(NOTE);
    out
}

/// Percent-encodes a query parameter value (RFC 3986 unreserved characters pass through).
pub fn encode_query_value(s: &str) -> String {
    let mut out = String::with_capacity(s.len() * 3);
    for b in s.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => out.push(b as char),
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}

/// The link that opens a new Claude chat with `prompt` prefilled.
pub fn claude_chat_url(prompt: &str) -> String {
    format!("{NEW_CHAT_URL}?q={}", encode_query_value(prompt))
}

impl Editor {
    /// Starts the saved routine if one is set up; otherwise opens a new Claude
    /// chat with the current script prefilled (and copied to the clipboard).
    pub fn open_in_claude(&mut self, ctx: &egui::Context) {
        let script = current_script(self);
        let url = self.assistant.byok.routine_fire_url.clone();
        let token = self.assistant.byok.routine_token.clone();
        if !url.trim().is_empty() || !token.trim().is_empty() {
            if let Err(e) = validate_fire_url(&url).and(validate_routine_token(&token)) {
                set_routine_status(Some(RoutineStatus::Failed(e.to_string())));
                return;
            }
            if routine_status() == Some(RoutineStatus::Starting) {
                return;
            }
            let text = routine_text(script.as_ref(), &self.assistant.input);
            self.assistant.input.clear();
            crate::android_bridge::haptic(crate::android_bridge::HapticKind::Click);
            fire_routine(ctx.clone(), url, token, text);
            return;
        }

        let mut prompt = build_prompt(script.as_ref());
        prompt.push_str(self.assistant.input.trim());
        self.assistant.input.clear();
        crate::android_bridge::clipboard_set(&prompt);
        let url = claude_chat_url(&shorten_for_link(&prompt, MAX_LINK_PROMPT_CHARS));
        crate::android_bridge::open_url(&url);
        crate::android_bridge::haptic(crate::android_bridge::HapticKind::Click);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn script(src: &str) -> ScriptContext {
        ScriptContext {
            path: "ServerScriptService.Main".into(),
            class: "Script".into(),
            source: src.into(),
        }
    }

    #[test]
    fn prompt_includes_path_class_and_source() {
        let p = build_prompt(Some(&script("print('hi')\n")));
        assert!(p.contains("Script `ServerScriptService.Main`"));
        assert!(p.contains("```lua\nprint('hi')\n```"));
    }

    #[test]
    fn prompt_without_script_is_generic() {
        assert!(build_prompt(None).starts_with("I'm working on a Roblox game"));
    }

    #[test]
    fn encodes_reserved_and_unicode() {
        assert_eq!(encode_query_value("a b&c=d/é~"), "a%20b%26c%3Dd%2F%C3%A9~");
        assert_eq!(encode_query_value("\n`#"), "%0A%60%23");
    }

    #[test]
    fn url_has_prefilled_query() {
        assert_eq!(claude_chat_url("hi there"), "https://claude.ai/new?q=hi%20there");
    }

    #[test]
    fn short_prompt_is_unchanged() {
        assert_eq!(shorten_for_link("abc", 10), "abc");
    }

    const FIRE: &str = "https://api.anthropic.com/v1/claude_code/routines/trig_01ABC/fire";

    #[test]
    fn fire_url_validation() {
        assert!(validate_fire_url(FIRE).is_ok());
        assert!(validate_fire_url(&format!("  {FIRE}\n")).is_ok());
        assert!(validate_fire_url("https://api.anthropic.com/v1/claude_code/routines//fire").is_err());
        assert!(validate_fire_url("https://claude.ai/code/routines/trig_01ABC").is_err());
        assert!(validate_fire_url("https://api.anthropic.com/v1/claude_code/routines/trig_01ABC").is_err());
    }

    #[test]
    fn token_validation() {
        assert!(validate_routine_token("sk-ant-oat01-abcDEF_123").is_ok());
        assert!(validate_routine_token("sk-ant-api03-abc").is_err());
        assert!(validate_routine_token("sk-ant-oat01-").is_err());
        assert!(validate_routine_token("sk-ant-oat01-ab cd").is_err());
    }

    #[test]
    fn routine_text_has_script_and_request() {
        let t = routine_text(Some(&script("print(1)")), "  make it print 2 ");
        assert!(t.contains("print(1)"));
        assert!(t.ends_with("make it print 2"));
        assert!(routine_text(None, "").contains("no specific request"));
    }

    #[test]
    fn routine_text_respects_limit_and_keeps_request() {
        let big = "x".repeat(MAX_ROUTINE_TEXT_CHARS * 2);
        let t = routine_text(Some(&script(&big)), "fix it");
        assert!(t.chars().count() <= MAX_ROUTINE_TEXT_CHARS);
        assert!(t.ends_with("fix it"));
    }

    #[test]
    fn parses_session_url() {
        let ok = r#"{"type":"routine_fire","claude_code_session_id":"session_1","claude_code_session_url":"https://claude.ai/code/session_1"}"#;
        assert_eq!(parse_fire_response(ok).unwrap(), "https://claude.ai/code/session_1");
        assert!(parse_fire_response("{}").is_err());
        assert!(parse_fire_response("nope").is_err());
    }

    #[test]
    fn describes_errors() {
        let body = r#"{"type":"error","error":{"type":"authentication_error","message":"bad token"}}"#;
        let m = describe_fire_error(401, body);
        assert!(m.contains("token was rejected") && m.contains("401: bad token"));
        assert!(describe_fire_error(429, "").contains("(429)"));
    }

    #[test]
    fn long_prompt_is_cut_to_limit_on_char_boundary() {
        let long = "é".repeat(20_000);
        let cut = shorten_for_link(&long, MAX_LINK_PROMPT_CHARS);
        assert!(cut.chars().count() <= MAX_LINK_PROMPT_CHARS);
        assert!(cut.contains("full text is on my clipboard"));
    }
}
