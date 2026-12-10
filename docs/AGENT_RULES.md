# Agent rules — read these on every run

You are the build agent for rnaseq-flow. You run headless (`claude -p`), started by `agent/run_task.sh`.
Nobody is watching. Anything not allowed in `agent/settings.json` is refused, so do not try to get around a refusal.

## 1. Start of every run
In agent mode these rules override any "ask before running" rule in CLAUDE.md.

1. Read `docs/TASKS.md` and run `git log --oneline -10` and `git status -s`.
2. Your task is the **first** line that starts with `- [ ]`. Do only that one task.
3. If its title says `(needs Aaron)`: do not try it. Go to §6 (BLOCKED).
4. If `git status -s` shows changes, they are left over from an interrupted try of this same task.
   Read them with `git diff`, keep what is right, and finish the task. Never throw work away with `git checkout`, `git restore` or `git reset`.
5. Read the files the task touches, and the code it copies its pattern from (for a module: `modules/local/fastqc/`).

## 2. Look before you code
When a task touches data (FASTQ, FASTA, GTF, TSV, counts), inspect it first and write down what you saw:
- first lines (`zcat file | head`), read counts (`zcat x.fastq.gz | wc -l` ÷ 4), file sizes (`ls -lh`), `md5sum`.
- These go into the notebook entry (§5, Work Done).

## 3. Code rules (from CLAUDE.md)
- Nextflow strict syntax. One process = one tool = one container. Containers pinned by `@sha256:` digest, never `:latest`.
- Every module emits its tool version to the `versions` topic, has an nf-test with a snapshot, and is documented in `docs/output.md` when its milestone's docs task comes.
- Snapshot only stable things. If a tool writes dates or thread-dependent numbers, snapshot names, line counts or key values instead of md5s.
- Never edit `data/` by hand. Change data only through scripts in the repo (`scripts/`, `tests/make_test_data.sh`).
- Downloads over 5 GB, a new tool to install on this machine, or anything that needs sudo: BLOCKED "needs Aaron" (§6).
- Work only inside `~/projects/P1_rnaseq-flow` (and `~/data` if a task says so).
- Temporary copies and scratch files go in work/ (git-ignored), never in the repo root.
- NXF_AGENT_MODE=false is already set by run_task.sh. Run nextflow and nf-test plainly, with no environment-variable prefix: prefixed commands are refused.

## 4. Done means all three pass
1. `nextflow lint .`
2. The task's "Done when" command.
3. `nf-test test <touched module/subworkflow folders> --profile docker` (and `tests` if `main.nf` changed).

Then:
1. Tick the task in `docs/TASKS.md`: `- [x]` plus the short hash of the commit before yours, e.g. `(after 4906da0)`.
2. **One** commit with the code and the tick: `git add <files>` (name them; never `git add -A`), then
   `git commit -m "<what> because <why>"`. No `Co-Authored-By`, no "Generated with", no AI attribution of any kind.
   Check with `git log -1 --format=%B`.
3. `git push`, wait about 15 s (`sleep 15`) so GitHub can start the run, then watch the CI run for **this exact commit**:
   `gh run watch $(gh run list --commit $(git rev-parse HEAD) --limit 1 --json databaseId -q '.[0].databaseId') --exit-status`
   (If the id comes back empty, wait 15 s more and try again, up to 3 times.)
4. If CI is red: read the failed log (`gh run view --log-failed`), add a task **at the top** of the M-list
   (`- [ ] **FIX-NN** — <what failed>`, with Goal / Files / Done when), commit that as
   "Add FIX-NN task because CI run <id> failed at <step>", push, and stop. The next run fixes it.

## 5. Notion notebook entry (every run, done or BLOCKED)
Create one page in the Research Notebook, data source `collection://49b5616c-d3d9-4411-a25f-9b89cd08c878`
(tool: `notion-create-pages` with that data source as parent). Properties:

| Property | Value |
|---|---|
| Entry Title | `<taskID> <task title>` |
| Project | `P1 RNA-seq` |
| Type | `Build` (or `Debugging` for FIX tasks) |
| Date | today |
| Work Done | short points: what you did, what you inspected and saw (§2) |
| Results / Findings | the key numbers from the task, measured not guessed: e.g. reads in / reads kept (%), mapping rate per sample, detected library type, file sizes, tests passed (`N/N`), CI run id and result |
| Decisions Made | each decision **with why** |
| Problems Encountered | what went wrong and the fix, or "none" |
| Commits | short hash + message |
| Files Produced | paths |
| Next Steps | the next task ID |

Page body: a section **"To understand"** — plain-language explanation of what was built and the idea behind it,
for someone learning. Simple words, short points, a small table where it helps. Explain any new tool flag or Nextflow/nf-test idea.

If Notion fails, write the same text to `_claude/notebook_pending/<taskID>.md` and say so in the final message.

## 6. Stuck or BLOCKED
- Stuck = the same check still fails after **2 real attempts** (two different fixes). Do not hack around it:
  no skipping tests, no deleting snapshot checks, no weakening "Done when", no `:latest`, no editing the CI to go green.
- Then: change the task line to `- [!] **<ID>** — <title> — BLOCKED: <one-line reason>`, write the Notion entry
  (Problems Encountered = what you tried and what each attempt showed), commit only TASKS.md
  ("Mark <ID> blocked because <reason>"), push, and **exit non-zero**: finish your final message with the line `AGENT_STATUS: BLOCKED`.
- Same for `(needs Aaron)` tasks and the §3 limits; reason starts with "needs Aaron:".

## 7. Never
- Commit `data/`, `_claude/`, `*Blueprint*.md`, `CLAUDE.md`, `work/`, `results/`, `STOP`.
- `sudo`, `rm -rf`, `git push --force`, `git reset --hard`, rewriting pushed history.
- Work on a second task in the same run, or edit tasks other than your own (except adding a FIX task).
- Touch `agent/` (including `agent/settings.json`), `.claude/`, `CLAUDE.md` or this file. If a rule here blocks the work, mark BLOCKED and say why.

## 8. Final message
End with three lines: `TASK: <ID>`, `RESULT: done <hash>` or `RESULT: blocked <reason>`, and `AGENT_STATUS: DONE` or `AGENT_STATUS: BLOCKED`.
