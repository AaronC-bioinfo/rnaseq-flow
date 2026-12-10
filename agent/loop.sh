#!/usr/bin/env bash
# Run tasks one after another until something says stop.
# Start it inside tmux so it keeps going when you close the terminal:
#   tmux new -s agent 'agent/loop.sh'      (detach: Ctrl-b then d;  come back: tmux attach -t agent)
#
# It stops when:
#   - every task is [x]
#   - a file named STOP exists in the repo root   (touch STOP)
#   - a task is BLOCKED ([!] in docs/TASKS.md)
#   - run_task.sh fails twice in a row
#   - run_task.sh cannot start (for example Docker is not running)
set -uo pipefail

REPO="$HOME/projects/P1_rnaseq-flow"
PAUSE=60
cd "$REPO"

fails=0
while true; do
    if [[ -f STOP ]]; then
        echo "STOP file found. Stopping. (rm STOP to allow runs again)"
        exit 0
    fi
    if grep -qE '^- \[!\]' docs/TASKS.md; then
        echo "A task is BLOCKED:"
        grep -E '^- \[!\]' docs/TASKS.md
        exit 2
    fi
    if ! grep -qE '^- \[ \]' docs/TASKS.md; then
        echo "All tasks are done."
        exit 0
    fi

    agent/run_task.sh
    rc=$?

    case $rc in
        0) fails=0 ;;
        2) echo "Stopping: task BLOCKED."; exit 2 ;;
        3) echo "Stopping: run_task.sh could not start."; exit 3 ;;
        *)
            fails=$((fails + 1))
            echo "run_task.sh failed ($fails in a row)."
            if [[ $fails -ge 2 ]]; then
                echo "Stopping: two failures in a row. Check the newest log in _claude/logs/."
                exit 1
            fi
            ;;
    esac

    echo "Waiting ${PAUSE} s before the next task… (touch STOP to end the loop)"
    sleep "$PAUSE"
done
