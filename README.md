# ClaudeSwitchProvider

Swap Claude Code between an **AWS Bedrock** backend and your **Claude Max** subscription by flipping `~/.claude/settings.json` between two saved profiles.

## Why

Claude Code reads provider configuration (`CLAUDE_CODE_USE_BEDROCK`, `AWS_REGION`, `AWS_BEARER_TOKEN_BEDROCK`, default model IDs, etc.) from the `env` block in `~/.claude/settings.json` on startup. To switch providers you either hand-edit that file or keep two versions lying around. This script does the second thing, cleanly.

## Requirements

- macOS or Linux with `bash` and `jq` (macOS ships a compatible `jq` at `/usr/bin/jq`).
- An existing `~/.claude/settings.json`.

## Install

Clone the repo and wire it into your shell:

```sh
git clone https://github.com/erikbuild/ClaudeSwitchProvider.git ~/Code/ClaudeSwitchProvider
```

Then add these two lines near the bottom of `~/.zshrc` (or your shell's rc file):

```sh
[ -f "$HOME/.claude/secrets.env" ] && source "$HOME/.claude/secrets.env"
alias claude-switch="$HOME/Code/ClaudeSwitchProvider/switch-provider.sh"
```

The first line loads your Bedrock token from a local, gitignored secrets file (see next section). The second line makes the script available as `claude-switch`. Open a new terminal or `source ~/.zshrc`.

## Secrets

The Bedrock token is **not** stored in the profile file or in `~/.claude/settings.json`. Instead it lives in `~/.claude/secrets.env` and is exported into your shell environment, where Claude Code picks it up like any other env var.

Create `~/.claude/secrets.env` once:

```sh
umask 077
cat > ~/.claude/secrets.env <<'EOF'
export AWS_BEARER_TOKEN_BEDROCK="<your-bedrock-api-key>"
EOF
chmod 600 ~/.claude/secrets.env
```

This file should **never** be committed. Keep it in `~/.claude/`, not in this repo directory.

If `claude-switch bedrock` is run in a shell where `AWS_BEARER_TOKEN_BEDROCK` isn't set, it prints a warning — the switch still happens, but Bedrock calls will 401 until the env var is available.

## First-time setup

Run this once, from a shell where `~/.claude/settings.json` is already configured for one of the providers (typically Bedrock):

```sh
claude-switch init
```

This creates:

- `~/.claude/profiles/settings.bedrock.json` — a copy of your current settings with `AWS_BEARER_TOKEN_BEDROCK` stripped from the `env` block.
- `~/.claude/profiles/settings.max.json` — a copy with the `env` block removed entirely and `model` set to `claude-opus-4-7`.

Re-running `init` is safe: existing profile files are left alone.

Review both files and tweak the `model` / any other keys to taste:

```sh
claude-switch edit     # opens both profiles in $EDITOR
```

## Usage

```sh
claude-switch bedrock   # switch Claude Code to AWS Bedrock
claude-switch max       # switch Claude Code to Claude Max
claude-switch status    # show which profile is active
claude-switch edit      # open both profile files in $EDITOR
claude-switch init      # create profiles from current settings (one-time)
```

**You must restart Claude Code after switching** — the env block is only read at process start.

## What the script does

1. Validates the target profile is valid JSON.
2. Copies the current `~/.claude/settings.json` to `~/.claude/settings.json.bak`.
3. Copies the chosen profile over `~/.claude/settings.json`.

`status` compares the active settings file byte-for-byte against each profile and reports `bedrock`, `max`, or `custom` (anything else, e.g. if you've hand-edited since the last switch).

## Files it touches

| Path | Purpose |
| --- | --- |
| `~/.claude/settings.json` | Claude Code's live settings (swapped on every switch) |
| `~/.claude/settings.json.bak` | Last-known settings, written before each swap |
| `~/.claude/profiles/settings.bedrock.json` | Canonical Bedrock profile (no secrets) |
| `~/.claude/profiles/settings.max.json` | Canonical Max profile |
| `~/.claude/secrets.env` | Bedrock API token, sourced by your shell (chmod 600, never committed) |

Nothing outside `~/.claude/` is modified.

## Uninstall

```sh
rm -rf ~/.claude/profiles
rm -f  ~/.claude/settings.json.bak
rm -f  ~/.claude/secrets.env
rm -rf ~/Code/ClaudeSwitchProvider
```

Then remove the `claude-switch` alias and the `secrets.env` source line from `~/.zshrc`.
