# Completions of wt. The branches come from what git knows already: nothing is fetched.
function __wt_bases
    if git remote get-url origin >/dev/null 2>&1
        __wt_origin
    else
        git for-each-ref --sort=-committerdate --format='%(refname:lstrip=2)' refs/heads 2>/dev/null
    end
end

function __wt_origin
    git for-each-ref --sort=-committerdate --format='%(refname:lstrip=3)' refs/remotes/origin 2>/dev/null | string match -v HEAD
end

function __wt_worktrees
    git worktree list --porcelain 2>/dev/null | string replace -rf '^branch refs/heads/' ''
end

complete -c wt -f
complete -c wt -n __fish_use_subcommand -a new -d 'Start a task in a new worktree'
complete -c wt -n __fish_use_subcommand -a get -d 'Make a worktree for a branch of origin'
complete -c wt -n __fish_use_subcommand -a open -d 'Open a worktree'
complete -c wt -n __fish_use_subcommand -a list -d 'Show the worktrees'
complete -c wt -n __fish_use_subcommand -a convert -d 'Convert a normal clone to the .bare layout'
complete -c wt -n __fish_use_subcommand -a unborn -d 'Point bare HEAD at the unborn _no_base'
complete -c wt -n '__fish_seen_subcommand_from unborn' -l apply -d 'Confirm and change bare HEAD'
complete -c wt -n '__fish_seen_subcommand_from convert unborn' -s n -l dry-run -d 'Preview changes (default)'
complete -c wt -n '__fish_seen_subcommand_from convert' -l apply -d 'Confirm, back up and convert'
complete -c wt -n __fish_use_subcommand -a done -d 'Close a finished task'
complete -c wt -s h -l help -d 'Show the full description'

complete -c wt -n '__fish_seen_subcommand_from new' -a '(__wt_bases)'
complete -c wt -n '__fish_seen_subcommand_from get' -a '(__wt_origin)'
complete -c wt -n '__fish_seen_subcommand_from open done' -a '(__wt_worktrees)'
complete -c wt -n '__fish_seen_subcommand_from new get open' -l here -d 'In this terminal'
complete -c wt -n '__fish_seen_subcommand_from new get open' -l new-space -d 'In a new space of Herdr'
complete -c wt -n '__fish_seen_subcommand_from new get' -l no-open -d 'Do not open it'
complete -c wt -n '__fish_seen_subcommand_from done' -s n -l dry-run -d 'Show the checks, remove nothing'
complete -c wt -n '__fish_seen_subcommand_from done' -l yes -d 'Do not ask when there is no warning'
complete -c wt -n '__fish_seen_subcommand_from done' -l no-distill -d 'Close it although its memory is not distilled'
