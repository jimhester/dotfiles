# Loaded from ~/.zsh_plugins.txt between the plugins that add completions and
# the ones that need compinit to have run (fzf-tab, then widget wrappers).
# Earlier plugins called the compdef shim defined in ~/.zshrc; replay them now.
(( $+functions[compdef] )) && unfunction compdef
autoload -Uz compinit
if [[ -n $ZSH_CACHE_DIR/zcompdump(#qN.mh+24) ]]; then
    compinit -u -d "$ZSH_CACHE_DIR/zcompdump"
else
    compinit -u -C -d "$ZSH_CACHE_DIR/zcompdump"
fi
for _c in "${_compdefs[@]}"; do eval "compdef $_c"; done
unset _c _compdefs
