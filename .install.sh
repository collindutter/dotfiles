#!/bin/bash
set -euo pipefail

die() { printf '%s\n' "$*" >&2; exit 1; }
[[ $(uname -s) == Darwin && $EUID != 0 ]] || die 'Run as your macOS login user, not with sudo.'
cd "$HOME"
[[ -f .config/homebrew/Brewfile && -d .dotfiles ]] || die 'Check out the dotfiles first (see README.md).'
xcode-select -p >/dev/null || die 'Run xcode-select --install, wait for it to finish, and retry.'
user=$(id -un)
domain="gui/$(id -u)"
launchctl print "$domain" >/dev/null || die 'Log in to the desktop before running setup.'
/usr/bin/git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" config --local status.showUntrackedFiles no

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
case $(uname -m) in
    arm64) prefix=/opt/homebrew ;;
    x86_64) prefix=/usr/local ;;
    *) die 'Unsupported Mac architecture.' ;;
esac
if [[ ! -x $prefix/bin/brew ]]; then
    curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$tmp/brew-install.sh"
    /bin/bash "$tmp/brew-install.sh"
fi
export PATH="$prefix/bin:$prefix/sbin:$PATH"
brew analytics off
brew bundle install --no-upgrade --file="$HOME/.config/homebrew/Brewfile"
mise install

fish_bin="$(brew --prefix)/bin/fish"
if ! grep -Fxq "$fish_bin" /etc/shells; then
    printf '%s\n' "$fish_bin" | sudo tee -a /etc/shells >/dev/null
fi
login_shell=$(dscl . -read "/Users/$user" UserShell)
if [[ $login_shell != "UserShell: $fish_bin" ]]; then
    chsh -s "$fish_bin"
fi

defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock show-recents -bool false
defaults write com.apple.dock tilesize -float 76
defaults write com.apple.screencapture target -string clipboard
defaults write com.apple.screencapture target-screenshot -string clipboard
defaults write com.apple.screencapture target-screenrecording -string file
defaults write com.apple.finder ShowStatusBar -bool true
defaults write com.apple.WindowManager HideDesktop -bool true
defaults write com.apple.WindowManager EnableTiledWindowMargins -bool false
defaults write NSGlobalDomain com.apple.mouse.linear -bool true
defaults write NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically -bool true
defaults write com.apple.spaces spans-displays -bool false
defaults write NSGlobalDomain AppleShowAllExtensions -bool true
defaults write NSGlobalDomain InitialKeyRepeat -int 15
defaults write NSGlobalDomain KeyRepeat -int 1
defaults write com.apple.finder ShowExternalHardDrivesOnDesktop -bool false
defaults write com.apple.finder ShowHardDrivesOnDesktop -bool false
defaults write com.apple.finder ShowMountedServersOnDesktop -bool false
defaults write com.apple.finder ShowRemovableMediaOnDesktop -bool false
defaults write com.apple.finder AppleShowAllFiles -bool true
defaults write com.apple.finder FXPreferredViewStyle -string Nlsv

tpm="$HOME/.config/tmux/plugins/tpm"
if [[ ! -x $tpm/tpm ]]; then
    git clone https://github.com/tmux-plugins/tpm "$tpm"
fi
"$tpm/bin/install_plugins"

manifest=.config/fish/fish_plugins
if [[ ! -f .config/fish/functions/fisher.fish ]]; then
    curl -fsSL https://raw.githubusercontent.com/jorgebucaran/fisher/4.4.8/functions/fisher.fish -o "$tmp/fisher.fish"
fi
# Fisher rewrites its manifest even when a download fails. Keep the desired list for retries.
cp "$manifest" "$tmp/fish_plugins"
status=0
"$fish_bin" -c '
    test ! -f "$argv[1]/fisher.fish"; or source "$argv[1]/fisher.fish"
    set -l desired (string match -r "^\\S+\$" < "$argv[1]/fish_plugins")
    set -l missing
    for plugin in $desired
        contains -- $plugin (fisher list); or set -a missing $plugin
    end
    if set -q missing[1]
        fisher install $missing; or exit 1
        for plugin in $desired
            contains -- $plugin (fisher list); or exit 1
        end
    end
' "$tmp" || status=$?
cmp -s "$tmp/fish_plugins" "$manifest" || cp "$tmp/fish_plugins" "$manifest"
[[ $status == 0 ]] || die 'Fisher setup failed; fix the reported error and rerun.'

if ! launchctl print "$domain/local.paper-edge" >/dev/null 2>&1; then
    launchctl bootstrap "$domain" "$HOME/Library/LaunchAgents/local.paper-edge.plist"
fi

# Caps Lock -> Control, reapplied at every login.
if ! launchctl print "$domain/local.capslock-ctrl" >/dev/null 2>&1; then
    launchctl bootstrap "$domain" "$HOME/Library/LaunchAgents/local.capslock-ctrl.plist"
fi
