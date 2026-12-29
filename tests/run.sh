#!/bin/bash
# Tests of wt: throwaway repositories in both layouts, a home of their own, stand-ins for Herdr.
# Needs git, jq, python3, lb and task-memory; fish for the function and the completions.
set -u

repo="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$work"' EXIT

# Only what the tests name: no fzf, no Herdr of this machine.
mkdir -p "$work/bin" "$work/home"
for tool in jq python3 lb task-memory fish; do
    place="$(command -v "$tool")" || { [ "$tool" = fish ] && continue; echo "missing $tool"; exit 1; }
    ln -s "$place" "$work/bin/$tool"
done
export PATH="$repo/bin:$work/bin:/usr/bin:/bin" HOME="$work/home"
export GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1 AI_AGENT=test NO_COLOR=1 TERM=dumb
unset HC_TERMINAL_ID XDG_CONFIG_HOME XDG_DATA_HOME WT_AFTER_FILE CLAUDECODE
git config --global user.name Test
git config --global user.email test@example.com
git config --global init.defaultBranch main
git config --global advice.detachedHead false
git config --global wt.linePattern '^rel_([0-9]+(_[0-9]+)*)_main$'

pass=0
fail=0
good() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); printf 'FAIL [%s] %s\n' "$layout" "$1"; }
is() { if [ "$2" = "$3" ]; then good; else bad "$1: got «$2», expected «$3»"; fi; }
has() { case "$2" in *"$3"*) good ;; *) bad "$1: «$3» is not in «$2»" ;; esac; }
hasnt() { case "$2" in *"$3"*) bad "$1: «$3» is in «$2»" ;; *) good ;; esac; }
there() { if [ -e "$2" ]; then good; else bad "$1: no $2"; fi; }
gone() { if [ -e "$2" ]; then bad "$1: $2 is there"; else good; fi; }
# refused <name> <text of the error> <command>...
refused() {
    local name=$1 text=$2 out
    shift 2
    if out="$("$@" 2>&1)"; then bad "$name: it was not refused: $out"; else has "$name" "$out" "$text"; fi
}
typed() { python3 "$repo/tests/typed.py" "$@"; }
branch_config() { git config --get "branch.$1.$2"; }
exists() { git show-ref --verify --quiet "refs/heads/$1"; }
write_log() { lb -C "$1/.task" add --kind log --title "$2" --text "$2." >/dev/null; }
distill() { (cd "$1" && task-memory distilled "$(task-memory hash)" >/dev/null); }
# tick - every commit is a minute younger than the one before: wt offers the newest branch first.
minute=0
tick() {
    minute=$((minute + 1))
    export GIT_COMMITTER_DATE="$((1790000000 + minute * 60)) +0000"
    export GIT_AUTHOR_DATE="$GIT_COMMITTER_DATE"
}
# commit_in <directory> <file> - a commit with a new file.
commit_in() { tick; echo "$2" >"$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -q -m "Add $2"; }

# make_repo - origin with two pairs of release lines and branches of others, and a clone. Sets clone
# (where the commands run), trees (where the worktrees go) and origin.
make_repo() {
    local seed="$work/$layout/seed" b
    origin="$work/$layout/origin.git"
    git init -q "$seed"
    commit_in "$seed" first
    for b in rel_12_3_main rel_13_1_main rel_13_1_1_main; do
        git -C "$seed" switch -q -c "$b" main
        commit_in "$seed" "$b.txt"
    done
    git -C "$seed" switch -q -c 13-1-colleague rel_13_1_main
    commit_in "$seed" colleague
    git -C "$seed" switch -q -c loose main
    commit_in "$seed" loose
    git -C "$seed" branch with/slash main
    git -C "$seed" tag v1 main
    git -C "$seed" switch -q main
    git clone -q --bare "$seed" "$origin"
    if [ "$layout" = bare ]; then
        clone="$work/$layout/project"
        trees="$clone"
        git clone -q --bare "$origin" "$clone/.bare"
        git -C "$clone/.bare" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
        git -C "$clone/.bare" for-each-ref --format='%(refname:short)' refs/heads \
            | grep -v '^main$' | xargs git -C "$clone/.bare" branch -q -D
        git -C "$clone/.bare" fetch -q origin
        git -C "$clone/.bare" worktree add -q "$clone/main" main
        cd "$clone/main" || exit 1
    else
        clone="$work/$layout/project"
        trees="$clone.worktrees"
        git clone -q "$origin" "$clone"
        cd "$clone" || exit 1
    fi
    git remote set-head origin main
}
# land <branch> <line> - squashes a branch into a line on origin, as a merge request does.
land() {
    local tmp="$work/$layout/land"
    git clone -q -b "$2" "$origin" "$tmp"
    tick
    git -C "$tmp" merge -q --squash "origin/$1" >/dev/null
    git -C "$tmp" commit -q -m "Land $1"
    commit_in "$tmp" "after-$1"
    git -C "$tmp" push -q origin "$2"
    [ "${3:-}" != delete ] || git -C "$tmp" push -q origin --delete "$1"
    rm -rf "$tmp"
}

for layout in normal bare; do
    make_repo

    # ---- new, by an agent
    out="$(wt new 13-1 13-1-fix 2>&1)" || bad "wt new: $out"
    t="$trees/13-1-fix"
    there "the worktree" "$t/rel_13_1_main.txt"
    is "it starts at the line" "$(git -C "$t" rev-parse HEAD)" "$(git rev-parse origin/rel_13_1_main)"
    is "it has no upstream" "$(branch_config 13-1-fix merge)" ""
    is "the release line" "$(branch_config 13-1-fix wtReleaseLine)" rel_13_1_main
    is "where it started" "$(branch_config 13-1-fix wtBaseCommit)" "$(git rev-parse origin/rel_13_1_main)"
    is "the task memory is blank" "$(cd "$t" && task-memory state)" blank
    has "the note names the line" "$(cat "$t/TASK.local.md")" '`rel_13_1_main` is its release line'
    is "git sees a clean tree" "$(git -C "$t" status --porcelain)" ""
    has "an agent opens nothing" "$out" "terminal   not opened"
    has "the last line" "$out" "ready: cd $t"
    n=0
    for form in 12.3 12_3 rel_12_3_main origin/rel_12_3_main; do
        n=$((n + 1))
        wt new "$form" "12-3-form$n" >/dev/null 2>&1 || bad "the base $form"
        is "the line of $form" "$(branch_config "12-3-form$n" wtReleaseLine)" rel_12_3_main
    done
    refused "a wrong start" "must start with the release line: 13-1-" wt new 13-1 12-3-x
    refused "a name of another line" "reads as the release line 13_1_1" wt new 13-1 13-1-1-x
    refused "a slash" 'must not contain "/"' wt new 13-1 13-1-a/b
    refused "a name that is taken" "already exists" wt new 13-1 13-1-fix
    refused "a name on origin" "wt get 13-1-colleague" wt new 13-1 13-1-colleague
    refused "an unknown line" "no release line 14" wt new 14 14-x
    refused "an unknown branch" "no such branch or ref" wt new nothing x
    refused "no base" "nobody to ask" wt new
    refused "no name" "nobody to ask" wt new 13-1
    refused "two places" "do not go together" wt new --no-open --new-space 13-1 13-1-p
    refused "here by an agent" "a person types" wt new --here 13-1 13-1-p
    refused "a space outside of Herdr" "needs a terminal of Herdr" wt new --new-space 13-1 13-1-p
    exists 13-1-p && bad "a refused command made a branch"
    git branch -q rel_13_1_main origin/rel_12_3_main
    wt new rel_13_1_main 13-1-stale >/dev/null 2>&1
    is "origin is preferred" "$(git rev-parse 13-1-stale)" "$(git rev-parse origin/rel_13_1_main)"
    git branch -q -D rel_13_1_main
    wt new v1 from-tag >/dev/null 2>&1
    is "a tag is no target" "$(branch_config from-tag wtReleaseLine)" ""
    git config wt.linePattern '^$'
    wt new main any-name >/dev/null 2>&1
    is "without lines any base is the target" "$(branch_config any-name wtReleaseLine)" main
    wt get loose >/dev/null 2>&1
    is "and the default branch for a get" "$(branch_config loose wtReleaseLine)" main
    git config --unset wt.linePattern

    # ---- get
    out="$(wt get 13-1-colleague 2>&1)" || bad "wt get: $out"
    is "it follows origin" "$(branch_config 13-1-colleague merge)" refs/heads/13-1-colleague
    is "the line by the name" "$(branch_config 13-1-colleague wtReleaseLine)" rel_13_1_main
    is "no task memory" "$(cd "$trees/13-1-colleague" && task-memory state)" none
    refused "a second worktree" "has a worktree already" wt get 13-1-colleague
    refused "a line is no task" "is a release line" wt get rel_13_1_main
    refused "a branch that is not there" "no branch nothing on origin" wt get nothing
    refused "a branch with a slash" 'contains "/"' wt get with/slash
    git worktree remove "$trees/loose"
    git branch -q -D loose
    is "the settings go with the branch" "$(git config --get-regexp '^branch\.loose\.')" ""
    has "a line that is not clear" "$(wt get loose 2>&1)" "line       not known"
    git branch -m 13-1-stale 13-1-renamed
    is "the settings follow a new name" "$(branch_config 13-1-renamed wtReleaseLine)" rel_13_1_main

    # ---- list
    git worktree add -q -b 13-1-byhand "$trees/13-1-byhand" origin/rel_13_1_main 2>/dev/null
    commit_in "$t" work
    echo x >"$t/new-file"
    out="$(wt list)"
    row() { printf '%s\n' "$out" | grep -E "^[ *] $1 " | tr -s ' '; }
    has "changed files" "$(row 13-1-fix)" "rel_13_1_main 1 changed, not on origin"
    has "a guess has a mark" "$(row 13-1-byhand)" "rel_13_1_main? clean"
    has "an unknown line" "$(row loose)" " ? clean, pushed"
    has "no commits" "$(row 13-1-renamed)" "no commits"
    has "the main checkout has no line" "$(row main)" " - clean, pushed"
    is "the current one" "$(cd "$t" && wt ls | grep '^\*' | awk '{print $2}')" 13-1-fix

    # ---- done: refusals
    main_tree="$clone"
    [ "$layout" = normal ] || main_tree="$clone/main"
    [ "$layout" = bare ] || refused "the main checkout" "main checkout" wt done --yes main
    [ "$layout" = normal ] || refused "the default branch" "default branch" wt done --yes main
    refused "changes" "1 changed files are not committed" wt done --yes 13-1-fix
    rm "$t/new-file"
    refused "commits that are only here" "push the branch first" wt done --yes 13-1-fix
    refused "nobody to ask" "nobody to ask" wt done 13-1-fix
    refused "an unknown name" "no worktree nothing" wt done --yes nothing
    git worktree add -q --detach "$trees/detached" main
    refused "a detached HEAD" "detached HEAD" wt done --yes detached
    git worktree add -q -b rel_12_3_main "$trees/rel_12_3_main" origin/rel_12_3_main 2>/dev/null
    refused "a release line" "is a release line" wt done --yes rel_12_3_main
    git worktree lock "$trees/13-1-byhand"
    refused "a locked one" "locked" wt done --yes 13-1-byhand
    git worktree unlock "$trees/13-1-byhand"

    # ---- done: the memory and the merge
    write_log "$t" "Found the cause"
    git -C "$t" push -q -u origin HEAD
    refused "not merged" "not distilled" wt done --yes 13-1-fix
    has "the plan" "$(wt done -n 13-1-fix)" "WARNING    the branch is not merged"
    land 13-1-fix rel_13_1_main
    refused "merged, not distilled" "not distilled" wt done --yes 13-1-fix
    refused "an agent can not skip it" "only for a person" wt done --no-distill 13-1-fix
    distill "$t"
    write_log "$t" "One more thing"
    has "changed after it" "$(wt done -n 13-1-fix)" "CHANGED AFTER"
    distill "$t"
    mkdir "$work/$layout/git"
    printf '#!/bin/bash\n[ "$1 ${2:-}" != "worktree remove" ] || { echo "it is busy"; exit 1; }\nPATH=%s exec git "$@"\n' \
        "'$PATH'" >"$work/$layout/git/git"
    chmod +x "$work/$layout/git/git"
    refused "git refuses" "its memory and the branch stay" env PATH="$work/$layout/git:$PATH" wt done --yes 13-1-fix
    is "the memory is back" "$(cd "$t" && task-memory state)" yes
    archive="$HOME/knowledge/.archive/project/$(date +%F)-13-1-fix"
    gone "and not in the archive" "$archive"
    out="$(cd "$t" && wt done --yes 2>&1)" || bad "wt done: $out"
    gone "the worktree is removed" "$t"
    exists 13-1-fix && bad "the branch is still there"
    there "the memory is in the archive" "$archive/.task/lorebook.toml"
    has "the summary: memory" "$out" "✓ memory archived in $archive"
    has "the summary: branch" "$out" "origin/13-1-fix stays"
    has "the last word" "$out" "You can close this terminal now."
    is "nothing is pending" "$(task-memory pending)" ""
    is "no settings are left" "$(git config --get-regexp '^branch\.13-1-fix\.')" ""
    rm -rf "$HOME/knowledge/.archive"

    out="$(wt done --yes 13-1-renamed 2>&1)" || bad "a task without commits: $out"
    has "a blank memory is not kept" "$out" "nothing to keep"
    hasnt "another terminal is not this one" "$out" "You can close this terminal"
    refused "a merge that is not proved" "only a task without a warning" wt done --yes loose
    git -C "$trees/loose" config branch.loose.wtReleaseLine main
    has "the target can be set by hand" "$(wt list)" "main  "
    echo old >"$trees/13-1-colleague/CLAUDE.local.md"
    echo /CLAUDE.local.md >>"$(git rev-parse --path-format=absolute --git-path info/exclude)"
    land 13-1-colleague rel_13_1_main delete
    out="$(wt done -n 13-1-colleague)"
    has "a branch that is gone after a squash" "$out" "merged into rel_13_1_main; origin/13-1-colleague is gone"
    has "old notes are named" "$out" "WARNING    CLAUDE.local.md has notes"
    rm "$trees/13-1-colleague/CLAUDE.local.md"
    out="$(wt done --yes 13-1-colleague 2>&1)" || bad "a task without memory: $out"
    has "without memory" "$out" "no task memory"

    # ---- a person types
    out="$(typed 'release line (number' 1 'Name of the branch' 12-3-x 'Name of the branch' 13-1-asked -- wt new)" || bad "typed new: $out"
    has "the lines are offered" "$out" "origin/rel_13_1_1_main"
    has "a wrong name is asked again" "$out" "must start with the release line"
    is "the answer is used" "$(branch_config 13-1-asked wtReleaseLine)" rel_13_1_main
    has "without the function" "$out" "cd $trees/13-1-asked"
    typed 'release line (number' '' -- wt new >/dev/null || bad "an empty answer cancels"
    out="$(typed 'release line (number' 4 'base branch (number' loose 'Name of the branch' other -- wt new)"
    is "any branch can be the base" "$(branch_config other wtReleaseLine)" loose
    after="$work/after"
    : >"$after"
    WT_AFTER_FILE="$after" typed -- wt open --here 13-1-asked >/dev/null
    is "the function gets the directory" "$(cat "$after")" "$trees/13-1-asked"
    git -C "$trees/loose" switch -q --detach
    git branch -q -D loose
    git worktree remove "$trees/loose"
    out="$(typed 'release line of loose' '' -- wt get --no-open loose)"
    has "the question can be skipped" "$out" "line       not known"
    git worktree remove "$trees/loose"
    git branch -q -D loose
    typed 'release line of loose' 3 -- wt get --no-open loose >/dev/null
    has "or answered" "$(branch_config loose wtReleaseLine)" "rel_1"

    n="$trees/13-1-asked"
    write_log "$n" Something
    out="$(typed 'all the same? [y/N]' n -- wt done --no-distill 13-1-asked)"
    has "no keeps it" "$out" "kept: $n"
    there "it is kept" "$n"
    : >"$after"
    out="$(cd "$n" && WT_AFTER_FILE="$after" typed 'all the same? [y/N]' y -- wt done --no-distill)" || bad "typed done: $out"
    gone "yes removes it" "$n"
    has "it says what is left" "$out" "/distill pending does it later"
    has "it is pending" "$(task-memory pending)" "-13-1-asked (no)"
    is "the shell leaves the directory" "$(cat "$after")" "$clone"
    out="$(typed 'local branch other? [y/N]' y -- wt done other)" || bad "done without a warning: $out"
    exists other && bad "the branch other is still there"

    # ---- Herdr
    export HC_STUB="$work/$layout/hc" HC_TERMINAL_ID=t90
    mkdir "$HC_STUB"
    : >"$HC_STUB/log"
    own='{"address":"t90","state":"live","cwd":"/","foreground":{"cwd":"/","name":"wt"},"status":{},"labels":{"herdr.space":"mine"}}'
    echo "$own" >"$HC_STUB/t90.json"
    calls() { cat "$HC_STUB/log"; : >"$HC_STUB/log"; }
    path="$PATH"
    PATH="$repo/tests/stubs:$path"
    label() { jq -r --arg l "$2" '.labels[$l]' "$HC_STUB/$1.json"; }

    out="$(wt new 13-1 13-1-agent --new-space 2>&1)" || bad "new space: $out"
    s="$trees/13-1-agent"
    has "the address for the agent" "$out" "terminal t1"
    has "how to start something" "$out" "hc send t1 'COMMAND'"
    is "where the shell is" "$(jq -r .cwd "$HC_STUB/t1.json")" "$s"
    is "whose space it came from" "$(label t1 wt.from)" mine
    is "the mark of the worktree" "$(label t1 wt.path)" "$s"
    hasnt "an agent moves no focus" "$(calls)" herdr-app
    has "an agent does not switch" "$(wt open 13-1-agent)" "not opened"
    space="$(label t1 herdr.space)"
    out="$(typed 'is open already (number' 1 -- wt open 13-1-agent)" || bad "switch: $out"
    has "the menu has the space" "$out" "Switch to its space (t1: fish)"
    has "it is selected" "$(calls)" "herdr-app do space.select --id $space"
    : >"$after"
    WT_AFTER_FILE="$after" typed 'is open already (number' 2 -- wt open 13-1-agent >/dev/null
    is "open here" "$(cat "$after")" "$s"
    typed 'is open already (number' 3 -- wt open 13-1-agent >/dev/null
    there "open in a new space" "$HC_STUB/t2.json"
    calls >/dev/null
    out="$(typed 'is open already (number' '' -- wt open 13-1-agent)"
    has "nothing is a choice" "$out" "terminal   not opened"
    hasnt "and does nothing" "$(calls)" "herdr-app"
    typed -- wt open --new-space 13-1-agent >/dev/null
    there "a flag asks nothing" "$HC_STUB/t3.json"
    rm "$HC_STUB"/t[123].json
    jq '.labels = {} | .address = "t5"' <<<"$own" | jq --arg d "$s" '.foreground.cwd = $d' >"$HC_STUB/t5.json"
    calls >/dev/null
    typed -- wt open 13-1-agent >/dev/null
    there "a hidden terminal is not a space" "$HC_STUB/t1.json"
    has "a person gets the focus" "$(calls)" "space.select --id $(label t1 herdr.space)"
    has "this terminal is there" "$(cd "$s" && typed -- wt open 13-1-agent)" "is in 13-1-agent already"
    rm "$HC_STUB"/t[15].json
    git config wt.openMode here
    has "the setting" "$(typed -- wt open 13-1-agent)" "cd $s"
    git config wt.openMode sideways
    has "a wrong setting" "$(typed -- wt open 13-1-agent)" 'wt.openMode is "sideways"'
    git config --unset wt.openMode
    touch "$HC_STUB/refuse"
    out="$(typed -- wt new 13-1 13-1-noroom)" || bad "a space that is refused is no failure: $out"
    has "the reason" "$out" "no room"
    there "the worktree is ready" "$trees/13-1-noroom/TASK.local.md"
    rm "$HC_STUB/refuse"
    wt open --new-space 13-1-noroom >/dev/null
    out="$(wt done --yes 13-1-noroom 2>&1)" || bad "done with a terminal: $out"
    has "its terminals are named" "$out" "You can close the terminals of the task now: t1 (fish)"
    hasnt "and not closed" "$(calls)" "hc kill"
    mkdir "$work/$layout/nohead"
    ln -s "$repo/tests/stubs/hc" "$work/$layout/nohead/hc"
    PATH="$work/$layout/nohead:$path"
    wt open --new-space 13-1-agent >/dev/null
    out="$(typed 'is open already (number' 3 -- wt open 13-1-agent)"
    has "a machine without the window" "$out" "this machine can not switch to it"
    hasnt "has no switch" "$out" "Switch to its space"
    PATH="$path"
    unset HC_TERMINAL_ID HC_STUB

    # ---- fish
    if command -v fish >/dev/null; then
        out="$(typed -- fish --no-config -c "source $repo/functions/wt.fish; wt open --here 13-1-agent; echo \"code \$status in \$PWD\"")"
        has "the function changes the directory" "$out" "code 0 in $s"
        out="$(typed -- fish --no-config -c "source $repo/functions/wt.fish; wt open nothing; echo \"code \$status in \$PWD\"")"
        has "the function keeps the code" "$out" "code 1 in $main_tree"
        complete_wt() { fish --no-config -c "source $repo/completions/wt.fish; complete -C '$1'" | cut -f 1 | tr '\n' ' '; }
        is "commands" "$(complete_wt 'wt ')" "convert done get list new open unborn "
        has "branches of origin" "$(complete_wt 'wt new ')" "rel_13_1_main"
        has "worktrees" "$(complete_wt 'wt done 13-1-a')" "13-1-agent"
        has "options" "$(complete_wt 'wt done --')" "--no-distill"
    fi
    rm -rf "$HOME/knowledge"
done

# ---- a repository without a remote
for layout in local local-bare; do
    clone="$work/$layout/project"
    if [ "$layout" = local ]; then
        main_tree="$clone"; trees="$clone.worktrees"
        git init -q "$clone"
        cd "$clone" || exit 1
        refused "no commits" "has no commits yet" wt new main early
    else
        main_tree="$clone/main"; trees="$clone"
        git init -q --bare "$clone/.bare"
        git -C "$clone/.bare" worktree add -q --orphan -b main "$main_tree" 2>/dev/null \
            || { echo "skipped $layout: git worktree add has no --orphan"; continue; }
        cd "$main_tree" || exit 1
    fi
    commit_in "$main_tree" first
    out="$(wt new main fix 2>&1)" || bad "wt new: $out"
    t="$trees/fix"
    hasnt "nothing is fetched" "$out" "fatal"
    has "it is said" "$out" "no origin, the local branches are used"
    is "the line is the local branch" "$(branch_config fix wtReleaseLine)" main
    has "the note names it" "$(cat "$t/TASK.local.md")" 'the target of its merge.'
    hasnt "the note needs no fetch" "$(cat "$t/TASK.local.md")" "git fetch"
    out="$(wt list)"
    has "a task without commits" "$out" "clean, no commits"
    hasnt "nothing about origin" "$out" "origin"
    has "the main branch is no task" "$(row main)" " main - clean"
    refused "get" "has no origin to get a branch from" wt get fix

    commit_in "$t" work
    refused "commits that are nowhere else" "not merged into main, and 1 commit(s) are only here" wt done --yes fix
    git -C "$main_tree" merge -q --squash fix >/dev/null 2>&1
    tick
    git -C "$main_tree" commit -q -m "Land fix"
    commit_in "$main_tree" after
    has "a squash merge" "$(wt list)" "clean, merged"
    out="$(wt done --yes fix 2>&1)" || bad "wt done: $out"
    has "its state" "$out" "state      merged into main"
    hasnt "no word about origin" "$out" "origin/"
    gone "the worktree" "$t"
    if exists fix; then bad "the branch is there"; else good; fi

    out="$(typed 'base branch (number' 1 'Name of the branch' second -- wt new --no-open)" || bad "a typed new: $out"
    commit_in "$trees/second" more
    git -C "$main_tree" merge -q --ff-only second
    has "a fast-forward is a merge" "$(wt done -n second 2>&1)" "merged into main"
    git worktree add -q -b by-hand "$trees/by-hand" main
    commit_in "$trees/by-hand" other
    refused "a branch that wt did not make" "git config branch.by-hand.wtReleaseLine" wt done --yes by-hand
    git branch rel_13_1_main
    wt new 13-1 13-1-local >/dev/null 2>&1 || bad "a local release line"
    is "a local release line" "$(branch_config 13-1-local wtReleaseLine)" rel_13_1_main
    refused "the main branch" "it is the" wt done --yes main
    if command -v fish >/dev/null; then
        has "local branches are offered" "$(complete_wt 'wt new ')" "rel_13_1_main"
    fi
    rm -rf "$HOME/knowledge"
done

layout=convert
clone="$work/normal clone"
git init -q "$clone"
cd "$clone" || exit 1
commit_in . first
git worktree add -q -b fix "$clone.worktrees/fix"
git config branch.fix.wtReleaseLine main
echo local >>first
git stash -q
stash=$(git rev-parse refs/stash)
echo staged >>first
git add first
echo unstaged >>first
echo ignored >.gitignore
touch ignored .hidden "$clone.worktrees/fix/TASK.local.md"
echo changed >>"$clone.worktrees/fix/first"
before="$(git status --porcelain --ignored)"
git worktree lock "$clone.worktrees/fix"
refused locked locked wt convert -n
git worktree unlock "$clone.worktrees/fix"
git branch _no_base
refused 'existing _no_base' 'already exists' wt convert
git branch -qd _no_base
has preview "$(wt convert --dry-run)" 'main checkout -> main/'
has 'preview HEAD' "$(wt convert)" 'bare HEAD -> _no_base'
is 'preview keeps HEAD' "$(git symbolic-ref HEAD)" refs/heads/main
is 'default preview' "$(typed -- wt convert)" "$(wt convert --dry-run)"
has 'apply hint' "$(wt convert)" 'wt convert --apply'
refused 'conflicting options' 'usage:' wt convert --dry-run --apply
refused confirmation 'requires confirmation' wt convert --apply
there original .git/index
gone preview .bare
out="$(typed 'Back up and convert?' y -- wt convert --apply 2>&1)" || bad "convert: $out"
there backup "$clone".backup.*/checkout/.git/index
there 'backup of fix' "$clone".backup.*/worktrees/fix/TASK.local.md
is bare "$(git rev-parse --is-bare-repository)" true
is 'unborn HEAD' "$(git symbolic-ref HEAD)" refs/heads/_no_base
is 'no placeholder branch' "$(git branch --list _no_base)" ''
is 'checkout HEAD' "$(git -C main symbolic-ref HEAD)" refs/heads/main
refused 'reserved name' 'reserved for the bare HEAD' wt new main _no_base --no-open
refused 'protect original branch' 'default branch' wt done -n main
is index "$(git -C main status --porcelain --ignored)" "$before"
is stash "$(git rev-parse --verify -q refs/stash)" "$stash"
is config "$(branch_config fix wtReleaseLine)" main
there memory fix/TASK.local.md
has linked "$(git -C fix diff)" '+changed'
has list "$(wt list)" fix
refused repeat 'normal clone' wt convert -n
out="$(wt new main fresh --no-open 2>&1)" || bad "new after conversion: $out"
there 'new layout' fresh/.git

git init -q "$work/single"
cd "$work/single" || exit 1
commit_in . main
git remote add origin "$origin"
git fetch -q origin
git remote set-head origin main
git rev-parse HEAD >.git/REBASE_HEAD
for state in rebase-merge rebase-apply; do
    mkdir ".git/$state"
    refused "active $state" ".git/$state" wt convert -n
    rmdir ".git/$state"
done
has 'leftover REBASE_HEAD' "$(wt convert -n)" 'main checkout -> main/'
git worktree add -q -b other "$work/single.worktrees/main"
refused collision 'duplicate destination' wt convert -n
git worktree remove "$work/single.worktrees/main"
out="$(typed 'Back up and convert?' y -- wt convert --apply 2>&1)" || bad "single checkout: $out"
there 'file named after branch' main/main
is 'preserve origin HEAD' "$(git symbolic-ref refs/remotes/origin/HEAD)" refs/remotes/origin/main
is 'unborn with origin' "$(git symbolic-ref HEAD)" refs/heads/_no_base
is 'clean checkout' "$(git -C main status --porcelain)" ''

layout=unborn
refused 'already unborn' 'usage:' wt unborn --apply -n
has 'already converted' "$(wt unborn)" 'already unborn'
cd main || exit 1
refused checkout 'not a checkout' wt unborn
git clone -q --bare . "$work/existing/.bare"
cd "$work/existing" || exit 1
echo 'gitdir: ./.bare' >.git
git worktree add -q main main
git branch _no_base
refused collision 'already exists' wt unborn
git branch -qd _no_base
has preview "$(wt unborn)" 'wt unborn --apply'
refused confirmation 'requires confirmation' wt unborn --apply
is 'preview keeps HEAD' "$(git symbolic-ref HEAD)" refs/heads/main
is 'preview keeps config' "$(git config --local wt.defaultBranch)" ''
out="$(typed 'Change bare HEAD?' y -- wt unborn --apply 2>&1)" || bad "unborn: $out"
is 'bare HEAD' "$(git symbolic-ref HEAD)" refs/heads/_no_base
is 'checkout unaffected' "$(git -C main symbolic-ref HEAD)" refs/heads/main
is 'no new branch' "$(git branch --list _no_base)" ''
has repeat "$(wt unborn --apply)" 'already unborn'
is 'saved branch' "$(git config --local wt.defaultBranch)" main

layout="-"
cd "$work" || exit 1
refused "outside of a repository" "not inside a git repository" wt list
refused "an unknown command" "unknown command" wt send
refused "an unknown option" "unknown option" wt done --all
has "the help" "$(wt --help)" "wt.linePattern"

export HOME="$work/new"
mkdir -p "$HOME/.config/fish/completions"
echo other >"$HOME/.config/fish/completions/wt.fish"
out="$("$repo/install.sh" 2>&1)" && bad "a conflict must give an error code"
has "a file of another tool stays" "$out" "Conflict: kept $HOME/.config/fish/completions/wt.fish"
is "it is not changed" "$(cat "$HOME/.config/fish/completions/wt.fish")" other
there "the script" "$HOME/.local/bin/wt"
there "the function" "$HOME/.config/fish/functions/wt.fish"
rm "$HOME/.config/fish/completions/wt.fish"
out="$("$repo/install.sh" 2>&1)" || bad "install: $out"
is "a second run has nothing to do" "$("$repo/install.sh" 2>&1)" ""

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
