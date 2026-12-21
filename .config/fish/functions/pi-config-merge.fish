function pi-config-merge --description 'Build ~/.pi/agent settings.json and mcp.json from tracked *.base.json and untracked *.local.json'
    set -l dir ~/.pi/agent
    if set -q PI_CODING_AGENT_DIR
        set dir $PI_CODING_AGENT_DIR
    end

    # settings.json keeps keys pi writes itself (lastChangelogVersion, /settings
    # toggles), so it is merged under base and local instead of replaced.
    __pi_config_merge_file $dir/settings.json $dir/settings.json $dir/settings.base.json $dir/settings.local.json
    or return
    # Pi does not write mcp.json, so it is rebuilt from scratch.
    __pi_config_merge_file $dir/mcp.json $dir/mcp.base.json $dir/mcp.local.json
end

# Usage: __pi_config_merge_file OUT IN...
# Deep-merges the IN files that exist, later files winning. Arrays are replaced,
# not concatenated. Leaves OUT untouched when no IN file exists or jq fails.
function __pi_config_merge_file
    set -l out $argv[1]
    set -l inputs
    for f in $argv[2..]
        test -f $f; and set -a inputs $f
    end
    test (count $inputs) -gt 0; or return 0

    set -l tmp (mktemp $out.XXXXXX)
    if jq -s 'reduce .[] as $x ({}; . * $x)' $inputs >$tmp
        mv $tmp $out
    else
        rm -f $tmp
        echo "pi-config-merge: failed to merge $out from $inputs" >&2
        return 1
    end
end
