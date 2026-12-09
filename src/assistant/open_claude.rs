//! "Claude" button for the Android AI tab.
//!
//! Opens the Claude app (or claude.ai in the browser if the app isn't
//! installed) in a new chat, prefilled with the script you were last editing
//! so you can ask Claude about it using your own Claude plan. The full prompt
//! is also copied to the clipboard, in case the link can't carry all of it.

use rbx_dom_weak::types::Variant;

use crate::app::Editor;
use crate::mcp::tree;

/// Claude truncates prefilled prompt text at roughly 14,000 characters, so we
/// keep what goes into the link comfortably below that.
pub const MAX_LINK_PROMPT_CHARS: usize = 12_000;

const NEW_CHAT_URL: &str = "https://claude.ai/new";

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
    /// Copies the full prompt to the clipboard and opens Claude with it prefilled.
    pub fn open_in_claude(&mut self) {
        let script = current_script(self);
        let prompt = build_prompt(script.as_ref());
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

    #[test]
    fn long_prompt_is_cut_to_limit_on_char_boundary() {
        let long = "é".repeat(20_000);
        let cut = shorten_for_link(&long, MAX_LINK_PROMPT_CHARS);
        assert!(cut.chars().count() <= MAX_LINK_PROMPT_CHARS);
        assert!(cut.contains("full text is on my clipboard"));
    }
}
