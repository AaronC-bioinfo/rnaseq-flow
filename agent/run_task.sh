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
LOG="$LOG_DIR/$(date +%F)_${TASK_ID}.log"
touch "$LOG"
# A retry on the same day appends to the same log: remember where this run starts.
START_LINE=$(( $(wc -l < "$LOG") + 1 ))
this_run() { tail -n +"$START_LINE" "$LOG"; }

{
    echo "===== $(date '+%F %T') start $TASK_ID (max turns $MAX_TURNS, timeout $TASK_TIMEOUT)"
    echo "HEAD: $(git log --oneline -1)"
} >> "$LOG"
echo "Running $TASK_ID — log: $LOG"

# timeout: stop after TASK_TIMEOUT; kill hard 60 s later if it ignores the stop.
# --settings: load the agent-only permissions (chats with Aaron do not use them).
# --permission-mode dontAsk: anything not allowed in agent/settings.json is refused, never asked.
set +e
timeout --kill-after=60s "$TASK_TIMEOUT" \
    claude -p "$PROMPT" \
        --max-turns "$MAX_TURNS" \
        --settings "$REPO/agent/settings.json" \
        --permission-mode dontAsk \
        --output-format text \
    >> "$LOG" 2>&1
STATUS=$?
set -e

echo "===== $(date '+%F %T') end $TASK_ID (claude exit $STATUS)" >> "$LOG"

if [[ $STATUS -eq 124 || $STATUS -eq 137 ]]; then
    echo "$TASK_ID: timed out after $TASK_TIMEOUT." | tee -a "$LOG"
    exit 1
fi

# BLOCKED: the agent said so, or the task line is now marked [!]
if grep -q 'AGENT_STATUS: BLOCKED' <(this_run) || grep -qE "^- \[!\] \*\*${TASK_ID}\*\*" docs/TASKS.md; then
    echo "$TASK_ID: BLOCKED. See docs/TASKS.md and $LOG" | tee -a "$LOG"
    exit 2
fi

if [[ $STATUS -ne 0 ]]; then
    echo "$TASK_ID: claude exited with $STATUS." | tee -a "$LOG"
    exit 1
fi

# DONE only counts if the task is really ticked in TASKS.md
if grep -q 'AGENT_STATUS: DONE' <(this_run) && grep -qE "^- \[x\] \*\*${TASK_ID}\*\*" docs/TASKS.md; then
    echo "$TASK_ID: done ($(git log --oneline -1))" | tee -a "$LOG"
    exit 0
fi

echo "$TASK_ID: run ended without a DONE status and a ticked task (turn limit?)." | tee -a "$LOG"
exit 1
