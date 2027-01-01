//! SmartDesktop Rust plugin monitoring local Orca, Antigravity, Claude Code, and Codex agent rooms.

use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
use std::collections::HashSet;
use std::env;
use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

const TOPIC_ROOMS: &str = "plugin.agent-office.rooms";
const MAX_ROOMS: usize = 8;
const MAX_AGENTS_PER_ROOM: usize = 6;
const MAX_TITLE_CHARS: usize = 36;
const MAX_ACTIVITY_CHARS: usize = 48;
const MAX_NAME_CHARS: usize = 28;
const AGY_HEAD_BYTES: usize = 1_536;
const AGY_TAIL_BYTES: u64 = 16_384;
const CLAUDE_TAIL_BYTES: u64 = 12_288;
const CODEX_HEAD_BYTES: usize = 4_096;
const CODEX_TAIL_BYTES: u64 = 8_192;
const WORKING_SECS: i64 = 45;
const THINKING_SECS: i64 = 180;
const IDLE_SECS: i64 = 1_800;
const CLAUDE_MAX_AGE_SECS: i64 = 86_400;

#[derive(Clone)]
struct AgentSeat {
    id: String,
    name: String,
    role: String,
    status: String,
    activity: String,
    is_subagent: bool,
}

impl AgentSeat {
    fn to_json(&self) -> JsonValue {
        json!({
            "id": self.id.as_str(),
            "name": truncate_chars(&self.name, MAX_NAME_CHARS),
            "role": self.role.as_str(),
            "status": self.status.as_str(),
            "activity": truncate_chars(&self.activity, MAX_ACTIVITY_CHARS),
            "isSubagent": self.is_subagent
        })
    }
}

#[derive(Clone)]
struct OfficeRoom {
    id: String,
    title: String,
    repo: String,
    source: String,
    status: String,
    workspace: String,
    updated_ago_sec: i64,
    agents: Vec<AgentSeat>,
}

impl OfficeRoom {
    fn to_json(&self) -> JsonValue {
        let agents: Vec<JsonValue> = self.agents.iter().take(MAX_AGENTS_PER_ROOM).map(AgentSeat::to_json).collect();
        json!({
            "id": self.id.as_str(),
            "title": truncate_chars(&self.title, MAX_TITLE_CHARS),
            "repo": truncate_chars(&self.repo, MAX_NAME_CHARS),
            "source": self.source.as_str(),
            "status": self.status.as_str(),
            "workspace": self.workspace.as_str(),
            "updatedAgoSec": self.updated_ago_sec.max(0),
            "agents": agents
        })
    }
}

struct AgentOfficePlugin {
    home_dir: String,
    cached_rooms: Vec<OfficeRoom>,
}

impl Plugin for AgentOfficePlugin {
    fn init(_ctx: &mut Context) -> Result<Self, PluginError> {
        Ok(Self { home_dir: env::var("HOME").unwrap_or_default(), cached_rooms: Vec::new() })
    }

    fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
        let payload = self.scan_and_build(ctx);
        ctx.emit(TOPIC_ROOMS, payload)
    }

    fn on_command(&mut self, cmd: &str, params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
        match cmd {
            "refresh_now" => {
                let payload = self.scan_and_build(ctx);
                let total = payload.get_i64("totalRooms").unwrap_or(0);
                let working = payload.get_i64("workingAgents").unwrap_or(0);
                let scanned = payload.get_i64("scannedAtMs").unwrap_or(0);
                ctx.emit(TOPIC_ROOMS, payload)?;
                Ok(json!({ "ok": true, "totalRooms": total, "workingAgents": working, "scannedAtMs": scanned }))
            }
            "inspect_room" => {
                if self.cached_rooms.is_empty() { let _ = self.scan_and_build(ctx); }
                let target = params.get_str("roomId").unwrap_or("");
                match self.cached_rooms.iter().find(|r| r.id == target) {
                    Some(room) => Ok(json!({ "found": true, "room": room.to_json() })),
                    None => Ok(json!({ "found": false })),
                }
            }
            _ => Err(PluginError::unknown_command(cmd)),
        }
    }
}

impl AgentOfficePlugin {
    fn scan_and_build(&mut self, ctx: &Context) -> JsonValue {
        let now_ms = ctx.now_ms();
        let now_sec = (now_ms / 1_000).max(0);
        let mut rooms = scan_orca_and_agy(ctx, &self.home_dir, now_sec);
        rooms.extend(scan_claude_projects(&self.home_dir, now_sec));
        rooms.extend(scan_codex_sessions(&self.home_dir, now_sec));
        rooms.sort_by(|a, b| status_rank(&a.status).cmp(&status_rank(&b.status)).then_with(|| a.updated_ago_sec.cmp(&b.updated_ago_sec)));
        rooms.truncate(MAX_ROOMS);
        for room in &mut rooms {
            room.agents.sort_by(|a, b| a.is_subagent.cmp(&b.is_subagent).then_with(|| status_rank(&a.status).cmp(&status_rank(&b.status))));
            room.agents.truncate(MAX_AGENTS_PER_ROOM);
        }
        self.cached_rooms = rooms;

        let (mut orca, mut claude, mut codex, mut active, mut total_ag, mut working_ag) = (0i64, 0i64, 0i64, 0i64, 0i64, 0i64);
        let mut room_vals = Vec::with_capacity(self.cached_rooms.len());
        for room in &self.cached_rooms {
            match room.source.as_str() { "orca" => orca += 1, "claude" => claude += 1, "codex" => codex += 1, _ => {} }
            if room.status == "working" || room.status == "thinking" { active += 1; }
            total_ag += room.agents.len() as i64;
            working_ag += room.agents.iter().filter(|a| a.status == "working").count() as i64;
            room_vals.push(room.to_json());
        }
        json!({
            "rooms": room_vals,
            "totalRooms": self.cached_rooms.len(),
            "activeRooms": active,
            "totalAgents": total_ag,
            "workingAgents": working_ag,
            "sources": { "orca": orca, "claude": claude, "codex": codex },
            "scannedAtMs": now_ms
        })
    }
}

fn scan_orca_and_agy(ctx: &Context, home: &str, now_sec: i64) -> Vec<OfficeRoom> {
    let agy_root = PathBuf::from(home).join("Library/Application Support/orca/agy-sessions");
    let agy_dirs = list_subdirs_by_mtime(&agy_root);
    let mut matched = HashSet::new();
    let mut rooms = Vec::new();
    let raw = ctx.run_cmd_readonly("orca", &["agent", "list", "--json"]).or_else(|_| {
        ctx.run_cmd_readonly("/Applications/Orca.app/Contents/Resources/bin/orca", &["agent", "list", "--json"])
    });
    if let Ok(out) = raw {
        if let Ok(parsed) = JsonValue::parse(out.trim()) {
            let items = parsed.as_array()
                .or_else(|| parsed.get("result").and_then(|r| r.get("agents")).and_then(JsonValue::as_array))
                .or_else(|| parsed.get("agents").and_then(JsonValue::as_array));
            if let Some(list) = items {
                for item in list {
                    if let Some(room) = build_orca_room(item, home, now_sec, &agy_dirs, &mut matched) {
                        rooms.push(room);
                    }
                }
            }
        }
    }
    for (dir_path, mtime) in agy_dirs.iter().take(6) {
        let Some(name) = dir_path.file_name().and_then(|n| n.to_str()) else { continue };
        let ago = (now_sec - *mtime).max(0);
        if matched.contains(name) || ago > IDLE_SECS { continue; }
        let brain = dir_path.join("brain");
        let subs = scan_agy_brain(&brain, now_sec);
        if subs.is_empty() { continue; }
        rooms.push(OfficeRoom {
            id: format!("agy:{}", short_id(name)),
            title: format!("Antigravity {}", short_id(name)),
            repo: "orca".to_string(),
            source: "orca".to_string(),
            status: best_agent_status(&subs, ago),
            workspace: sanitize_home(&brain.to_string_lossy(), home),
            updated_ago_sec: ago,
            agents: subs,
        });
    }
    rooms
}

fn build_orca_room(
    item: &JsonValue,
    home: &str,
    now_sec: i64,
    agy_dirs: &[(PathBuf, i64)],
    matched: &mut HashSet<String>,
) -> Option<OfficeRoom> {
    let sid = item.get_str("orcaSessionId").or_else(|| item.get_str("paneKey")).unwrap_or("unknown");
    let repo = item.get_str("repo").filter(|s| !s.is_empty()).unwrap_or("workspace");
    let title = item.get_str("title").filter(|s| !s.is_empty()).unwrap_or(repo);
    let raw_ws = item.get_str("worktreeId").and_then(|w| w.rsplit("::").next()).filter(|s| s.starts_with('/'))
        .or_else(|| item.get_str("workspace")).unwrap_or(repo);
    let updated_ms = item.get_i64("updatedAt").unwrap_or(0);
    let mut ago = if updated_ms > 0 { (now_sec - (updated_ms / 1_000)).max(0) } else { IDLE_SECS + 1 };
    let state = item.get_str("state").unwrap_or("");
    let main_state = item.get_str("mainAgentState").unwrap_or(state);
    let mut agents = Vec::new();
    if let Some(agy_path) = match_agy_dir(item.get_str("paneKey").unwrap_or(""), agy_dirs) {
        if let Some(n) = agy_path.file_name().and_then(|x| x.to_str()) { matched.insert(n.to_string()); }
        let brain_agents = scan_agy_brain(&agy_path.join("brain"), now_sec);
        if let Some(min_ago) = brain_agents.iter().filter_map(sub_freshness).min() { ago = ago.min(min_ago); }
        agents.extend(brain_agents);
    }
    let main_status = classify_status(state, main_state, ago);
    let activity = item.get_str("lastAssistantMessage").map(first_meaningful_line).filter(|s| !s.is_empty())
        .unwrap_or_else(|| default_activity(main_status));
    agents.insert(0, AgentSeat {
        id: format!("orca:{}:main", short_id(sid)),
        name: format_brand(item.get_str("agent").unwrap_or("agent")),
        role: "lead".to_string(),
        status: main_status.to_string(),
        activity,
        is_subagent: false,
    });
    Some(OfficeRoom {
        id: format!("orca:{}", short_id(sid)),
        title: title.to_string(),
        repo: repo.to_string(),
        source: "orca".to_string(),
        status: best_agent_status(&agents, ago),
        workspace: sanitize_home(raw_ws, home),
        updated_ago_sec: ago,
        agents,
    })
}

fn match_agy_dir(pane_key: &str, agy_dirs: &[(PathBuf, i64)]) -> Option<PathBuf> {
    let hex: String = pane_key.rsplit(':').next().unwrap_or(pane_key)
        .chars().filter(|c| c.is_ascii_hexdigit()).map(|c| c.to_ascii_lowercase()).collect();
    if hex.len() < 24 { return None; }
    for (path, _) in agy_dirs {
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else { continue };
        let low = name.to_ascii_lowercase();
        if low == hex || (hex.len() == 32 && low.len() == 32 && low[..12] == hex[..12] && low[20..] == hex[20..]) {
            return Some(path.clone());
        }
    }
    None
}

fn scan_agy_brain(brain_dir: &Path, now_sec: i64) -> Vec<AgentSeat> {
    let mut convs = Vec::new();
    for (conv_dir, _) in list_subdirs_by_mtime(brain_dir).into_iter().take(12) {
        let logs = conv_dir.join(".system_generated/logs");
        let target = if logs.join("transcript.jsonl").is_file() { logs.join("transcript.jsonl") }
            else if logs.join("transcript_full.jsonl").is_file() { logs.join("transcript_full.jsonl") }
            else { continue };
        let ago = (now_sec - file_mtime_sec(&target)).max(0);
        if ago > IDLE_SECS * 12 { continue; }
        let cid = conv_dir.file_name().and_then(|n| n.to_str()).unwrap_or("sub");
        let head = read_head_utf8(&target, AGY_HEAD_BYTES);
        let tail = read_tail_utf8(&target, AGY_TAIL_BYTES);
        let (role, name, activity) = parse_agy_transcript(&head, &tail, cid);
        convs.push((ago, AgentSeat {
            id: format!("agy:{}", short_id(cid)),
            name,
            role,
            status: classify_status("", "", ago).to_string(),
            activity,
            is_subagent: true,
        }));
    }
    convs.sort_by_key(|(ago, _)| *ago);
    convs.into_iter().take(MAX_AGENTS_PER_ROOM - 1).map(|(_, s)| s).collect()
}

fn parse_agy_transcript(head: &str, tail: &str, cid: &str) -> (String, String, String) {
    let (mut role, mut name) = detect_role_hint(head).unwrap_or_else(|| ("subagent".to_string(), format!("Subagent {}", short_id(cid))));
    let mut activity = String::new();
    for line in tail.lines().rev() {
        let trimmed = line.trim();
        if !trimmed.starts_with('{') { continue; }
        let Ok(val) = JsonValue::parse(trimmed) else { continue };
        if role == "subagent" {
            if let Some((r, n)) = detect_role_hint(trimmed) { role = r; name = n; }
        }
        if activity.is_empty() {
            if let Some(t) = val.get_str("thinking").map(first_meaningful_line).filter(|s| !s.is_empty()) {
                activity = t;
            } else if let Some(c) = val.get_str("content").map(first_meaningful_line).filter(|s| !s.is_empty()) {
                activity = c;
            }
        }
        if !activity.is_empty() && role != "subagent" { break; }
    }
    if activity.is_empty() { activity = "Processing subagent task".to_string(); }
    (role, name, activity)
}

fn scan_claude_projects(home: &str, now_sec: i64) -> Vec<OfficeRoom> {
    let root = PathBuf::from(home).join(".claude/projects");
    let mut rooms = Vec::new();
    for (proj_dir, pmtime) in list_subdirs_by_mtime(&root).into_iter().take(12) {
        if (now_sec - pmtime).max(0) > CLAUDE_MAX_AGE_SECS { continue; }
        let mut sessions = list_files_with_ext(&proj_dir, "jsonl");
        sessions.sort_by(|a, b| b.1.cmp(&a.1));
        for (path, mtime) in sessions.into_iter().take(3) {
            let ago = (now_sec - mtime).max(0);
            if ago > CLAUDE_MAX_AGE_SECS { continue; }
            let stem = path.file_stem().and_then(|s| s.to_str()).unwrap_or("session");
            let (slug, cwd, branch, activity) = parse_claude_tail(&read_tail_utf8(&path, CLAUDE_TAIL_BYTES));
            let workspace = if !cwd.is_empty() { sanitize_home(&cwd, home) } else { proj_dir.file_name().and_then(|n| n.to_str()).unwrap_or("claude").to_string() };
            let repo = Path::new(&workspace).file_name().and_then(|n| n.to_str()).unwrap_or("claude").to_string();
            let title = if !slug.is_empty() { slug } else if !branch.is_empty() { format!("{} ({})", repo, branch) } else { format!("Claude {}", repo) };
            let mut agents = vec![AgentSeat {
                id: format!("claude:{}:main", short_id(stem)),
                name: "Claude Code".to_string(),
                role: "lead".to_string(),
                status: classify_status("", "", ago).to_string(),
                activity,
                is_subagent: false,
            }];
            let mut subs = list_files_with_ext(&proj_dir.join(stem).join("subagents"), "jsonl");
            subs.sort_by(|a, b| b.1.cmp(&a.1));
            for (sub_path, sub_mtime) in subs.into_iter().take(MAX_AGENTS_PER_ROOM - 1) {
                let sname = sub_path.file_stem().and_then(|s| s.to_str()).unwrap_or("");
                if !sname.starts_with("agent-") { continue; }
                let sub_ago = (now_sec - sub_mtime).max(0);
                let (_, _, _, sub_act) = parse_claude_tail(&read_tail_utf8(&sub_path, CLAUDE_TAIL_BYTES));
                agents.push(AgentSeat {
                    id: format!("claude:{}", short_id(sname)),
                    name: format!("Agent {}", short_id(sname.trim_start_matches("agent-"))),
                    role: "subagent".to_string(),
                    status: classify_status("", "", sub_ago).to_string(),
                    activity: sub_act,
                    is_subagent: true,
                });
            }
            rooms.push(OfficeRoom {
                id: format!("claude:{}", short_id(stem)),
                title,
                repo,
                source: "claude".to_string(),
                status: best_agent_status(&agents, ago),
                workspace,
                updated_ago_sec: ago,
                agents,
            });
        }
    }
    rooms
}

fn parse_claude_tail(tail: &str) -> (String, String, String, String) {
    let (mut slug, mut cwd, mut branch, mut activity) = (String::new(), String::new(), String::new(), String::new());
    for line in tail.lines().rev() {
        let trimmed = line.trim();
        if !trimmed.starts_with('{') { continue; }
        let Ok(val) = JsonValue::parse(trimmed) else { continue };
        if slug.is_empty() { if let Some(s) = val.get_str("slug").filter(|s| !s.is_empty()) { slug = s.to_string(); } }
        if cwd.is_empty() { if let Some(c) = val.get_str("cwd").filter(|s| !s.is_empty()) { cwd = c.to_string(); } }
        if branch.is_empty() { if let Some(b) = val.get_str("gitBranch").filter(|s| !s.is_empty()) { branch = b.to_string(); } }
        if activity.is_empty() { if let Some(a) = extract_claude_activity(&val) { activity = a; } }
        if !slug.is_empty() && !cwd.is_empty() && !activity.is_empty() { break; }
    }
    if activity.is_empty() { activity = "Claude session active".to_string(); }
    (slug, cwd, branch, activity)
}

fn extract_claude_activity(val: &JsonValue) -> Option<String> {
    if let Some(content) = val.get("message").and_then(|m| m.get("content")) {
        if let Some(text) = content.as_str() {
            let line = first_meaningful_line(text);
            if !line.is_empty() { return Some(line); }
        }
        if let Some(arr) = content.as_array() {
            for block in arr.iter().rev() {
                if let Some(tool) = block.get_str("name") { return Some(format!("Tool: {}", tool)); }
                if let Some(text) = block.get_str("text") {
                    let line = first_meaningful_line(text);
                    if !line.is_empty() { return Some(line); }
                }
            }
        }
    }
    val.get_str("content").map(first_meaningful_line).filter(|s| !s.is_empty())
}

fn scan_codex_sessions(home: &str, now_sec: i64) -> Vec<OfficeRoom> {
    let root = PathBuf::from(home).join(".codex/sessions");
    let mut files = Vec::new();
    for day in collect_codex_day_dirs(&root, 3) {
        for (path, mtime) in list_files_with_ext(&day, "jsonl") {
            if path.file_name().and_then(|n| n.to_str()).unwrap_or("").starts_with("rollout-") {
                files.push((path, mtime));
            }
        }
    }
    files.sort_by(|a, b| b.1.cmp(&a.1));
    files.truncate(6);
    let mut rooms = Vec::new();
    for (path, mtime) in files {
        let ago = (now_sec - mtime).max(0);
        let (sid, cwd) = parse_codex_head(&read_head_utf8(&path, CODEX_HEAD_BYTES), &path);
        let (activity, completed) = parse_codex_tail(&read_tail_utf8(&path, CODEX_TAIL_BYTES));
        let workspace = sanitize_home(&cwd, home);
        let repo = Path::new(&workspace).file_name().and_then(|n| n.to_str()).filter(|s| !s.is_empty()).unwrap_or("codex").to_string();
        let status = if completed && ago > 15 { if ago <= IDLE_SECS { "idle" } else { "done" } } else { classify_status("", "", ago) };
        rooms.push(OfficeRoom {
            id: format!("codex:{}", sid),
            title: format!("Codex · {}", repo),
            repo,
            source: "codex".to_string(),
            status: status.to_string(),
            workspace,
            updated_ago_sec: ago,
            agents: vec![AgentSeat {
                id: format!("codex:{}:main", sid),
                name: "Codex CLI".to_string(),
                role: "coder".to_string(),
                status: status.to_string(),
                activity,
                is_subagent: false,
            }],
        });
    }
    rooms
}

fn collect_codex_day_dirs(root: &Path, limit: usize) -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    for y in sorted_subdirs_desc(root) {
        for m in sorted_subdirs_desc(&y) {
            for d in sorted_subdirs_desc(&m) {
                dirs.push(d);
                if dirs.len() >= limit { return dirs; }
            }
        }
    }
    dirs
}

fn parse_codex_head(head: &str, path: &Path) -> (String, String) {
    let stem = path.file_stem().and_then(|s| s.to_str()).unwrap_or("codex");
    let fallback_id = tail_short_id(stem);
    let sid = extract_json_str_field(head, "id")
        .or_else(|| extract_json_str_field(head, "session_id"))
        .map(|s| tail_short_id(&s))
        .unwrap_or(fallback_id);
    let cwd = extract_json_str_field(head, "cwd")
        .or_else(|| extract_json_str_field(head, "workdir"))
        .unwrap_or_else(|| "~/.codex".to_string());
    (sid, cwd)
}

fn parse_codex_tail(tail: &str) -> (String, bool) {
    let mut activity = String::new();
    let mut completed = false;
    for line in tail.lines().rev() {
        let trimmed = line.trim();
        if !trimmed.starts_with('{') { continue; }
        let Ok(val) = JsonValue::parse(trimmed) else { continue };
        if let Some(p) = val.get("payload") {
            let ptype = p.get_str("type").unwrap_or("");
            if ptype == "task_complete" { completed = true; }
            if activity.is_empty() {
                if let Some(m) = p.get_str("last_agent_message").map(first_meaningful_line).filter(|s| !s.is_empty()) { activity = m; }
                else if let Some(m) = p.get_str("message").map(first_meaningful_line).filter(|s| !s.is_empty()) { activity = m; }
                else if let Some(n) = p.get_str("name") { activity = format!("Tool: {}", n); }
                else if !ptype.is_empty() && ptype != "token_count" { activity = format!("Event: {}", ptype.replace('_', " ")); }
            }
        }
        if !activity.is_empty() { break; }
    }
    if activity.is_empty() { activity = "Codex session ready".to_string(); }
    (activity, completed)
}

fn extract_json_str_field(raw: &str, key: &str) -> Option<String> {
    let needle = format!("\"{}\":\"", key);
    let start = raw.find(&needle)? + needle.len();
    let rest = &raw[start..];
    let mut out = String::new();
    let mut escaped = false;
    for ch in rest.chars() {
        if escaped { out.push(ch); escaped = false; continue; }
        if ch == '\\' { escaped = true; continue; }
        if ch == '"' { return if out.is_empty() { None } else { Some(out) }; }
        out.push(ch);
    }
    None
}

fn classify_status(state: &str, main_state: &str, ago: i64) -> &'static str {
    let s = state.to_ascii_lowercase();
    let m = main_state.to_ascii_lowercase();
    if s == "running" || s == "working" || m == "running" || m == "working" || ago <= WORKING_SECS { "working" }
    else if s == "waiting" || m == "waiting" || ago <= THINKING_SECS { "thinking" }
    else if s == "idle" || ago <= IDLE_SECS { "idle" }
    else { "done" }
}

fn status_rank(s: &str) -> u8 {
    match s { "working" => 0, "thinking" => 1, "idle" => 2, _ => 3 }
}

fn best_agent_status(agents: &[AgentSeat], ago: i64) -> String {
    agents.iter().min_by_key(|a| status_rank(&a.status)).map(|a| a.status.clone())
        .unwrap_or_else(|| classify_status("", "", ago).to_string())
}

fn sub_freshness(agent: &AgentSeat) -> Option<i64> {
    match agent.status.as_str() { "working" => Some(5), "thinking" => Some(60), _ => None }
}

fn detect_role_hint(text: &str) -> Option<(String, String)> {
    let low = text.to_ascii_lowercase();
    for (needle, role, label) in [
        ("smartdesktop-native-dev", "native-dev", "Native Dev"),
        ("smartdesktop-canvas-dev", "canvas-dev", "Canvas Dev"),
        ("smartdesktop-qa", "qa", "QA Engineer"),
        ("smartdesktop-architect", "architect", "Architect"),
        ("smartdesktop-designer", "designer", "UI Designer"),
        ("smartdesktop-infra-dev", "infra-dev", "Infra Dev"),
    ] {
        if low.contains(needle) { return Some((role.to_string(), label.to_string())); }
    }
    None
}

fn format_brand(kind: &str) -> String {
    match kind.to_ascii_lowercase().as_str() {
        "antigravity" => "Antigravity Lead".to_string(),
        "claude" | "claude-code" => "Claude Code".to_string(),
        "codex" => "Codex Agent".to_string(),
        "" => "Orca Agent".to_string(),
        other => format!("{} Agent", other),
    }
}

fn default_activity(status: &str) -> String {
    match status {
        "working" => "Actively running agent turn".to_string(),
        "thinking" => "Waiting on model or tool response".to_string(),
        "idle" => "Standing by at workstation".to_string(),
        _ => "Session completed".to_string(),
    }
}

fn list_subdirs_by_mtime(dir: &Path) -> Vec<(PathBuf, i64)> {
    let Ok(entries) = fs::read_dir(dir) else { return Vec::new() };
    let mut list: Vec<(PathBuf, i64)> = entries.flatten().map(|e| e.path()).filter(|p| p.is_dir())
        .map(|p| { let m = file_mtime_sec(&p); (p, m) }).collect();
    list.sort_by(|a, b| b.1.cmp(&a.1));
    list
}

fn sorted_subdirs_desc(dir: &Path) -> Vec<PathBuf> {
    let Ok(entries) = fs::read_dir(dir) else { return Vec::new() };
    let mut dirs: Vec<PathBuf> = entries.flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect();
    dirs.sort_by(|a, b| b.file_name().cmp(&a.file_name()));
    dirs
}

fn list_files_with_ext(dir: &Path, ext: &str) -> Vec<(PathBuf, i64)> {
    let Ok(entries) = fs::read_dir(dir) else { return Vec::new() };
    entries.flatten().map(|e| e.path())
        .filter(|p| p.is_file() && p.extension().and_then(|e| e.to_str()) == Some(ext))
        .map(|p| { let m = file_mtime_sec(&p); (p, m) }).collect()
}

fn file_mtime_sec(path: &Path) -> i64 {
    fs::metadata(path).and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_secs() as i64)
        .unwrap_or_else(|| SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0))
}

fn read_head_utf8(path: &Path, max_bytes: usize) -> String {
    let Ok(mut file) = File::open(path) else { return String::new() };
    let mut buf = vec![0u8; max_bytes];
    let n = file.read(&mut buf).unwrap_or(0);
    buf.truncate(n);
    String::from_utf8_lossy(&buf).into_owned()
}

fn read_tail_utf8(path: &Path, max_bytes: u64) -> String {
    let Ok(mut file) = File::open(path) else { return String::new() };
    let len = file.metadata().map(|m| m.len()).unwrap_or(0);
    let read_len = len.min(max_bytes);
    if len > read_len { let _ = file.seek(SeekFrom::End(-(read_len as i64))); }
    let mut buf = Vec::with_capacity(read_len as usize);
    let _ = file.read_to_end(&mut buf);
    String::from_utf8_lossy(&buf).into_owned()
}

fn sanitize_home(path: &str, home: &str) -> String {
    if !home.is_empty() && path.starts_with(home) { format!("~{}", &path[home.len()..]) } else { path.to_string() }
}

fn short_id(raw: &str) -> String {
    let cleaned: String = raw.chars().filter(|c| c.is_ascii_alphanumeric()).take(8).collect();
    if cleaned.is_empty() { "session".to_string() } else { cleaned }
}

fn tail_short_id(raw: &str) -> String {
    let alnum: Vec<char> = raw.chars().filter(|c| c.is_ascii_alphanumeric()).collect();
    let start = alnum.len().saturating_sub(8);
    let s: String = alnum[start..].iter().collect();
    if s.is_empty() { "session".to_string() } else { s }
}

fn first_meaningful_line(raw: &str) -> String {
    for line in raw.lines() {
        let t = line.trim().trim_start_matches(['#', '-', '*', '>']).trim();
        if !t.is_empty()
            && !t.starts_with("Created At:")
            && !t.starts_with("Completed At:")
            && !t.starts_with("Command exited with code")
            && !t.starts_with("Command output:")
            && !t.starts_with("Showing lines ")
            && !t.starts_with("The tool's output")
            && !t.starts_with("The following is a <SYSTEM_MESSAGE>")
            && !t.starts_with("<SYSTEM_MESSAGE>")
        {
            return t.to_string();
        }
    }
    String::new()
}

fn truncate_chars(text: &str, max_chars: usize) -> String {
    let mut iter = text.chars();
    let collected: String = iter.by_ref().take(max_chars).collect();
    if iter.next().is_some() && max_chars > 1 {
        let shorter: String = collected.chars().take(max_chars - 1).collect();
        format!("{}…", shorter)
    } else {
        collected
    }
}

sd_plugin_sdk::run!(AgentOfficePlugin);
