if status is-interactive
    # Commands to run in interactive sessions can go here
end

# Environment variables
set -x EDITOR hx
set -x VISUAL hx
set -x COLORTERM truecolor
set -g theme_nerd_fonts yes
#set -g theme_color_scheme dracula
set -x TERM xterm-256color

# Add custom paths
fish_add_path /home/$USER/ICEbreaker/bin
fish_add_path $HOME/.local/bin
fish_add_path $HOME/.cargo/bin

# Aliases ported from .zshrc
alias napster='yt-dlp -x --audio-format best -o "%(title)s.%(ext)s" --embed-thumbnail --embed-metadata --parse-metadata "playlist_index:%(track_number)s"'
alias pipes='~/ICEbreaker/bin/pipes.sh'
alias weather='curl wttr.in/Hermosillo'
alias ip='ip -c=auto'
alias rm='rm -v'
alias mv='mv -v'
alias cp='cp -v'
alias df='df -h'
alias arena='cd /mnt/d'
alias polygon='. .venv/bin/activate.fish'
alias musikcube='/mnt/d/musikcube/musikcube-cmd.exe'
# alias genpass='pwgen -s -y 16 1 | clip.exe && echo "Contraseña copiada al portapapeles"'
alias genpass='pwgen -s -y 16 1'
zoxide init fish | source

set fish_greeting ""

function jwt-decod-deve
  echo $argv[1] | jq -R 'split(".") |.[0:2] | map(gsub("-"; "+") | gsub("_"; "/") | gsub("%3D"; "=") | @base64d) | map(fromjson)'
end

eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv fish)"

# Created by `pipx`
