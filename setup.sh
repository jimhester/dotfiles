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
    sudo apt update && sudo apt install -y zsh neovim ripgrep fd-find fzf jq tmux stow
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
PACKAGES=(zsh tmux nvim git R perl inputrc dircolors colemak starship bin claude agents)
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
git config --global user.name "Jim Hester"
git config --global user.email "james.f.hester@gmail.com"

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
