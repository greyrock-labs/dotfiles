# CachyOS defaults: prompt helpers, aliases, key bindings and the done notification plugin
if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

# Disable the fish greeting message
set fish_greeting ""

# 1Password CLI plugins
if test -f ~/.config/op/plugins.sh
    source ~/.config/op/plugins.sh
end
