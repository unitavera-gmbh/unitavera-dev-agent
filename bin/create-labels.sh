#!/usr/bin/env bash
# Usage: create-labels.sh owner/repo   — creates the labels the agent workflow uses
set -euo pipefail
R="${1:?usage: create-labels.sh owner/repo}"
mk() { gh label create "$1" -R "$R" --color "$2" --description "$3" --force; }
mk agent-ready       0E8A16 "Ready to be picked up by an agent"
mk agent-in-progress FBCA04 "An agent container is working on this"
mk agent-pr-open     1D76DB "Agent opened a PR, waiting for review"
mk agent-needs-info  D93F0B "Agent asked a question in the comments"
mk agent-failed      B60205 "Agent run failed, see comment"
mk agent-rework      5319E7 "PR has review feedback; agent should rework"
mk priority/high     B60205 "Do first"
mk priority/low      C2E0C6 "Do last"
