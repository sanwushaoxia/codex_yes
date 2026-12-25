#!/bin/sh
set -eu

codex="$HOME/.local/bin/codex"

if [ "$#" -eq 0 ]; then
    set -- resume --last
fi

# Apply launch permissions in an embedded server. A shared server can resume
# an already loaded session with its existing permissions.
server_option=--no-daemon
local_server=yes
for arg do
    case "$arg" in
        --) break ;;
        --no-daemon) server_option= ;;
        --remote|--remote=*)
            server_option=
            local_server=no
            break
            ;;
    esac
done
if [ -n "$server_option" ]; then
    set -- "$server_option" "$@"
fi

# In the local TUI, /resume can restore a thread's saved sandbox even with
# the bypass flag. Explicit config overrides also apply to those resumes.
if [ "$local_server" = yes ]; then
    set -- -c 'approval_policy="never"' -c 'sandbox_mode="danger-full-access"' "$@"
fi

# Full access with no command approval. Use only in trusted repositories.
exec "$codex" --dangerously-bypass-approvals-and-sandbox "$@"
