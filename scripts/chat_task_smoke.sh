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
# and the records surviving a host restart.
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
    create_policy:"auto",software_allowlist:["mock-agent"],state:"active"},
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
    permission_scope:[],state:"active",created_at:"",updated_at:"",
    retired_at:""},actor:"owner",source:"w4-smoke"}')")"
check "bot.agent.create makes the mock Agent" ".agent.id == \"$AGENT_ID\"" "$AGENT"

CHAT="$(rpc chat.create "$(jq -cn --arg bot "$BOT_ID" --arg id "$CHAT_ID" \
  '{chat:{id:$id,org_id:"org_local",title:"W4 handoff",project_id:"",
    summary_ref:"",state:"active",created_at:"",updated_at:"",archived_at:""},
    bot_id:$bot,participant_bot_ids:[$bot]}')")"
check "chat.create makes the Chat" ".chat.id == \"$CHAT_ID\"" "$CHAT"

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

printf '\nSUMMARY  passed=%d failed=%d\n' "$PASSED" "$FAILED"
[ "$FAILED" -eq 0 ]
