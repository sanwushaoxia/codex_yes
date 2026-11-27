#!/bin/sh
set -eu

# Select the official reviewer for this invocation. Codex resolves the
# approval policy and sandbox settings from its usual configuration.
exec codex -c 'approvals_reviewer="auto_review"' "$@"
