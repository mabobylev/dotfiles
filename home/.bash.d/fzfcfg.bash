#######################################################
# FZF settings
#######################################################
export FZF_DEFAULT_COMMAND='fd --type f'
# Опции — одной строкой: переводы строк в окружении не любят ни systemd
# (ругается на control characters), ни некоторые обёртки вокруг fzf.
export FZF_DEFAULT_OPTS='--layout=reverse --exact --info=inline --border=rounded --margin=3% --height=90% --color=dark'
#  --pointer 
# --color=fg:#ECEFF4,fg+:#EBCB8B,bg+:#3B4252
# --color=hl:#81A1C1,hl+:#5E81AC,info:#A3BE8C,marker:#3B4252
# --color=pointer:#BF616A,spinner:#af5fff,prompt:#876253,header:#87afaf'
# Preview file content using bat
export FZF_CTRL_T_OPTS="--walker-skip .git,node_modules,target,PortProton,Music --preview 'bat -n --color=always {}' --bind 'ctrl-/:change-preview-window(down|hidden|)'"
# CTRL-/ to toggle small preview window to see the full command
# CTRL-Y copies the command via ~/.local/bin/pbcopy, which auto-detects
# Wayland/X11 and works in fzf's non-interactive shell.
export FZF_CTRL_R_OPTS="--preview 'echo {}' --preview-window up:3:hidden:wrap --bind 'ctrl-/:toggle-preview' --bind 'ctrl-y:execute-silent(echo -n {2..} | pbcopy)+abort' --color header:italic --header 'Press CTRL-Y to copy command into clipboard'"
