# Prompt with switchable colour flavours.
#   prompt-flavor            list flavours (* marks the active one)
#   prompt-flavor <name>     switch the current shell
# Set PROMPT_FLAVOR before sourcing this file to pick the default.
autoload -Uz vcs_info add-zsh-hook
add-zsh-hook precmd vcs_info
setopt prompt_subst transient_rprompt
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' stagedstr '+'
zstyle ':vcs_info:git:*' unstagedstr '*'

# name: user|dim|path|git|char|fail|style
#   hud     — two-line Neuromancer deck HUD (workstation)
#   classic — user@host:path on one line, $ on the next (servers), plus git branch,
#             background jobs (&N), exit code on failure, and a # prompt char when root
typeset -gA _PROMPT_FLAVORS=(
  neuromancer '#3dff8a|#6b3fa0|#c39bff|#3dff8a|#3dff8a|#ff3c28|hud'      # green phosphor, purple cabling
  green       '#5fff5f|#4a6b4a|#e6d27a|#6fc3df|#5fff5f|#ff5f5f|classic'  # Pip-Boy green, wasteland sand, teal git
  cyan        '#2ee6ff|#3b6e80|#ffd23f|#8fb8ff|#ffd23f|#ff5f5f|classic'  # Vault-Tec blue and yellow
  red         '#ff4040|#6e2a2a|#d0d4dc|#9fb4c8|#ff4040|#ffd23f|classic'  # Enclave red and power-armour steel
  amber       '#ffb000|#7a5200|#5fd7d7|#ff7a3d|#ffb000|#ff3c28|classic'  # amber CRT with Blade Runner teal
)

prompt-flavor() {
  if [[ -z $1 ]]; then
    local n; for n in ${(o)${(k)_PROMPT_FLAVORS}}; do
      [[ $n == $PROMPT_FLAVOR ]] && print "$n *" || print $n
    done
    return
  fi
  local c=("${(@s:|:)_PROMPT_FLAVORS[$1]}")
  (( $#c == 7 )) || { print -u2 "prompt-flavor: unknown flavour '$1' (${(j:, :)${(@o)${(@k)_PROMPT_FLAVORS}}})"; return 1 }
  local u=$c[1] d=$c[2] p=$c[3] g=$c[4] ch=$c[5] f=$c[6]
  if [[ $c[7] == hud ]]; then
    local J="%F{$d}╾─╼%f"
    zstyle ':vcs_info:git:*' formats " $J %F{$g}%b%F{$d}%c%u%f"
    zstyle ':vcs_info:git:*' actionformats " $J %F{$g}%b%F{$f}/%a%F{$d}%c%u%f"
    PROMPT="%F{$d}╭─╼%f %F{$u}%n%F{$d}@%F{$u}%m%f $J %F{$p}%~%f\${vcs_info_msg_0_}
%F{$d}╰─%(?.%F{$ch}.%F{$f})λ%f "
  else
    zstyle ':vcs_info:git:*' formats " %F{$d}(%F{$g}%b%F{$d}%c%u)%f"
    zstyle ':vcs_info:git:*' actionformats " %F{$d}(%F{$g}%b%F{$f}|%a%F{$d}%c%u)%f"
    PROMPT="%B%F{$u}%n@%m%b%F{$d}:%F{$p}%~%f\${vcs_info_msg_0_}%(1j. %F{$d}&%j.)%(?.. %F{$f}%?)%f
%(!.%B%F{$f}#%b.%(?.%F{$ch}.%F{$f})$)%f "
  fi
  RPROMPT="%F{$d}%D{%H:%M:%S}%f"
  PROMPT_FLAVOR=$1
}

prompt-flavor ${PROMPT_FLAVOR:-neuromancer}
