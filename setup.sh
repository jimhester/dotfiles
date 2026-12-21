#!/bin/bash

# Cross-platform dotfiles setup script
# Works on macOS and Linux/WSL

set -e

DOTFILES_DIR="$HOME/dotfiles"
EM_DIR="${EPISODIC_MEMORY_DIR:-$HOME/p/episodic-memory}"

# Detect OS
if [[ "$OSTYPE" == darwin* ]]; then
    OS="macos"
else
    OS="linux"
fi

echo "Setting up dotfiles for $OS..."

# Install packages
echo "Installing packages..."
if [[ "$OS" == "linux" ]]; then
    sudo apt update && sudo apt install -y zsh neovim ripgrep fd-find fzf jq tmux stow git-delta gh
else
    [[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
    brew bundle --file="$DOTFILES_DIR/Brewfile"
fi

# antidote (zsh plugin manager); macOS gets it from the Brewfile
if [[ "$OS" == "linux" && ! -d "$HOME/.antidote" ]]; then
    git clone --depth 1 https://github.com/mattmc3/antidote.git "$HOME/.antidote"
fi

# starship prompt; macOS gets it from the Brewfile
if [[ "$OS" == "linux" ]] && ! command -v starship >/dev/null 2>&1 && [[ ! -x "$HOME/.local/bin/starship" ]]; then
    mkdir -p "$HOME/.local/bin"
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
fi

# herdr and omp; macOS gets them from the Brewfile. Both installers put a
# prebuilt binary in ~/.local/bin.
if [[ "$OS" == "linux" ]]; then
    command -v herdr >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/herdr" ]] \
        || curl -fsSL https://herdr.dev/install.sh | sh \
        || echo "warning: herdr install failed" >&2
    command -v omp >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/omp" ]] \
        || curl -fsSL https://omp.sh/install | sh -s -- --binary \
        || echo "warning: omp install failed" >&2
fi

# nvm (multiple node versions). PROFILE=/dev/null keeps the installer out of rc files;
# zshrc already sets up nvm lazily.
if [[ ! -d "$HOME/.nvm" ]]; then
    echo "Installing nvm..."
    curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | PROFILE=/dev/null bash
    export NVM_DIR="$HOME/.nvm"
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh" && nvm install 24 && nvm alias default 24
fi

# Resolve a symlink chain to an absolute path (no GNU readlink -m; bash 3.2 safe)
function resolve_link(){
    local p="$1" t i=0
    while [[ -h "$p" && $i -lt 20 ]]; do
        t="$(readlink "$p")"
        if [[ "$t" == /* ]]; then p="$t"; else p="${p%/*}/$t"; fi
        i=$((i+1))
    done
    # normalise ".." and "." segments lexically
    local out="" seg IFS=/
    for seg in $p; do
        case "$seg" in
            ''|.) ;;
            ..) out="${out%/*}" ;;
            *) out="$out/$seg" ;;
        esac
    done
    echo "$out"
}

function make_link(){
    # Make parent directories
    mkdir -p "${1%/*}"
    if [[ -h "$1" ]]; then
        rm "$1"
    elif [[ -e "$1" ]]; then
        mv "$1" "$1.bak.$(date +%Y%m%d%H%M%S)"
    fi
    ln -s "$2" "$1"
}

# Symlinks via GNU stow: each top-level package directory mirrors $HOME.
PACKAGES=(zsh tmux nvim git ssh R perl inputrc dircolors colemak starship bin claude agents)
if [[ "$OS" == "macos" ]]; then
    # Ghostty on macOS reads ~/Library/Application Support/com.mitchellh.ghostty
    PACKAGES+=(ghostty-mac herdr-default)
else
    PACKAGES+=(ghostty bin-linux)
    # WSL renders inline images with sixel; elsewhere herdr's default is kitty graphics
    if grep -qi microsoft /proc/version 2>/dev/null; then
        PACKAGES+=(herdr-wsl)
    else
        PACKAGES+=(herdr-default)
    fi
fi

# Before stowing, clear what would conflict: symlinks into the dotfiles repo
# (an older layout) are removed, real files are moved to <name>.bak.<timestamp>.
function clear_conflicts(){
    local pkg="$1" rel target dir stamp
    stamp="$(date +%Y%m%d%H%M%S)"
    while IFS= read -r rel; do
        target="$HOME/$rel"
        # a parent directory that is a symlink into the repo would redirect stow into it
        dir="${target%/*}"
        while [[ "$dir" != "$HOME" && "$dir" == "$HOME"/* ]]; do
            if [[ -h "$dir" && "$(resolve_link "$dir")" == "$DOTFILES_DIR"/* ]]; then
                rm "$dir"
            fi
            dir="${dir%/*}"
        done
        if [[ -h "$target" ]]; then
            if [[ "$(resolve_link "$target")" == "$DOTFILES_DIR"/* ]]; then
                rm "$target"
            else
                mv "$target" "$target.bak.$stamp"
            fi
        elif [[ -e "$target" ]]; then
            mv "$target" "$target.bak.$stamp"
        fi
    done < <(cd "$DOTFILES_DIR/$pkg" && find . \( -type f -o -type l \) | sed 's|^\./||')
}

# Dangling links from layouts that no longer exist in the repo
for _l in "$HOME"/* "$HOME"/.[!.]*; do
    if [[ -h "$_l" && ! -e "$_l" && "$(readlink "$_l")" == "$DOTFILES_DIR"/* ]]; then rm "$_l"; fi
done

# Private SSH hosts: a real ~/.ssh/config not managed by stow becomes config.local
if [[ -f "$HOME/.ssh/config" && ! -h "$HOME/.ssh/config" ]]; then
    if [[ ! -e "$HOME/.ssh/config.local" ]]; then
        mv "$HOME/.ssh/config" "$HOME/.ssh/config.local"
        chmod 600 "$HOME/.ssh/config.local"
    else
        mv "$HOME/.ssh/config" "$HOME/.ssh/config.bak.$(date +%Y%m%d%H%M%S)"
    fi
fi
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"

for pkg in "${PACKAGES[@]}"; do
    clear_conflicts "$pkg"
done
# --no-folding: tools write into ~/.config, ~/.claude, ~/.local/bin etc.; link files, not directories
stow --no-folding --restow --dir="$DOTFILES_DIR" --target="$HOME" "${PACKAGES[@]}"

# Windows Terminal (WSL): merge the Catppuccin scheme into settings.json and
# make it the default. A JSON fragment didn't apply its profile updates here,
# and Windows can't follow WSL symlinks, so edit settings.json in place.
CMD_EXE=/mnt/c/Windows/System32/cmd.exe
if [[ "$OS" == "linux" ]] && grep -qi microsoft /proc/version 2>/dev/null && [[ -x "$CMD_EXE" ]]; then
    WIN_LOCALAPPDATA="$(wslpath "$(cd /mnt/c && "$CMD_EXE" /c 'echo %LOCALAPPDATA%' 2>/dev/null | tr -d '\r')")"
    WT_SETTINGS="$WIN_LOCALAPPDATA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
    if [[ -f "$WT_SETTINGS" ]]; then
        python3 - "$WT_SETTINGS" "$DOTFILES_DIR/windows-terminal/catppuccin.json" <<'EOF' || echo "Skipping Windows Terminal theme: could not parse settings.json"
import json, sys
settings_path, scheme_path = sys.argv[1:]
settings = json.load(open(settings_path, encoding="utf-8"))
scheme = json.load(open(scheme_path, encoding="utf-8"))
schemes = [s for s in settings.get("schemes", []) if s.get("name") != scheme["name"]]
settings["schemes"] = schemes + [scheme]
settings.setdefault("profiles", {}).setdefault("defaults", {})["colorScheme"] = scheme["name"]
with open(settings_path, "w", encoding="utf-8") as f:
    json.dump(settings, f, indent=4)
    f.write("\n")
EOF
    fi
fi

# Episodic memory for omp (MCP server + session sync hook)
"$DOTFILES_DIR/scripts/setup-episodic-memory" || echo "warning: episodic-memory setup failed; re-run scripts/setup-episodic-memory after fixing" >&2

# Codex config: render the template once. Codex writes machine state (project
# trust, hooks) into the live file, so it is neither symlinked nor overwritten.
# An older layout symlinked it into the repo: keep the live content as a real file.
if [[ -h ~/.codex/config.toml && "$(resolve_link ~/.codex/config.toml)" == "$DOTFILES_DIR"/* ]]; then
    if [[ -e ~/.codex/config.toml ]]; then
        cp -L ~/.codex/config.toml ~/.codex/config.toml.real && mv -f ~/.codex/config.toml.real ~/.codex/config.toml
    else
        rm ~/.codex/config.toml
    fi
fi
if [[ ! -e ~/.codex/config.toml ]]; then
    mkdir -p ~/.codex
    sed "s|__HOME__|$HOME|g" "$DOTFILES_DIR/codex/config.toml" > ~/.codex/config.toml
fi

SUPERPOWERS_SKILLS=""
if [[ -d "$HOME/.codex/superpowers/skills" ]]; then
    SUPERPOWERS_SKILLS="$HOME/.codex/superpowers/skills"
elif [[ -d "$HOME/.codex/.tmp/plugins/plugins/superpowers/skills" ]]; then
    SUPERPOWERS_SKILLS="$HOME/.codex/.tmp/plugins/plugins/superpowers/skills"
else
    echo "Cloning superpowers for Codex..."
    git clone https://github.com/obra/superpowers.git "$HOME/.codex/superpowers"
    SUPERPOWERS_SKILLS="$HOME/.codex/superpowers/skills"
fi

make_link ~/.agents/skills/superpowers "$SUPERPOWERS_SKILLS"

if [[ -d "$EM_DIR/skills" ]]; then
    make_link ~/.agents/skills/episodic-memory "$EM_DIR/skills"
fi

if [[ -f "$EM_DIR/agents/search-conversations.md" ]]; then
    make_link ~/.agents/agents/search-conversations.md "$EM_DIR/agents/search-conversations.md"
fi

# Git config (the global ignore file is ~/.config/git/ignore, from the git package)
git config --global --unset core.excludesfile || true

# Per-machine git config: commit signing with an SSH key (untracked; included last
# by ~/.config/git/config). Only the signing block is regenerated.
CONF_LOCAL="$HOME/.config/git/config.local"
SIGN_BEGIN="# BEGIN signing (setup.sh)"
SIGN_END="# END signing (setup.sh)"
SIGN_KEY=""
SIGN_PROGRAM=""
if [[ "$OS" == "macos" ]]; then
    OP_SOCK="$HOME/Library/Group Containers/2BUA8C4S2Y.com.1password/data/t/agent.sock"
    [[ -S "$OP_SOCK" ]] && SIGN_KEY="$(SSH_AUTH_SOCK="$OP_SOCK" ssh-add -L 2>/dev/null | head -1 || true)"
    SIGN_PROGRAM="/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
elif [[ -f "$HOME/.ssh/id_ed25519.pub" ]]; then
    SIGN_KEY="$(head -1 "$HOME/.ssh/id_ed25519.pub")"
fi
if [[ -z "$SIGN_KEY" || "$SIGN_KEY" != ssh-* && "$SIGN_KEY" != ecdsa-* && "$SIGN_KEY" != sk-* ]]; then
    echo "No SSH key available for commit signing; skipping. Enable the 1Password SSH agent (macOS) or create ~/.ssh/id_ed25519, then re-run setup.sh."
else
    mkdir -p "${CONF_LOCAL%/*}"
    touch "$CONF_LOCAL"
    # drop any previous signing block, then append the current one
    sed "/^$SIGN_BEGIN\$/,/^$SIGN_END\$/d" "$CONF_LOCAL" > "$CONF_LOCAL.tmp"
    {
        echo "$SIGN_BEGIN"
        echo "[gpg]"
        echo "	format = ssh"
        [[ -n "$SIGN_PROGRAM" ]] && printf '[gpg "ssh"]\n\tprogram = %s\n\tallowedSignersFile = ~/.config/git/allowed_signers\n' "$SIGN_PROGRAM" \
            || printf '[gpg "ssh"]\n\tallowedSignersFile = ~/.config/git/allowed_signers\n'
        echo "[commit]"
        echo "	gpgsign = true"
        echo "[user]"
        # Linux: sign with the key file (no agent needed); macOS: the public key selects it in the 1Password agent
        if [[ -n "$SIGN_PROGRAM" ]]; then echo "	signingkey = $SIGN_KEY"; else echo "	signingkey = ~/.ssh/id_ed25519"; fi
        echo "$SIGN_END"
    } >> "$CONF_LOCAL.tmp"
    mv "$CONF_LOCAL.tmp" "$CONF_LOCAL"
    echo "james.f.hester@gmail.com $SIGN_KEY" > "$HOME/.config/git/allowed_signers"
fi

# GitHub: git credentials and extensions (need `gh auth login` first)
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    gh auth setup-git || true
    for ext in dlvhdr/gh-dash seachicken/gh-poi meiji163/gh-notify; do
        if ! gh extension list 2>/dev/null | grep -q "$ext"; then
            gh extension install "$ext" || echo "warning: could not install $ext" >&2
        fi
    done
else
    echo "gh not authenticated; run 'gh auth login' then re-run setup.sh for git credentials and gh extensions."
fi

# 1Password-injected secrets
if command -v op >/dev/null 2>&1 && op whoami >/dev/null 2>&1; then
    ( umask 077; op inject -f -i "$DOTFILES_DIR/secrets/zshenv.secrets.tpl" -o "$HOME/.zshenv.secrets" ) \
        || echo "warning: op inject failed; check the 1Password items (see README)" >&2
else
    echo "1Password CLI not signed in; later run: (umask 077; op inject -i $DOTFILES_DIR/secrets/zshenv.secrets.tpl -o ~/.zshenv.secrets)"
fi

if [[ "$OS" == "macos" ]]; then
    "$DOTFILES_DIR/macos/defaults.sh" || echo "warning: macOS defaults failed" >&2

    # Touch ID for sudo (survives macOS updates via sudo_local)
    PAM_WANT=$'auth       optional       /opt/homebrew/lib/pam/pam_reattach.so ignore_ssh\nauth       sufficient     pam_tid.so'
    if [[ "$(cat /etc/pam.d/sudo_local 2>/dev/null)" != "$PAM_WANT" ]]; then
        echo "Enabling Touch ID for sudo..."
        printf '%s\n' "$PAM_WANT" | sudo tee /etc/pam.d/sudo_local >/dev/null
    fi
fi

# R via rig (macOS: Brewfile cask; Linux: official tarball)
if [[ "$OS" == "linux" ]] && ! command -v rig >/dev/null 2>&1; then
    curl -fsSL "https://github.com/r-lib/rig/releases/download/latest/rig-linux-$(uname -m)-latest.tar.gz" | sudo tar xz -C /usr/local \
        || echo "warning: rig install failed" >&2
fi
if command -v rig >/dev/null 2>&1 && [[ "$(rig list --json 2>/dev/null | tr -d "[:space:]")" == "[]" ]]; then
    rig add release || echo "warning: rig add release failed" >&2
fi

echo ""
echo "Dotfiles linked!"

# Set zsh as default shell if not already
if [[ "$SHELL" != *"zsh"* ]]; then
    echo "Setting zsh as default shell..."
    chsh -s "$(which zsh)"
fi

echo ""
echo "=== Setup complete! ==="
echo ""
echo "Start a new terminal or run 'zsh' to use your new shell."
echo "Neovim plugins will auto-install on first launch."
echo ""
