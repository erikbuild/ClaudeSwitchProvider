#!/usr/bin/env bash
# ABOUTME: Swaps ~/.claude/settings.json between named provider profiles.
# ABOUTME: Profiles live in ~/.claude/profiles/settings.<name>.json.

set -euo pipefail

SETTINGS="$HOME/.claude/settings.json"
PROFILE_DIR="$HOME/.claude/profiles"
BACKUP="$SETTINGS.bak"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
EXAMPLES_DIR="$SCRIPT_DIR/examples"

usage() {
    cat <<EOF
Usage: $(basename "$0") <command> [args]

Commands:
  <name>          Activate profile ~/.claude/profiles/settings.<name>.json
  switch <name>   Same, explicit form
  list            List available profiles and mark the active one
  status          Show the active profile
  init            Copy any missing example profiles into ~/.claude/profiles/
  edit [<name>]   Open profile(s) in \$EDITOR (all if no name given)

Provider reference (matching the /login menu):
  subscription   Claude Pro / Max / Team / Enterprise (OAuth via /login)
  console        Anthropic Console - API usage billing (ANTHROPIC_API_KEY)
  bedrock        AWS Bedrock (CLAUDE_CODE_USE_BEDROCK + AWS creds)
  foundry        Microsoft Foundry (CLAUDE_CODE_USE_FOUNDRY + Azure auth)
  vertex         Google Vertex AI (CLAUDE_CODE_USE_VERTEX + GCP ADC)

Restart Claude Code after switching for changes to take effect.
EOF
}

profile_path() { echo "$PROFILE_DIR/settings.$1.json"; }

valid_name() {
    [[ "$1" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
}

list_profiles() {
    [ -d "$PROFILE_DIR" ] || return 0
    shopt -s nullglob
    local f name
    for f in "$PROFILE_DIR"/settings.*.json; do
        name="${f##*/settings.}"; name="${name%.json}"
        echo "$name"
    done
    shopt -u nullglob
}

active_name() {
    [ -f "$SETTINGS" ] || { echo "none"; return; }
    local name
    while IFS= read -r name; do
        [ -z "$name" ] && continue
        if cmp -s "$SETTINGS" "$(profile_path "$name")"; then
            echo "$name"; return
        fi
    done < <(list_profiles)
    echo "custom"
}

require_jq() {
    command -v jq >/dev/null 2>&1 || { echo "jq is required but not found in PATH." >&2; exit 1; }
}

cmd_list() {
    local active names
    active=$(active_name)
    names=$(list_profiles)
    if [ -z "$names" ]; then
        echo "No profiles in $PROFILE_DIR."
        echo "Run '$(basename "$0") init' to scaffold example profiles."
        return
    fi
    local name
    while IFS= read -r name; do
        if [ "$name" = "$active" ]; then
            echo "* $name  (active)"
        else
            echo "  $name"
        fi
    done <<< "$names"
    [ "$active" = "custom" ] && echo "  (settings.json does not match any profile)" || true
}

cmd_status() {
    echo "Active profile: $(active_name)"
    echo "Profile dir:    $PROFILE_DIR"
    [ -f "$BACKUP" ] && echo "Last backup:    $BACKUP" || true
}

cmd_init() {
    require_jq
    mkdir -p "$PROFILE_DIR"
    if [ ! -d "$EXAMPLES_DIR" ]; then
        echo "Examples dir missing: $EXAMPLES_DIR" >&2
        exit 1
    fi
    if [ ! -f "$SETTINGS" ]; then
        echo "No $SETTINGS found — launch Claude Code at least once so it can create this file." >&2
        exit 1
    fi
    shopt -s nullglob
    local src base dst copied=0
    for src in "$EXAMPLES_DIR"/settings.*.json; do
        base=$(basename "$src")
        dst="$PROFILE_DIR/$base"
        if [ -f "$dst" ]; then
            echo "  keep   $base"
        else
            jq --slurpfile ex "$src" 'del(.env, .model) + $ex[0]' "$SETTINGS" > "$dst"
            echo "  wrote  $base (merged your plugins/settings with the $base template)"
            copied=$((copied + 1))
        fi
    done
    shopt -u nullglob
    echo "Initialized $copied new profile(s) in $PROFILE_DIR"
}

cmd_edit() {
    : "${EDITOR:=vi}"
    if [ $# -eq 0 ]; then
        local files=() name
        while IFS= read -r name; do
            [ -z "$name" ] && continue
            files+=("$(profile_path "$name")")
        done < <(list_profiles)
        [ ${#files[@]} -gt 0 ] || { echo "No profiles to edit. Run init first." >&2; exit 1; }
        "$EDITOR" "${files[@]}"
    else
        valid_name "$1" || { echo "Invalid profile name: $1" >&2; exit 2; }
        local p; p=$(profile_path "$1")
        [ -f "$p" ] || { echo "Profile missing: $p" >&2; exit 1; }
        "$EDITOR" "$p"
    fi
}

check_env_for() {
    case "$1" in
        bedrock)
            [ -n "${AWS_BEARER_TOKEN_BEDROCK:-}" ] || [ -n "${AWS_ACCESS_KEY_ID:-}" ] || \
                echo "Warning: no AWS credentials found in shell env (AWS_BEARER_TOKEN_BEDROCK or AWS_ACCESS_KEY_ID)." >&2
            ;;
        console)
            [ -n "${ANTHROPIC_API_KEY:-}" ] || \
                echo "Warning: ANTHROPIC_API_KEY is not set in this shell." >&2
            ;;
        vertex)
            [ -n "${ANTHROPIC_VERTEX_PROJECT_ID:-}" ] || \
                echo "Warning: ANTHROPIC_VERTEX_PROJECT_ID is not set in this shell." >&2
            ;;
        foundry)
            echo "Note: Foundry requires Azure auth configured in your shell env. See README." >&2
            ;;
    esac
}

cmd_switch() {
    local name="$1"
    valid_name "$name" || { echo "Invalid profile name: $name" >&2; exit 2; }
    local src; src=$(profile_path "$name")
    if [ ! -f "$src" ]; then
        echo "Profile missing: $src" >&2
        local avail; avail=$(list_profiles | tr '\n' ' ')
        [ -n "$avail" ] && echo "Available: $avail" >&2
        exit 1
    fi
    require_jq
    jq empty "$src" >/dev/null 2>&1 || { echo "Profile $src is not valid JSON." >&2; exit 1; }
    [ -f "$SETTINGS" ] && cp "$SETTINGS" "$BACKUP"
    cp "$src" "$SETTINGS"
    echo "Switched to '$name'. Restart Claude Code to apply."
    check_env_for "$name"
}

case "${1:-}" in
    ""|-h|--help) usage ;;
    list)         cmd_list ;;
    status)       cmd_status ;;
    init)         cmd_init ;;
    edit)         shift; cmd_edit "$@" ;;
    switch)       shift; [ $# -eq 1 ] || { usage; exit 2; }; cmd_switch "$1" ;;
    *)            cmd_switch "$1" ;;
esac
