#!/usr/bin/env bash
# W4 — chat Task handoff and human acceptance smoke test (ADR-0022).
#
# TEST HARNESS ONLY. Runs a real host against a temp state dir and a temp
# HOME; the mock ACP agent under tests/agent is a test double and is never
# linked into monexus-host. The owner's ~/.monexus is never touched.
#
# Covers: task.create with chat_id/accept_mode, the ACP turn hook settling the
# newest running chat Task into waiting_approval, an accept review pointing at
# the assistant message, the changes loop (review -> running -> next reply ->
# waiting_approval -> accept), the Bot reply as the Task's result_summary,
# a Task's document output (artifact.save v1/v2, artifact.list/read/recent, a
# global and bot_id-scoped recent projection, a stale base_version refused),
# Bot shared memory (bot.memory.read/write, base_digest conflict, injection
# into the Bot Agent session, diff Artifact, surviving a host restart),
# atomic chat.agent.switch handoff (runtime prep, same-binding rejection,
# visible boundary, correlated canonical events, idempotent retry, new runtime
# reply), and the records surviving a host restart.
#
# Usage:
#   bash scripts/chat_task_smoke.sh
#   HOST_BIN=/path/to/host.exe bash scripts/chat_task_smoke.sh
set -u -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST_BIN="${HOST_BIN:-$ROOT/_build/native/debug/build/monexus/host/host.exe}"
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/monexus-w4-smoke.XXXXXX")"
STATE="$WORK/state"
WS_ROOT="$WORK/ws"
mkdir -p "$WORK/home" "$STATE" "$WS_ROOT"
printf '# W4 smoke workspace\n' >"$WS_ROOT/AGENTS.md"
printf 'notes\n' >"$WS_ROOT/notes.txt"
export HOME="$WORK/home"

# ADR-0017 canonical IDs: `<prefix>_<26-char ULID>`.
SUFFIX="01J00000000000000000000000"
BOT_ID="bot_$SUFFIX"
AGENT_ID="agw_$SUFFIX"
CHAT_ID="cht_$SUFFIX"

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
# The CLI may print the result body directly or wrap it in `result`.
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

if [ ! -x "$HOST_BIN" ]; then
  printf 'host binary missing: %s\nrun: moon build --target native\n' "$HOST_BIN" >&2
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

printf '== W4/W5 smoke: chat handoff -> reply -> acceptance -> output ==\n'
"$HOST_BIN" serve --state-dir "$STATE" >"$STATE/.log" 2>&1 &
HOST_PID=$!
for _ in $(seq 1 100); do
  "$HOST_BIN" status --state-dir "$STATE" >/dev/null 2>&1 && break
  kill -0 "$HOST_PID" 2>/dev/null || { cat "$STATE/.log"; exit 2; }
  sleep 0.1
done

WS="$(rpc workspace.open "$(jq -cn --arg root "$WS_ROOT" \
  '{target:"local",root:$root}')")"
WS_ID="$(pick "$WS" 'workspace.id')"
WS_ROOT_RESOLVED="$(pick "$WS" 'workspace.root')"
[ -n "$WS_ID" ] && pass "workspace.open registers the temp workspace" ||
  fail "workspace.open" "$WS"

BOT="$(rpc bot.create "$(jq -cn --arg id "$BOT_ID" \
  '{bot:{id:$id,org_id:"org_local",name:"W4 smoke",
    create_policy:"auto",software_allowlist:["mock-agent"],
    permission_ceiling:["repo:read"],state:"active"},
    actor:"owner",source:"w4-smoke"}')")"
check "bot.create makes the Bot" ".bot.id == \"$BOT_ID\"" "$BOT"

BINDING="$(jq -cn --arg cmd "$NODE_BIN" --arg script "$MOCK_ACP" \
  '{software_id:"mock-agent",adapter_id:"mock-acp",launch_kind:"acp",
    command:$cmd,args:[$script],model_profile:"test",tools:[],skills:[],
    version:"0.1.0-smoke",hash:"sha256:w4-smoke"}')"
AGENT="$(rpc bot.agent.create "$(jq -cn --arg bot "$BOT_ID" \
  --arg id "$AGENT_ID" --argjson binding "$BINDING" \
  '{bot_id:$bot,agent:{id:$id,org_id:"org_local",bot_id:$bot,
    name:"W4 Agent",specialty:"",tags:[],runtime_binding:$binding,
    permission_scope:["repo:read"],state:"active",created_at:"",
    updated_at:"",retired_at:""},actor:"owner",source:"w4-smoke"}')")"
check "bot.agent.create makes the mock Agent" ".agent.id == \"$AGENT_ID\"" "$AGENT"

CHAT="$(rpc chat.create "$(jq -cn --arg bot "$BOT_ID" --arg id "$CHAT_ID" \
  '{chat:{id:$id,org_id:"org_local",title:"W4 handoff",project_id:"",
    summary_ref:"",state:"active",created_at:"",updated_at:"",archived_at:""},
    bot_id:$bot,participant_bot_ids:[$bot]}')")"
check "chat.create makes the Chat" ".chat.id == \"$CHAT_ID\"" "$CHAT"

# ADR-0017 §5.1: one shared memory file per Bot, host-mediated writes with a
# stale base_digest refused. The Bot Agent session injects this shared memory,
# not a private per-Agent MEMORY.md.
BOT_MEM_EMPTY="$(rpc bot.memory.read "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "bot.memory.read starts empty with a digest" \
  ".bot_id == \"$BOT_ID\" and .content == \"\" and (.digest | startswith(\"fnv-\"))" \
  "$BOT_MEM_EMPTY"
DIGEST0="$(pick "$BOT_MEM_EMPTY" 'digest')"
BOT_MEM_BODY="# Shared Bot memory

SMOKE-MEMORY: shared pricing note
"
BOT_MEM_WRITE="$(rpc bot.memory.write "$(jq -cn --arg bot "$BOT_ID" \
  --arg content "$BOT_MEM_BODY" --arg base "$DIGEST0" \
  '{bot_id:$bot,content:$content,base_digest:$base,actor:"owner"}')")"
MEM_BYTES="$(printf '%s' "$BOT_MEM_BODY" | wc -c | tr -d ' ')"
check "bot.memory.write commits shared memory with a new digest" \
  ".ok == true and .bot_id == \"$BOT_ID\" and .redacted == false and
   .bytes == $MEM_BYTES and (.digest | startswith(\"fnv-\")) and
   (.artifact_id | startswith(\"art_\"))" "$BOT_MEM_WRITE"
DIGEST1="$(pick "$BOT_MEM_WRITE" 'digest')"
ART_MEM_ID="$(pick "$BOT_MEM_WRITE" 'artifact_id')"
BOT_MEM_READ1="$(rpc bot.memory.read "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "bot.memory.read returns the saved shared memory" \
  '(.content | contains("SMOKE-MEMORY: shared pricing note")) and
   .digest == "'"$DIGEST1"'"' "$BOT_MEM_READ1"
if [ -f "$STATE/bots/$BOT_ID/MEMORY.md" ] && [ -f "$STATE/bots/$BOT_ID/artifacts/$ART_MEM_ID.diff" ]; then
  pass "Bot shared memory and its snapshot diff live under bots/<bot_id>"
else
  fail "Bot shared memory and its snapshot diff live under bots/<bot_id>" "$BOT_MEM_WRITE"
fi
if grep -q 'SMOKE-MEMORY: shared pricing note' "$STATE/bots/$BOT_ID/artifacts/$ART_MEM_ID.diff"; then
  pass "the Bot memory diff Artifact records the added line"
else
  fail "the Bot memory diff Artifact records the added line" "$STATE/bots/$BOT_ID/artifacts/$ART_MEM_ID.diff"
fi
BOT_MEM_STALE="$(rpc bot.memory.write "$(jq -cn --arg bot "$BOT_ID" \
  --arg base "$DIGEST0" '{bot_id:$bot,content:"stale overwrite",base_digest:$base}')")"
if printf '%s' "$BOT_MEM_STALE" | grep -q 'Bot memory changed'; then
  pass "a stale Bot memory base_digest is refused"
else
  fail "a stale Bot memory base_digest is refused" "$BOT_MEM_STALE"
fi
BOT_MEM_STILL="$(rpc bot.memory.read "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
if printf '%s' "$BOT_MEM_STILL" | jq -e --arg body "$BOT_MEM_BODY" \
  '(.result // .) | .content == $body' >/dev/null 2>&1; then
  pass "a refused stale write leaves the shared memory intact"
else
  fail "a refused stale write leaves the shared memory intact" "$BOT_MEM_STILL"
fi

SESSION="$(rpc chat.agent_session.start "$(jq -cn --arg chat "$CHAT_ID" \
  --arg agent "$AGENT_ID" --arg ws "$WS_ID" --arg root "$WS_ROOT_RESOLVED" \
  '{chat_id:$chat,agent_id:$agent,workspace_id:$ws,
    workspace_root:$root,worktree_id:""}')")"
SID="$(pick "$SESSION" 'session.id')"
[ -n "$SID" ] && pass "chat.agent_session.start starts the session" ||
  fail "chat.agent_session.start" "$SESSION"

TASK="$(rpc task.create "$(jq -cn --arg chat "$CHAT_ID" \
  '{title:"Prepare the pricing table",
    goal:"Compare three pricing pages and hand over.",
    status:"running",chat_id:$chat,accept_mode:"human"}')")"
check "task.create makes a running, human-acceptance chat Task" \
  ".task.status == \"running\" and .task.chat_id == \"$CHAT_ID\" and
   .task.accept_mode == \"human\" and .task.assignee_bot_id == \"$BOT_ID\"" \
  "$TASK"
TASK_ID="$(pick "$TASK" 'task.id')"

SEND="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,text:"Prepare the pricing table and hand over.",
    actor:"owner"}')")"
check "chat.send sends the brief once" \
  '.message.body == "Prepare the pricing table and hand over."' "$SEND"

# The ACP response is the only reliable per-turn signal: wait for the
# assistant message, then for the Task to settle.
replied=0
settled=0
GET=""
MSGS=""
for _ in $(seq 1 200); do
  MSGS="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_ID" \
    '{chat_id:$chat,after:"",limit:50}')")"
  if printf '%s' "$MSGS" | jq -e \
    '(.result // .) | [.messages[]? | select(.role == "assistant")] | length > 0' \
    >/dev/null 2>&1; then
    replied=1
  fi
  GET="$(rpc task.get "$(jq -cn --arg id "$TASK_ID" '{task_id:$id}')")"
  if [ "$(pick "$GET" 'task.status')" = "waiting_approval" ]; then
    settled=1
    break
  fi
  sleep 0.1
done
[ "$replied" -eq 1 ] && pass "the ACP turn persisted an assistant message" ||
  fail "assistant message" "$MSGS"
[ "$settled" -eq 1 ] &&
  pass "the reply settled the Task into waiting_approval" ||
  fail "automatic settlement" "$GET"
# The settled Task's summary is the Bot's own reply, not a run tally.
ASSISTANT_BODY="$(printf '%s' "$MSGS" | jq -r \
  '(.result // .) | [.messages[]? | select(.role == "assistant")][-1].body // empty')"
SUMMARY="$(pick "$GET" 'task.result_summary')"
if [ -n "$ASSISTANT_BODY" ] && [ "$SUMMARY" = "$ASSISTANT_BODY" ]; then
  pass "the Task summary is the Bot reply"
else
  fail "the Task summary is the Bot reply" \
    "summary=$SUMMARY assistant=$ASSISTANT_BODY"
fi
# The mock ACP Agent emits MEMORY_SEEN only when its prompt carried
# SMOKE-MEMORY. Reaching the reply proves the host injected the Bot's shared
# memory into the Bot-owned Agent session.
if printf '%s' "$ASSISTANT_BODY" | grep -q 'MEMORY_SEEN'; then
  pass "the Bot Agent session is injected with the shared Bot memory"
else
  fail "the Bot Agent session is injected with the shared Bot memory" \
    "$ASSISTANT_BODY"
fi
if [ -f "$STATE/bots/$BOT_ID/MEMORY.md" ] && [ ! -f "$STATE/agents/$AGENT_ID/MEMORY.md" ]; then
  pass "a Bot-owned Agent creates no private MEMORY.md"
else
  fail "a Bot-owned Agent creates no private MEMORY.md" \
    "bots=$STATE/bots/$BOT_ID/MEMORY.md agents=$STATE/agents/$AGENT_ID/MEMORY.md"
fi

REVIEW="$(rpc task.review "$(jq -cn --arg id "$TASK_ID" \
  '{task_id:$id,outcome:"accept",note:"",by:"owner"}')")"
check "task.review accepts the finished work" \
  '.task.status == "succeeded" and .task.review.outcome == "accept" and
   .task.review.by == "owner"' "$REVIEW"
MSG_ID="$(pick "$REVIEW" 'task.review.message_id')"
[ -n "$MSG_ID" ] && pass "the accepted review points at the Bot reply" ||
  fail "review.message_id" "$REVIEW"

FINAL="$(rpc task.get "$(jq -cn --arg id "$TASK_ID" '{task_id:$id}')")"
check "task.get keeps the acceptance record" \
  '.task.status == "succeeded" and .task.review.outcome == "accept"' "$FINAL"

# Changes: 要改 records the note, the note is sent back, and the next reply
# returns the Task to review.
TASK2="$(rpc task.create "$(jq -cn --arg chat "$CHAT_ID" \
  '{title:"Tighten the table",goal:"Widen the price column.",
    status:"running",chat_id:$chat,accept_mode:"human"}')")"
check "a second chat Task is created" ".task.chat_id == \"$CHAT_ID\"" "$TASK2"
TASK2_ID="$(pick "$TASK2" 'task.id')"
rpc chat.send "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,text:"Tighten the table.",actor:"owner"}')" >/dev/null
GET2=""
for _ in $(seq 1 200); do
  GET2="$(rpc task.get "$(jq -cn --arg id "$TASK2_ID" '{task_id:$id}')")"
  [ "$(pick "$GET2" 'task.status')" = "waiting_approval" ] && break
  sleep 0.1
done
CHANGES="$(rpc task.review "$(jq -cn --arg id "$TASK2_ID" \
  '{task_id:$id,outcome:"changes",note:"Widen the price column",
    by:"owner"}')")"
check "要改 re-opens the Task and records the note" \
  '.task.status == "running" and .task.review.outcome == "changes" and
   .task.review.note == "Widen the price column"' "$CHANGES"
SEND2="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,text:"Widen the price column",actor:"owner"}')")"
check "the change request goes back to the Bot" \
  '.message.body == "Widen the price column"' "$SEND2"
GET3=""
for _ in $(seq 1 200); do
  GET3="$(rpc task.get "$(jq -cn --arg id "$TASK2_ID" '{task_id:$id}')")"
  [ "$(pick "$GET3" 'task.status')" = "waiting_approval" ] && break
  sleep 0.1
done
check "the next Bot reply returns the Task to waiting_approval" \
  '.task.status == "waiting_approval"' "$GET3"
REVIEW2="$(rpc task.review "$(jq -cn --arg id "$TASK2_ID" \
  '{task_id:$id,outcome:"accept",note:"",by:"owner"}')")"
check "the revised work is accepted" '.task.status == "succeeded"' "$REVIEW2"

# ADR-0023: the same chat Task keeps a Markdown output on the host. Each save
# is one immutable version; a stale base_version is refused.
OUT1="$(rpc artifact.save "$(jq -cn --arg id "$TASK_ID" \
  '{task_id:$id,base_version:0,media_type:"text/markdown",
    body:"# Pricing table\n\n| Vendor | Team |\n| --- | --- |\n| B | $24 |\n" }')")"
check "artifact.save writes the first output version" \
  '.artifact.version == 1 and .artifact.kind == "document" and
   .artifact.title == "Prepare the pricing table.md"' "$OUT1"
ART_ID="$(pick "$OUT1" 'artifact.id')"
LIST1="$(rpc artifact.list "$(jq -cn --arg id "$TASK_ID" '{task_id:$id}')")"
check "artifact.list returns the output chain" \
  '(.artifacts | length) == 1 and .artifacts[0].id == "'"$ART_ID"'"' "$LIST1"
READ1="$(rpc artifact.read "$(jq -cn --arg id "$ART_ID" '{artifact_id:$id}')")"
check "artifact.read returns the stored Markdown" \
  '(.text | contains("| B | $24 |"))' "$READ1"
OUT2="$(rpc artifact.save "$(jq -cn --arg id "$TASK_ID" \
  '{task_id:$id,base_version:1,
    body:"# Pricing table v2\n\nThree vendors compared.\n" }')")"
check "the second save appends version 2" '.artifact.version == 2' "$OUT2"
ART2_ID="$(pick "$OUT2" 'artifact.id')"
RECENT1="$(rpc artifact.recent '{}')"
check "artifact.recent returns the newest version per Task" \
  '(.artifacts | length) == 1 and .artifacts[0].version == 2 and
   .artifacts[0].id == "'"$ART2_ID"'"' "$RECENT1"
RECENT_BOT="$(rpc artifact.recent "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "artifact.recent with bot_id returns that Bot's newest output" \
  '(.artifacts | length) == 1 and .artifacts[0].version == 2 and
   .artifacts[0].id == "'"$ART2_ID"'"' "$RECENT_BOT"
OTHER_BOT_ID="bot_01J00000000000000000000099"
RECENT_OTHER="$(rpc artifact.recent "$(jq -cn --arg bot "$OTHER_BOT_ID" \
  '{bot_id:$bot}')")"
check "artifact.recent for another Bot leaves its Tasks out" \
  '(.artifacts | length) == 0' "$RECENT_OTHER"
STALE="$(rpc artifact.save "$(jq -cn --arg id "$TASK_ID" \
  '{task_id:$id,base_version:0,body:"stale write"}')")"
if printf '%s' "$STALE" | grep -q 'changed to version 2'; then
  pass "a stale base_version is refused"
else
  fail "a stale base_version is refused" "$STALE"
fi

# ADR-0017 §3.5: chat.agent.switch prepares the target runtime before commit,
# ends the old session, records a visible handoff boundary, starts one new
# session, and never lets two sessions stay active. A target with the same
# runtime binding is refused before touching the old session.
AGENT2_ID="agw_${SUFFIX%0}1"
AGENT_SAME_ID="agw_${SUFFIX%0}2"
BINDING2="$(jq -cn --arg cmd "$NODE_BIN" --arg script "$MOCK_ACP" \
  '{software_id:"mock-agent",adapter_id:"mock-acp",launch_kind:"acp",
    command:$cmd,args:[$script],model_profile:"handoff",tools:[],skills:[],
    version:"0.1.0-smoke",hash:"sha256:w4-smoke-handoff"}')"
AGENT2="$(rpc bot.agent.create "$(jq -cn --arg bot "$BOT_ID" \
  --arg id "$AGENT2_ID" --argjson binding "$BINDING2" \
  '{bot_id:$bot,agent:{id:$id,org_id:"org_local",bot_id:$bot,
    name:"W4 Handoff Agent",specialty:"",tags:[],runtime_binding:$binding,
    permission_scope:[],state:"active",created_at:"",updated_at:"",
    retired_at:""},actor:"owner",source:"w4-smoke"}')")"
check "bot.agent.create makes the distinct-binding handoff Agent" \
  ".agent.id == \"$AGENT2_ID\"" "$AGENT2"
AGENT_SAME="$(rpc bot.agent.create "$(jq -cn --arg bot "$BOT_ID" \
  --arg id "$AGENT_SAME_ID" --argjson binding "$BINDING" \
  '{bot_id:$bot,agent:{id:$id,org_id:"org_local",bot_id:$bot,
    name:"W4 Same Binding",specialty:"",tags:[],runtime_binding:$binding,
    permission_scope:["repo:read"],state:"active",created_at:"",
    updated_at:"",retired_at:""},actor:"owner",source:"w4-smoke"}')")"
check "bot.agent.create makes the same-binding rejection Agent" \
  ".agent.id == \"$AGENT_SAME_ID\"" "$AGENT_SAME"

SWITCH_SAME_PARAMS="$(jq -cn --arg chat "$CHAT_ID" \
  --arg agent "$AGENT_SAME_ID" --arg ws "$WS_ID" \
  --arg root "$WS_ROOT_RESOLVED" \
  '{client_request_id:"cid_w4_switch_same",chat_id:$chat,agent_id:$agent,
    workspace_id:$ws,workspace_root:$root,worktree_id:""}')"
SWITCH_SAME="$(rpc chat.agent.switch "$SWITCH_SAME_PARAMS")"
if printf '%s' "$SWITCH_SAME" | grep -q 'different runtime binding'; then
  pass "a same-binding target Agent is refused before commit"
else
  fail "a same-binding target Agent is refused before commit" "$SWITCH_SAME"
fi
GET_AFTER_SAME="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat}')")"
check "a rejected switch leaves the old AgentSession active" \
  '.chat.state == "active" and .agent.id == "'"$AGENT_ID"'" and
   .active_agent_session.id == "'"$SID"'" and .active_agent_session.state == "active"' \
  "$GET_AFTER_SAME"

SWITCH_PARAMS="$(jq -cn --arg chat "$CHAT_ID" --arg agent "$AGENT2_ID" \
  --arg ws "$WS_ID" --arg root "$WS_ROOT_RESOLVED" \
  '{client_request_id:"cid_w4_switch_1",chat_id:$chat,agent_id:$agent,
    workspace_id:$ws,workspace_root:$root,worktree_id:""}')"
SWITCH="$(rpc chat.agent.switch "$SWITCH_PARAMS")"
check "chat.agent.switch commits the handoff and activates the new runtime" \
  '(.boundary_id | startswith("hnd_")) and
   .from_session.id == "'"$SID"'" and .from_session.state == "ended" and
   .from_session.end_reason == "agent_switch" and
   .to_session.id != "'"$SID"'" and .to_session.state == "active" and
   .to_session.agent_id == "'"$AGENT2_ID"'" and
   .to_session.handoff_from_session_id == "'"$SID"'" and
   .to_session.workspace_id == "'"$WS_ID"'" and
   .to_session.runtime_session_id != "" and
   .agent.id == "'"$AGENT2_ID"'" and
   .old_permission_snapshot_hash == .from_session.permission_snapshot_hash and
   .new_permission_snapshot_hash == .to_session.permission_snapshot_hash and
   .new_permission_snapshot_hash != .old_permission_snapshot_hash' "$SWITCH"
BOUNDARY_ID="$(pick "$SWITCH" 'boundary_id')"
TO_SID="$(pick "$SWITCH" 'to_session.id')"
GET_SWITCHED="$(rpc chat.get "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat}')")"
check "chat.get binds the Chat to the handoff Agent and one active session" \
  '.agent.id == "'"$AGENT2_ID"'" and
   .active_agent_session.id == "'"$TO_SID"'" and
   .active_agent_session.state == "active" and
   .active_agent_session.agent_id == "'"$AGENT2_ID"'" and
   .active_agent_session.handoff_from_session_id == "'"$SID"'"' \
  "$GET_SWITCHED"
MSGS_SWITCHED="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,after:"",limit:50}')")"
check "chat.messages exposes the system handoff boundary" \
  '([ .messages[] | select(.body_ref == "'"$BOUNDARY_ID"'") ] | length) == 1 and
   ([ .messages[] | select(.body_ref == "'"$BOUNDARY_ID"'") ][0] |
    (.role == "system" and .agent_session_id == "" and .actor == "host" and
     (.body | contains("权限已重新评估")) and
     (.body | contains("Bot 共享记忆")) and
     (.body | contains("不继承")) and
     (.body | contains("W4 Agent")) and
     (.body | contains("W4 Handoff Agent")) and
     (.body | contains("'"$SID"'"))))' "$MSGS_SWITCHED"
EVENTS_SWITCH="$(rpc events.list '{"since":0,"limit":3000}')"
check_args "the switch writes one correlated canonical event trail" \
  '([ .events[] | select(.correlation_id == $boundary) | .type ]) ==
   ["chat.agent_session.updated","chat.agent_session.ended",
    "chat.agent.switched","chat.agent_session.started",
    "chat.message.appended"] and
   (([ .events[] | select(.correlation_id == $boundary and .type == "chat.agent.switched") ][0].payload) |
    (.from_agent_id == $agent and
     .to_agent_id == $target and
     .from_session_id == $sid and .to_session_id == $to_sid and
     .boundary_id == $boundary))' "$EVENTS_SWITCH" \
  --arg boundary "$BOUNDARY_ID" --arg agent "$AGENT_ID" \
  --arg target "$AGENT2_ID" --arg sid "$SID" --arg to_sid "$TO_SID"
BASE_SWITCH_KEY="chat.agent.switch:$CHAT_ID:$SID:$AGENT2_ID:cid_w4_switch_1"
check_args "the canonical switch events share the base idempotency key" \
  '([ .events[] | select(.correlation_id == $boundary) ] | length) == 5 and
   ([ .events[] | select(.correlation_id == $boundary) |
      select((.idempotency_key | startswith($base)) | not) ] | length) == 0' \
  "$EVENTS_SWITCH" --arg boundary "$BOUNDARY_ID" --arg base "$BASE_SWITCH_KEY"

SWITCH_RETRY="$(rpc chat.agent.switch "$SWITCH_PARAMS")"
if [ "$(printf '%s' "$SWITCH" | jq -S -c '(.result // .)')" = \
     "$(printf '%s' "$SWITCH_RETRY" | jq -S -c '(.result // .)')" ]; then
  pass "a retried chat.agent.switch returns the cached result"
else
  fail "a retried chat.agent.switch returns the cached result" "$SWITCH_RETRY"
fi
EVENTS_RETRY="$(rpc events.list '{"since":0,"limit":3000}')"
EVENTS_SWITCH_COUNT="$(printf '%s' "$EVENTS_SWITCH" | jq -r \
  '(.result // .).events | length')"
EVENTS_RETRY_COUNT="$(printf '%s' "$EVENTS_RETRY" | jq -r \
  '(.result // .).events | length')"
EVENTS_SWITCH_NEXT="$(printf '%s' "$EVENTS_SWITCH" | jq -r \
  '(.result // .).next_seq')"
EVENTS_RETRY_NEXT="$(printf '%s' "$EVENTS_RETRY" | jq -r \
  '(.result // .).next_seq')"
if [ "$EVENTS_SWITCH_COUNT" = "$EVENTS_RETRY_COUNT" ] &&
   [ "$EVENTS_SWITCH_NEXT" = "$EVENTS_RETRY_NEXT" ]; then
  pass "a retried switch appends no events"
else
  fail "a retried switch appends no events" \
    "before=$EVENTS_SWITCH_COUNT/$EVENTS_SWITCH_NEXT after=$EVENTS_RETRY_COUNT/$EVENTS_RETRY_NEXT"
fi
MSGS_RETRY="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,after:"",limit:50}')")"
check "a retried switch does not append a second boundary" \
  '([ .messages[] | select(.body_ref == "'"$BOUNDARY_ID"'") ] | length) == 1' \
  "$MSGS_RETRY"

ASST_BEFORE_SWITCH="$(printf '%s' "$MSGS_SWITCHED" | jq -r \
  '(.result // .) | [.messages[]? | select(.role == "assistant")] | length')"
SEND_AFTER_SWITCH="$(rpc chat.send "$(jq -cn --arg chat "$CHAT_ID" \
  '{chat_id:$chat,text:"Hello after handoff.",actor:"owner"}')")"
check "the switched Agent session accepts a new chat.send" \
  '.message.body == "Hello after handoff."' "$SEND_AFTER_SWITCH"
replied2=0
LAST_AFTER=""
MSGS_AFTER=""
for _ in $(seq 1 200); do
  MSGS_AFTER="$(rpc chat.messages "$(jq -cn --arg chat "$CHAT_ID" \
    '{chat_id:$chat,after:"",limit:50}')")"
  ASST_AFTER="$(printf '%s' "$MSGS_AFTER" | jq -r \
    '(.result // .) | [.messages[]? | select(.role == "assistant")] | length')"
  if [ "${ASST_AFTER:-0}" -gt "$ASST_BEFORE_SWITCH" ]; then
    replied2=1
    LAST_AFTER="$(printf '%s' "$MSGS_AFTER" | jq -r \
      '(.result // .) | [.messages[]? | select(.role == "assistant")][-1].body // empty')"
    break
  fi
  sleep 0.1
done
if [ "$replied2" -eq 1 ] && printf '%s' "$LAST_AFTER" | grep -q 'MEMORY_SEEN'; then
  pass "the switched runtime answers the next prompt with Bot shared memory"
else
  fail "the switched runtime answers the next prompt with Bot shared memory" \
    "$LAST_AFTER"
fi

# The acceptance is a stored projection, not memory: it survives a restart.
kill "$HOST_PID" 2>/dev/null || true
wait "$HOST_PID" 2>/dev/null || true
HOST_PID=""
"$HOST_BIN" serve --state-dir "$STATE" >"$STATE/.log" 2>&1 &
HOST_PID=$!
for _ in $(seq 1 100); do
  "$HOST_BIN" status --state-dir "$STATE" >/dev/null 2>&1 && break
  sleep 0.1
done
PERSIST="$(rpc task.get "$(jq -cn --arg id "$TASK_ID" '{task_id:$id}')")"
check "the acceptance survives a host restart" \
  '.task.status == "succeeded" and .task.review.outcome == "accept" and
   .task.review.message_id != ""' "$PERSIST"
if printf '%s' "$PERSIST" | jq -e --arg body "$ASSISTANT_BODY" \
  '(.result // .) | .task.result_summary == $body' >/dev/null 2>&1; then
  pass "the Bot summary survives a host restart"
else
  fail "the Bot summary survives a host restart" "$PERSIST"
fi
LIST2="$(rpc artifact.list "$(jq -cn --arg id "$TASK_ID" '{task_id:$id}')")"
check "the output chain survives a host restart" \
  '(.artifacts | length) == 2 and .artifacts[1].version == 2 and
   .artifacts[1].id == "'"$ART2_ID"'"' "$LIST2"
READ2="$(rpc artifact.read "$(jq -cn --arg id "$ART2_ID" '{artifact_id:$id}')")"
check "the saved output text survives a host restart" \
  '(.text | contains("Three vendors compared."))' "$READ2"
RECENT2="$(rpc artifact.recent '{}')"
check "the recent output projection survives a host restart" \
  '(.artifacts | length) == 1 and .artifacts[0].version == 2 and
   .artifacts[0].id == "'"$ART2_ID"'"' "$RECENT2"
RECENT_BOT2="$(rpc artifact.recent "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "the Bot-scoped recent projection survives a host restart" \
  '(.artifacts | length) == 1 and .artifacts[0].version == 2 and
   .artifacts[0].id == "'"$ART2_ID"'"' "$RECENT_BOT2"
BOT_MEM_PERSIST="$(rpc bot.memory.read "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "the shared Bot memory survives a host restart" \
  '(.content | contains("SMOKE-MEMORY: shared pricing note")) and
   .digest == "'"$DIGEST1"'"' "$BOT_MEM_PERSIST"
BOT_MEM_UPDATED="# Shared Bot memory

SMOKE-MEMORY: shared pricing note
- updated after restart
"
MEM_BYTES2="$(printf '%s' "$BOT_MEM_UPDATED" | wc -c | tr -d ' ')"
BOT_MEM_WRITE2="$(rpc bot.memory.write "$(jq -cn --arg bot "$BOT_ID" \
  --arg content "$BOT_MEM_UPDATED" --arg base "$DIGEST1" \
  '{bot_id:$bot,content:$content,base_digest:$base,actor:"owner"}')")"
check "a Bot memory save after restart records a new diff Artifact" \
  '.ok == true and .bytes == '"$MEM_BYTES2"' and .redacted == false and
   (.digest != "'"$DIGEST1"'") and (.artifact_id | startswith("art_"))' \
  "$BOT_MEM_WRITE2"
DIGEST2="$(pick "$BOT_MEM_WRITE2" 'digest')"
ART_MEM_ID2="$(pick "$BOT_MEM_WRITE2" 'artifact_id')"
BOT_MEM_READ2="$(rpc bot.memory.read "$(jq -cn --arg bot "$BOT_ID" \
  '{bot_id:$bot}')")"
check "the updated shared Bot memory reads back" \
  '(.content | contains("updated after restart")) and .digest == "'"$DIGEST2"'"' \
  "$BOT_MEM_READ2"
if [ -f "$STATE/bots/$BOT_ID/artifacts/$ART_MEM_ID.diff" ] &&
   [ -f "$STATE/bots/$BOT_ID/artifacts/$ART_MEM_ID2.diff" ]; then
  pass "the first Bot memory diff Artifact stays immutable after a new save"
else
  fail "the first Bot memory diff Artifact stays immutable after a new save" \
    "$STATE/bots/$BOT_ID/artifacts"
fi

printf '\nSUMMARY  passed=%d failed=%d\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
