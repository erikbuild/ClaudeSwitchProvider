# ClaudeSwitchProvider

Swap Claude Code between any of the provider backends it supports — Claude subscription, Anthropic Console, AWS Bedrock, Microsoft Foundry, Google Vertex AI — by flipping `~/.claude/settings.json` between named profiles.

## Why

Claude Code picks its backend at startup from the `env` block in `~/.claude/settings.json` (flags like `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX`, default model IDs, etc.) plus whatever credentials are in your shell environment. Changing providers means editing that file. This script keeps a separate JSON profile per provider in `~/.claude/profiles/` and copies the one you want into place.

The five profiles correspond to the options in Claude Code's `/login` menu:

| Profile | Provider | Auth source |
| --- | --- | --- |
| `subscription` | Pro / Max / Team / Enterprise | OAuth via `/login` |
| `console` | Anthropic Console (API usage billing) | `ANTHROPIC_API_KEY` in your shell env |
| `bedrock` | AWS Bedrock | `AWS_BEARER_TOKEN_BEDROCK` or standard AWS creds |
| `foundry` | Microsoft Foundry | Azure auth configured in your shell env |
| `vertex` | Google Vertex AI | `gcloud` Application Default Credentials |

You can add your own profiles too — any `~/.claude/profiles/settings.<name>.json` becomes `claude-switch <name>`.

## Requirements

- `bash` and `jq` (macOS ships a compatible `jq` at `/usr/bin/jq`; on Linux: `apt install jq` or equivalent).
- An existing `~/.claude/settings.json` (created on first Claude Code launch).

## Install

Clone the repo and wire it into your shell:

```sh
git clone https://github.com/erikbuild/ClaudeSwitchProvider.git ~/Code/ClaudeSwitchProvider
```

Add these two lines near the bottom of `~/.zshrc` (or your shell's rc file):

```sh
[ -f "$HOME/.claude/secrets.env" ] && source "$HOME/.claude/secrets.env"
alias claude-switch="$HOME/Code/ClaudeSwitchProvider/switch-provider.sh"
```

The first line loads provider credentials from a local, gitignored secrets file (see [Secrets](#secrets)). The second makes the script available as `claude-switch`. Open a new terminal or `source ~/.zshrc`.

Then scaffold the example profiles:

```sh
claude-switch init
```

For each missing profile, `init` merges your current `~/.claude/settings.json` (minus `env` and `model`) with the matching template in `examples/`. Your `enabledPlugins`, `extraKnownMarketplaces`, `effortLevel`, and any other top-level keys are preserved across providers — only the provider-specific `env` block and default `model` come from the template. Existing profiles are never overwritten, so re-running `init` after adding new examples is safe.

## Secrets

Credentials live in `~/.claude/secrets.env`, not in profile files. The rc snippet above sources that file on every shell startup, which puts the vars in your environment where Claude Code picks them up.

Create it once (with restrictive permissions), exporting only the vars you actually need:

```sh
umask 077
cat > ~/.claude/secrets.env <<'EOF'
# Anthropic Console (console profile)
# export ANTHROPIC_API_KEY="sk-ant-..."

# AWS Bedrock (bedrock profile) - either the Bedrock API key OR standard AWS creds
# export AWS_BEARER_TOKEN_BEDROCK="..."
# export AWS_ACCESS_KEY_ID="..."
# export AWS_SECRET_ACCESS_KEY="..."

# Google Vertex (vertex profile) - usually auth'd via `gcloud auth application-default login`,
# but project/region can be overridden here if the profile doesn't hardcode them.
# export ANTHROPIC_VERTEX_PROJECT_ID="my-gcp-project"
# export CLOUD_ML_REGION="us-east5"
EOF
chmod 600 ~/.claude/secrets.env
```

`secrets.env` must never be committed. It lives in `~/.claude/`, not in this repo directory, and this repo's `.gitignore` excludes it as a second line of defense.

When `claude-switch <provider>` detects a required env var is missing, it prints a warning but still performs the swap.

## Usage

```sh
claude-switch subscription   # switch to Claude subscription (Pro/Max/Team/Enterprise)
claude-switch console        # switch to Anthropic Console API
claude-switch bedrock        # switch to AWS Bedrock
claude-switch foundry        # switch to Microsoft Foundry
claude-switch vertex         # switch to Google Vertex AI
claude-switch <any-name>     # switch to any profile in ~/.claude/profiles/settings.<name>.json

claude-switch list           # list all profiles, mark the active one
claude-switch status         # show active profile and backup path
claude-switch edit           # open all profiles in $EDITOR
claude-switch edit bedrock   # open just one profile
claude-switch init           # scaffold missing example profiles
```

**You must restart Claude Code after switching** — the env block is only read at process start.

## Customizing profiles

The example profiles are starting points, not complete configurations. After `init`, edit the ones you'll actually use:

```sh
claude-switch edit bedrock
```

Common tweaks:

- **Bedrock**: set `AWS_REGION`, pin `ANTHROPIC_DEFAULT_{SONNET,OPUS,HAIKU}_MODEL` to inference-profile IDs available in your account.
- **Vertex**: set `ANTHROPIC_VERTEX_PROJECT_ID` and `CLOUD_ML_REGION` to your GCP project and a region where Anthropic models are available.
- **Foundry**: the example is intentionally minimal — check Anthropic's Foundry docs for the exact env vars your deployment needs, then add them under `env`.
- **All profiles**: set `"model"` to the ID you want selected by default (e.g. `claude-opus-4-7` for subscription/console, Bedrock inference-profile IDs for bedrock).

Model IDs and provider-specific env vars change — consult [docs.anthropic.com/claude-code](https://docs.anthropic.com/en/docs/claude-code) for the current set.

## Adding a new profile

Just drop a JSON file in `~/.claude/profiles/settings.<name>.json` (name must be lowercase alphanumeric, with optional `-` or `_`). `claude-switch <name>` will pick it up.

## What the script does

1. Validates the target profile name and confirms the file is valid JSON.
2. Copies the current `~/.claude/settings.json` to `~/.claude/settings.json.bak`.
3. Copies the chosen profile over `~/.claude/settings.json`.
4. Warns if required shell env vars for the target provider look missing.

`status` and `list` compare the active settings file byte-for-byte against each profile. If neither matches, they report `custom` (you've hand-edited since the last switch).

## Files it touches

| Path | Purpose |
| --- | --- |
| `~/.claude/settings.json` | Claude Code's live settings (swapped on every switch) |
| `~/.claude/settings.json.bak` | Last-known settings, written before each swap |
| `~/.claude/profiles/settings.<name>.json` | Profiles — one per provider |
| `~/.claude/secrets.env` | Credentials sourced by your shell (chmod 600, never committed) |

Nothing outside `~/.claude/` is modified.

## Uninstall

```sh
rm -rf ~/.claude/profiles
rm -f  ~/.claude/settings.json.bak
rm -f  ~/.claude/secrets.env
rm -rf ~/Code/ClaudeSwitchProvider
```

Then remove the `claude-switch` alias and the `secrets.env` source line from `~/.zshrc`.

## License

MIT — see [LICENSE](LICENSE).
