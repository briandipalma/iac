#! /bin/bash

# Set bash options to make the script stop at first error:
# `-e` errexit (unexpected command failure i.e. not a test)
# `-u` fail on unset variable use
# `-o pipefail` pipeline fails if any command in it fails
set -euo pipefail

printf '\nSetting hostname\n'

sudo hostnamectl set-hostname briands-pcspecialist-cachyos

# Install CLI programs and setup their configs
sudo pacman -S --needed --noconfirm git-delta
sudo pacman -S --needed --noconfirm zoxide
source ~/dev/iac/hosts/common/install-and-link-config.sh fish
source ~/dev/iac/hosts/common/install-and-link-config.sh git
source ~/dev/iac/hosts/common/install-and-link-config.sh lazygit
source ~/dev/iac/hosts/common/install-and-link-config.sh nvim
source ~/dev/iac/hosts/common/install-and-link-config.sh starship starship.toml
ln -sf ~/dev/iac/dotfiles/ssh/config ~/.ssh/config
# mason.nvim uses npm to update language-servers
sudo pacman -S --needed --noconfirm npm

# Install GUI programs and setup their configs
source ~/dev/iac/hosts/common/install-and-link-config.sh noctalia
source ~/dev/iac/hosts/common/install-and-link-config.sh satty
source ~/dev/iac/hosts/common/install-and-link-config.sh kitty
ln -sf ~/dev/iac/dotfiles/kitty/work-session.conf ~/.config/kitty/host-session.conf
ln -sf ~/dev/iac/dotfiles/bin/screenshot.sh ~/.local/bin/
ln -sf ~/dev/iac/dotfiles/mimeapps.list ~/.config/

source ~/dev/iac/hosts/common/link-my-data.sh

# source ~/dev/iac/hosts/common/link-gui-config.sh
# source ~/dev/iac/hosts/common/link-autostart-config.sh
# source ~/dev/iac/hosts/common/install-gui-packages-cachyos.sh
# source ~/dev/iac/hosts/common/install-work-packages-cachyos.sh
# source ~/dev/iac/hosts/common/install-gui-packages-flatpak.sh
#
# # Host unique setup steps, can only run after common steps
#
#
# printf '\nInstalling workstation GUI programs\n'
#
# # Fleet tray app, the orbit agent comes from the Fleet server
# shelly install aur --needed --no-confirm fleet-desktop
# flatpak install -y flathub com.slack.Slack
# # utility to manage AppImages, for Vial (keyboard configuration)
# flatpak install -y flathub it.mijorus.gearlever
#
# printf '\nLog in to NetBird\n'
# printf 'Install the Fleet agent (orbit) package from the Fleet server to enroll this machine\n'
