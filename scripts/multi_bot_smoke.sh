#!/usr/bin/env bash
# ADR-0024 P4 — multi-Bot participant routing smoke test.
#
# TEST HARNESS ONLY. Runs a real host against a temp state dir and a temp
# HOME; the mock ACP agent under tests/agent is a test double and is never
# linked into monexus-host. The owner's ~/.monexus is never touched.
#
# Covers: two active Bot participants with independent AgentSessions in one
# Chat, explicit recipient routing and rejection of missing/wrong recipients,
# recipient-owned chat Task/Run boundaries, membership revocation of one Bot
# that leaves the other Chat usable and rejects stale Tasks, add_participant
# auto-routing (omitted target for the unique remaining participant and
# explicit target adding a new participant), and restart readability of Chat
# IDs, participants, sessions and routed transcripts.
#
# Usage:
#   bash scripts/multi_bot_smoke.sh
#   HOST_BIN=/path/to/host.exe bash scripts/multi_bot_smoke.sh
set -u -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pick_bin() {
  local candidate
  for candidate in "$@"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then printf '%s\n' "$candidate"; return 0; fi
  done
  return 1
}
HOST_BIN="${HOST_BIN:-$(pick_bin \
  "$ROOT/_build/native/release/build/monexus/host/host.exe" \
  "$ROOT/_build/native/debug/build/monexus/host/host.exe" || true)}"
MOCK_ACP="$ROOT/tests/agent/mock_acp_agent.mjs"
NODE_BIN="$(command -v node || true)"

PASSED=0
FAILED=0
pass() { PASSED=$((PASSED + 1)); printf 'PASS  %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL  %s\n' "$1"
  if [ -n "${2:-}" ]; then printf '%s\n' "--- output ---" "$2" "--------------"; fi
}

WORK="$(mktemp -d "${TMPDIR:-/tmp}/monexus-p4-smoke.XXXXXX")"
STATE="$WORK/state"
WS_ROOT="$WORK/ws"
mkdir -p "$WORK/home" "$STATE" "$WS_ROOT"
printf '# P4 multi-Bot smoke workspace\n' >"$WS_ROOT/AGENTS.md"
printf 'notes\n' >"$WS_ROOT/notes.txt"
export HOME="$WORK/home"

# ADR-0017 canonical IDs: `<prefix>_<26-char ULID>`.
SUFFIX="01J00000000000000000000000"
BOT_A_ID="bot_${SUFFIX%0}1"
BOT_B_ID="bot_${SUFFIX%0}2"
BOT_C_ID="bot_${SUFFIX%0}3"
AGENT_A_ID="agw_${SUFFIX%0}4"
AGENT_B_ID="agw_${SUFFIX%0}5"
CHAT_M_ID="cht_${SUFFIX%0}6"
CHAT_N_ID="cht_${SUFFIX%0}7"

HOST_PID=""
cleanup() {
  if [ -n "$HOST_PID" ]; then
    kill "$HOST_PID" 2>/dev/null || true
    wait "$HOST_PID" 2>/dev/null || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

rpc() { # method params-json
  "$HOST_BIN" rpc --state-dir "$STATE" --method "$1" --params "$2" 2>&1
}
pick() { # json jq path without the optional .result prefix
  printf '%s' "$1" | jq -r "(.result.$2 // .$2) // empty" 2>/dev/null
}
check() { # label jq filter json
  if printf '%s' "$3" | jq -e "(.result // .) | $2" >/dev/null 2>&1; then
    pass "$1"
  else
    fail "$1" "$3"
  fi
}
check_args() { # label jq filter json jq --arg args...
  local label="$1"
  local filter="$2"
  local json="$3"
  shift 3
  if printf '%s' "$json" | jq -e "$@" "(.result // .) | $filter" >/dev/null 2>&1; then
    pass "$label"
  else
    fail "$label" "$json"
  fi
}
contains() { # label needle output
  if printf '%s' "$3" | grep -q -- "$2"; then
    pass "$1"
  else
    fail "$1" "$3"
  fi
}

wait_reply_session() { # chat_id agent_session_id min_count label
  local chat="$1"
  local sid="$2"
  local min_count="$3"
  local label="$4"
  local msgs="" count="" last_sid=""
  for _ in $(seq 1 250); do
    msgs="$(rpc chat.messages "$(jq -cn --arg chat "$chat" \
      '{chat_id:$chat,after:"",limit:100}')")"
    count="$(printf '%s' "$msgs" | jq -r \
      '(.result // .) | [.messages[]? | select(.role == "assistant")] | length' \
      2>/dev/null)"
    if [ "${count:-0}" -ge "$min_count" ]; then
      last_sid="$(printf '%s' "$msgs" | jq -r \
        '(.result // .) | [.messages[]? | select(.role == "assistant")][-1].agent_session_id // empty' \
        2>/dev/null)"
      if [ "$last_sid" = "$sid" ]; then
        pass "$label"
        return 0
      fi
    fi
    sleep 0.1
  done
  fail "$label" "$msgs"
  return 1
}

start_host() {
  "$HOST_BIN" serve --state-dir "$STATE" >"$STATE/.log" 2>&1 &
  HOST_PID=$!
  for _ in $(seq 1 100); do
    "$HOST_BIN" status --state-dir "$STATE" >/dev/null 2>&1 && return 0
    kill -0 "$HOST_PID" 2>/dev/null || { cat "$STATE/.log" >&2; exit 2; }
    sleep 0.1
  done
  cat "$STATE/.log" >&2
  exit 2
}
stop_host() {
  if [ -n "$HOST_PID" ]; then
    kill "$HOST_PID" 2>/dev/null || true
    wait "$HOST_PID" 2>/dev/null || true
    HOST_PID=""
  fi
}

if [ -z "$HOST_BIN" ] || [ ! -x "$HOST_BIN" ]; then
  printf 'host binary missing: %s\nrun: moon build --target native --release\n' "$HOST_BIN" >&2
  exit 2
fi
if [ -z "$NODE_BIN" ]; then
  printf 'node is required for the mock ACP agent\n' >&2
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  printf 'jq is required for this smoke test\n' >&2
  exit 2
fi

printf '== P4 smoke: multi-Bot participants -> explicit recipient -> revoke -> add_participant route -> restart ==\n'
start_host

WS="$(rpc workspace.open "$(jq -cn --arg root "$WS_ROOT" \
  '{target:"local",root:$root}')")"
WS_ID="$(pick "$WS" 'workspace.id')"
WS_ROOT_RESOLVED="$(pick "$WS" 'workspace.root')"
[ -n "$WS_ID" ] && pass "workspace.open registers the temp workspace" ||
  fail "workspace.open" "$WS"

create_bot() { # id name
  rpc bot.create "$(jq -cn --arg id "$1" --arg name "$2" \
    '{bot:{id:$id,org_id:"org_local",name:$name,create_policy:"auto",
      agent_count_cap:4,agent_concurrency_cap:4,
      software_allowlist:["mock-agent"],permission_ceiling:["repo:read"],
      state:"active"},actor:"owner",source:"p4-smoke"}')"
}
BOT_A="$(create_bot "$BOT_A_ID" "P4 smoke Bot A")"
BOT_B="$(create_bot "$BOT_B_ID" "P4 smoke Bot B")"
BOT_C="$(create_bot "$BOT_C_ID" "P4 smoke Bot C")"
check "bot.create makes Bot A" ".bot.id == \"$BOT_A_ID\"" "$BOT_A"
check "bot.create makes Bot B" ".bot.id == \"$BOT_B_ID\"" "$BOT_B"
check "bot.create makes outsider Bot C" ".bot.id == \"$BOT_C_ID\"" "$BOT_C"

BINDING="$(jq -cn --arg cmd "$NODE_BIN" --arg script "$MOCK_ACP" \
  '{software_id:"mock-agent",adapter_id:"mock-acp",launch_kind:"acp",
    command:$cmd,args:[$script],model_profile:"test",tools:[],skills:[],
    version:"0.1.0-smoke",hash:"sha256:p4-smoke"}')"
create_agent() { # bot_id agent_id name
  rpc bot.agent.create "$(jq -cn --arg bot "$1" --arg id "$2" \
    --arg name "$3" --argjson binding "$BINDING" \
    '{bot_id:$bot,agent:{id:$id,org_id:"org_local",bot_id:$bot,name:$name,
      specialty:"",tags:[],runtime_binding:$binding,
      permission_scope:["repo:read"],state:"active",created_at:"",
      updated_at:"",retired_at:""},actor:"owner",source:"p4-smoke"}')"
}
AGENT_A="$(create_agent "$BOT_A_ID" "$AGENT_A_ID" "P4 Agent A")"
AGENT_B="$(create_agent "$BOT_B_ID" "$AGENT_B_ID" "P4 Agent B")"
check "bot.agent.create makes Agent A" ".agent.id == \"$AGENT_A_ID\"" "$AGENT_A"
check "bot.agent.create makes Agent B" ".agent.id == \"$AGENT_B_ID\"" "$AGENT_B"

PROJECT="$(rpc project.create "$(jq -cn \
  '{name:"P4 Multi-Bot Project",repo_url:"",default_branch:"main",verify:[]}')")"
PROJECT_ID="$(pick "$PROJECT" 'project.id')"
[ -n "$PROJECT_ID" ] && pass "project.create makes the routing Project" ||
  fail "project.create" "$PROJECT"

add_membership() { # bot_id cid
  rpc project.membership.add "$(jq -cn --arg project "$PROJECT_ID" \
    --arg bot "$1" --arg cid "$2" \
    '{client_request_id:$cid,project_id:$project,bot_id:$bot,actor:"owner"}')"
}
MEM_A="$(add_membership "$BOT_A_ID" "cid_p4_mem_a")"
MEM_B="$(add_membership "$BOT_B_ID" "cid_p4_mem_b")"
MEM_C="$(add_membership "$BOT_C_ID" "cid_p4_mem_c")"
check "project.membership.add grants Bot A active access" \
  '.membership.state == "active" and .membership.bot_id == "'"$BOT_A_ID"'"' "$MEM_A"
check "project.membership.add grants Bot B active access" \
  '.membership.state == "active" and .membership.bot_id == "'"$BOT_B_ID"'"' "$MEM_B"
check "project.membership.add grants outsider Bot C active access" \
  '.membership.state == "active" and .membership.bot_id == "'"$BOT_C_ID"'"' "$MEM_C"

CHAT_M="$(rpc chat.create "$(jq -cn --arg bot "$BOT_A_ID" --arg id "$CHAT_M_ID" \
  --arg project "$PROJECT_ID" \
  '{chat:{id:$id,org_id:"org_local",title:"P4 multi-Bot Chat",
    project_id:$project,summary_ref:"",state:"active",created_at:"",
    updated_at:"",archived_at:""},bot_id:$bot,participant_bot_ids:[$bot]}')")"
check "chat.create makes the Project Chat with Bot A" \
  '.chat.id == "'"$CHAT_M_ID"'" and .chat.project_id == "'"$PROJECT_ID"'" and
   (.participants | length) == 1 and
   .participants[0].bot_id == "'"$BOT_A_ID"'"' "$CHAT_M"

ADD_B="$(rpc chat.participant.add "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_B_ID" \
  '{client_request_id:"cid_p4_add_b",chat_id:$chat,bot_id:$bot,actor:"owner"}')")"
check "chat.participant.add joins Bot B without changing the Chat ID" \
  '.chat.id == "'"$CHAT_M_ID"'" and (.participants | length) == 2 and
   ([.participants[] | select(.bot_id == "'"$BOT_B_ID"'" and
      .state == "active")] | length) == 1 and
   (.participant_states | length) == 2' "$ADD_B"

# Bot B has no AgentSession yet: neither chat.send nor task.create may borrow
# Bot A's running session.
B_NO_SESSION_SEND="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_B_ID" \
  '{chat_id:$chat,text:"too early for Bot B",actor:"owner",
    recipient_bot_id:$bot}')")"
contains "explicit recipient Bot B without its own session is refused" \
  'recipient Bot has no active AgentSession' "$B_NO_SESSION_SEND"
B_NO_SESSION_TASK="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_B_ID" \
  '{title:"Too early for Bot B",goal:"Needs Bot B session.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$bot}')")"
contains "task.create for recipient Bot B without a session is refused" \
  'recipient Bot has no active AgentSession' "$B_NO_SESSION_TASK"

start_chat_session() { # chat_id agent_id cid
  rpc chat.agent_session.start "$(jq -cn --arg chat "$1" --arg agent "$2" \
    --arg ws "$WS_ID" --arg root "$WS_ROOT_RESOLVED" --arg cid "$3" \
    '{client_request_id:$cid,chat_id:$chat,agent_id:$agent,
      workspace_id:$ws,workspace_root:$root,worktree_id:""}')"
}
SESSION_A="$(start_chat_session "$CHAT_M_ID" "$AGENT_A_ID" "cid_p4_start_a")"
SA_ID="$(pick "$SESSION_A" 'session.id')"
check "Bot A starts its own active AgentSession in the shared Chat" \
  '.session.state == "active" and .session.chat_id == "'"$CHAT_M_ID"'" and
   .session.agent_id == "'"$AGENT_A_ID"'" and
   .session.project_id == "'"$PROJECT_ID"'" and
   .session.runtime_session_id != ""' "$SESSION_A"

SESSION_B="$(start_chat_session "$CHAT_M_ID" "$AGENT_B_ID" "cid_p4_start_b")"
SB_ID="$(pick "$SESSION_B" 'session.id')"
check "Bot B starts its own active AgentSession in the same Chat" \
  '.session.state == "active" and .session.chat_id == "'"$CHAT_M_ID"'" and
   .session.agent_id == "'"$AGENT_B_ID"'" and
   .session.project_id == "'"$PROJECT_ID"'" and
   .session.runtime_session_id != ""' "$SESSION_B"
[ -n "$SA_ID" ] && [ -n "$SB_ID" ] && [ "$SA_ID" != "$SB_ID" ] &&
  pass "the two Bot participants hold distinct AgentSessions" ||
  fail "the two Bot participants hold distinct AgentSessions" \
    "A=$SA_ID B=$SB_ID"
# Give both mock ACP processes time to finish their stdio handshake.
sleep 1

GET_M="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_M_ID" '{chat_id:$chat}')")"
check_args "chat.get exposes per-participant session states for a multi-Bot Chat" \
  '(.participants | length) == 2 and
   (.participant_states | length) == 2 and
   ([.participant_states[] |
     select(.participant.bot_id == $a and .participant.state == "active" and
            .active_agent_session.id == $sa)] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $b and .participant.state == "active" and
            .active_agent_session.id == $sb)] | length) == 1 and
   .active_agent_session == null' \
  "$GET_M" --arg a "$BOT_A_ID" --arg b "$BOT_B_ID" \
  --arg sa "$SA_ID" --arg sb "$SB_ID"

SEND_NO_RECIPIENT="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{chat_id:$chat,text:"unaddressed message",actor:"owner"}')")"
contains "chat.send without recipient on multi-Bot Chat is refused" \
  'recipient_bot_id is required for multi-Bot Chat' "$SEND_NO_RECIPIENT"
contains "missing recipient reports Conflict" 'Conflict' "$SEND_NO_RECIPIENT"
SEND_AGENT_RECIPIENT="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg agent "$AGENT_B_ID" \
  '{chat_id:$chat,text:"wrong recipient kind",actor:"owner",
    recipient_bot_id:$agent}')")"
contains "an Agent id cannot be a Chat recipient" \
  'must be a canonical Bot id, not an Agent id' "$SEND_AGENT_RECIPIENT"
SEND_OUTSIDER="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_C_ID" \
  '{chat_id:$chat,text:"outsider recipient",actor:"owner",
    recipient_bot_id:$bot}')")"
contains "an authorized outsider Bot that is not a participant is refused" \
  'not an active Bot participant in this Chat' "$SEND_OUTSIDER"

SEND_B="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_B_ID" \
  '{chat_id:$chat,text:"Hello second participant Bot B.",actor:"owner",
    recipient_bot_id:$bot}')")"
check_args "chat.send routes the owner turn to Bot B's own AgentSession" \
  '.routed_bot_id == $bot and .message.recipient_bot_id == $bot and
   .message.role == "user" and .message.body == "Hello second participant Bot B." and
   .session.id == $sid and .session.agent_id == $agent' \
  "$SEND_B" --arg bot "$BOT_B_ID" --arg sid "$SB_ID" --arg agent "$AGENT_B_ID"
wait_reply_session "$CHAT_M_ID" "$SB_ID" 1 "Bot B's session answers the routed turn"

SEND_A="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_A_ID" \
  '{chat_id:$chat,text:"Hello first participant Bot A.",actor:"owner",
    recipient_bot_id:$bot}')")"
check_args "chat.send routes the next owner turn to Bot A's own AgentSession" \
  '.routed_bot_id == $bot and .message.recipient_bot_id == $bot and
   .session.id == $sid and .session.agent_id == $agent' \
  "$SEND_A" --arg bot "$BOT_A_ID" --arg sid "$SA_ID" --arg agent "$AGENT_A_ID"
wait_reply_session "$CHAT_M_ID" "$SA_ID" 2 "Bot A's session answers its routed turn"

# Multi-Bot task.create and run.create route to the recipient Bot's boundary.
TASK_NO_RECIPIENT="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{title:"Multi-Bot task without recipient",goal:"Must name a recipient.",
    status:"running",chat_id:$chat,accept_mode:"human"}')")"
contains "multi-Bot task.create without recipient is refused" \
  'recipient_bot_id is required for multi-Bot Chat' "$TASK_NO_RECIPIENT"
TASK_AGENT_RECIPIENT="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg agent "$AGENT_B_ID" \
  '{title:"Agent recipient task",goal:"Agent id is not a Bot recipient.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$agent}')")"
contains "task.create rejects an Agent id as recipient" \
  'must be a canonical Bot id, not an Agent id' "$TASK_AGENT_RECIPIENT"
TASK_OUTSIDER="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_C_ID" \
  '{title:"Outsider recipient task",goal:"Outsider is not a participant.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$bot}')")"
contains "task.create rejects an outsider Bot recipient" \
  'not an active Bot participant in this Chat' "$TASK_OUTSIDER"

TASK_B="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_B_ID" \
  '{title:"Route task to Bot B",goal:"Bot B owns this task.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$bot}')")"
check_args "task.create attributes the Task and session boundary to recipient Bot B" \
  '.task.chat_id == $chat and .task.assignee_bot_id == $bot and
   .task.agent_session_id == $sid and .task.status == "running"' \
  "$TASK_B" --arg chat "$CHAT_M_ID" --arg bot "$BOT_B_ID" --arg sid "$SB_ID"
TASK_B_ID="$(pick "$TASK_B" 'task.id')"

TASK_A="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_A_ID" \
  '{title:"Route task to Bot A",goal:"Bot A owns this task.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$bot}')")"
check_args "task.create attributes a second Task and session boundary to Bot A" \
  '.task.assignee_bot_id == $bot and .task.agent_session_id == $sid' \
  "$TASK_A" --arg bot "$BOT_A_ID" --arg sid "$SA_ID"
TASK_A_ID="$(pick "$TASK_A" 'task.id')"

RUN_B="$(rpc run.create "$(jq -cn --arg task "$TASK_B_ID" --arg ws "$WS_ID" \
  '{client_request_id:"cid_p4_run_b",task_id:$task,workspace_id:$ws,
    mode:"command",command:"rm -rf build",
    idempotency_key:"p4/run/b"}')")"
check_args "run.create binds a Bot B Task Run to Bot B's AgentSession" \
  '.run.task_id == $task and .run.chat_id == $chat and
   .run.status == "waiting_approval" and .run.agent_session_id == $sid' \
  "$RUN_B" --arg task "$TASK_B_ID" --arg chat "$CHAT_M_ID" --arg sid "$SB_ID"

# ADR-0024 §5: revoking Bot A membership ends only Bot A's session and removes
# only Bot A's participant relation; Bot B keeps the Chat usable.
REVOKE_A="$(rpc project.membership.remove "$(jq -cn --arg project "$PROJECT_ID" \
  --arg bot "$BOT_A_ID" \
  '{client_request_id:"cid_p4_revoke_a",project_id:$project,bot_id:$bot,
    reason:"owner revoked Bot A",actor:"owner"}')")"
check "project.membership.remove marks only Bot A's membership removed" \
  '.membership.state == "removed" and .membership.bot_id == "'"$BOT_A_ID"'"' \
  "$REVOKE_A"

GET_M_AFTER_REVOKE="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{chat_id:$chat}')")"
check_args "revoking Bot A leaves Chat M active with Bot B and its session intact" \
  '.chat.state == "active" and (.participants | length) == 2 and
   ([.participants[] | select(.bot_id == $a and .state == "removed")] | length) == 1 and
   ([.participants[] | select(.bot_id == $b and .state == "active")] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $a and .participant.state == "removed" and
            (.latest_agent_session.state == "ended") and
            .latest_agent_session.end_reason == "project_access_revoked")] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $b and .participant.state == "active" and
            .active_agent_session.id == $sb and
            .active_agent_session.state == "active")] | length) == 1' \
  "$GET_M_AFTER_REVOKE" --arg a "$BOT_A_ID" --arg b "$BOT_B_ID" --arg sb "$SB_ID"

# A stale Task created for the revoked Bot cannot start a new Run even though
# Bot B keeps the Chat usable.
STALE_RUN="$(rpc run.create "$(jq -cn --arg task "$TASK_A_ID" --arg ws "$WS_ID" \
  '{client_request_id:"cid_p4_stale_run_a",task_id:$task,workspace_id:$ws,
    mode:"command",command:"rm -rf dist",
    idempotency_key:"p4/run/stale-a"}')")"
contains "run.create refuses a stale Task whose assignee Bot was removed" \
  'task assignee Bot is not an active participant in this Chat' "$STALE_RUN"
TASK_REMOVED_RECIPIENT="$(rpc task.create "$(jq -cn --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_A_ID" \
  '{title:"Removed recipient task",goal:"Removed Bot cannot receive tasks.",
    status:"running",chat_id:$chat,accept_mode:"human",
    recipient_bot_id:$bot}')")"
contains "task.create refuses a removed participant Bot as recipient" \
  'not an active Bot participant in this Chat' "$TASK_REMOVED_RECIPIENT"

# With Bot B the sole active participant again, omitted recipient defaults to
# Bot B and uses Bot B's session.
SEND_DEFAULT_AFTER_REVOKE="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{chat_id:$chat,text:"Default routing after Bot A was revoked.",
    actor:"owner"}')")"
check_args "after revocation the sole active Bot B receives an omitted-recipient send" \
  '.routed_bot_id == $bot and .message.recipient_bot_id == $bot and
   .session.id == $sid and .session.agent_id == $agent' \
  "$SEND_DEFAULT_AFTER_REVOKE" --arg bot "$BOT_B_ID" --arg sid "$SB_ID" \
  --arg agent "$AGENT_B_ID"
wait_reply_session "$CHAT_M_ID" "$SB_ID" 3 \
  "Bot B answers the post-revocation default turn"

# ADR-0024 §4: the revocation Decision's add_participant option auto-routes to
# the unique remaining authorized participant when target_bot_id is omitted.
PENDING_M="$(rpc decision.list '{"status":"pending"}')"
DEC_M_ID="$(printf '%s' "$PENDING_M" | jq -r --arg chat "$CHAT_M_ID" --arg bot "$BOT_A_ID" \
  '(.result // .) | [.decisions[] | select(.kind == "project_access_revoked" and
   .chat_id == $chat and .bot_id == $bot and .status == "pending")][0].id // empty')"
check_args "revoking one participant of a multi-Bot Chat files a scoped owner Decision" \
  '([.decisions[] | select(.id == $dec)] | length) == 1 and
   ([.decisions[] | select(.id == $dec)][0] |
    (.kind == "project_access_revoked" and .status == "pending" and
     .chat_id == $chat and .bot_id == $bot and .project_id == $project and
     ([.options[].option_id] | index("add_participant") != null) and
     ([.options[].option_id] | index("regrant") != null) and
     ([.options[].option_id] | index("archive_chat") != null)))' \
  "$PENDING_M" --arg dec "$DEC_M_ID" --arg chat "$CHAT_M_ID" \
  --arg bot "$BOT_A_ID" --arg project "$PROJECT_ID"
[ -n "$DEC_M_ID" ] && pass "Chat M revocation Decision carries an id" ||
  fail "Chat M revocation Decision carries an id" "$PENDING_M"

RESPOND_M="$(rpc decision.respond "$(jq -cn --arg id "$DEC_M_ID" \
  '{client_request_id:"cid_p4_respond_m",decision_id:$id,
    option_id:"add_participant",text:"route to the remaining participant",
    answered_by:"owner"}')")"
check_args "omitted add_participant target auto-routes to unique participant Bot B" \
  '.decision.status == "answered" and .decision.option_id == "add_participant" and
   .decision.routed_bot_id == $bot and .decision.delivery_error == ""' \
  "$RESPOND_M" --arg bot "$BOT_B_ID"

GET_M_ROUTED="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_M_ID" '{chat_id:$chat}')")"
check_args "auto-routing keeps the existing Bot B participant relation unchanged" \
  '(.participants | length) == 2 and
   ([.participants[] | select(.bot_id == $b and .state == "active")] | length) == 1 and
   ([.participants[] | select(.bot_id == $a and .state == "removed")] | length) == 1' \
  "$GET_M_ROUTED" --arg a "$BOT_A_ID" --arg b "$BOT_B_ID"

SEND_AUTO_ROUTE="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{chat_id:$chat,text:"Auto-routed after add_participant Decision.",
    actor:"owner"}')")"
check_args "after add_participant routing an omitted recipient reaches Bot B" \
  '.routed_bot_id == $bot and .message.recipient_bot_id == $bot and .session.id == $sid' \
  "$SEND_AUTO_ROUTE" --arg bot "$BOT_B_ID" --arg sid "$SB_ID"
wait_reply_session "$CHAT_M_ID" "$SB_ID" 4 \
  "Bot B answers the auto-routed turn"

# ADR-0024 §4 explicit target: a single-participant Chat blocked by revocation
# adds a new authorized participant and becomes usable with default routing.
CHAT_N="$(rpc chat.create "$(jq -cn --arg bot "$BOT_C_ID" --arg id "$CHAT_N_ID" \
  --arg project "$PROJECT_ID" \
  '{chat:{id:$id,org_id:"org_local",title:"P4 target replace Chat",
    project_id:$project,summary_ref:"",state:"active",created_at:"",
    updated_at:"",archived_at:""},bot_id:$bot,participant_bot_ids:[$bot]}')")"
check "chat.create makes the single-participant Chat N for Bot C" \
  '.chat.id == "'"$CHAT_N_ID"'" and (.participants | length) == 1 and
   .participants[0].bot_id == "'"$BOT_C_ID"'"' "$CHAT_N"

REVOKE_C="$(rpc project.membership.remove "$(jq -cn --arg project "$PROJECT_ID" \
  --arg bot "$BOT_C_ID" \
  '{client_request_id:"cid_p4_revoke_c",project_id:$project,bot_id:$bot,
    reason:"owner revoked sole participant Bot C",actor:"owner"}')")"
check "revoking Chat N's sole participant marks Bot C membership removed" \
  '.membership.state == "removed"' "$REVOKE_C"
BLOCKED_SEND_N="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_N_ID" \
  '{chat_id:$chat,text:"Blocked sole-participant send",actor:"owner"}')")"
contains "a Chat with no active participant rejects chat.send" \
  'no active Bot participant' "$BLOCKED_SEND_N"

PENDING_N="$(rpc decision.list '{"status":"pending"}')"
DEC_N_ID="$(printf '%s' "$PENDING_N" | jq -r --arg chat "$CHAT_N_ID" --arg bot "$BOT_C_ID" \
  '(.result // .) | [.decisions[] | select(.kind == "project_access_revoked" and
   .chat_id == $chat and .bot_id == $bot and .status == "pending")][0].id // empty')"
[ -n "$DEC_N_ID" ] && pass "Chat N revocation Decision carries an id" ||
  fail "Chat N revocation Decision carries an id" "$PENDING_N"

RESPOND_N="$(rpc decision.respond "$(jq -cn --arg id "$DEC_N_ID" \
  --arg target "$BOT_B_ID" \
  '{client_request_id:"cid_p4_respond_n",decision_id:$id,
    option_id:"add_participant",text:"replace with Bot B",
    answered_by:"owner",target_bot_id:$target}')")"
check_args "explicit target_bot_id adds Bot B as the replacement participant and routes to it" \
  '.decision.status == "answered" and .decision.option_id == "add_participant" and
   .decision.routed_bot_id == $bot and .decision.delivery_error == ""' \
  "$RESPOND_N" --arg bot "$BOT_B_ID"

GET_N_ROUTED="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_N_ID" '{chat_id:$chat}')")"
check_args "explicit add_participant makes Chat N active with removed Bot C and active Bot B" \
  '.chat.state == "active" and (.participants | length) == 2 and
   ([.participants[] | select(.bot_id == $c and .state == "removed")] | length) == 1 and
   ([.participants[] | select(.bot_id == $b and .state == "active")] | length) == 1' \
  "$GET_N_ROUTED" --arg b "$BOT_B_ID" --arg c "$BOT_C_ID"

# Host does not auto-create the target's AgentSession; the owner starts one.
SESSION_B_N="$(start_chat_session "$CHAT_N_ID" "$AGENT_B_ID" "cid_p4_start_b_n")"
SB_N_ID="$(pick "$SESSION_B_N" 'session.id')"
check "Bot B starts its own AgentSession in the replacement Chat N" \
  '.session.state == "active" and .session.chat_id == "'"$CHAT_N_ID"'" and
   .session.agent_id == "'"$AGENT_B_ID"'"' "$SESSION_B_N"
sleep 1
SEND_N_DEFAULT="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_N_ID" \
  '{chat_id:$chat,text:"Chat N default route after replacement.",actor:"owner"}')")"
check_args "Chat N routes an omitted recipient to the sole replacement participant Bot B" \
  '.routed_bot_id == $bot and .message.recipient_bot_id == $bot and
   .session.id == $sid and .session.agent_id == $agent' \
  "$SEND_N_DEFAULT" --arg bot "$BOT_B_ID" --arg sid "$SB_N_ID" --arg agent "$AGENT_B_ID"
wait_reply_session "$CHAT_N_ID" "$SB_N_ID" 1 \
  "Bot B answers the Chat N default turn after replacement"

# Restart: Chat IDs, participant relations, latest session records, routed
# owner messages and answered Decisions stay readable from projections.
stop_host
start_host

GET_M_RESTART="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_M_ID" '{chat_id:$chat}')")"
check_args "Chat M keeps its ID, participants and session history after restart" \
  '.chat.id == $chat and .chat.state == "active" and
   (.participants | length) == 2 and
   ([.participants[] | select(.bot_id == $a and .state == "removed")] | length) == 1 and
   ([.participants[] | select(.bot_id == $b and .state == "active")] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $a and
            (.latest_agent_session.id // "") == $sa)] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $b and
            (.latest_agent_session.id // "") == $sb)] | length) == 1' \
  "$GET_M_RESTART" --arg chat "$CHAT_M_ID" --arg a "$BOT_A_ID" --arg b "$BOT_B_ID" \
  --arg sa "$SA_ID" --arg sb "$SB_ID"

MSGS_M_RESTART="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_M_ID" \
  '{chat_id:$chat,after:"",limit:100}')")"
check_args "Chat M routed owner recipients and assistant session labels survive restart" \
  '([.messages[] | select(.role == "user" and .recipient_bot_id == $b)] | length) == 3 and
   ([.messages[] | select(.role == "user" and .recipient_bot_id == $a)] | length) == 1 and
   ([.messages[] | select(.role == "assistant" and .agent_session_id == $sa)] | length) >= 1 and
   ([.messages[] | select(.role == "assistant" and .agent_session_id == $sb)] | length) >= 3 and
   ([.messages[] | select(.role == "assistant" and .agent_session_id == "")] | length) == 0' \
  "$MSGS_M_RESTART" --arg a "$BOT_A_ID" --arg b "$BOT_B_ID" \
  --arg sa "$SA_ID" --arg sb "$SB_ID"

GET_N_RESTART="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_N_ID" '{chat_id:$chat}')")"
check_args "Chat N keeps its replacement participants and session history after restart" \
  '.chat.id == $chat and .chat.state == "active" and
   (.participants | length) == 2 and
   ([.participants[] | select(.bot_id == $c and .state == "removed")] | length) == 1 and
   ([.participants[] | select(.bot_id == $b and .state == "active")] | length) == 1 and
   ([.participant_states[] |
     select(.participant.bot_id == $b and
            (.latest_agent_session.id // "") == $sbn)] | length) == 1' \
  "$GET_N_RESTART" --arg chat "$CHAT_N_ID" --arg b "$BOT_B_ID" \
  --arg c "$BOT_C_ID" --arg sbn "$SB_N_ID"

MSGS_N_RESTART="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_N_ID" \
  '{chat_id:$chat,after:"",limit:100}')")"
check_args "Chat N keeps the routed owner message and Bot B reply after restart" \
  '([.messages[] | select(.role == "user" and .recipient_bot_id == $b and
      (.body | contains("Chat N default route")))] | length) == 1 and
   ([.messages[] | select(.role == "assistant" and .agent_session_id == $sbn)] | length) >= 1' \
  "$MSGS_N_RESTART" --arg b "$BOT_B_ID" --arg sbn "$SB_N_ID"

DECISIONS_RESTART="$(rpc decision.list '{}')"
check_args "answered add_participant Decisions keep their routed Bot after restart" \
  '([.decisions[] | select(.id == $mdec)] | length) == 1 and
   ([.decisions[] | select(.id == $mdec)][0] |
    (.status == "answered" and .option_id == "add_participant" and
     .routed_bot_id == $b)) and
   ([.decisions[] | select(.id == $ndec)] | length) == 1 and
   ([.decisions[] | select(.id == $ndec)][0] |
    (.status == "answered" and .option_id == "add_participant" and
     .routed_bot_id == $b))' \
  "$DECISIONS_RESTART" --arg mdec "$DEC_M_ID" --arg ndec "$DEC_N_ID" \
  --arg b "$BOT_B_ID"

RUN_B_RESTART="$(rpc run.get "$(jq -cn --arg id "$(pick "$RUN_B" 'run.id')" \
  '{run_id:$id}')")"
check_args "the recipient-owned Run keeps its Chat and session boundary after restart" \
  '.run.task_id == $task and .run.chat_id == $chat and
   .run.agent_session_id == $sid' \
  "$RUN_B_RESTART" --arg task "$TASK_B_ID" --arg chat "$CHAT_M_ID" --arg sid "$SB_ID"

printf '\nP4 smoke: %s passed, %s failed\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
