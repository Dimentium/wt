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
`task-memory` of lorebookworm for the memory of a task.

## Convert a normal clone

At the root of the main checkout, run `wt convert` to check the paths without changing files.
This is the default (`-n` or `--dry-run`). Stop editors, builds and other writers in all worktrees.
Then run `wt convert --apply` and confirm in a terminal.

For a checkout on `main`, `project/.git/` becomes `project/.bare/`, and the checkout moves
into `project/main/`. A `.git` file points to `.bare`. Each `project.worktrees/NAME` moves
to `project/NAME`. Reopen terminals and editors at the new paths. Check `wt list` and
`git status` in each worktree. Update any tools that use absolute paths.

The bare `HEAD` points to `refs/heads/_no_base` without creating a branch or commit.
Conversion refuses an existing local `_no_base` branch. Each checkout keeps its branch and
`origin/HEAD` stays unchanged. Without `origin`, `wt done` protects the original checkout
branch recorded in `wt.defaultBranch`. Run commands that need a commit, such as `git log`,
inside a worktree. When cloning from this local repository, specify a branch with `-b`.

The command keeps the index, local changes, untracked and ignored files. Before moving files,
it copies the checkout and all linked worktrees to `project.backup.XXXXXX` next to the clone.
Allow space for a full copy. Keep it until you verify the result. It is a file backup, not
an independent clone: Git pointers still refer to the original paths. If conversion stops
after the backup, set the partial directories aside and restore `checkout` and the contents
of `worktrees` to their original paths before using Git again.

Use a normal checkout on a branch without `/`. Finish any merge or rebase first. Locked,
missing or non-sibling worktrees, submodules and custom worktree configuration are not supported.

## Change HEAD in an existing bare repository

Run `wt unborn` in the bare repository, not in a checkout. If the root has no `.git` pointer,
run it inside `.bare/`. Review the preview, then run `wt unborn --apply` and confirm.
The command saves the previous branch name in `wt.defaultBranch` and points bare `HEAD`
at the unborn `_no_base`. It does not move files or change checkout branches. Running it
again leaves the saved branch unchanged. As with `wt convert`, use this for local repositories,
not a server that clients clone without specifying a branch.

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
