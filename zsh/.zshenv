setopt no_global_rcs

# Cross-platform PATH setup
if [[ "$OSTYPE" == darwin* ]]; then
    # macOS with Homebrew
    # NOTE: do NOT add "." or "./node_modules/.bin" to PATH. A relative entry
    # lets a bare command (e.g. r-languageserver) resolve to a binary in the
    # current directory, which corrupted git indices. See
    # docs/r-lsp-git-index-corruption.md.
    export PATH=$HOME/bin:$HOME/.local/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/opt/node@24/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/Library/TeX/texbin
    # HOMEBREW_*, MANPATH and INFOPATH
    [[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
else
    # Linux/WSL
    export PATH=$HOME/bin:$HOME/.local/bin:$HOME/.local/share/nvim/mason/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
    # WSL keeps nvidia-smi and the CUDA driver libraries here
    [[ -d /usr/lib/wsl/lib ]] && export PATH=$PATH:/usr/lib/wsl/lib
fi
#history base for per directory history
export HISTORY_BASE=$HOME/.directory_history
export HISTFILE=$HOME/.zsh_history
export R_KEEP_PKG_SOURCE=yes
#export MAKEFLAGS=-j16

#export NOT_CRAN="true"

# hopefully fixes claude code flickering
export ENABLE_INCREMENTAL_TUI=true

# Disable Vercel plugin telemetry in Claude Code
export VERCEL_PLUGIN_TELEMETRY=off

# omp disables inline images under herdr; herdr passes kitty graphics through
[[ -n "$HERDR_ENV" ]] && export PI_FORCE_IMAGE_PROTOCOL=kitty

# 1Password-injected secrets (setup.sh: op inject), then local overrides
[[ -f ~/.zshenv.secrets ]] && source ~/.zshenv.secrets
# Source local secrets if they exist (API keys, etc.)
# `if`, not `&&`: a missing file must not leave status 1 (breaks `ssh host exit`)
if [[ -f ~/.zshenv.local ]]; then source ~/.zshenv.local; fi
