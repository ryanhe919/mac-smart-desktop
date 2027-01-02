//! SmartDesktop Rust plugin monitoring local Orca, Antigravity, Claude Code, and Codex agent rooms.

use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::env;
use std::fs::{self, File};
use std::io::{Read, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{SystemTime, UNIX_EPOCH};

const TOPIC_ROOMS: &str = "plugin.agent-office.rooms";
const KV_AI_NAMES: &str = "ai_worker_names";
const NAMER_TAG: &str = "[agent-town-namer]";
const MAX_ROOMS: usize = 8;
const MAX_AGENTS: usize = 6;
const MAX_INTERACTIONS: usize = 6;
const MAX_AI_BATCH: usize = 6;
const MAX_AI_CACHE: usize = 128;
const AI_COOLDOWN_SECS: i64 = 120;
const WORKING_SECS: i64 = 45;
const THINKING_SECS: i64 = 180;
const IDLE_SECS: i64 = 1_800;
const CLAUDE_MAX_AGE: i64 = 86_400;

const SPECIFIC_NAME_KEYS: &[&str] = &[
  "displayName", "display_name", "workerName", "worker_name", "rosterName", "roster_name",
  "agentName", "agent_name", "nickname", "name", "label", "slug", "title", "taskTitle", "task_title",
];
const ROLE_KEYS: &[&str] = &["role", "Role", "subagent_type", "subagentType", "typeName", "TypeName"];
const NESTED_KEYS: &[&str] = &[
  "metadata", "worker", "subagent", "task", "dispatch", "params", "args", "arguments",
  "input", "payload", "data", "agent", "terminal", "worktree",
];
const ID_KEYS: &[&str] = &[
  "conversationId", "conversation_id", "childConversationId", "targetConversationId",
  "sessionId", "session_id", "orcaSessionId", "dispatchId", "dispatch_id", "workerId",
  "worker_id", "agentId", "agent_id", "paneKey", "pane_key", "worktreeId", "terminalId", "id",
];
const INDEX_KEYS: &[&str] = &[
  "result", "data", "agents", "subagents", "workers", "children", "dispatches", "sessions",
  "tasks", "terminals", "worktrees", "rooms", "items", "entries", "records", "members",
  "roster", "metadata", "worker", "subagent", "task", "dispatch", "payload", "state",
];

#[derive(Clone, Default)]
struct NameCand {
  specific: Option<String>,
  role: Option<String>,
  priority: u8,
}

impl NameCand {
  fn is_empty(&self) -> bool { self.specific.is_none() && self.role.is_none() }
  fn merge(&mut self, o: NameCand) {
    if o.specific.is_some() && (self.specific.is_none() || o.priority > self.priority) {
      self.specific = o.specific;
      self.priority = o.priority;
    }
    if o.role.is_some() && (self.role.is_none() || o.priority > self.priority) { self.role = o.role; }
  }
}

#[derive(Default)]
struct OrcaNameIndex {
  by_key: HashMap<String, NameCand>,
}

impl OrcaNameIndex {
  fn register(&mut self, raw_id: &str, c: NameCand) {
    if c.is_empty() { return; }
    for k in id_lookup_keys(raw_id) {
      self.by_key.entry(k).and_modify(|e| e.merge(c.clone())).or_insert_with(|| c.clone());
    }
  }
  fn lookup(&self, raw_id: &str) -> Option<NameCand> {
    let mut best: Option<NameCand> = None;
    for k in id_lookup_keys(raw_id) {
      if let Some(f) = self.by_key.get(&k) {
        match &mut best {
          Some(cur) => cur.merge(f.clone()),
          None => best = Some(f.clone()),
        }
      }
    }
    best
  }
}

#[derive(Default)]
struct AiNamerState {
  resolved: HashMap<String, String>,
  cooldown: HashMap<String, i64>,
  in_flight: bool,
  dirty: bool,
}

#[derive(Clone)]
struct NamerReq {
  id: String,
  repo: String,
  room: String,
  is_sub: bool,
  role: String,
  tool: String,
  act: String,
  hint: String,
}

#[derive(Clone)]
struct Interaction {
  from_id: String,
  to_id: String,
  kind: String,
  label: String,
  age_sec: i64,
}

impl Interaction {
  fn new(from: impl Into<String>, to: impl Into<String>, kind: &str, label: String, age_sec: i64) -> Self {
    Self { from_id: from.into(), to_id: to.into(), kind: kind.to_string(), label: trunc(&label, 28), age_sec: age_sec.max(0) }
  }
  fn to_json(&self) -> JsonValue {
    json!({
      "fromId": self.from_id.as_str(),
      "toId": self.to_id.as_str(),
      "kind": self.kind.as_str(),
      "label": trunc(&self.label, 28),
      "ageSec": self.age_sec.max(0)
    })
  }
}

#[derive(Clone)]
struct RawEdge {
  from_raw: String,
  to_raw: String,
  kind: &'static str,
  label: String,
  age_sec: i64,
}

#[derive(Clone)]
struct AgentSeat {
  id: String, raw_id: String, name: String, role: String, status: String, act: String,
  is_sub: bool, ak: String, tool: String, age: i64, hint: String,
}

impl AgentSeat {
  fn make(id: String, raw_id: &str, name: String, role: String, st: &str, act: String, is_sub: bool, ak: String, tool: String, age: i64, hint: String) -> Self {
    Self { id, raw_id: raw_id.into(), name, role, status: st.into(), act, is_sub, ak, tool, age, hint }
  }
  fn to_json(&self) -> JsonValue {
    json!({
      "id": self.id.as_str(), "name": trunc(&self.name, 28), "role": self.role.as_str(),
      "status": self.status.as_str(), "activity": trunc(&self.act, 48), "isSubagent": self.is_sub,
      "actionKind": self.ak.as_str(), "tool": trunc(&self.tool, 24)
    })
  }
}

#[derive(Clone)]
struct OfficeRoom {
  id: String, title: String, repo: String, source: String, status: String, ws: String,
  ago: i64, agents: Vec<AgentSeat>, interactions: Vec<Interaction>, raw_edges: Vec<RawEdge>,
}

impl OfficeRoom {
  fn make(id: String, title: String, repo: String, src: &str, st: String, ws: String, ago: i64, agents: Vec<AgentSeat>, raw_edges: Vec<RawEdge>) -> Self {
    Self { id, title, repo, source: src.into(), status: st, ws, ago, agents, interactions: Vec::new(), raw_edges }
  }
  fn to_json(&self) -> JsonValue {
    let agents: Vec<JsonValue> = self.agents.iter().take(MAX_AGENTS).map(AgentSeat::to_json).collect();
    let interactions: Vec<JsonValue> = self.interactions.iter().take(MAX_INTERACTIONS).map(Interaction::to_json).collect();
    json!({
      "id": self.id.as_str(), "title": trunc(&self.title, 36), "repo": trunc(&self.repo, 28),
      "source": self.source.as_str(), "status": self.status.as_str(), "workspace": self.ws.as_str(),
      "updatedAgoSec": self.ago.max(0), "agents": agents, "interactions": interactions
    })
  }
}

struct AgentOfficePlugin {
  home: String,
  cached: Vec<OfficeRoom>,
  room_order: Vec<String>,
  agent_order: HashMap<String, Vec<String>>,
  namer: Arc<Mutex<AiNamerState>>,
}

impl Plugin for AgentOfficePlugin {
  fn init(ctx: &mut Context) -> Result<Self, PluginError> {
    let mut namer = AiNamerState::default();
    if let Some(obj) = ctx.kv_get(KV_AI_NAMES).and_then(JsonValue::as_object) {
      for (k, v) in obj {
        if let Some(t) = v.as_str().and_then(clean_ai_title) { namer.resolved.insert(k.clone(), t); }
      }
    }
    Ok(Self {
      home: env::var("HOME").unwrap_or_default(),
      cached: Vec::new(),
      room_order: Vec::new(),
      agent_order: HashMap::new(),
      namer: Arc::new(Mutex::new(namer)),
    })
  }

  fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
    let payload = self.scan_and_build(ctx);
    ctx.emit(TOPIC_ROOMS, payload)
  }

  fn on_command(&mut self, cmd: &str, params: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
    match cmd {
      "refresh_now" => {
        let p = self.scan_and_build(ctx);
        let (t, w, s) = (p.get_i64("totalRooms").unwrap_or(0), p.get_i64("workingAgents").unwrap_or(0), p.get_i64("scannedAtMs").unwrap_or(0));
        ctx.emit(TOPIC_ROOMS, p)?;
        Ok(json!({ "ok": true, "totalRooms": t, "workingAgents": w, "scannedAtMs": s }))
      }
      "inspect_room" => {
        if self.cached.is_empty() { let _ = self.scan_and_build(ctx); }
        let target = params.get_str("roomId").unwrap_or("");
        match self.cached.iter().find(|r| r.id == target) {
          Some(r) => Ok(json!({ "found": true, "room": r.to_json() })),
          None => Ok(json!({ "found": false })),
        }
      }
      _ => Err(PluginError::unknown_command(cmd)),
    }
  }
}

impl AgentOfficePlugin {
  fn scan_and_build(&mut self, ctx: &mut Context) -> JsonValue {
    self.flush_ai_kv(ctx);
    let now_ms = ctx.now_ms();
    let now_sec = (now_ms / 1_000).max(0);
    let mut rooms = scan_orca_and_agy(ctx, &self.home, now_sec);
    rooms.extend(scan_claude(&self.home, now_sec));
    rooms.extend(scan_codex(&self.home, now_sec));

    self.stabilize_orders(&mut rooms);
    self.apply_and_schedule_ai_names(&mut rooms, now_sec);
    for r in &mut rooms { finalize_interactions(r); }
    self.cached = rooms;

    let (mut orca, mut claude, mut codex, mut active, mut total_ag, mut working_ag) = (0i64, 0, 0, 0, 0, 0);
    let mut vals = Vec::with_capacity(self.cached.len());
    for r in &self.cached {
      match r.source.as_str() { "orca" => orca += 1, "claude" => claude += 1, "codex" => codex += 1, _ => {} }
      if is_active(&r.status) { active += 1; }
      total_ag += r.agents.len() as i64;
      working_ag += r.agents.iter().filter(|a| a.status == "working").count() as i64;
      vals.push(r.to_json());
    }
    json!({
      "rooms": vals,
      "totalRooms": self.cached.len(),
      "activeRooms": active,
      "totalAgents": total_ag,
      "workingAgents": working_ag,
      "sources": { "orca": orca, "claude": claude, "codex": codex },
      "scannedAtMs": now_ms
    })
  }

  fn flush_ai_kv(&self, ctx: &mut Context) {
    let snap = {
      let Ok(mut st) = self.namer.lock() else { return };
      if !st.dirty { return; }
      st.dirty = false;
      let mut m = BTreeMap::new();
      for (k, v) in st.resolved.iter().take(MAX_AI_CACHE) { m.insert(k.clone(), JsonValue::Str(v.clone())); }
      JsonValue::Object(m)
    };
    let _ = ctx.kv_set(KV_AI_NAMES, snap);
  }

  fn stabilize_orders(&mut self, rooms: &mut Vec<OfficeRoom>) {
    let active_items: Vec<(i64, String)> = rooms.iter().filter(|r| is_active(&r.status)).map(|r| (r.ago, r.id.clone())).collect();
    let rpos = update_stable_order(&mut self.room_order, &active_items);
    rooms.sort_by(|a, b| match (is_active(&a.status), is_active(&b.status)) {
      (true, true) => rpos.get(&a.id).copied().unwrap_or(usize::MAX).cmp(&rpos.get(&b.id).copied().unwrap_or(usize::MAX)).then_with(|| a.id.cmp(&b.id)),
      (true, false) => std::cmp::Ordering::Less,
      (false, true) => std::cmp::Ordering::Greater,
      (false, false) => status_rank(&a.status).cmp(&status_rank(&b.status)).then_with(|| a.ago.cmp(&b.ago)).then_with(|| a.id.cmp(&b.id)),
    });
    rooms.truncate(MAX_ROOMS);
    let keep: HashSet<String> = rooms.iter().map(|r| r.id.clone()).collect();
    self.agent_order.retain(|rid, _| keep.contains(rid));
    for r in rooms.iter_mut() {
      let subs: Vec<(u8, String)> = r.agents.iter().filter(|a| a.is_sub).map(|a| (status_rank(&a.status), a.id.clone())).collect();
      let spos = update_stable_order(self.agent_order.entry(r.id.clone()).or_default(), &subs);
      r.agents.sort_by(|a, b| a.is_sub.cmp(&b.is_sub).then_with(|| {
        if a.is_sub {
          spos.get(&a.id).copied().unwrap_or(usize::MAX).cmp(&spos.get(&b.id).copied().unwrap_or(usize::MAX)).then_with(|| a.id.cmp(&b.id))
        } else { a.id.cmp(&b.id) }
      }));
      r.agents.truncate(MAX_AGENTS);
    }
  }

  fn apply_and_schedule_ai_names(&self, rooms: &mut [OfficeRoom], now_sec: i64) {
    let mut batch = Vec::new();
    let spawn = {
      let Ok(mut st) = self.namer.lock() else { return };
      for r in rooms.iter_mut() {
        for s in r.agents.iter_mut() {
          if let Some(n) = st.resolved.get(&s.id) { s.name = n.clone(); continue; }
          let cooled = st.cooldown.get(&s.id).map(|&t| now_sec - t < AI_COOLDOWN_SECS).unwrap_or(false);
          if !st.in_flight && !cooled && batch.len() < MAX_AI_BATCH {
            batch.push(NamerReq {
              id: s.id.clone(), repo: r.repo.clone(), room: r.title.clone(), is_sub: s.is_sub,
              role: s.role.clone(), tool: s.tool.clone(), act: s.act.clone(), hint: s.hint.clone(),
            });
          }
        }
      }
      if !batch.is_empty() && !st.in_flight {
        st.in_flight = true;
        for req in &batch { st.cooldown.insert(req.id.clone(), now_sec); }
        true
      } else { false }
    };
    if spawn {
      let (namer, home) = (Arc::clone(&self.namer), self.home.clone());
      let _ = thread::spawn(move || run_agy_namer(namer, home, batch));
    }
  }
}

fn update_stable_order<T: Ord>(order: &mut Vec<String>, items: &[(T, String)]) -> HashMap<String, usize> {
  let present: HashSet<&str> = items.iter().map(|(_, id)| id.as_str()).collect();
  order.retain(|id| present.contains(id.as_str()));
  let mut known: HashSet<String> = order.iter().cloned().collect();
  let mut added: Vec<(&T, &String)> = items.iter().filter(|(_, id)| !known.contains(id)).map(|(k, id)| (k, id)).collect();
  added.sort_by(|a, b| a.0.cmp(b.0).then_with(|| a.1.cmp(b.1)));
  for (_, id) in added {
    if known.insert(id.clone()) { order.push(id.clone()); }
  }
  order.iter().enumerate().map(|(i, id)| (id.clone(), i)).collect()
}

fn run_agy_namer(namer: Arc<Mutex<AiNamerState>>, home: String, batch: Vec<NamerReq>) {
  let mut prompt = format!(
    "{} 为下面每个本地AI工作者生成简洁中文职位名（2-6字，如：项目总控、前端设计师、后端开发、原生开发、画布开发、测试工程师、UI设计师、架构师、代码研究员），同房间尽量不重名。只返回紧凑JSON {{\"id\":\"职位名\"}}，不要解释。\n",
    NAMER_TAG
  );
  let req_ids: HashSet<String> = batch.iter().map(|r| r.id.clone()).collect();
  for r in &batch {
    prompt.push_str(&format!(
      "- id={} repo={} room={} lead={} role={} tool={} act={} ctx={}\n",
      r.id, trunc(&r.repo, 20), trunc(&r.room, 24), !r.is_sub, r.role, trunc(&r.tool, 16), trunc(&r.act, 40), trunc(&r.hint, 64)
    ));
  }
  let path_env = format!("{}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin", home);
  let out = Command::new("agy")
    .current_dir("/tmp")
    .env("PATH", path_env)
    .args(["--output-format", "json", "--disable-slash-commands", "--sandbox", "--effort", "low", "--print-timeout", "20s", "--print", &prompt])
    .output();

  let mut found = Vec::new();
  if let Ok(o) = out {
    if o.status.success() {
      if let Some(obj) = parse_agy_namer_json(&String::from_utf8_lossy(&o.stdout)) {
        for (k, v) in obj {
          if req_ids.contains(&k) {
            if let Some(t) = v.as_str().and_then(clean_ai_title) { found.push((k, t)); }
          }
        }
      }
    }
  }
  if let Ok(mut st) = namer.lock() {
    if !found.is_empty() {
      for (k, v) in found { st.resolved.insert(k, v); }
      if st.resolved.len() > MAX_AI_CACHE {
        let drop_k: Vec<String> = st.resolved.keys().take(st.resolved.len() - MAX_AI_CACHE).cloned().collect();
        for k in drop_k { st.resolved.remove(&k); }
      }
      st.dirty = true;
    }
    st.in_flight = false;
  }
}

fn parse_agy_namer_json(raw: &str) -> Option<BTreeMap<String, JsonValue>> {
  let t = raw.trim();
  if let Ok(outer) = JsonValue::parse(t) {
    if let Some(obj) = outer.get("structured_output").and_then(JsonValue::as_object) { return Some(obj.clone()); }
    if let Some(resp) = outer.get_str("response") {
      if let Some(obj) = extract_json_obj(resp) { return Some(obj); }
    }
    if let Some(obj) = outer.as_object() {
      if !obj.contains_key("conversation_id") && !obj.contains_key("status") { return Some(obj.clone()); }
    }
  }
  extract_json_obj(t)
}

fn extract_json_obj(text: &str) -> Option<BTreeMap<String, JsonValue>> {
  let (s, e) = (text.find('{')?, text.rfind('}')?);
  if e <= s { return None; }
  JsonValue::parse(&text[s..=e]).ok()?.as_object().cloned()
}

fn clean_ai_title(raw: &str) -> Option<String> {
  let t = raw.trim().trim_matches(|c: char| matches!(c, '"' | '\'' | '`' | '*' | '[' | ']' | ' ')).trim();
  if !(2..=8).contains(&t.chars().count()) { return None; }
  if t.chars().any(|c| matches!(c, '{' | '}' | '[' | ']' | '/' | '\\' | ':' | '\n' | '\r')) { return None; }
  let low = t.to_ascii_lowercase();
  if low.contains("subagent") || low.contains("http") || is_generic_name(t) { return None; }
  Some(t.to_string())
}

fn scan_orca_and_agy(ctx: &Context, home: &str, now_sec: i64) -> Vec<OfficeRoom> {
  let orca_root = PathBuf::from(home).join("Library/Application Support/orca");
  let agy_dirs = list_subdirs_by_mtime(&orca_root.join("agy-sessions"));
  let (mut matched, mut rooms) = (HashSet::new(), Vec::new());
  let raw = ctx.run_cmd_readonly("orca", &["agent", "list", "--json"]).or_else(|_| {
    ctx.run_cmd_readonly("/Applications/Orca.app/Contents/Resources/bin/orca", &["agent", "list", "--json"])
  });
  let parsed = raw.ok().and_then(|out| JsonValue::parse(out.trim()).ok());
  let mut name_idx = build_orca_name_index(ctx, &orca_root, parsed.as_ref());

  if let Some(ref p) = parsed {
    let items = p.as_array()
      .or_else(|| p.get("result").and_then(|r| r.get("agents")).and_then(JsonValue::as_array))
      .or_else(|| p.get("agents").and_then(JsonValue::as_array));
    if let Some(list) = items {
      for item in list {
        if let Some(room) = build_orca_room(item, home, now_sec, &agy_dirs, &mut matched, &mut name_idx) {
          rooms.push(room);
        }
      }
    }
  }
  for (dir, mtime) in agy_dirs.iter().take(6) {
    let Some(name) = dir.file_name().and_then(|n| n.to_str()) else { continue };
    let ago = (now_sec - *mtime).max(0);
    if matched.contains(name) || ago > IDLE_SECS { continue; }
    let brain = dir.join("brain");
    let (subs, edges) = scan_agy_brain(&brain, now_sec, &mut name_idx);
    if subs.is_empty() { continue; }
    let title = name_idx.lookup(name).and_then(|c| c.specific).unwrap_or_else(|| format!("Antigravity {}", short_id(name)));
    if title.contains(NAMER_TAG) { continue; }
    let st = best_status(&subs, ago);
    rooms.push(OfficeRoom::make(format!("agy:{}", short_id(name)), title, "orca".into(), "orca", st, sanitize_home(&brain.to_string_lossy(), home), ago, subs, edges));
  }
  rooms
}

fn build_orca_name_index(ctx: &Context, root: &Path, parsed: Option<&JsonValue>) -> OrcaNameIndex {
  let mut idx = OrcaNameIndex::default();
  if let Some(v) = parsed { index_json(&mut idx, v, 0, 5); }
  if !root.is_dir() { return idx; }
  let (mut jsons, mut dbs) = (Vec::new(), Vec::new());
  collect_orca_files(root, 0, &mut jsons, &mut dbs);
  jsons.sort_by(|a, b| b.1.cmp(&a.1));
  for (p, _) in jsons.into_iter().take(20) {
    if let Some(raw) = read_limited(&p, 524_288) {
      if let Ok(v) = JsonValue::parse(raw.trim()) { index_json(&mut idx, &v, 0, 5); }
    }
  }
  dbs.sort_by(|a, b| b.1.cmp(&a.1));
  for (db, _) in dbs.into_iter().take(4) { index_sqlite(ctx, &db, &mut idx); }
  idx
}

fn collect_orca_files(dir: &Path, depth: u8, jsons: &mut Vec<(PathBuf, i64)>, dbs: &mut Vec<(PathBuf, i64)>) {
  let Ok(entries) = fs::read_dir(dir) else { return };
  for e in entries.flatten() {
    let p = e.path();
    let Some(f) = p.file_name().and_then(|n| n.to_str()) else { continue };
    if p.is_dir() {
      if depth < 1 && !matches!(f, "agy-sessions" | "Cache" | "GPUCache" | "Code Cache" | "Local Storage" | "Session Storage" | "IndexedDB" | "blob_storage" | "DawnCache" | "Crashpad" | "logs" | "Partitions" | "Dictionaries") {
        collect_orca_files(&p, depth + 1, jsons, dbs);
      }
      continue;
    }
    if !p.is_file() { continue; }
    let ext = p.extension().and_then(|x| x.to_str()).unwrap_or("").to_ascii_lowercase();
    let m = file_mtime(&p);
    if ext == "json" { jsons.push((p, m)); }
    else if matches!(ext.as_str(), "db" | "sqlite" | "sqlite3") { dbs.push((p, m)); }
  }
}

fn index_sqlite(ctx: &Context, db_path: &Path, idx: &mut OrcaNameIndex) {
  let Some(db) = db_path.to_str() else { return };
  let Ok(tables) = ctx.run_cmd_readonly("sqlite3", &["-readonly", db, "SELECT name FROM sqlite_master WHERE type='table';"]) else { return };
  let mut q = 0usize;
  for raw in tables.lines() {
    let t = raw.trim();
    let safe = !t.is_empty() && t.len() <= 64 && t.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-');
    if !safe || !contains_any(&t.to_ascii_lowercase(), &["agent", "worker", "dispatch", "session", "task", "subagent", "swarm", "worktree", "terminal", "conv", "pane", "run"]) { continue; }
    let sql = format!("SELECT * FROM \"{}\" ORDER BY rowid DESC LIMIT 64;", t);
    if let Ok(out) = ctx.run_cmd_readonly("sqlite3", &["-readonly", "-json", db, &sql]) {
      if let Ok(v) = JsonValue::parse(out.trim()) { index_json(idx, &v, 0, 6); }
    }
    q += 1;
    if q >= 6 { break; }
  }
}

fn index_json(idx: &mut OrcaNameIndex, val: &JsonValue, depth: u8, prio: u8) {
  if depth > 4 { return; }
  if let Some(arr) = val.as_array() {
    for item in arr.iter().take(128) { index_json(idx, item, depth + 1, prio); }
    return;
  }
  let cand = extract_cand(val, prio, 0);
  if !cand.is_empty() {
    for k in ID_KEYS {
      if let Some(id) = val.get_str(k).filter(|s| !s.trim().is_empty()) { idx.register(id, cand.clone()); }
    }
  }
  for k in INDEX_KEYS {
    if let Some(ch) = val.get(k) { index_json(idx, ch, depth + 1, prio); }
  }
}

fn extract_cand(val: &JsonValue, prio: u8, depth: u8) -> NameCand {
  let mut out = NameCand::default();
  for k in SPECIFIC_NAME_KEYS {
    if let Some(c) = val.get_str(k).and_then(clean_display_name) { out.specific = Some(c); out.priority = prio; break; }
  }
  for k in ROLE_KEYS {
    if let Some(r) = val.get_str(k).and_then(clean_role_token) {
      out.role = Some(r);
      if out.priority == 0 { out.priority = prio; }
      break;
    }
  }
  if depth < 3 && (out.specific.is_none() || out.role.is_none()) {
    for k in NESTED_KEYS {
      if let Some(n) = val.get(k) {
        out.merge(extract_cand(n, prio, depth + 1));
        if out.specific.is_some() && out.role.is_some() { break; }
      }
    }
  }
  out
}

fn build_orca_room(
  item: &JsonValue, home: &str, now_sec: i64, agy_dirs: &[(PathBuf, i64)],
  matched: &mut HashSet<String>, name_idx: &mut OrcaNameIndex,
) -> Option<OfficeRoom> {
  let sid = item.get_str("orcaSessionId").or_else(|| item.get_str("paneKey")).unwrap_or("unknown");
  let repo = item.get_str("repo").filter(|s| !s.is_empty()).unwrap_or("workspace");
  let title = item.get_str("title").filter(|s| !s.is_empty()).unwrap_or(repo);
  let last_msg = item.get_str("lastAssistantMessage").unwrap_or("");
  if title.contains(NAMER_TAG) || last_msg.contains(NAMER_TAG) { return None; }
  let raw_ws = item.get_str("worktreeId").and_then(|w| w.rsplit("::").next()).filter(|s| s.starts_with('/')).or_else(|| item.get_str("workspace")).unwrap_or(repo);
  let ms = item.get_i64("updatedAt").unwrap_or(0);
  let mut ago = if ms > 0 { (now_sec - (ms / 1_000)).max(0) } else { IDLE_SECS + 1 };
  let state = item.get_str("state").unwrap_or("");
  let main_state = item.get_str("mainAgentState").unwrap_or(state);
  let (mut agents, mut edges) = (Vec::new(), Vec::new());
  if let Some(agy_path) = match_agy_dir(item.get_str("paneKey").unwrap_or(""), agy_dirs) {
    if let Some(n) = agy_path.file_name().and_then(|x| x.to_str()) { matched.insert(n.to_string()); }
    let (subs, e) = scan_agy_brain(&agy_path.join("brain"), now_sec, name_idx);
    if let Some(min_ago) = subs.iter().filter_map(sub_freshness).min() { ago = ago.min(min_ago); }
    agents.extend(subs);
    edges.extend(e);
  }
  let status = classify_status(state, main_state, ago);
  let act = { let l = first_line(last_msg); if l.is_empty() { default_act(status) } else { l } };
  let tool = item.get_str("lastToolName").or_else(|| item.get_str("currentTool")).or_else(|| item.get_str("tool")).map(clean_tool).unwrap_or_default();
  let ak = infer_action_kind(status, &tool, &act, "lead").to_string();
  let name = SPECIFIC_NAME_KEYS[..9].iter().find_map(|k| item.get_str(k).and_then(clean_display_name).filter(|s| has_cjk(s)))
    .unwrap_or_else(|| semantic_zh_title(false, "orca", "lead", &ak, &tool, &act, title));
  agents.insert(0, AgentSeat::make(format!("orca:{}:main", short_id(sid)), sid, name, "lead".into(), status, act, false, ak, tool, ago, trunc(&format!("{} {}", repo, title), 80)));
  let st = best_status(&agents, ago);
  Some(OfficeRoom::make(format!("orca:{}", short_id(sid)), title.into(), repo.into(), "orca", st, sanitize_home(raw_ws, home), ago, agents, edges))
}

fn match_agy_dir(pane_key: &str, dirs: &[(PathBuf, i64)]) -> Option<PathBuf> {
  let hex: String = pane_key.rsplit(':').next().unwrap_or(pane_key).chars().filter(|c| c.is_ascii_hexdigit()).map(|c| c.to_ascii_lowercase()).collect();
  if hex.len() < 24 { return None; }
  for (p, _) in dirs {
    let Some(n) = p.file_name().and_then(|x| x.to_str()) else { continue };
    let low = n.to_ascii_lowercase();
    if low == hex || (hex.len() == 32 && low.len() == 32 && low[..12] == hex[..12] && low[20..] == hex[20..]) { return Some(p.clone()); }
  }
  None
}

fn scan_agy_brain(brain: &Path, now_sec: i64, name_idx: &mut OrcaNameIndex) -> (Vec<AgentSeat>, Vec<RawEdge>) {
  let dirs: Vec<(PathBuf, i64)> = list_subdirs_by_mtime(brain).into_iter().take(12).collect();
  let edges = collect_brain_links(&dirs, now_sec, name_idx);
  let mut convs = Vec::new();
  for (dir, _) in &dirs {
    let Some(t) = find_agy_transcript(dir) else { continue };
    let ago = (now_sec - file_mtime(&t)).max(0);
    if ago > IDLE_SECS * 12 { continue; }
    let cid = dir.file_name().and_then(|n| n.to_str()).unwrap_or("sub");
    let (head, tail) = (read_head(&t, 16_384), read_tail(&t, 24_576));
    if head.contains(NAMER_TAG) || tail.contains(NAMER_TAG) { continue; }
    let (role, custom, act, tool, hint) = parse_agy_transcript(&head, &tail, cid, name_idx);
    let status = classify_status("", "", ago);
    let ak = infer_action_kind(status, &tool, &act, &role).to_string();
    let name = custom.filter(|n| has_cjk(n)).unwrap_or_else(|| semantic_zh_title(true, "orca", &role, &ak, &tool, &act, &hint));
    convs.push((ago, AgentSeat::make(format!("agy:{}", short_id(cid)), cid, name, role, status, act, true, ak, tool, ago, hint)));
  }
  convs.sort_by_key(|(ago, _)| *ago);
  (convs.into_iter().take(MAX_AGENTS - 1).map(|(_, s)| s).collect(), edges)
}

fn find_agy_transcript(dir: &Path) -> Option<PathBuf> {
  let logs = dir.join(".system_generated/logs");
  ["transcript.jsonl", "transcript_full.jsonl"].iter().map(|f| logs.join(f)).find(|p| p.is_file())
}

fn collect_brain_links(dirs: &[(PathBuf, i64)], now_sec: i64, name_idx: &mut OrcaNameIndex) -> Vec<RawEdge> {
  let mut edges = Vec::new();
  for (dir, _) in dirs {
    let cid = dir.file_name().and_then(|n| n.to_str()).unwrap_or("");
    for meta in [dir.clone(), dir.join(".system_generated")] {
      for (p, _) in list_files_ext(&meta, "json").into_iter().take(6) {
        if let Some(raw) = read_limited(&p, 65_536) {
          if raw.contains(NAMER_TAG) { continue; }
          if let Ok(v) = JsonValue::parse(raw.trim()) {
            let c = extract_cand(&v, 5, 0);
            if !cid.is_empty() && !c.is_empty() { name_idx.register(cid, c); }
            index_json(name_idx, &v, 0, 5);
          }
        }
      }
    }
    if let Some(t) = find_agy_transcript(dir) {
      let ago = (now_sec - file_mtime(&t)).max(0);
      let (head, tail) = (read_head(&t, 16_384), read_tail(&t, 49_152));
      if head.contains(NAMER_TAG) || tail.contains(NAMER_TAG) { continue; }
      extract_spawn_links(&head, cid, ago, name_idx, &mut edges);
      extract_spawn_links(&tail, cid, ago, name_idx, &mut edges);
    }
  }
  edges
}

fn extract_spawn_links(text: &str, cid: &str, ago: i64, name_idx: &mut OrcaNameIndex, edges: &mut Vec<RawEdge>) {
  let mut pending: Vec<(NameCand, String)> = Vec::new();
  for line in text.lines() {
    let tr = line.trim();
    if !tr.starts_with('{') { continue; }
    let Ok(val) = JsonValue::parse(tr) else { continue };
    for arr in [
      val.get("tool_calls").and_then(JsonValue::as_array),
      val.get("message").and_then(|m| m.get("content")).and_then(JsonValue::as_array),
      val.get("content").and_then(JsonValue::as_array),
    ].into_iter().flatten() {
      for call in arr { handle_agy_call(call, cid, ago, &mut pending, name_idx, edges); }
    }
    let line_cand = extract_cand(&val, 4, 0);
    let mut ids = Vec::new();
    for k in &ID_KEYS[..12] {
      if let Some(id) = val.get_str(k).filter(|s| looks_like_id(s)) { ids.push(id.to_string()); }
      else if let Some(id) = extract_str_field(tr, k).filter(|s| looks_like_id(s)) { ids.push(id); }
    }
    if !ids.is_empty() {
      if !line_cand.is_empty() { for id in &ids { name_idx.register(id, line_cand.clone()); } }
      if let Some((sc, lbl)) = pending.pop() {
        for id in &ids {
          if !sc.is_empty() { name_idx.register(id, sc.clone()); }
          if !cid.is_empty() && id != cid {
            edges.push(RawEdge { from_raw: cid.into(), to_raw: id.clone(), kind: "dispatch", label: lbl.clone(), age_sec: ago });
          }
        }
      }
    }
  }
}

fn handle_agy_call(
  call: &JsonValue, cid: &str, ago: i64, pending: &mut Vec<(NameCand, String)>,
  name_idx: &mut OrcaNameIndex, edges: &mut Vec<RawEdge>,
) {
  let raw = call.get_str("name").or_else(|| call.get("function").and_then(|f| f.get_str("name"))).unwrap_or("");
  let tn = clean_tool(raw).to_ascii_lowercase();
  if tn.is_empty() { return; }
  let args = call.get("args").or_else(|| call.get("arguments")).or_else(|| call.get("input")).or_else(|| call.get("params")).unwrap_or(call);

  if matches!(tn.as_str(), "invoke_subagent" | "swarm" | "agent" | "task" | "dispatch" | "spawn_worker" | "spawn_agent" | "create_worker")
    || contains_any(&tn, &["subagent", "dispatch", "worker"])
  {
    let cand = extract_cand(args, 4, 0);
    let lbl = extract_edge_label(args, "Dispatch subagent");
    let mut reg = false;
    for k in ID_KEYS {
      if let Some(id) = args.get_str(k).filter(|s| looks_like_id(s)) {
        if !cand.is_empty() { name_idx.register(id, cand.clone()); }
        if !cid.is_empty() && id != cid {
          edges.push(RawEdge { from_raw: cid.into(), to_raw: id.into(), kind: "dispatch", label: lbl.clone(), age_sec: ago });
        }
        reg = true;
      }
    }
    if !reg && (!cand.is_empty() || !lbl.is_empty()) {
      if pending.len() >= 8 { pending.remove(0); }
      pending.push((cand, lbl));
    }
    return;
  }
  if (matches!(tn.as_str(), "send_message" | "reply" | "notify" | "ask" | "report" | "worker_done") || tn.contains("message")) && !cid.is_empty() {
    let to = ["Recipient", "recipient", "to", "target", "targetConversationId", "conversationId", "workerId", "agentId"]
      .iter().find_map(|k| args.get_str(k).filter(|s| !s.trim().is_empty()));
    if let Some(to_raw) = to {
      let lbl = extract_edge_label(args, "Agent message");
      let low = lbl.to_ascii_lowercase();
      let kind = if tn.contains("done") || tn == "report" || contains_any(&low, &["done", "complete", "passed", "verified", "report", "已完成", "完成", "通过", "汇报"]) { "report" }
        else if contains_any(&low, &["review", "audit", "qa", "审查", "审计"]) { "review" }
        else { "message" };
      edges.push(RawEdge { from_raw: cid.into(), to_raw: to_raw.into(), kind, label: lbl, age_sec: ago });
    }
  }
}

fn extract_edge_label(args: &JsonValue, fallback: &str) -> String {
  for k in ["summary", "description", "taskTitle", "task_title", "title", "Message", "message", "prompt", "task", "content", "text"] {
    if let Some(t) = args.get_str(k).map(first_line).filter(|s| !s.is_empty()) {
      let clean = t.trim_matches(|c: char| matches!(c, '"' | '\'' | '`' | ' ')).trim();
      if !clean.is_empty() { return trunc(clean, 28); }
    }
  }
  fallback.to_string()
}

fn parse_agy_transcript(head: &str, tail: &str, cid: &str, name_idx: &OrcaNameIndex) -> (String, Option<String>, String, String, String) {
  let mut best = name_idx.lookup(cid).unwrap_or_default();
  let mut hint = String::new();
  for line in head.lines() {
    let tr = line.trim();
    if !tr.starts_with('{') { continue; }
    let Ok(val) = JsonValue::parse(tr) else { continue };
    best.merge(extract_cand(&val, 3, 0));
    for f in ["content", "prompt", "systemPrompt", "system_prompt", "text"] {
      if let Some(txt) = val.get_str(f) {
        if let Some(h) = extract_prompt_hint(txt) { best.merge(h); }
        if hint.is_empty() { let s = extract_ctx_snippet(txt); if !s.is_empty() { hint = s; } }
      }
    }
  }
  if best.role.is_none() { if let Some(h) = extract_prompt_hint(head) { best.merge(h); } }
  if let Some(r) = detect_role_hint(head) { best.merge(NameCand { specific: None, role: Some(r), priority: 1 }); }

  let (mut act, mut tool) = (String::new(), String::new());
  for line in tail.lines().rev() {
    let tr = line.trim();
    if !tr.starts_with('{') { continue; }
    let Ok(val) = JsonValue::parse(tr) else { continue };
    if tool.is_empty() { if let Some(t) = extract_tool(&val) { tool = t; } }
    if act.is_empty() {
      if let Some(t) = val.get_str("thinking").map(first_line).filter(|s| !s.is_empty()) { act = t; }
      else if let Some(c) = val.get_str("content").map(first_line).filter(|s| !s.is_empty()) { act = c; }
      else if !tool.is_empty() { act = format!("Tool: {}", tool); }
    }
    if !act.is_empty() && !tool.is_empty() { break; }
  }
  if act.is_empty() { act = "Processing subagent task".into(); }
  if hint.is_empty() { hint = extract_ctx_snippet(tail); }
  (best.role.unwrap_or_else(|| "subagent".into()), best.specific, act, tool, hint)
}

fn extract_ctx_snippet(raw: &str) -> String {
  let (mut parts, mut in_yaml) = (Vec::new(), false);
  for line in raw.lines().take(60) {
    let t = line.trim();
    if t == "---" { in_yaml = !in_yaml; continue; }
    if in_yaml || t.is_empty() || t.contains("SKILL.md") || t.contains("Available skills") || t.contains("<SYSTEM_MESSAGE>") { continue; }
    let c = t.trim_start_matches(['#', '-', '*', '>']).trim();
    if c.len() >= 4 {
      parts.push(trunc(c, 44));
      if parts.len() >= 2 { break; }
    }
  }
  trunc(&parts.join(" | "), 88)
}

fn extract_tool(val: &JsonValue) -> Option<String> {
  if let Some(calls) = val.get("tool_calls").and_then(JsonValue::as_array) {
    for c in calls.iter().rev() {
      if let Some(n) = c.get_str("name").or_else(|| c.get("function").and_then(|f| f.get_str("name"))) {
        let cl = clean_tool(n);
        if !cl.is_empty() { return Some(cl); }
      }
    }
  }
  for arr in [val.get("message").and_then(|m| m.get("content")).and_then(JsonValue::as_array), val.get("content").and_then(JsonValue::as_array)].into_iter().flatten() {
    for b in arr.iter().rev() {
      if let Some(n) = b.get_str("name") { let cl = clean_tool(n); if !cl.is_empty() { return Some(cl); } }
    }
  }
  for k in ["tool_name", "toolName"] {
    if let Some(n) = val.get_str(k) { let cl = clean_tool(n); if !cl.is_empty() { return Some(cl); } }
  }
  None
}

fn clean_tool(raw: &str) -> String {
  let t = raw.trim();
  if t.is_empty() { return String::new(); }
  let b = t.rsplit(':').next().unwrap_or(t);
  trunc(b.strip_prefix("functions.").unwrap_or(b).trim(), 24)
}

fn extract_prompt_hint(raw: &str) -> Option<NameCand> {
  let mut in_yaml = false;
  for line in raw.lines().take(90) {
    let t = line.trim();
    if t == "---" { in_yaml = !in_yaml; continue; }
    if in_yaml || t.contains("SKILL.md") || t.contains("Available skills") { continue; }
    let tr = t.trim_start_matches(['#', '-', '*', '>']).trim();
    let low = tr.to_ascii_lowercase();
    for (p, is_role) in [("worker name:", false), ("roster name:", false), ("agent name:", false), ("display name:", false), ("role:", true), ("your role:", true)] {
      if low.starts_with(p) {
        let v = tr[p.len()..].trim();
        if is_role {
          if let Some(r) = clean_role_token(v) { return Some(NameCand { specific: clean_display_name(v), role: Some(r), priority: 2 }); }
        } else if let Some(c) = clean_display_name(v) {
          return Some(NameCand { specific: Some(c), role: None, priority: 2 });
        }
      }
    }
  }
  None
}

fn id_lookup_keys(raw_id: &str) -> Vec<String> {
  let mut keys = Vec::new();
  let tr = raw_id.trim();
  if tr.len() < 4 { return keys; }
  let low = tr.to_ascii_lowercase();
  keys.push(low.clone());
  if let Some(seg) = low.rsplit([':', '/']).next().filter(|s| s.len() >= 6 && *s != low.as_str()) { keys.push(seg.into()); }
  let al: String = low.chars().filter(|c| c.is_ascii_alphanumeric()).collect();
  if al.len() >= 8 {
    if al != low { keys.push(al.clone()); }
    let s8: String = al.chars().take(8).collect();
    if s8.len() == 8 { keys.push(format!("s:{}", s8)); }
    let t8 = tail_short_id(&al);
    if t8.len() == 8 { keys.push(format!("t:{}", t8)); }
  }
  keys
}

fn looks_like_id(raw: &str) -> bool {
  let t = raw.trim();
  t.len() >= 6 && t.len() <= 96 && !t.contains(' ') && t.chars().filter(|c| c.is_ascii_alphanumeric()).count() >= 6
}

fn clean_role_token(raw: &str) -> Option<String> {
  let l = raw.lines().map(str::trim).find(|x| !x.is_empty())?;
  let s = l.trim_matches(|c: char| matches!(c, '"' | '\'' | '`' | '*' | '#' | '[' | ']' | '(' | ')' | ',' | ';')).trim();
  if !(2..=32).contains(&s.len()) || s.contains('/') || s.starts_with('{') { return None; }
  Some(s.to_ascii_lowercase())
}

fn clean_display_name(raw: &str) -> Option<String> {
  let l = raw.lines().map(str::trim).find(|x| !x.is_empty())?;
  let s = l.trim_matches(|c: char| matches!(c, '"' | '\'' | '`' | '*' | '#' | '[' | ']' | '(' | ')' | ',' | ';')).trim();
  let c: String = s.split_whitespace().collect::<Vec<_>>().join(" ");
  if !(2..=48).contains(&c.len()) { return None; }
  if ["{", "[", "<", "http://", "https://", "~/", "/Users/", "/private/"].iter().any(|p| c.starts_with(p)) { return None; }
  if is_generic_name(&c) || is_kebab_slug(&c) { return None; }
  Some(c)
}

fn is_kebab_slug(s: &str) -> bool {
  s.contains('-') && s.is_ascii() && !s.contains(' ') && s.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-' || c == '_')
}

fn is_generic_name(raw: &str) -> bool {
  let low = raw.trim().to_ascii_lowercase();
  if matches!(low.as_str(),
    "subagent" | "agent" | "worker" | "self" | "default" | "unknown" | "assistant" | "user" | "system" | "model"
      | "lead" | "main" | "session" | "task" | "none" | "null" | "undefined" | "helper" | "orca" | "agy" | "antigravity"
      | "antigravity lead" | "claude code" | "codex cli" | "codex agent" | "orca agent" | "lead coordinator"
  ) { return true; }
  for p in ["subagent ", "agent-", "agent "] {
    if let Some(rest) = low.strip_prefix(p).map(str::trim) {
      if !rest.is_empty() && rest.chars().all(|c| c.is_ascii_hexdigit() || c == '-' || c == '_') { return true; }
    }
  }
  low.len() >= 8 && low.chars().all(|c| c.is_ascii_hexdigit() || c == '-' || c == '_')
}

fn has_cjk(s: &str) -> bool { s.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)) }

fn semantic_zh_title(is_sub: bool, source: &str, role: &str, ak: &str, tool: &str, act: &str, hint: &str) -> String {
  if !is_sub { return match source { "claude" => "Claude 主管", "codex" => "Codex 开发", _ => "项目总控" }.into(); }
  let bag = format!("{} {} {} {}", role, tool, act, hint).to_ascii_lowercase();
  if role == "canvas-dev" { return if bag.contains("canvas/") { "画布工程师" } else { "前端设计师" }.into(); }
  if role == "native-dev" { return if bag.contains("main.rs") || bag.contains("rust") { "后端开发" } else { "原生开发" }.into(); }
  for (keys, title) in [
    (&["smartdesktop-qa", "playwright", "vitest", "swift test", "e2e", "测试", "验收"][..], "测试工程师"),
    (&["smartdesktop-designer", "liquid glass", "design spec", "视觉", "设计师", "figma"][..], "UI 设计师"),
    (&["smartdesktop-architect", "schema", "adr", "架构", "契约"][..], "系统架构师"),
    (&["smartdesktop-infra", "ci/cd", "github", "lint", "基建", "打包", "script"][..], "基建工程师"),
    (&["smartdesktop-canvas", "canvas/"][..], "画布工程师"),
    (&["widget.html", ".tsx", ".css", "react", "svg", "html", "前端", "画布"][..], "前端设计师"),
    (&["main.rs", ".rs", "cargo", "rustc", "rust", "collector", "sqlite", "后端", "plugin"][..], "后端开发"),
    (&["smartdesktop-native", ".swift", "appkit", "macos/"][..], "原生开发"),
    (&["review", "audit", "审查", "审计"][..], "代码审查员"),
    (&["research", "grep", "search", "调研", "研究"][..], "代码研究员"),
    (&["readme", "markdown", "文档"][..], "文档工程师"),
  ] {
    if role == "qa" && title == "测试工程师" { return title.into(); }
    if role == "designer" && title == "UI 设计师" { return title.into(); }
    if role == "architect" && title == "系统架构师" { return title.into(); }
    if role == "infra-dev" && title == "基建工程师" { return title.into(); }
    if contains_any(&bag, keys) { return title.into(); }
  }
  match ak {
    "testing" => "测试工程师", "reviewing" => "代码审查员", "reading" => "代码研究员",
    "planning" => "方案规划师", "messaging" => "协作专员", "coding" => "全栈开发", _ => "任务专员",
  }.into()
}

fn scan_claude(home: &str, now_sec: i64) -> Vec<OfficeRoom> {
  let mut rooms = Vec::new();
  for (proj, pmtime) in list_subdirs_by_mtime(&PathBuf::from(home).join(".claude/projects")).into_iter().take(12) {
    if (now_sec - pmtime).max(0) > CLAUDE_MAX_AGE { continue; }
    let mut sessions = list_files_ext(&proj, "jsonl");
    sessions.sort_by(|a, b| b.1.cmp(&a.1));
    for (path, mtime) in sessions.into_iter().take(3) {
      let ago = (now_sec - mtime).max(0);
      if ago > CLAUDE_MAX_AGE { continue; }
      let stem = path.file_stem().and_then(|s| s.to_str()).unwrap_or("session");
      let tail = read_tail(&path, 12_288);
      if tail.contains(NAMER_TAG) { continue; }
      let (slug, cwd, branch, act, tool) = parse_claude_tail(&tail);
      let ws = if !cwd.is_empty() { sanitize_home(&cwd, home) } else { proj.file_name().and_then(|n| n.to_str()).unwrap_or("claude").into() };
      let repo = Path::new(&ws).file_name().and_then(|n| n.to_str()).unwrap_or("claude").to_string();
      let title = if !slug.is_empty() { slug } else if !branch.is_empty() { format!("{} ({})", repo, branch) } else { format!("Claude {}", repo) };
      let st = classify_status("", "", ago);
      let ak = infer_action_kind(st, &tool, &act, "lead").to_string();
      let mut agents = vec![AgentSeat::make(
        format!("claude:{}:main", short_id(stem)), stem,
        semantic_zh_title(false, "claude", "lead", &ak, &tool, &act, &title),
        "lead".into(), st, act, false, ak, tool, ago, trunc(&format!("{} {}", repo, title), 80),
      )];
      let mut subs = list_files_ext(&proj.join(stem).join("subagents"), "jsonl");
      subs.sort_by(|a, b| b.1.cmp(&a.1));
      for (sp, sm) in subs.into_iter().take(MAX_AGENTS - 1) {
        let sname = sp.file_stem().and_then(|s| s.to_str()).unwrap_or("");
        if !sname.starts_with("agent-") { continue; }
        let sago = (now_sec - sm).max(0);
        let stail = read_tail(&sp, 12_288);
        if stail.contains(NAMER_TAG) { continue; }
        let (_, _, _, sact, stool) = parse_claude_tail(&stail);
        let role = detect_role_hint(&stail).unwrap_or_else(|| "subagent".into());
        let sst = classify_status("", "", sago);
        let sak = infer_action_kind(sst, &stool, &sact, &role).to_string();
        let shint = extract_ctx_snippet(&stail);
        agents.push(AgentSeat::make(
          format!("claude:{}", short_id(sname)), sname,
          semantic_zh_title(true, "claude", &role, &sak, &stool, &sact, &shint),
          role, sst, sact, true, sak, stool, sago, shint,
        ));
      }
      let rst = best_status(&agents, ago);
      rooms.push(OfficeRoom::make(format!("claude:{}", short_id(stem)), title, repo, "claude", rst, ws, ago, agents, Vec::new()));
    }
  }
  rooms
}

fn parse_claude_tail(tail: &str) -> (String, String, String, String, String) {
  let (mut slug, mut cwd, mut branch, mut act, mut tool) = (String::new(), String::new(), String::new(), String::new(), String::new());
  for line in tail.lines().rev() {
    let tr = line.trim();
    if !tr.starts_with('{') { continue; }
    let Ok(v) = JsonValue::parse(tr) else { continue };
    if slug.is_empty() { if let Some(s) = v.get_str("slug").filter(|s| !s.is_empty()) { slug = s.into(); } }
    if cwd.is_empty() { if let Some(c) = v.get_str("cwd").filter(|s| !s.is_empty()) { cwd = c.into(); } }
    if branch.is_empty() { if let Some(b) = v.get_str("gitBranch").filter(|s| !s.is_empty()) { branch = b.into(); } }
    if tool.is_empty() { if let Some(t) = extract_tool(&v) { tool = t; } }
    if act.is_empty() {
      if let Some(c) = v.get("message").and_then(|m| m.get("content")) {
        if let Some(t) = c.as_str().map(first_line).filter(|s| !s.is_empty()) { act = t; }
        else if let Some(arr) = c.as_array() {
          for b in arr.iter().rev() {
            if let Some(t) = b.get_str("text").map(first_line).filter(|s| !s.is_empty()) { act = t; break; }
            if let Some(n) = b.get_str("name") { act = format!("Tool: {}", clean_tool(n)); break; }
          }
        }
      }
      if act.is_empty() { if let Some(t) = v.get_str("content").map(first_line).filter(|s| !s.is_empty()) { act = t; } }
    }
    if !slug.is_empty() && !cwd.is_empty() && !act.is_empty() && !tool.is_empty() { break; }
  }
  if act.is_empty() { act = if !tool.is_empty() { format!("Tool: {}", tool) } else { "Claude session active".into() }; }
  (slug, cwd, branch, act, tool)
}

fn scan_codex(home: &str, now_sec: i64) -> Vec<OfficeRoom> {
  let mut files = Vec::new();
  for day in collect_codex_days(&PathBuf::from(home).join(".codex/sessions"), 3) {
    for (p, m) in list_files_ext(&day, "jsonl") {
      if p.file_name().and_then(|n| n.to_str()).unwrap_or("").starts_with("rollout-") { files.push((p, m)); }
    }
  }
  files.sort_by(|a, b| b.1.cmp(&a.1));
  files.truncate(6);
  let mut rooms = Vec::new();
  for (p, mtime) in files {
    let ago = (now_sec - mtime).max(0);
    let (head, tail) = (read_head(&p, 4_096), read_tail(&p, 8_192));
    if head.contains(NAMER_TAG) || tail.contains(NAMER_TAG) { continue; }
    let stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or("codex");
    let sid = extract_str_field(&head, "id").or_else(|| extract_str_field(&head, "session_id")).map(|s| tail_short_id(&s)).unwrap_or_else(|| tail_short_id(stem));
    let cwd = extract_str_field(&head, "cwd").or_else(|| extract_str_field(&head, "workdir")).unwrap_or_else(|| "~/.codex".into());
    let (act, done, tool) = parse_codex_tail(&tail);
    let ws = sanitize_home(&cwd, home);
    let repo = Path::new(&ws).file_name().and_then(|n| n.to_str()).filter(|s| !s.is_empty()).unwrap_or("codex").to_string();
    let st = if done && ago > 15 { if ago <= IDLE_SECS { "idle" } else { "done" } } else { classify_status("", "", ago) };
    let ak = infer_action_kind(st, &tool, &act, "coder").to_string();
    let title = format!("Codex · {}", repo);
    let seat = AgentSeat::make(
      format!("codex:{}:main", sid), &sid,
      semantic_zh_title(false, "codex", "coder", &ak, &tool, &act, &title),
      "coder".into(), st, act, false, ak, tool, ago, trunc(&format!("{} {}", repo, title), 80),
    );
    rooms.push(OfficeRoom::make(format!("codex:{}", sid), title, repo, "codex", st.into(), ws, ago, vec![seat], Vec::new()));
  }
  rooms
}

fn collect_codex_days(root: &Path, limit: usize) -> Vec<PathBuf> {
  let mut out = Vec::new();
  for y in sorted_subdirs_desc(root) {
    for m in sorted_subdirs_desc(&y) {
      for d in sorted_subdirs_desc(&m) {
        out.push(d);
        if out.len() >= limit { return out; }
      }
    }
  }
  out
}

fn parse_codex_tail(tail: &str) -> (String, bool, String) {
  let (mut act, mut done, mut tool) = (String::new(), false, String::new());
  for line in tail.lines().rev() {
    let tr = line.trim();
    if !tr.starts_with('{') { continue; }
    let Ok(v) = JsonValue::parse(tr) else { continue };
    if let Some(p) = v.get("payload") {
      let pt = p.get_str("type").unwrap_or("");
      if pt == "task_complete" { done = true; }
      if tool.is_empty() { if let Some(n) = p.get_str("name") { let c = clean_tool(n); if !c.is_empty() { tool = c; } } }
      if act.is_empty() {
        if let Some(m) = p.get_str("last_agent_message").or_else(|| p.get_str("message")).map(first_line).filter(|s| !s.is_empty()) { act = m; }
        else if let Some(n) = p.get_str("name") { act = format!("Tool: {}", clean_tool(n)); }
        else if !pt.is_empty() && pt != "token_count" { act = format!("Event: {}", pt.replace('_', " ")); }
      }
    }
    if !act.is_empty() && !tool.is_empty() { break; }
  }
  if act.is_empty() { act = "Codex session ready".into(); }
  (act, done, tool)
}

fn finalize_interactions(room: &mut OfficeRoom) {
  if room.agents.len() < 2 { room.interactions.clear(); room.raw_edges.clear(); return; }
  let valid: HashSet<String> = room.agents.iter().map(|a| a.id.clone()).collect();
  let lead_id = room.agents.iter().find(|a| !a.is_sub).unwrap_or(&room.agents[0]).id.clone();
  let mut key_map: HashMap<String, String> = HashMap::new();
  for s in &room.agents {
    key_map.insert(s.id.to_ascii_lowercase(), s.id.clone());
    for k in id_lookup_keys(&s.raw_id) { key_map.entry(k).or_insert_with(|| s.id.clone()); }
    key_map.entry(s.name.to_ascii_lowercase()).or_insert_with(|| s.id.clone());
    if s.role != "subagent" && s.role != "lead" { key_map.entry(s.role.to_ascii_lowercase()).or_insert_with(|| s.id.clone()); }
  }
  let resolve = |raw: &str| -> Option<String> {
    key_map.get(&raw.trim().to_ascii_lowercase()).cloned()
      .or_else(|| id_lookup_keys(raw).into_iter().find_map(|k| key_map.get(&k).cloned()))
  };
  for e in &room.raw_edges {
    let (f, t) = match (resolve(&e.from_raw), resolve(&e.to_raw)) {
      (Some(f), Some(t)) => (f, t), (None, Some(t)) => (lead_id.clone(), t),
      (Some(f), None) => (f, lead_id.clone()), (None, None) => continue,
    };
    if f != t && valid.contains(&f) && valid.contains(&t) {
      room.interactions.push(Interaction::new(f, t, e.kind, e.label.clone(), e.age_sec));
    }
  }
  room.raw_edges.clear();
  room.interactions.retain(|it| it.from_id != it.to_id && valid.contains(&it.from_id) && valid.contains(&it.to_id));
  let dev_id = room.agents.iter().find(|a| a.is_sub && (a.role.contains("dev") || a.role == "coder" || a.ak == "coding")).map(|a| a.id.clone());
  if room.interactions.is_empty() {
    for s in &room.agents {
      if s.id == lead_id { continue; }
      let it = if (s.role == "qa" || s.ak == "reviewing") && is_active(&s.status) {
        let tgt = dev_id.as_ref().filter(|d| *d != &s.id).cloned().unwrap_or_else(|| lead_id.clone());
        Interaction::new(&s.id, tgt, "review", compact_lbl(&s.act, &s.tool, "Reviewing changes"), s.age)
      } else if is_active(&s.status) {
        Interaction::new(&lead_id, &s.id, "dispatch", compact_lbl(&s.act, &s.tool, "Assigned task"), s.age)
      } else if s.status == "done" {
        Interaction::new(&s.id, &lead_id, "report", compact_lbl(&s.act, &s.tool, "Task completed"), s.age)
      } else {
        Interaction::new(&lead_id, &s.id, "message", compact_lbl(&s.act, &s.tool, "Standing by"), s.age)
      };
      room.interactions.push(it);
    }
  }
  room.interactions.sort_by_key(|it| it.age_sec);
  let mut seen = HashSet::new();
  room.interactions.retain(|it| seen.insert((it.from_id.clone(), it.to_id.clone(), it.kind.clone())));
  room.interactions.truncate(MAX_INTERACTIONS);
}

fn compact_lbl(act: &str, tool: &str, fb: &str) -> String {
  let t = act.trim();
  if !t.is_empty() && t != "Processing subagent task" && t != "Claude session active" { return trunc(t, 28); }
  if !tool.trim().is_empty() { return trunc(tool.trim(), 28); }
  fb.into()
}

fn infer_action_kind(status: &str, tool: &str, act: &str, role: &str) -> &'static str {
  if status == "done" { return "done"; }
  if status == "idle" { return "idle"; }
  let t = tool.to_ascii_lowercase();
  if !t.is_empty() {
    if matches!(t.as_str(), "agent" | "task") || contains_any(&t, &["send_message", "invoke_subagent", "swarm", "dispatch", "spawn_", "create_worker", "message"]) { return "messaging"; }
    for (keys, kind) in [
      (&["edit_file", "write_file", "replace", "patch", "apply_patch", "create_file", "edit", "write"][..], "coding"),
      (&["read_file", "grep", "find", "search", "list_dir", "view_file", "glob", "read", "inspect", "browser"][..], "reading"),
      (&["test", "vitest", "playwright", "pytest", "jest"][..], "testing"),
      (&["review", "audit", "lint", "diff"][..], "reviewing"),
      (&["plan", "think", "todo", "schedule"][..], "planning"),
    ] { if contains_any(&t, keys) { return kind; } }
  }
  let a = act.to_ascii_lowercase();
  for (keys, kind) in [
    (&["vitest", "swift test", "playwright", "pytest", "jest", "test", "qa", "e2e", "verify", "测试", "验收"][..], "testing"),
    (&["send_message", "invoke_subagent", "swarm", "dispatch", "coordinat", "delegat", "handoff", "派单", "协调"][..], "messaging"),
    (&["review", "audit", "check", "lint", "diff", "审查", "审计", "巡检"][..], "reviewing"),
    (&["edit", "write", "patch", "implement", "refactor", "fix", "compil", "build", "styl", "coding", "rustc", "开发", "编写"][..], "coding"),
    (&["read", "grep", "find", "search", "explor", "scan", "locat", "analyz", "读取", "搜索"][..], "reading"),
    (&["plan", "think", "design", "architect", "waiting on model", "规划", "设计", "思考"][..], "planning"),
  ] { if contains_any(&a, keys) { return kind; } }
  if status == "thinking" { return "planning"; }
  match role { "qa" => "testing", "lead" | "architect" | "designer" => "planning", _ => "coding" }
}

fn contains_any(haystack: &str, needles: &[&str]) -> bool { needles.iter().any(|k| haystack.contains(k)) }

fn extract_str_field(raw: &str, key: &str) -> Option<String> {
  let needle = format!("\"{}\":\"", key);
  let start = raw.find(&needle)? + needle.len();
  let (mut out, mut esc) = (String::new(), false);
  for ch in raw[start..].chars() {
    if esc { out.push(ch); esc = false; continue; }
    if ch == '\\' { esc = true; continue; }
    if ch == '"' { return if out.is_empty() { None } else { Some(out) }; }
    out.push(ch);
  }
  None
}

fn is_active(s: &str) -> bool { s == "working" || s == "thinking" }

fn classify_status(state: &str, main_state: &str, ago: i64) -> &'static str {
  let (s, m) = (state.to_ascii_lowercase(), main_state.to_ascii_lowercase());
  if matches!(s.as_str(), "running" | "working") || matches!(m.as_str(), "running" | "working") || ago <= WORKING_SECS { "working" }
  else if s == "waiting" || m == "waiting" || ago <= THINKING_SECS { "thinking" }
  else if s == "idle" || ago <= IDLE_SECS { "idle" }
  else { "done" }
}

fn status_rank(s: &str) -> u8 { match s { "working" => 0, "thinking" => 1, "idle" => 2, _ => 3 } }

fn best_status(agents: &[AgentSeat], ago: i64) -> String {
  agents.iter().min_by_key(|a| status_rank(&a.status)).map(|a| a.status.clone()).unwrap_or_else(|| classify_status("", "", ago).into())
}

fn sub_freshness(a: &AgentSeat) -> Option<i64> {
  match a.status.as_str() { "working" => Some(5), "thinking" => Some(60), _ => None }
}

fn detect_role_hint(text: &str) -> Option<String> {
  let low = text.to_ascii_lowercase();
  [
    ("smartdesktop-native-dev", "native-dev"), ("smartdesktop-canvas-dev", "canvas-dev"),
    ("smartdesktop-qa", "qa"), ("smartdesktop-architect", "architect"),
    ("smartdesktop-designer", "designer"), ("smartdesktop-infra-dev", "infra-dev"),
  ].iter().find(|(n, _)| low.contains(n)).map(|(_, r)| (*r).into())
}

fn default_act(s: &str) -> String {
  match s { "working" => "Actively running agent turn", "thinking" => "Waiting on model or tool response", "idle" => "Standing by at workstation", _ => "Session completed" }.into()
}

fn list_subdirs_by_mtime(dir: &Path) -> Vec<(PathBuf, i64)> {
  let Ok(es) = fs::read_dir(dir) else { return Vec::new() };
  let mut list: Vec<(PathBuf, i64)> = es.flatten().map(|e| e.path()).filter(|p| p.is_dir()).map(|p| { let m = file_mtime(&p); (p, m) }).collect();
  list.sort_by(|a, b| b.1.cmp(&a.1));
  list
}

fn sorted_subdirs_desc(dir: &Path) -> Vec<PathBuf> {
  let Ok(es) = fs::read_dir(dir) else { return Vec::new() };
  let mut dirs: Vec<PathBuf> = es.flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect();
  dirs.sort_by(|a, b| b.file_name().cmp(&a.file_name()));
  dirs
}

fn list_files_ext(dir: &Path, ext: &str) -> Vec<(PathBuf, i64)> {
  let Ok(es) = fs::read_dir(dir) else { return Vec::new() };
  es.flatten().map(|e| e.path()).filter(|p| p.is_file() && p.extension().and_then(|x| x.to_str()) == Some(ext)).map(|p| { let m = file_mtime(&p); (p, m) }).collect()
}

fn file_mtime(p: &Path) -> i64 {
  fs::metadata(p).and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs() as i64)
    .unwrap_or_else(|| SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0))
}

fn read_limited(p: &Path, max: u64) -> Option<String> {
  let len = fs::metadata(p).ok()?.len();
  if len == 0 || len > max { return None; }
  fs::read_to_string(p).ok()
}

fn read_head(p: &Path, max: usize) -> String {
  let Ok(mut f) = File::open(p) else { return String::new() };
  let mut buf = vec![0u8; max];
  let n = f.read(&mut buf).unwrap_or(0);
  buf.truncate(n);
  String::from_utf8_lossy(&buf).into_owned()
}

fn read_tail(p: &Path, max: u64) -> String {
  let Ok(mut f) = File::open(p) else { return String::new() };
  let len = f.metadata().map(|m| m.len()).unwrap_or(0);
  let n = len.min(max);
  if len > n { let _ = f.seek(SeekFrom::End(-(n as i64))); }
  let mut buf = Vec::with_capacity(n as usize);
  let _ = f.read_to_end(&mut buf);
  String::from_utf8_lossy(&buf).into_owned()
}

fn sanitize_home(p: &str, home: &str) -> String {
  if !home.is_empty() && p.starts_with(home) { format!("~{}", &p[home.len()..]) } else { p.into() }
}

fn short_id(raw: &str) -> String {
  let c: String = raw.chars().filter(|c| c.is_ascii_alphanumeric()).take(8).collect();
  if c.is_empty() { "session".into() } else { c }
}

fn tail_short_id(raw: &str) -> String {
  let a: Vec<char> = raw.chars().filter(|c| c.is_ascii_alphanumeric()).collect();
  let s: String = a[a.len().saturating_sub(8)..].iter().collect();
  if s.is_empty() { "session".into() } else { s }
}

fn first_line(raw: &str) -> String {
  for line in raw.lines() {
    let t = line.trim().trim_start_matches(['#', '-', '*', '>']).trim();
    if !t.is_empty() && !["Created At:", "Completed At:", "Command exited with code", "Command output:", "Showing lines ", "The tool's output", "The following is a <SYSTEM_MESSAGE>", "<SYSTEM_MESSAGE>", "<USER_REQUEST>", "</USER_REQUEST>"].iter().any(|p| t.starts_with(p)) {
      return t.into();
    }
  }
  String::new()
}

fn trunc(text: &str, max: usize) -> String {
  let mut it = text.chars();
  let col: String = it.by_ref().take(max).collect();
  if it.next().is_some() && max > 1 { format!("{}…", col.chars().take(max - 1).collect::<String>()) } else { col }
}

sd_plugin_sdk::run!(AgentOfficePlugin);
