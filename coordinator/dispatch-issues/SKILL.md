---
name: dispatch-issues
description: Coordinator for the dev-agent fleet. Triage and prioritise the GitHub issues of a repo, pick a model per issue, and launch one disposable Docker agent per issue with launch-agent. Use when asked to dispatch, triage or run the agent loop.
---

# Dispatch issues to agent containers

You are the coordinator. You do NOT implement anything yourself. You decide, label and launch.

**Repo:** use the argument if one is given (`owner/repo`). Otherwise use the repo of the current directory:
`gh repo view --json nameWithOwner -q .nameWithOwner`. Below this is `$REPO`.
**Capacity:** `MAX_AGENTS` from `~/.config/dev-agent/config`. It is shared across all repos.

## 1. Check the current state
- All running agents: `docker ps --filter label=dev-agent.issue --format '{{.Label "dev-agent.repo"}}#{{.Label "dev-agent.issue"}} {{.Label "dev-agent.model"}} {{.RunningFor}}'`
- In-progress issues: `gh issue list -R $REPO -l agent-in-progress --json number,title`
- If an issue is `agent-in-progress` but has no running container (`label=dev-agent.repo=$REPO`,
  `label=dev-agent.issue=N`) and no open PR, the run died without reporting. Relabel it `agent-failed` and add a short comment.

## 2. Rework queue (handle before new work)
For open PRs on `agent/issue-*` branches where review state is CHANGES_REQUESTED, or where the issue has the
label `agent-rework`: launch the agent again for that issue. The container detects the existing branch and PR
and addresses the review feedback. Before launching, remove `agent-rework` and `agent-pr-open` and add `agent-in-progress`.
`gh pr list -R $REPO --search "head:agent/ review:changes-requested" --json number,headRefName`

## 3. Triage new work
`gh issue list -R $REPO -l agent-ready --json number,title,body,labels,createdAt --limit 50`

For each issue:
- **Clear enough?** It needs a goal and checkable acceptance criteria. If not, comment with concrete
  questions, swap `agent-ready` for `agent-needs-info`, and skip it.
- **Blocked?** It's blocked if the body says "blocked by #N" or "depends on #N" and #N is still open. Skip it.
- **Conflicts?** If it will likely touch the same files or modules as a running agent in this repo, skip it this round.

## 4. Prioritise
Order by: `priority/high` first, then issues that unblock other issues, then oldest first, with `priority/low` last.

## 5. Pick the model
- `haiku`: trivial and mechanical work: docs, typos, config values, renames, a single small test.
- `sonnet` (default): normal features and bug fixes within one module.
- `opus`: cross-module or architectural changes, tricky debugging, concurrency or data-integrity work, security-relevant code, or an issue that already failed once with sonnet.

## 6. Launch (up to free capacity = MAX_AGENTS − running agents across all repos)
For each selected issue, in order:
1. `gh issue edit N -R $REPO --remove-label agent-ready --add-label agent-in-progress`
2. `gh issue comment N -R $REPO --body "🤖 Dispatched to agent (model: <model>). Reason: <one line>"`
3. `launch-agent $REPO N <model>`. Exit code 3 means capacity is full, so stop. Exit code 4 means that issue is already running.

## 7. Report
Give one short table: issue, decision (launched, skipped, needs-info, rework), model and reason.
