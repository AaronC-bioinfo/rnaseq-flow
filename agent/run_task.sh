#!/usr/bin/env bash
# Run ONE task from docs/TASKS.md with Claude Code in headless mode.
#
# Exit codes:
#   0  task done (agent said AGENT_STATUS: DONE)
#   1  run failed (timeout, crash, turn limit, or no status line)
#   2  task BLOCKED
#   3  cannot start (Docker not running, or no unchecked task)
#
# Settings you can change when you call it:
#   MAX_TURNS=80  TASK_TIMEOUT=90m  agent/run_task.sh
set -euo pipefail

# Nextflow 26.04+ turns on "agent output mode" when CLAUDECODE is set (Claude Code sets it); it glues view() lines together and breaks the samplesheet test. CI does not set CLAUDECODE, so turn it off here to match CI.
export NXF_AGENT_MODE=false

REPO="$HOME/projects/P1_rnaseq-flow"
MAX_TURNS="${MAX_TURNS:-80}"
TASK_TIMEOUT="${TASK_TIMEOUT:-90m}"
PROMPT="Follow docs/AGENT_RULES.md and do the next unchecked task in docs/TASKS.md"

cd "$REPO"

# Which task is next? (first "- [ ] **ID**" line)
TASK_ID=$(grep -m1 -oE '^- \[ \] \*\*[A-Z0-9]+-[A-Z0-9]+\*\*' docs/TASKS.md | grep -oE '[A-Z0-9]+-[A-Z0-9]+' || true)
if [[ -z "$TASK_ID" ]]; then
    echo "No unchecked task in docs/TASKS.md."
    exit 3
fi

# Module tests need Docker. Docker Desktop must be running on Windows.
if ! docker info > /dev/null 2>&1; then
    echo "Docker is not running. Start Docker Desktop, then try again."
    exit 3
fi

LOG_DIR="$REPO/_claude/logs"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/$(date +%F)_${TASK_ID}.log"              # short log: start/end lines + the agent's final message
STREAM="$LOG_DIR/$(date +%F)_${TASK_ID}.stream.jsonl"  # everything, live (one JSON event per line)
touch "$LOG" "$STREAM"
# A retry on the same day appends to the same files: remember where this run starts in the stream.
STREAM_START=$(( $(wc -l < "$STREAM") + 1 ))
# The agent's final message for THIS run only. The status checks read this file and nothing else,
# because the stream also contains AGENT_RULES.md, which itself mentions both status words.
RESULT_TXT=$(mktemp)
trap 'rm -f "$RESULT_TXT"' EXIT

{
    echo "===== $(date '+%F %T') start $TASK_ID (max turns $MAX_TURNS, timeout $TASK_TIMEOUT)"
    echo "HEAD: $(git log --oneline -1)"
} >> "$LOG"
echo "Running $TASK_ID — log: $LOG"
echo "Watch it live: tail -f $STREAM | jq -rR 'fromjson? | select(.type==\"assistant\") | .message.content[]? | select(.type==\"text\") | .text'"

# timeout: stop after TASK_TIMEOUT; kill hard 60 s later if it ignores the stop.
# --settings: load the agent-only permissions (chats with Aaron do not use them).
# --permission-mode dontAsk: anything not allowed in agent/settings.json is refused, never asked.
# --output-format stream-json --verbose: write every step as it happens, not only the end.
set +e
timeout --kill-after=60s "$TASK_TIMEOUT" \
    claude -p "$PROMPT" \
        --max-turns "$MAX_TURNS" \
        --settings "$REPO/agent/settings.json" \
        --permission-mode dontAsk \
        --output-format stream-json \
        --verbose \
    >> "$STREAM" 2>> "$LOG"
STATUS=$?
set -e

# Pull out only this run's final result text (fromjson? skips any line that is not valid JSON).
tail -n +"$STREAM_START" "$STREAM" \
    | jq -rR 'fromjson? | select(.type=="result") | .result // empty' > "$RESULT_TXT" || true
SUBTYPE=$(tail -n +"$STREAM_START" "$STREAM" | jq -rR 'fromjson? | select(.type=="result") | .subtype // empty' | tail -1 || true)

{
    cat "$RESULT_TXT"
    echo "===== $(date '+%F %T') end $TASK_ID (claude exit $STATUS, result: ${SUBTYPE:-none})"
} >> "$LOG"

if [[ $STATUS -eq 124 || $STATUS -eq 137 ]]; then
    echo "$TASK_ID: timed out after $TASK_TIMEOUT." | tee -a "$LOG"
    exit 1
fi

# BLOCKED: the agent said so, or the task line is now marked [!]
if grep -q 'AGENT_STATUS: BLOCKED' "$RESULT_TXT" || grep -qE "^- \[!\] \*\*${TASK_ID}\*\*" docs/TASKS.md; then
    echo "$TASK_ID: BLOCKED. See docs/TASKS.md and $LOG" | tee -a "$LOG"
    exit 2
fi

if [[ $STATUS -ne 0 ]]; then
    echo "$TASK_ID: claude exited with $STATUS." | tee -a "$LOG"
    exit 1
fi

# DONE only counts if the task is really ticked in TASKS.md
if grep -q 'AGENT_STATUS: DONE' "$RESULT_TXT" && grep -qE "^- \[x\] \*\*${TASK_ID}\*\*" docs/TASKS.md; then
    echo "$TASK_ID: done ($(git log --oneline -1))" | tee -a "$LOG"
    exit 0
fi

echo "$TASK_ID: run ended without a DONE status and a ticked task (turn limit?)." | tee -a "$LOG"
exit 1
