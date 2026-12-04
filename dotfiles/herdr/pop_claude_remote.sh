#!/usr/bin/env bash
# Herdr side of pop_claude.py. It is piped to `bash -s` on whichever host herdr
# runs on (over ssh, or locally), so it doesn't need to be installed there.
#
#   info <kitty_public_key> <kitty_window_id>
#       Find the herdr client running in that kitty window and print, as JSON, the
#       Claude session in its focused pane, that pane's cwd, the herdr session to
#       pop it into and whether that session is already running.
#   resume <herdr_session> <claude_session_id>
#       Wait for <herdr_session> to have a focused pane, then start
#       `claude --resume <claude_session_id>` in it.
set -euo pipefail

fail() { echo "$*" >&2; exit 1; }

# herdr with --session, or the default session for "default".
hs() {
    local session=$1; shift
    if [[ $session == default ]]; then herdr "$@"; else herdr --session "$session" "$@"; fi
}

# The session a herdr client was started for, from its argv
# (`herdr --session X`, `herdr --session=X`, `herdr session attach X`, `herdr`).
client_session() {
    local arg prev=
    for arg in "$@"; do
        case $arg in --session=*) echo "${arg#--session=}"; return ;; esac
        if [[ $prev == --session || $prev == attach ]]; then echo "$arg"; return; fi
        prev=$arg
    done
    echo default
}

# Herdr clients inherit KITTY_PUBLIC_KEY (unique per kitty instance) and
# KITTY_WINDOW_ID from the kitty window they run in; the ssh kitten forwards both.
find_session() {
    local key=$1 window_id=$2 pid env matches=()
    local -a argv
    for pid in $(pgrep -u "$(id -u)" -x herdr); do
        mapfile -d '' -t argv < "/proc/$pid/cmdline" 2>/dev/null || continue
        [[ ${argv[1]:-} == server ]] && continue
        env=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null) || continue
        grep -qxF "KITTY_PUBLIC_KEY=$key" <<<"$env" || continue
        if grep -qxF "KITTY_WINDOW_ID=$window_id" <<<"$env"; then
            client_session "${argv[@]:1}"
            return
        fi
        matches+=("$(client_session "${argv[@]:1}")")
    done
    # Same kitty instance but the window id didn't match: accept it if it's unambiguous.
    (( ${#matches[@]} == 1 )) || return 1
    echo "${matches[0]}"
}

case ${1:-} in
info)
    session=$(find_session "$2" "$3") || fail "No herdr client found in the focused kitty window."
    pane=$(hs "$session" pane list | jq -r '.result.panes[] | select(.focused) | .pane_id' | head -n1)
    [[ -n $pane ]] || fail "herdr session $session has no focused pane."

    IFS=$'\t' read -r claude_id cwd < <(hs "$session" pane get "$pane" | jq -r '
        .result.pane
        | [(.agent_session | select(.agent == "claude") | .value) // "", .foreground_cwd // .cwd // ""]
        | @tsv')
    [[ -n $claude_id ]] || fail "Pane $pane in herdr session $session has no Claude session."
    [[ -d $cwd ]] || cwd=$HOME

    # One herdr session per Claude session, so popping it out again re-attaches.
    new_session="$(basename "$cwd")-claude-${claude_id:0:8}"
    running=false
    herdr session list | awk -v s="$new_session" '$1 == s && $2 == "running" { f = 1 } END { exit !f }' \
        && running=true

    jq -n --arg id "$claude_id" --arg cwd "$cwd" --arg new "$new_session" --argjson running "$running" \
        '{claude_session_id: $id, cwd: $cwd, herdr_session: $new, running: $running}'
    ;;
resume)
    new_session=$2 claude_id=$3 pane=
    for _ in $(seq 300); do
        pane=$(herdr --session "$new_session" pane list 2>/dev/null \
            | jq -r '.result.panes[]? | select(.focused) | .pane_id' | head -n1) || true
        [[ -n $pane ]] && break
        sleep 0.1
    done
    [[ -n $pane ]] || fail "herdr session $new_session did not start."
    herdr --session "$new_session" pane run "$pane" "claude --resume $claude_id" >/dev/null
    ;;
*)
    fail "usage: $0 info <kitty_public_key> <kitty_window_id> | resume <herdr_session> <claude_session_id>"
    ;;
esac
