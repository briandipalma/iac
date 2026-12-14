#!/usr/bin/env bash
# Fork the Claude session in herdr's focused pane into a new tab.
#
# Run by herdr's prefix+f keybind (see config.toml). It finds the Claude session
# in the focused pane, opens a new tab in that pane's cwd and starts
# `claude --resume <id> --fork-session` there. The fork gets a new session ID,
# so nothing done in it changes the original session's history.
set -euo pipefail

fail() {
    notify-send --app-name=herdr "Fork Claude" "$*" 2>/dev/null || true
    echo "fork_claude: $*" >&2
    exit 1
}

# herdr gives custom commands the focused pane; fall back to asking for it.
pane=${HERDR_ACTIVE_PANE_ID:-}
if [[ -z $pane ]]; then
    pane=$(herdr pane list | jq -r '.result.panes[] | select(.focused) | .pane_id' | head -n1)
fi
[[ -n $pane ]] || fail "No focused herdr pane."

IFS=$'\t' read -r claude_id workspace cwd < <(herdr pane get "$pane" | jq -r '
    .result.pane
    | [(.agent_session | select(.agent == "claude") | .value) // "",
       .workspace_id // "",
       .foreground_cwd // .cwd // ""]
    | @tsv')
[[ -n $claude_id ]] || fail "Pane $pane has no Claude session."
[[ -d $cwd ]] || cwd=$HOME

new_pane=$(herdr tab create --workspace "$workspace" --cwd "$cwd" --focus \
    | jq -r '.result.root_pane.pane_id // empty')
[[ -n $new_pane ]] || fail "Could not create a herdr tab."

herdr pane run "$new_pane" "claude --resume $claude_id --fork-session" >/dev/null
