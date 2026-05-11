#!/usr/bin/env zsh
# night-run.sh — Run an unattended Opencode job on a safe Git branch
# Usage:  ./night-run.sh "your task description here"
#         ./night-run.sh "$(cat task.txt)"

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$SCRIPT_DIR"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "ERROR: This script must run inside a git repository."
  exit 1
fi

# Optional hard lock to one workspace path.
# Set WORKSPACE_LOCK to this repo path to prevent accidental use elsewhere.
WORKSPACE_LOCK="/Users/pa/Documents/_Pa/devop/ai-nigh-job"
if [[ "$SCRIPT_DIR" != "$WORKSPACE_LOCK" ]]; then
  echo "ERROR: Workspace lock mismatch."
  echo "  Current: $SCRIPT_DIR"
  echo "  Allowed: $WORKSPACE_LOCK"
  exit 1
fi

TASK="${1:-}"
if [[ -z "$TASK" ]]; then
  echo "Usage: ./night-run.sh \"task description\""
  exit 1
fi

# --- Safety: only allowed on ai/* branches ---
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
ALLOWED_PATTERN="ai/*"   # change this pattern to lock to a specific branch name

if [[ "$CURRENT_BRANCH" == main || "$CURRENT_BRANCH" == master ]]; then
  # Auto-create a safe branch instead of running on main
  NEW_BRANCH="ai/night-$(date +%Y-%m-%d-%H%M)"
  echo "ERROR: On protected branch '$CURRENT_BRANCH'."
  echo "Creating safe branch: $NEW_BRANCH"
  git checkout -b "$NEW_BRANCH"
  CURRENT_BRANCH="$NEW_BRANCH"
elif [[ "$CURRENT_BRANCH" != ${~ALLOWED_PATTERN} ]]; then
  # Branch exists but doesn't match the allowed pattern — hard stop
  echo "ERROR: Branch '$CURRENT_BRANCH' is not allowed."
  echo "  Allowed pattern: $ALLOWED_PATTERN"
  echo "  Switch to an allowed branch first, e.g.:"
  echo "    git checkout -b ai/my-task"
  exit 1
else
  echo "Branch check passed: $CURRENT_BRANCH"
fi

# Avoid mixing unattended edits with existing local changes.
if [[ -n "$(git status --porcelain)" ]]; then
  echo "ERROR: Working tree is not clean. Commit/stash changes first."
  git status --short
  exit 1
fi

# --- Run Opencode unattended with the nightjob agent ---
echo ""
echo "Starting Opencode nightjob agent..."
echo "Task: $TASK"
echo ""

opencode run --agent nightjob "$TASK"

# --- After completion: show what changed ---
echo ""
echo "=== Changes made ==="
git diff --stat HEAD

echo ""
echo "Branch: $(git rev-parse --abbrev-ref HEAD)"
echo "Done. Review the changes above, then: git push origin HEAD"
