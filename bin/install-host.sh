#!/usr/bin/env bash
# One-time host setup: config dir, secrets templates, launcher on PATH, coordinator skill (user-level).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="${DEV_AGENT_HOME:-$HOME/.config/dev-agent}"

mkdir -p "$CONF/logs" "$CONF/repos" "$HOME/.local/bin" "$HOME/.claude/skills"
[[ -f "$CONF/config" ]]    || cp "$HERE/templates/config"    "$CONF/config"
[[ -f "$CONF/agent.env" ]] || cp "$HERE/templates/agent.env" "$CONF/agent.env"
[[ -f "$CONF/repos/EXAMPLE-owner__repo.env" ]] || cp "$HERE/templates/repo.env" "$CONF/repos/EXAMPLE-owner__repo.env"
chmod 700 "$CONF" "$CONF/repos"
chmod 600 "$CONF/agent.env" "$CONF"/repos/*.env

ln -sf "$HERE/bin/launch-agent.sh"  "$HOME/.local/bin/launch-agent"
ln -sf "$HERE/bin/create-labels.sh" "$HOME/.local/bin/dev-agent-labels"
rm -rf "$HOME/.claude/skills/dispatch-issues"
cp -r "$HERE/coordinator/dispatch-issues" "$HOME/.claude/skills/dispatch-issues"

echo "Done. Now edit:"
echo "  $CONF/config               (IMAGE, MAX_AGENTS)"
echo "  $CONF/agent.env            (Claude token, default GitHub token, git identity)"
echo "  $CONF/repos/<owner>__<repo>.env   (optional per-repo token and secrets)"
