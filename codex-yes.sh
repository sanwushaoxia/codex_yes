#!/bin/sh
set -eu

# Auto-approve everything: no human approval, no Guardian review, no sandbox.
# EXTREMELY DANGEROUS: only use in trusted repos / disposable containers.
exec "$HOME/.local/bin/codex" --dangerously-bypass-approvals-and-sandbox "$@"
