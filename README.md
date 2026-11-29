# unitavera-dev-agent

A generic, disposable Docker environment for autonomous Claude Code agents. Each container works one GitHub issue in any repo and exits when done.

```
coordinator (Claude Code in any repo folder, /loop + dispatch-issues skill)
   └─ launch-agent <owner/repo> <issue> <model>   → docker run --rm ghcr.io/unitavera-gmbh/dev-agent
        └─ agent-run.sh: clone repo → branch agent/issue-N → mise install
             → claude -p (model chosen by coordinator) → tests → push → PR → exit → container removed
```

- `Dockerfile`: Debian with mise, gh, claude and chromium. Node and Python are fallbacks; the repo's `mise.toml` decides the versions actually used.
- `agent-run.sh`: the container entrypoint. It handles both new issues and rework on an existing PR.
- `bin/launch-agent.sh`: the host launcher, with a global concurrency limit and resource limits.
- `bin/install-host.sh`: one-time host setup in `~/.config/dev-agent/`.
- `bin/create-labels.sh`: creates the workflow labels in a target repo.
- `coordinator/dispatch-issues/SKILL.md`: the coordinator's playbook, installed as a user-level skill.
- `.github/workflows/build-image.yml`: builds the image and publishes it to `ghcr.io/<owner>/dev-agent`.
  The package is public, so pulling it needs no `docker login`.

Secrets live in `~/.config/dev-agent/agent.env` (shared) and `~/.config/dev-agent/repos/<owner>__<repo>.env` (per repo, optional).
Logs go to `~/.config/dev-agent/logs/<owner>__<repo>/`.

Labels: `agent-ready` → `agent-in-progress` → `agent-pr-open`. Side states are `agent-needs-info`, `agent-failed` and `agent-rework`.

## Requirements for a target repo
- A `CLAUDE.md` (and/or `AGENTS.md`) with architecture rules and the commands to run tests and lint.
- A `mise.toml` with the toolchain versions.
- Labels created with `dev-agent-labels owner/repo`.
