

# the checkout this file links into (wherever it lives): its bin/ on the PATH
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:${${(%):-%x}:A:h:h}/bin:$PATH"
eval "$(zoxide init zsh)"
export EDITOR="hx" VISUAL="hx"

setopt SHARE_HISTORY HIST_IGNORE_DUPS
HISTSIZE=50000
SAVEHIST=50000
HISTFILE=~/.zsh_history


# our own completions first (~/.zsh/completion: _just), so they win over the system ones; ~/.zfunc too
fpath=(~/.zsh/completion ~/.zfunc $fpath)
# the one compinit (NixOS's is off: programs.zsh.enableGlobalCompInit): from the cached dump, rebuilt (with its security
# check) when the dump is over a day old; bash-style completions after it
autoload -Uz compinit
() {
  if [[ $# -gt 0 ]]; then
    compinit -C
  else
    compinit
  fi
} ~/.zcompdump(N.mh-24)
autoload -Uz bashcompinit; bashcompinit

#export NVM_DIR="$HOME/.nvm"
#nvm() {
#  unset -f nvm
#  [ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh" --no-use
#  [ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"
#  nvm "$@"
#}

kubectl() {
    command kubectl "$@"
    local ret=$?
    if [[ -z $KUBECTL_COMPLETE ]]; then
        source <(command kubectl completion zsh)
        KUBECTL_COMPLETE=1
    fi
    return $ret
}

# complete -C '/opt/homebrew/bin/aws_completer' aws

source ~/.alias
#source ~/.functions
source ~/.zsh/git-aliases.zsh
source ~/.zsh/fzf-tab/fzf-tab.plugin.zsh
source ~/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh
source ~/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
source <(fzf --zsh)

eval "$(direnv hook zsh)"

autoload -Uz colors && colors

# Palette and prompt: Replika by default; covert (the stealth interface) while ~/.cache/kitty-covert.conf is non-empty
# (hypr/covert.sh writes it); bartmoss (Black ICE, the macos branch's deck prompt in ICE colours) while
# ~/.cache/kitty-blackice.conf is (hypr/blackice.sh writes it), which wins over covert.
# precmd re-checks it, so open shells switch at their next prompt.
typeset -A ZSH_HIGHLIGHT_STYLES
# ls: folders anyone can write to (/tmp, shared mounts) as the usual bold blue, underlined, instead of GNU's blue or
# black on a green block (unreadable in the terminal's palettes)
export LS_COLORS="${LS_COLORS:+$LS_COLORS:}ow=01;34;4:tw=01;34;4:st=01;34"
autoload -Uz vcs_info
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr '*'
zstyle ':vcs_info:git:*' stagedstr '+'
setopt PROMPT_SUBST

_ssh_tag=''
_ice_state=''
# the prompt's path, shortened like fish's once it passes 40 characters: every folder but the last two cut to its first
# letter (a dot folder keeps its dot), e.g. ~/D/d/h/.c/quickshell/fonts; % escaped so a folder name can't be read as a
# prompt code
_short_pwd=''
_shorten_pwd() {
  local p=${(%):-%~} i
  if (( ${#p} > 40 )); then
    local -a parts=("${(@s:/:)p}")
    for (( i = 1; i <= ${#parts} - 2; i++ )); do
      [[ -z ${parts[i]} || ${parts[i]} == '~'* ]] && continue
      [[ ${parts[i]} == .* ]] && parts[i]=${parts[i][1,2]} || parts[i]=${parts[i][1]}
    done
    p=${(j:/:)parts}
  fi
  _short_pwd=${p//\%/%%}
}
_apply_palette() {
  local mode=replika chev gold frame user path branch warn ok fail sshbg cmd builtin str misc dim fn
  [[ -s ${XDG_CACHE_HOME:-$HOME/.cache}/kitty-covert.conf ]] && mode=covert
  [[ -s ${XDG_CACHE_HOME:-$HOME/.cache}/kitty-blackice.conf ]] && mode=ice
  [[ $mode == $_ice_state ]] && return
  _ice_state=$mode
  if [[ $mode == ice ]]; then
    # kept to bartmoss's own blue steel, one ice cyan for strings and staged work, red only for failures (a muted amber
    # for unstaged changes): calm enough to live in
    frame='#3a4f9a' user='#a9bbe8' path='#e6f4ff' branch='#7f9bff' warn='#d9a84a' ok='#9fb3e6' fail='#ff3b5c' sshbg='#c4354f'
    cmd='#c8d6ff' builtin='#7f9bff' str='#7fc9d6' misc='#5b7cf5' dim='#4c5a8f'
  elif [[ $mode == covert ]]; then
    # Kanagawa Dragon (kanagawa.nvim's darkest variant), in its own roles: commands as its functions (blue), the shell's
    # own as its keywords (violet), your aliases and functions as its identifiers (yellow), strings green, operators red,
    # comments ash, errors samurai red; git in its own diff colours (yellow changed, green added)
    frame='#625e5a' user='#a6a69c' path='#c5c9c5' branch='#8992a7' warn='#dca561' ok='#76946a' fail='#e82424' sshbg='#c34043'
    cmd='#8ba4b0' builtin='#8992a7' str='#8a9a7b' misc='#c4746e' dim='#737c73' fn='#c4b28a' chev='#87a987' gold='#c4b28a'
  else
    frame='#4a4a4a' user='#8a9199' path='#ffffff' branch='#D41900' warn='#f0d22a' ok='#02b9ec' fail='#f07078' sshbg='#8E020F'
    cmd='#b8cc52' builtin='#95e5cb' str='#f0d22a' misc='#f19618' dim='#5c6773'
  fi
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=$dim"
  ZSH_HIGHLIGHT_STYLES[command]="fg=$cmd,bold"
  ZSH_HIGHLIGHT_STYLES[alias]="fg=${fn:-$cmd},bold"
  ZSH_HIGHLIGHT_STYLES[function]="fg=${fn:-$cmd},bold"
  ZSH_HIGHLIGHT_STYLES[builtin]="fg=$builtin,bold"
  ZSH_HIGHLIGHT_STYLES[precommand]="fg=$builtin,underline"
  ZSH_HIGHLIGHT_STYLES[unknown-token]="fg=$fail"
  ZSH_HIGHLIGHT_STYLES[path]="fg=$path,underline"
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]="fg=$str"
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]="fg=$str"
  ZSH_HIGHLIGHT_STYLES[globbing]="fg=$misc"
  ZSH_HIGHLIGHT_STYLES[commandseparator]="fg=$misc"
  ZSH_HIGHLIGHT_STYLES[redirection]="fg=$misc"
  ZSH_HIGHLIGHT_STYLES[comment]="fg=$dim"
  [[ -n $SSH_CONNECTION ]] && _ssh_tag="%K{$sshbg}%F{#ffffff}%B SSH %b%f%k "
  if [[ $mode == ice ]]; then
    # bartmoss: the deck prompt (from the macos branch) in Black ICE colours: ┌─[user@host] path  branch ● ✚, then └─◈❯;
    # the pointer turns red after a failed command
    local line=$frame at=$dim host='#6f7fae' mark='#5b7cf5'
    zstyle ':vcs_info:git:*' unstagedstr " %F{$warn}●"
    zstyle ':vcs_info:git:*' stagedstr " %F{$str}✚"
    zstyle ':vcs_info:git:*' formats " %F{$branch} %b%u%c%f"
    zstyle ':vcs_info:git:*' actionformats " %F{$branch} %b%f %F{$fail}(%a)%u%c%f"
    PROMPT="%F{$line}┌─[%f\${_ssh_tag}%F{$user}%n%F{$at}@%F{$host}%m%F{$line}]%f %F{$path}\${_short_pwd}%f\${vcs_info_msg_0_}
%F{$line}└─%F{$mark}◈%(?.%F{$ok}.%F{$fail})❯%f "
  elif [[ $mode == covert ]]; then
    # covert: a gold diamond (the bar's badge), the user in grey, the path in white, the branch in blue with
    # ● unstaged (orange) / ✚ staged (green); the chevron green, red after a failed command; the frame grey
    zstyle ':vcs_info:git:*' unstagedstr " %F{$warn}●"
    zstyle ':vcs_info:git:*' stagedstr " %F{$ok}✚"
    zstyle ':vcs_info:git:*' formats "  %F{$branch} %b%u%c%f"
    zstyle ':vcs_info:git:*' actionformats "  %F{$branch} %b%f %F{$fail}(%a)%u%c%f"
    PROMPT="%F{$frame}╭─%f \${_ssh_tag}%F{$gold}◆%f %F{$user}\${(U)USER}%f %F{$frame}·%f %F{$path}\${_short_pwd}%f\${vcs_info_msg_0_}
%F{$frame}╰─%(?.%F{$chev}.%F{$fail})›%f "
  else
    # git branch: branch name, * unstaged / + staged
    zstyle ':vcs_info:git:*' unstagedstr '*'
    zstyle ':vcs_info:git:*' stagedstr '+'
    zstyle ':vcs_info:git:*' formats " %F{$frame}::%f %F{$branch}%b%F{$warn}%u%c%f"
    zstyle ':vcs_info:git:*' actionformats " %F{$frame}::%f %F{$branch}%b|%a%F{$warn}%u%c%f"
    # brutalist prompt: frame, SSH tag inside remote sessions, user@host, path, branch; the pointer turns to the fail colour after a failed command
    PROMPT="%F{$frame}┏━%f \${_ssh_tag}%F{$user}\${(U)USER}@\${(U)\${HOST%%.*}}%f %F{$frame}::%f %B%F{$path}\${_short_pwd}%b%f\${vcs_info_msg_0_}
%F{$frame}┗━%(?.%F{$ok}.%F{$fail})■%f "
  fi
}
_apply_palette
# bartmoss's deck readout on the right: how long the last command ran (past 2 s) and, when it failed, its exit code in hex;
# the other modes keep the right side empty
zmodload zsh/datetime
_deck_t0=0
_deck_start() { _deck_t0=$EPOCHREALTIME }
_deck_readout() {
  local st=$? parts=()
  if [[ $_ice_state == ice ]]; then
    if (( _deck_t0 > 0 )); then
      local d=$(( EPOCHREALTIME - _deck_t0 ))
      (( d >= 2 )) && parts+=("%F{#4c5a8f}Δ $(printf '%.1f' $d)s%f")
    fi
    (( st != 0 )) && parts+=("%F{#ff3b5c}ERR 0x$(printf '%02X' $st)%f")
  fi
  _deck_t0=0
  RPROMPT="${(j: :)parts}"
}
preexec_functions+=(_deck_start)
precmd_functions=(_deck_readout $precmd_functions)
# a terminal opened in bartmoss jacks in: one dim line, then the prompt
[[ -o interactive && $_ice_state == ice ]] && print -P "%F{#4c5a8f}◈ JACK-IN · ${(U)HOST%%.*} · ${TTY#/dev/} · $(date '+%Y-%m-%d %H:%M')%f"
# bartmoss and covert get their own yazi themes: hypr/yazi.sh picks it (the Mod+N shortcut uses it too)
yazi() { ~/.config/hypr/yazi.sh "$@" }
# k9s in the mode's skin (k9s/skins/kasasagi-<mode>.yaml), read once at start; a K9S_SKIN already set wins
k9s() { _apply_palette; K9S_SKIN=${K9S_SKIN:-kasasagi-${_ice_state/#ice/bartmoss}} command k9s "$@" }
precmd_functions+=(_apply_palette _shorten_pwd vcs_info)

# remember the last directory: every cd is saved, and a new terminal that starts in ~ (e.g. Mod+Enter)
# jumps there. Terminals opened somewhere specific (Dolphin's "open terminal here") stay put.
_lastdir_file="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-lastdir"
_save_lastdir() { print -r -- "$PWD" >| "$_lastdir_file" }
chpwd_functions+=(_save_lastdir)
if [[ -o interactive && $PWD == $HOME && $SHLVL -le 2 && -r $_lastdir_file ]]; then
  _d=$(<"$_lastdir_file")
  [[ -d $_d && $_d != $HOME ]] && cd -q -- "$_d"
  unset _d
fi

bindkey -e
bindkey "^A" beginning-of-line
bindkey "^E" end-of-line

# just: our completion (~/.zsh/completion/_just) instead of just's own, which NixOS's /etc/zshrc already bound by path
unfunction _just 2>/dev/null; autoload -Uz ~/.zsh/completion/_just && compdef _just just

zstyle ':completion:*' menu select
# case-insensitive (and partial-word) completion: dow<Tab> → Downloads, nc/pho<Tab> → Nextcloud/Photos
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'

# >>> termium >>>
case ":$PATH:" in *:"$HOME/.local/bin":*) ;; *) export PATH="$HOME/.local/bin":"$PATH" ;; esac
# <<< termium <<<

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

[[ "$TERM" == "xterm-kitty" ]] && alias ssh="TERM=xterm-256color ssh"

