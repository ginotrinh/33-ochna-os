#!/usr/bin/env bash
# OCHNA-A012: read and write the kernel status (built=, checked=) kept in the file `status` on the
# branch kernel-status, so that main can require the pull request checks while the scheduled run still records.
# Usage: kernel/state.sh get <key>
#        kernel/state.sh set <commit message> <key=value>...   (needs a clone that may push to origin)
# Exit: 0 done | 1 key missing or a git or network failure | 2 usage
set -euo pipefail
BRANCH=kernel-status
REPO="${GITHUB_REPOSITORY:-ginotrinh/33-ochna-os}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

case "${1:-}" in
get)
    key="${2:?key}"
    # read over HTTPS: works without git and as root; GitHub may serve a copy up to a few minutes old
    url="https://raw.githubusercontent.com/$REPO/$BRANCH/status"
    value="$(curl -fsSL "$url" | sed -n "s/^$key=//p")"
    [ -n "$value" ] || { echo "kernel/state.sh: no $key in $url" >&2; exit 1; }
    printf '%s\n' "$value"
    ;;
set)
    message="${2:?commit message}"
    shift 2
    [ "$#" -gt 0 ] || { echo "usage: $0 set <message> <key=value>..." >&2; exit 2; }
    git -C "$ROOT" fetch -q --depth 1 origin "$BRANCH"
    tree="$(mktemp -d)/status"
    trap 'git -C "$ROOT" worktree remove --force "$tree" 2>/dev/null || true' EXIT
    git -C "$ROOT" worktree add -q --detach "$tree" FETCH_HEAD
    for pair in "$@"; do
        grep -q "^${pair%%=*}=" "$tree/status" || { echo "kernel/state.sh: no key ${pair%%=*}" >&2; exit 1; }
        sed -i "s/^${pair%%=*}=.*/$pair/" "$tree/status"
    done
    if git -C "$tree" diff --quiet; then
        echo "kernel/state.sh: nothing to record"
        exit 0
    fi
    git -C "$tree" -c user.name="github-actions[bot]" \
        -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -qam "$message"
    git -C "$tree" push -q origin "HEAD:$BRANCH"
    ;;
*)
    echo "usage: $0 get <key> | set <message> <key=value>..." >&2
    exit 2
    ;;
esac
