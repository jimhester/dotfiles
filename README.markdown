# Dotfiles

Personal dotfiles with colemak support, solarized color scheme, and AI coding-agent tooling.

## Setup

On a new machine, install Xcode CLT + Homebrew (macOS), then:

```bash
git clone https://github.com/jimhester/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh
```

`setup.sh` installs packages (`Brewfile` on macOS, apt on Linux), antidote,
starship and nvm, links the dotfiles with GNU stow, and runs the non-link steps
(Codex config, episodic-memory, git identity, Windows Terminal theme on WSL, `chsh`).
It is safe to re-run; conflicting real files are moved to `<name>.bak.<timestamp>`.

## Layout

Each top-level package directory mirrors `$HOME` and is linked with
`stow --no-folding` (files, not directories, so tools writing under `~/.config`,
`~/.claude` etc. don't write into the repo):

| Package | Contents |
| --- | --- |
| `zsh` | `.zshrc`, `.zshenv`, `.zsh_plugins.txt`, `.config/zsh/{aliases,functions}.zsh` |
| `tmux`, `nvim`, `R`, `perl`, `inputrc`, `dircolors`, `colemak`, `starship`, `git`, `ssh` | their dotfiles (`git` is `~/.config/git/{config,ignore}`; `ssh` is `~/.ssh/config`) |
| `bin` / `bin-linux` | `~/.local/bin` scripts (`bin-linux`: `memcap`, needs systemd) |
| `claude`, `agents` | `~/.claude/CLAUDE.md`; `~/.agents/skills/workon` |
| `ghostty` / `ghostty-mac` | Ghostty config (XDG on Linux, Application Support on macOS) |
| `herdr-default` / `herdr-wsl` | herdr config; WSL uses sixel graphics |

Not packages: `macos/` (defaults script), `secrets/` (1Password templates), `codex/` (config template), `omp/` (hook linked by the episodic-memory
setup), `windows-terminal/`, `scripts/`, `docs/`.

Add or change a link: edit the package, then `stow --no-folding --restow <package>`
from `~/dotfiles` (or re-run `setup.sh`).

## Shell

zsh with [antidote](https://github.com/mattmc3/antidote) (plugins in
`zsh/.zsh_plugins.txt`, cached as a static bundle in `~/.cache/zsh`, regenerated when
the list changes) and [starship](https://starship.rs) (`starship/.config/starship.toml`).
nvm loads lazily on first `nvm` call; the default node is on `PATH` from the start.

## AI coding agents

`workon` starts omp in a Herdr-managed git worktree:

```bash
workon 123                         # GitHub issue in the current repository
workon AIE-123                     # Jira issue
workon "add dark mode support"     # Free-form task
workon --dry-run 123               # Show the branch and prompt only
```

Herdr owns worktree creation, workspaces, agent state, session restoration, and
notifications. The launcher only resolves task metadata, fetches the base branch
(default: the remote HEAD, e.g. `origin/main`) so new worktrees start from the
latest remote code, and starts omp.

The `workon` Codex skill teaches agents to dispatch issue work through `workon`
and use Herdr for lifecycle management.

## Codex

`setup.sh`:

- renders `codex/config.toml` (a template; `__HOME__` is replaced with `$HOME`) into `~/.codex/config.toml`, including the episodic-memory MCP server. It is a real file, created only if missing, because Codex writes machine state (project trust, hooks) into it
- links `~/.agents/skills/superpowers` to the local Superpowers skills
- links `~/.agents/skills/episodic-memory` and `~/.agents/agents/search-conversations.md` when episodic-memory is present (`$EPISODIC_MEMORY_DIR`, default `~/p/episodic-memory`)

## Packages

On macOS `setup.sh` runs `brew bundle` against `Brewfile` (includes `herdr`, `omp` from
the `can1357/tap` tap, and Ghostty). On Linux it uses apt; install `herdr`
(`curl -fsSL https://herdr.dev/install.sh | sh`) and `omp`
(`curl -fsSL https://omp.sh/install | sh`) manually. `acli` (Jira lookups for `workon`)
is not installed.

## macOS

- `macos/defaults.sh` (run by `setup.sh`, idempotent): fast key repeat, no press-and-hold, Finder extensions/path/status bar, no `.DS_Store` on network/USB volumes, Dock autohide, screenshots to `~/Screenshots`.
- Touch ID for `sudo`: `pam-reattach` from the Brewfile; `setup.sh` writes `/etc/pam.d/sudo_local`.
- 1Password app and CLI are Brewfile casks.

## Git, SSH, signing

- `~/.config/git/config` is tracked (identity, delta pager, rebase/prune/rerere defaults) and includes the untracked `~/.config/git/config.local` last.
- `setup.sh` writes the signing block of `config.local` (SSH commit signing) plus `~/.config/git/allowed_signers`. macOS uses the key from the 1Password agent and `op-ssh-sign`; Linux uses `~/.ssh/id_ed25519`. With no key it skips signing; re-run `setup.sh` later.
- `~/.ssh/config` is tracked: `Include ~/.ssh/config.local`, `Host *` defaults, and the 1Password agent on macOS. Private hosts go in `~/.ssh/config.local`; an existing real `~/.ssh/config` is moved there on first run.
- `delta` comes from Brewfile / apt (`git-delta`).
- `setup.sh` installs the `gh` extensions `gh-dash`, `gh-poi` and `gh-notify` (needs `gh auth login`) and runs `gh auth setup-git`.

## Secrets

`secrets/zshenv.secrets.tpl` holds `op://` references; `setup.sh` runs `op inject` to create `~/.zshenv.secrets` (mode 600), which `.zshenv` sources before `~/.zshenv.local`. Needs a signed-in `op`.

## R

[rig](https://github.com/r-lib/rig) manages R on both OSes (Homebrew cask on macOS, official tarball on Linux); `setup.sh` runs `rig add release` if no R is installed through it.

## One-time manual steps

1. In 1Password (Private vault) create items `Google API Key`, `Gemini API Key`, `PixelLab API Token`, each with a `credential` field.
2. Enable the 1Password SSH agent (Settings > Developer) and add your key; sign in to the CLI (`op whoami`).
3. `gh auth login`.
4. Re-run `./setup.sh`.

Machine-specific shell config (not tracked) goes in `~/.zshrc.local` and
`~/.zshenv.local`.
