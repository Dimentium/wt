# Runs the script wt and then goes to the directory that it chose: a script can not change the
# directory of the shell that started it. The script writes the directory into WT_AFTER_FILE.
function wt --description 'The worktrees of the tasks of a repository'
    set -l after (mktemp -t wt-after.XXXXXX)
    or begin
        command wt $argv
        return
    end
    env WT_AFTER_FILE=$after wt $argv
    set -l code $status
    if test -s $after
        cd (cat $after)
    end
    rm -f $after
    return $code
end
