#!/usr/bin/env bash
# ABOUTME: Swaps ~/.claude/settings.json between Bedrock and Claude Max profiles.
# ABOUTME: Canonical profiles live in ~/.claude/profiles/; a .bak of the prior settings is kept.

set -euo pipefail

SETTINGS="$HOME/.claude/settings.json"
PROFILE_DIR="$HOME/.claude/profiles"
BEDROCK="$PROFILE_DIR/settings.bedrock.json"
MAX="$PROFILE_DIR/settings.max.json"
BACKUP="$SETTINGS.bak"

usage() {
    cat <<EOF
Usage: $(basename "$0") {bedrock|max|status|init|edit}

  bedrock   Switch Claude Code to AWS Bedrock
  max       Switch Claude Code to Claude Max subscription
  status    Show which profile is currently active
  init      Create profile files from the current settings.json
            (safe to re-run; will not clobber existing profiles)
  edit      Open both profile files in \$EDITOR

Restart Claude Code after switching for changes to take effect.

Profiles: $PROFILE_DIR
EOF
}

active_profile() {
    if [ ! -f "$SETTINGS" ]; then
        echo "none"; return
    fi
    if [ -f "$BEDROCK" ] && cmp -s "$SETTINGS" "$BEDROCK"; then
        echo "bedrock"
    elif [ -f "$MAX" ] && cmp -s "$SETTINGS" "$MAX"; then
        echo "max"
    else
        echo "custom (does not match either profile)"
    fi
}

require_jq() {
    command -v jq >/dev/null 2>&1 || { echo "jq is required but not found in PATH." >&2; exit 1; }
}

cmd_status() {
    echo "Active profile: $(active_profile)"
    [ -f "$BEDROCK" ] && echo "  bedrock profile: $BEDROCK" || echo "  bedrock profile: MISSING (run: $(basename "$0") init)"
    [ -f "$MAX" ]     && echo "  max profile:     $MAX"     || echo "  max profile:     MISSING (run: $(basename "$0") init)"
    [ -f "$BACKUP" ]  && echo "  last backup:     $BACKUP" || true
}

cmd_init() {
    require_jq
    mkdir -p "$PROFILE_DIR"
    if [ ! -f "$SETTINGS" ]; then
        echo "No $SETTINGS found; nothing to init from." >&2
        exit 1
    fi

    if [ -f "$BEDROCK" ]; then
        echo "Bedrock profile already exists at $BEDROCK (leaving alone)."
    else
        jq 'del(.env.AWS_BEARER_TOKEN_BEDROCK)' "$SETTINGS" > "$BEDROCK"
        echo "Wrote $BEDROCK (token stripped — set AWS_BEARER_TOKEN_BEDROCK in your shell env)."
    fi

    if [ -f "$MAX" ]; then
        echo "Max profile already exists at $MAX (leaving alone)."
    else
        jq 'del(.env) | .model = "claude-opus-4-7"' "$SETTINGS" > "$MAX"
        echo "Wrote $MAX (env removed, model set to claude-opus-4-7 — edit if needed)."
    fi
}

cmd_edit() {
    : "${EDITOR:=vi}"
    [ -f "$BEDROCK" ] || { echo "Missing $BEDROCK — run init first." >&2; exit 1; }
    [ -f "$MAX" ]     || { echo "Missing $MAX — run init first." >&2; exit 1; }
    "$EDITOR" "$BEDROCK" "$MAX"
}

cmd_switch() {
    local target="$1" src
    case "$target" in
        bedrock) src="$BEDROCK" ;;
        max)     src="$MAX" ;;
    esac
    if [ ! -f "$src" ]; then
        echo "Profile missing: $src" >&2
        echo "Run '$(basename "$0") init' first." >&2
        exit 1
    fi
    require_jq
    jq empty "$src" >/dev/null 2>&1 || { echo "Profile $src is not valid JSON." >&2; exit 1; }

    if [ -f "$SETTINGS" ]; then
        cp "$SETTINGS" "$BACKUP"
    fi
    cp "$src" "$SETTINGS"
    echo "Switched to '$target'. Restart Claude Code to apply."

    if [ "$target" = "bedrock" ] && [ -z "${AWS_BEARER_TOKEN_BEDROCK:-}" ]; then
        echo "Warning: AWS_BEARER_TOKEN_BEDROCK is not set in this shell." >&2
        echo "         Bedrock calls will fail until it is exported (e.g. via ~/.claude/secrets.env)." >&2
    fi
}

case "${1:-}" in
    bedrock|max)  cmd_switch "$1" ;;
    status)       cmd_status ;;
    init)         cmd_init ;;
    edit)         cmd_edit ;;
    -h|--help|"") usage ;;
    *)            usage; exit 2 ;;
esac
