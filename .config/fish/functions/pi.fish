function pi --description 'Run pi after building its config from base and local files'
    pi-config-merge
    command pi $argv
end
