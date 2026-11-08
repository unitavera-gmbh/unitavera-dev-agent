#!/usr/bin/env bash
# Container entrypoint: clone repo -> Claude implements one issue -> PR -> exit.
# Required env: REPO (owner/name), ISSUE, GH_TOKEN, CLAUDE_CODE_OAUTH_TOKEN or ANTHROPIC_API_KEY
# Optional env: MODEL (haiku|sonnet|opus, default sonnet), BASE_BRANCH, AGENT_TIMEOUT, GIT_USER_NAME, GIT_USER_EMAIL
set -euo pipefail

: "${REPO:?REPO (owner/name) required}"
: "${ISSUE:?ISSUE number required}"
: "${GH_TOKEN:?GH_TOKEN required}"
if [[ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}${ANTHROPIC_API_KEY:-}" ]]; then
  echo "CLAUDE_CODE_OAUTH_TOKEN or ANTHROPIC_API_KEY required" >&2
  exit 2
fi

MODEL="${MODEL:-sonnet}"
BASE_BRANCH="${BASE_BRANCH:-main}"
BRANCH="agent/issue-${ISSUE}"
TIMEOUT="${AGENT_TIMEOUT:-3h}"
STAMP="$(date +%Y%m%d-%H%M%S)"
RUN_ID="issue-${ISSUE}-${STAMP}"
LOG="/logs/${RUN_ID}.jsonl"
TXT="/logs/${RUN_ID}.txt"

log()   { echo "[agent #${ISSUE}] $*" | tee -a "$TXT"; }
label() { gh issue edit "$ISSUE" -R "$REPO" "$@" >/dev/null || true; }
fail() {
  log "FAILED: $1"
  label --remove-label agent-in-progress --add-label agent-failed
  gh issue comment "$ISSUE" -R "$REPO" \
    --body "🤖 Agent run failed (model: \`$MODEL\`): $1. Log on host: \`$RUN_ID\`" >/dev/null || true
  exit 1
}

log "start: repo=$REPO model=$MODEL"
gh auth setup-git
git config --global user.name  "${GIT_USER_NAME:-dev-agent}"
git config --global user.email "${GIT_USER_EMAIL:-dev-agent@users.noreply.github.com}"

cd /work
gh repo clone "$REPO" repo -- --filter=blob:none -q || fail "clone failed"
cd repo

PR_NUMBER=""
if git ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1; then
  git switch -q "$BRANCH"            # rework run, e.g. after review feedback
  PR_NUMBER="$(gh pr list -R "$REPO" --head "$BRANCH" --state open --json number -q '.[0].number')"
else
  git switch -q -c "$BRANCH" "origin/$BASE_BRANCH"
fi

if [[ -f mise.toml || -f .mise.toml || -f .tool-versions ]]; then
  mise trust -q . && mise install || fail "mise install failed"
fi

REWORK=""
if [[ -n "$PR_NUMBER" ]]; then
  REWORK="This is a REWORK run: PR #${PR_NUMBER} already exists for this branch. Read all review feedback first:
   gh pr view ${PR_NUMBER} --comments   and   gh api repos/${REPO}/pulls/${PR_NUMBER}/comments
   Address every point, push, then post a PR comment summarising what you changed."
fi

PROMPT="You are an autonomous developer working on GitHub issue #${ISSUE} of ${REPO}.
You are in a fresh clone at $(pwd) on branch ${BRANCH} (base: ${BASE_BRANCH}).
No human is available during this run. Work completely autonomously and do not ask questions in the terminal.

1. Read CLAUDE.md and AGENTS.md (if present) and follow the architecture rules strictly.
2. Read the issue: gh issue view ${ISSUE} -R ${REPO} --comments
   ${REWORK}
3. If the issue is too unclear to implement safely, post ONE issue comment with concrete questions
   (gh issue comment ${ISSUE}), make no code changes, and end your final message with the word NEEDS_INFO.
4. Write tests first, then implement. Keep the change scoped to this issue.
5. Run the relevant tests and linters until they pass. Never skip, delete or weaken tests to get green.
6. Commit with messages referencing #${ISSUE}, then: git push -u origin ${BRANCH}
7. If no PR exists yet: gh pr create --base ${BASE_BRANCH} --head ${BRANCH}
   with title '<concise title> (#${ISSUE})' and a body containing: summary of the change,
   'Closes #${ISSUE}', how it was tested (paste the test summary output), and points the reviewer should check.
8. Never put secrets or tokens from the environment into code, commits, comments or the PR."

log "running claude (timeout $TIMEOUT)"
RC=0
timeout "$TIMEOUT" claude -p "$PROMPT" \
  --model "$MODEL" \
  --dangerously-skip-permissions \
  --output-format stream-json --verbose \
  > "$LOG" 2> "${LOG%.jsonl}.err" || RC=$?

RESULT="$(jq -rs 'map(select(.type? == "result")) | last | .result // ""' "$LOG" 2>/dev/null || true)"

if [[ "$RESULT" == *NEEDS_INFO* ]]; then
  log "agent asked for clarification"
  label --remove-label agent-in-progress --add-label agent-needs-info
  exit 0
fi

PR_URL="$(gh pr list -R "$REPO" --head "$BRANCH" --state open --json url -q '.[0].url')"
[[ -n "$PR_URL" ]] || fail "no PR was created (claude exit code $RC)"

label --remove-label agent-in-progress --add-label agent-pr-open
log "done: $PR_URL"
