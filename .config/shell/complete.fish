fish_add_path --path --move --prepend "$_tatu_root/.config/bin"

function __tatu_at_argument
    test (count (commandline -opc)) -eq $argv[1]
end

function __tatu_recipes
    set -l tokens (commandline -opc)
    bash "$_tatu_root/.config/shell/recipes.sh" "$_tatu_root" $tokens[2..-1]
end

complete --command tatu --no-files --condition '__tatu_at_argument 1' --arguments 'vm tasks'
complete --command tatu --no-files --condition 'test (count (commandline -opc)) -ge 2' --arguments '(__tatu_recipes)'
