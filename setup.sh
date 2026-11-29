#!/bin/bash

# Cross-platform dotfiles setup script
# Works on macOS and Linux/WSL

set -e

DOTFILES_DIR="$HOME/dotfiles"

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
    sudo apt update && sudo apt install -y zsh neovim ripgrep fd-find fzf jq
else
    brew install zsh neovim ripgrep fd fzf jq
fi

# Install oh-my-zsh if not present
if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
    echo "Installing oh-my-zsh..."
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc
else
    echo "oh-my-zsh already installed"
fi

# Initialize git submodules (zsh plugins, etc.)
echo "Initializing git submodules..."
git -C "$DOTFILES_DIR" submodule update --init --recursive

# Generate terminfo if they do not already exist
mkdir -p ~/.terminfo/s/
if [[ ! -e ~/.terminfo/s/screen-256color ]]; then
    tic "$DOTFILES_DIR/terminfo/terminfo-20120811.src"
fi

function make_link(){
    # Make parent directories
    mkdir -p "${1%/*}"
    if [[ -h "$1" ]]; then
        rm "$1"
    elif [[ -f "$1" ]]; then
        mv "$1" "$1.bak"
    elif [[ -d "$1" ]]; then
        mv "$1" "$1.bak"
    fi
    ln -s "$2" "$1"
}

# Shell dotfiles
for file in \
    zsh/{zshenv,zshrc} \
    tmux/tmux.conf \
    inputrc/inputrc \
    R/{Renviron,Rprofile} \
    perl/perltidyrc; do
    make_link "$HOME/.${file##*/}" "$DOTFILES_DIR/$file"
done

# Make dircolors link
make_link ~/.dir_colors "$DOTFILES_DIR/dircolors/dircolors.ansi-dark"

# Make colemak directory link
make_link ~/.colemak "$DOTFILES_DIR/colemak/"

# Herdr config
make_link ~/.config/herdr/config.toml "$DOTFILES_DIR/herdr/config.toml"

# Ghostty config (macOS reads Application Support; Linux reads XDG)
if [[ "$OS" == "macos" ]]; then
    make_link "$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty" "$DOTFILES_DIR/ghostty/config.ghostty"
else
    make_link ~/.config/ghostty/config.ghostty "$DOTFILES_DIR/ghostty/config.ghostty"
fi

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

# Clone work repo for Claude Code tooling
WORK_REPO="$DOTFILES_DIR/work"
if [[ ! -d "$WORK_REPO" ]]; then
    echo "Cloning work repo..."
    git clone https://github.com/jimhester/work.git "$WORK_REPO"
else
    echo "Work repo already exists at $WORK_REPO"
fi

# Herdr/omp task launcher. Do not install a `work` command: Netflix provides
# its own agent-oriented command with that name.
make_link ~/.local/bin/workon "$DOTFILES_DIR/bin/workon"

# workon skill for dispatching tasks; ~/.agents/skills is read by both omp and Codex.
make_link ~/.agents/skills/workon "$DOTFILES_DIR/codex/skills/workon"

# become-agent: run commands as limited claude-agent user
make_link ~/.local/bin/become-agent "$DOTFILES_DIR/bin/become-agent"

# Fix metatron ACLs for claude-agent after cert refresh (launchd WatchPaths)
cp "$DOTFILES_DIR/bin/fix-metatron-acl.plist" ~/Library/LaunchAgents/com.jimhester.fix-metatron-acl.plist 2>/dev/null || true
launchctl load ~/Library/LaunchAgents/com.jimhester.fix-metatron-acl.plist 2>/dev/null || true

# llm CLI wrapper (Netflix Model Gateway via uvx)
make_link ~/.local/bin/llm "$DOTFILES_DIR/zsh/bin/llm"

# FULU bridge launcher for bambu-printer-mcp (BAMBU_NETWORK_BRIDGE_COMMAND)
make_link ~/.local/bin/fulu-host-wrapper "$DOTFILES_DIR/bin/fulu-host-wrapper"

# Claude Code config
make_link ~/.claude/CLAUDE.md "$DOTFILES_DIR/claude/CLAUDE.md"

# Episodic memory for omp (MCP server + session sync hook)
"$DOTFILES_DIR/bin/setup-episodic-memory"

# Codex config and skills
make_link ~/.codex/config.toml "$DOTFILES_DIR/codex/config.toml"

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

if [[ -d "$HOME/p/episodic-memory/skills" ]]; then
    make_link ~/.agents/skills/episodic-memory "$HOME/p/episodic-memory/skills"
fi

if [[ -f "$HOME/p/episodic-memory/agents/search-conversations.md" ]]; then
    make_link ~/.agents/agents/search-conversations.md "$HOME/p/episodic-memory/agents/search-conversations.md"
fi

# Git config
git config --global core.excludesfile "$DOTFILES_DIR/.gitignore"
git config --global user.name "Jim Hester"
git config --global user.email "james.f.hester@gmail.com"

# Neovim config (modern setup using lazy.nvim)
mkdir -p ~/.config
make_link ~/.config/nvim "$DOTFILES_DIR/nvim"

echo ""
echo "Dotfiles symlinks created!"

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
