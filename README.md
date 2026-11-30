# macOS dotfiles

Install the Xcode Command Line Tools with `xcode-select --install` if needed. Wait for installation to finish, then run as your login user:

```sh
git clone --bare https://github.com/collindutter/dotfiles.git "$HOME/.dotfiles"
git --git-dir="$HOME/.dotfiles" --work-tree="$HOME" checkout --no-overwrite-ignore
"$HOME/.install.sh"
```

If checkout reports conflicting files, back them up and retry the checkout. Do not force it.

Rerun `~/.install.sh` from a logged-in desktop session to install missing dependencies and reapply preferences. It does not pull dotfiles or prune packages. Use `brew-sync` separately for Homebrew upgrades and cleanup.
