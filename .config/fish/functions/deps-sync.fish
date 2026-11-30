function deps-sync --description 'Run brew-sync, mise up, and update nvim/tmux plugins'
    set -l dep_files ~/.config/nvim/lazy-lock.json ~/.config/mise/config.toml ~/.config/homebrew/Brewfile
    set -l dirty (dotfiles status --porcelain -- $dep_files)
    or return 1
    set -l failures

    brew-sync $argv
    or set -a failures brew-sync

    mise up
    or set -a failures 'mise up'

    nvim --headless '+Lazy! sync' +qa
    or set -a failures 'nvim lazy sync'

    ~/.config/tmux/plugins/tpm/bin/install_plugins
    or set -a failures 'tmux install_plugins'

    ~/.config/tmux/plugins/tpm/bin/update_plugins all
    or set -a failures 'tmux update_plugins'

    if test (count $failures) -gt 0
        echo '' >&2
        echo 'deps-sync: some steps failed:' >&2
        for step in $failures
            echo "  - $step" >&2
        end
        return 1
    end
    if set -q dirty[1]
        echo 'deps-sync: skipping commit; dependency files had local changes'
        return 0
    end

    set -l changed (dotfiles status --porcelain -- $dep_files)
    or return 1
    if not set -q changed[1]
        echo 'deps-sync: no dependency changes to commit'
        return 0
    end
    dotfiles commit --only -m 'chore(deps): sync dependencies' -- $dep_files
end
