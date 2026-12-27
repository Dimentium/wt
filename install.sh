#!/bin/bash
# Link wt into ~/.local/bin and its fish function and completions into the fish configuration.
# What is there and is not ours stays and is reported.
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd -P)"
if [ -f "$root/.git" ]; then
    echo "$root is a worktree: its links would die with it. Install from the main checkout." >&2
    exit 1
fi

status=0
link() {
    if [ "$1" -ef "$2" ]; then return; fi
    if [ -e "$2" ] || [ -L "$2" ]; then
        echo "Conflict: kept $2; it is not from here" >&2
        status=1
        return
    fi
    mkdir -p "$(dirname "$2")"
    ln -s "$1" "$2"
    echo "Linked $2"
}

fish="${XDG_CONFIG_HOME:-$HOME/.config}/fish"
link "$root/bin/wt" "$HOME/.local/bin/wt"
if [ -d "$fish" ]; then
    link "$root/functions/wt.fish" "$fish/functions/wt.fish"
    link "$root/completions/wt.fish" "$fish/completions/wt.fish"
fi
if [ -z "$(git config --global --get wt.linePattern || true)" ]; then
    echo "Note: git config --global wt.linePattern is not set, so no branch is a release line (see README.md)"
fi
exit "$status"
