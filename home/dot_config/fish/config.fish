# The following lines were added by Docker Desktop to add commands to your PATH.
export PATH="$PATH:/Users/todd/.docker/bin"
# End of Docker Desktop section.

# Disable the fish greeting message
set fish_greeting ""

# 1Password CLI plugins
if test -f ~/.config/op/plugins.sh
    source ~/.config/op/plugins.sh
end
