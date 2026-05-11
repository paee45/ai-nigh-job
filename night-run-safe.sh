#!/usr/bin/env zsh
# night-run-safe.sh — Unattended Opencode job in a throwaway clone
# Your primary repo is NEVER touched. Changes are reviewed before merge.
#
# Usage:  ./night-run-safe.sh "your task description"
#         ./night-run-safe.sh "$(cat task.txt)"
#
# Workflow:
#   1. Clones THIS repo into a temp directory
#   2. Creates an ai/* branch inside the clone
#   3. Runs Opencode nightjob agent there
#   4. Generates a patch file you can review and apply manually

set -euo pipefail

# ── Config ────────────────────────────────────────────────────────────────────
SOURCE_REPO="/Users/pa/Documents/_Pa/devop/ai-nigh-job"
CLONE_BASE="/tmp/opencode-night"
PATCH_OUT="$SOURCE_REPO/night-patches"
# ──────────────────────────────────────────────────────────────────────────────

TASK="${1:-}"
if [[ -z "$TASK" ]]; then
  echo "Usage: ./night-run-safe.sh \"task description\""
  exit 1
fi

# Ensure we always start from the real repo
if [[ ! -d "$SOURCE_REPO/.git" ]]; then
  echo "ERROR: Source repo not found at $SOURCE_REPO"
  exit 1
fi

# Create a fresh dated clone directory
TIMESTAMP=$(date +%Y-%m-%d-%H%M)
CLONE_DIR="$CLONE_BASE/$TIMESTAMP"
BRANCH="ai/night-$TIMESTAMP"

mkdir -p "$CLONE_BASE"
mkdir -p "$PATCH_OUT"

echo "=== Night-run (safe clone mode) ==="
echo "Source : $SOURCE_REPO"
echo "Clone  : $CLONE_DIR"
echo "Branch : $BRANCH"
echo "Task   : $TASK"
echo ""

# ── Clone + branch ────────────────────────────────────────────────────────────
echo "[1/4] Cloning repo into temp directory..."
git clone --local "$SOURCE_REPO" "$CLONE_DIR"
cd "$CLONE_DIR"
git checkout -b "$BRANCH"

# ── Run Opencode in the clone ─────────────────────────────────────────────────
echo ""
echo "[2/4] Running Opencode nightjob agent in clone..."
opencode run --agent nightjob "$TASK"

# ── Generate patch ────────────────────────────────────────────────────────────
echo ""
echo "[3/4] Generating patch file for review..."
PATCH_FILE="$PATCH_OUT/$TIMESTAMP.patch"
git diff HEAD > "$PATCH_FILE"

if [[ ! -s "$PATCH_FILE" ]]; then
  echo "No changes produced — nothing to patch."
  rm -f "$PATCH_FILE"
else
  PATCH_SIZE=$(wc -l < "$PATCH_FILE")
  echo "Patch saved: $PATCH_FILE ($PATCH_SIZE lines)"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "[4/4] Summary of changes in clone:"
git diff --stat HEAD

echo ""
echo "=== Done. Your primary repo was NOT touched. ==="
echo ""
echo "To review the patch:"
echo "  cat $PATCH_FILE | less"
echo ""
echo "To apply the patch to your real repo:"
echo "  cd $SOURCE_REPO"
echo "  git apply $PATCH_FILE"
echo ""
echo "To delete the clone when done:"
echo "  rm -rf $CLONE_DIR"
