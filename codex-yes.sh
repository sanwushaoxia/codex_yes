#!/bin/sh
set -eu

codex="$HOME/.local/bin/codex"

if [ "$#" -eq 0 ]; then
    set -- resume --last
fi

# Apply launch permissions in an embedded server. A shared server can resume
# an already loaded session with its existing permissions.
server_option=--no-daemon
for arg do
    case "$arg" in
        --) break ;;
        --remote|--remote=*|--no-daemon)
            server_option=
            break
            ;;
    esac
done
if [ -n "$server_option" ]; then
    set -- "$server_option" "$@"
fi

# Full access with no command approval. Use only in trusted repositories.
exec "$codex" --dangerously-bypass-approvals-and-sandbox "$@"
