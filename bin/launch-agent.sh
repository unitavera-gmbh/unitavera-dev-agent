#!/usr/bin/env bash
# Host side. Usage: launch-agent <owner/repo> <issue> [haiku|sonnet|opus]
# Starts one disposable agent container in the background (removed when it exits).
#
# Secrets: ~/.config/dev-agent/agent.env (shared), then optionally
#          ~/.config/dev-agent/repos/<owner>__<repo>.env (per repo, overrides shared values).
set -euo pipefail

REPO="${1:?usage: launch-agent <owner/repo> <issue> [haiku|sonnet|opus]}"
ISSUE="${2:?usage: launch-agent <owner/repo> <issue> [haiku|sonnet|opus]}"
MODEL="${3:-sonnet}"
[[ "$REPO" == */* ]] || { echo "repo must be owner/name"; exit 2; }

CONF="${DEV_AGENT_HOME:-$HOME/.config/dev-agent}"
# shellcheck source=/dev/null
source "$CONF/config"   # IMAGE, MAX_AGENTS, AGENT_CPUS, AGENT_MEMORY

SLUG="${REPO/\//__}"                       # owner__repo
NAME="dev-agent-${SLUG//_/-}-${ISSUE}"     # valid docker container name

if docker ps -q --filter "label=dev-agent.repo=$REPO" --filter "label=dev-agent.issue=$ISSUE" | grep -q .; then
  echo "agent for $REPO#$ISSUE is already running"; exit 4
fi
running="$(docker ps -q --filter label=dev-agent.issue | wc -l)"
if (( running >= ${MAX_AGENTS:-3} )); then
  echo "capacity reached ($running agents running)"; exit 3
fi

ENV_FILES=(--env-file "$CONF/agent.env")
[[ -f "$CONF/repos/$SLUG.env" ]] && ENV_FILES+=(--env-file "$CONF/repos/$SLUG.env")

mkdir -p "$CONF/logs/$SLUG"
docker run -d --rm --pull "${PULL_POLICY:-always}" \
  --name "$NAME" \
  --label "dev-agent.repo=$REPO" \
  --label "dev-agent.issue=$ISSUE" \
  --label "dev-agent.model=$MODEL" \
  "${ENV_FILES[@]}" \
  -e REPO="$REPO" -e ISSUE="$ISSUE" -e MODEL="$MODEL" \
  -v dev-agent-cache:/home/agent/.cache \
  -v "$CONF/logs/$SLUG:/logs" \
  --cpus "${AGENT_CPUS:-2}" --memory "${AGENT_MEMORY:-6g}" \
  "$IMAGE"
