export EDITOR=nvim

# Skip plugins/prompt when running in cursor / vscode's agent mode
if [[ -n "$VSCODE_SHELL_INTEGRATION" ]]; then
    export NONITERACTIVE=1
    export DEBIAN_FRONTEND=noninteractive
    export GIT_PAGER=cat
else
    export ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
    [[ -d "$ZSH_CACHE_DIR" ]] || mkdir -p "$ZSH_CACHE_DIR"

    # antidote: static bundle from ~/.zsh_plugins.txt, regenerated when it changes
    for _antidote in ~/.antidote/antidote.zsh /opt/homebrew/opt/antidote/share/antidote/antidote.zsh; do
        [[ -r "$_antidote" ]] && break
    done
    _plugin_txt=${ZDOTDIR:-$HOME}/.zsh_plugins.txt
    _plugin_zsh=$ZSH_CACHE_DIR/zsh_plugins.zsh
    if [[ -r "$_antidote" && ( ! -s $_plugin_zsh || $_plugin_txt -nt $_plugin_zsh ) ]]; then
        source "$_antidote"
        # build aside; keep the bundle only if every plugin was actually cloned,
        # otherwise drop it so the next shell retries
        if antidote bundle <"$_plugin_txt" >|"$_plugin_zsh.new" 2>/dev/null \
            && [[ -s $_plugin_zsh.new ]] \
            && _d=(${(f)"$(antidote list --dirs 2>/dev/null)"}) \
            && (( ${#_d} )) && _m=(${^_d}(N/)) && (( ${#_m} == ${#_d} )); then
            mv -f "$_plugin_zsh.new" "$_plugin_zsh"
            rm -f "$ZSH_CACHE_DIR"/zcompdump*(N)
        else
            rm -f "$_plugin_zsh.new" "$_plugin_zsh"
            print -u2 "zshrc: antidote bundle incomplete (network?); will retry next shell"
        fi
        unset _d _m
    fi
    # plugins call compdef before compinit has run: queue the calls and replay them
    typeset -ga _compdefs=()
    compdef() { _compdefs+=("${(j: :)${(@q)@}}"); }
    # (the compinit plugin in .zsh_plugins.txt runs compinit and replays these)
    [[ -s $_plugin_zsh ]] && source "$_plugin_zsh"
    # no bundle (antidote missing or clone failed): still run compinit
    (( ${+_compdefs} )) && source ~/.config/zsh/plugins/compinit/compinit.plugin.zsh
    unset _antidote _plugin_txt _plugin_zsh

    # fzf-tab: preview directory contents when completing cd
    zstyle ':completion:*' menu no
    zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls -1 --color=always $realpath'

    # aliases and functions
    for _f in ~/.config/zsh/*.zsh(N); do source "$_f"; done
    unset _f

    # the omz plugin binds only terminfo's ^[OA/^[OB; cover ^[[A/^[[B too (normal-mode sequence)
    for _m in emacs viins vicmd; do
        bindkey -M $_m '^[OA' history-substring-search-up
        bindkey -M $_m '^[[A' history-substring-search-up
        bindkey -M $_m '^[OB' history-substring-search-down
        bindkey -M $_m '^[[B' history-substring-search-down
    done
    unset _m

    # Edit the current command line in $EDITOR
    autoload -U edit-command-line
    zle -N edit-command-line
    bindkey '\C-x\C-e' edit-command-line

    HISTSIZE=1000000
    SAVEHIST=1000000

    #fix grep color
    unset GREP_COLOR

    # Use gdircolors on macOS (via Homebrew coreutils), dircolors on Linux
    if (( $+commands[gdircolors] )); then
        eval "$(gdircolors -b ~/.dir_colors)"
    elif (( $+commands[dircolors] )); then
        eval "$(dircolors -b ~/.dir_colors)"
    fi

    ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=250'

    [[ $TERM != dumb ]] && (( $+commands[starship] )) && eval "$(starship init zsh)"
fi

# nvm: put the default node's bin on PATH directly (global npm CLIs such as
# Codex live there) and load nvm itself only when `nvm` is first called.
export NVM_DIR="$HOME/.nvm"
if [[ -d "$NVM_DIR/versions/node" ]]; then
  _nvm_default="$(<"$NVM_DIR/alias/default" 2>/dev/null)"
  # follow alias chains (default -> lts/* -> lts/<name> -> vX.Y.Z)
  _nvm_n=0
  while [[ -n $_nvm_default && -f "$NVM_DIR/alias/$_nvm_default" ]] && (( _nvm_n++ < 10 )); do
    _nvm_default="$(<"$NVM_DIR/alias/$_nvm_default")"
  done
  _nvm_nodes=()
  case $_nvm_default in
    ''|node|stable) ;;
    *) _nvm_nodes=("$NVM_DIR"/versions/node/v${_nvm_default#v}(|.*)(Nn[-1]N)) ;;
  esac
  (( ${#_nvm_nodes} )) || _nvm_nodes=("$NVM_DIR"/versions/node/v*(Nn[-1]N))
  [[ -d "${_nvm_nodes[1]}/bin" ]] && export PATH="${_nvm_nodes[1]}/bin:$PATH"
  unset _nvm_default _nvm_nodes _nvm_n
fi
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  nvm() {
    unfunction nvm
    source "$NVM_DIR/nvm.sh"
    [[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"
    nvm "$@"
  }
fi

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# Machine-local config (untracked)
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
