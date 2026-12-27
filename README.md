# wt

One task is one branch in its own worktree. `wt` starts tasks from the right release line,
shows their state and closes them when nothing can be lost.

```sh
wt new                    # asks for the release line and the name
wt new 13-1 13-1-fix      # a new branch from the line 13_1, with task memory
wt get 13-1-review        # a worktree for a branch that is on origin
wt open 13-1-fix          # in this terminal or in a space of Herdr
wt list
wt done 13-1-fix          # checks, the archive of the memory, then the worktree and the branch go
```

`wt --help` has every option and rule.

## Install

```sh
./install.sh
git config --global wt.linePattern '^release_([0-9]+(_[0-9]+)*)$'   # your release lines
```

It links `bin/wt` into `~/.local/bin` (it must be in the `PATH`) and the function and the
completions of fish. The function lets `wt` change the directory of the shell; without it
`wt` prints the `cd` command.

Needs Bash 3.2 or later and Git 2.31, 2.38 to see a squash merge. Everything else is
optional: `fzf` for the choices, `hc` of herdr-core with `jq` for the spaces of Herdr, and
`task-memory` of lorebook-keeper for the memory of a task.

## Settings

| `git config` | Meaning |
| --- | --- |
| `wt.linePattern` | which branches of origin are release lines; group 1 of the expression is the version |
| `wt.openMode` | where a typed command opens a worktree: `here`, `new-space` or `no-open`. Without it: a new space in Herdr, this terminal elsewhere |
| `branch.NAME.wtReleaseLine` | the release line of a branch, the target of its merge. `wt` writes it; correct it by hand when it is wrong |

They are local. Git renames and deletes the settings of a branch together with the branch.

## Release lines

A repository with several release lines has no right default base. `wt new` takes the base
from a fresh `origin`, never from a local copy, and remembers it for the branch. The name of
the branch starts with the version of its line, so everybody sees where it belongs. `wt list`
and `wt done` compare a task with its own line and not with the default branch, also after a
squash merge.

## Without a remote

In a repository without `origin` the local branches take its place. `wt new` starts from one of
them. `wt done` checks the merge into that branch and refuses a task that is not merged, because
its commits are nowhere else. `wt get` has nothing to do there.

## Task memory

`wt new` makes `TASK.local.md` and `.task/` in the worktree and names the release line there.
`wt get` does not: the branch may be there only for a look. `wt done` refuses a task whose
memory is not distilled. A person can close it with `--no-distill`: the archive keeps the
memory for `/distill pending`. A memory that nobody wrote into is not kept.

## From an agent

A command that no person typed asks nothing and opens nothing by itself. To give a task to
another agent:

1. `wt new BASE NAME --new-space` makes the worktree and prints the address of a terminal in
   a new space, such as `t7`. The focus stays where it is.
2. Write the plan into `TASK.local.md` of the new worktree.
3. `hc send t7 "claude 'Load the task memory and do the plan'"` starts the agent there.

`wt done --yes NAME` closes a task that has no warning. Terminals stay open; the last lines
say which ones can be closed.

## Tests

```sh
tests/run.sh   # throwaway repositories, a home of their own, stand-ins for Herdr
```

## License

[MIT](LICENSE)
