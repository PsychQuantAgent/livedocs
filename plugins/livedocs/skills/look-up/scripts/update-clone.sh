#!/bin/bash
# Fast-forward one git clone from the commit it is at to a commit it already holds, or refuse.
#
#   update-clone.sh check  <folder> <from> <to>           would the script do it? prints a token
#   update-clone.sh update <folder> <from> <to> <token>   fast-forward the clone from <from> to <to>
#
# The look-up skill runs `check` before it asks the user and `update` after the user agreed. What the
# user agrees to is in the arguments: this folder, from this commit to that one. The token stands for
# the checkout `check` saw (its .git directory and its branch).
#
# The script looks first and refuses before it changes anything; only then does it start git's
# fast-forward. It takes on only a clone in which `git status` finds no change to a tracked file, so
# that no such change can be lost; what the user's own content filters or line-ending settings leave out
# of git does not show there and is replaced, as in any update with git. It does not fetch: <to> came with an earlier fetch. It runs nothing
# the clone holds: the clone's .git/config may set only the names in `settings` below, and no hook file
# is run. The rest of the user's own git configuration applies as in any git command they run: content
# filters (Git LFS for one, which may download the files it manages) and `hook.<name>` commands
# defined there do run.
#
# Exit status:
#   0   check: a token was printed; update: the clone is at <to>
#   3   refused before anything was changed
#   4   git began the fast-forward and did not finish it: the files may not match the version
#   64  wrong arguments
set -u -o pipefail
export LC_ALL=C

usage() { echo "usage: update-clone.sh check <folder> <from> <to> | update <folder> <from> <to> <token>"; exit 64; }
refuse() { echo "refused, nothing was changed: $1"; exit 3; }

case "${1:-}:$#" in check:4 | update:5) ;; *) usage ;; esac
mode=$1 folder=$2 from=$3 to=$4 token=${5:-}
commit='^([0-9a-f]{40}|[0-9a-f]{64})$'
[[ $from =~ $commit && $to =~ $commit ]] || usage

# What a clone's own configuration may set: what `git clone` and Git LFS write, and names that make git
# run nothing and read nothing else in a fast-forward. A closed list: any other name is refused.
settings='core\.(repositoryformatversion|filemode|bare|logallrefupdates|ignorecase|precomposeunicode)'
settings+='|remote\..*\.(url|fetch|gh-resolved)|branch\..*\.(remote|merge|vscode-merge-base)'
settings+='|submodule\.active|submodule\..*\.(url|active)|user\.(name|email)|lfs\.repositoryformatversion'

for name in "${!GIT_@}"; do unset "$name"; done
# commits as they are, without replacements; no question on the terminal; no write to the index before the merge
export GIT_NO_REPLACE_OBJECTS=1 GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0
g() { git -c core.hooksPath=/dev/null "$@"; }
# the commit of the checked-out branch, by its marker: the name HEAD could also be a tag's
head_commit() { g for-each-ref --format='%(HEAD)%(objectname)' refs/heads/ 2>/dev/null | sed -n 's/^\*//p'; }
# the first path <to> adds where something stands already, a folder on the way to it that is none included
in_the_way() {
  local path part
  g diff-tree -r -z --no-renames --name-only --diff-filter=A "$from" "$to" | while IFS= read -r -d '' path; do
    part=$path
    if [ -e "$path" ] || [ -L "$path" ]; then printf '%s\n' "$path"; return; fi
    while [[ $part == */* ]]; do
      part=${part%/*}
      if [ -L "$part" ] || { [ -e "$part" ] && [ ! -d "$part" ]; }; then printf '%s\n' "$part"; return; fi
    done
  done
}

# the folder itself, by its real path, with a .git of its own
cd -P -- "$folder" 2>/dev/null && [ "$PWD" = "$folder" ] || refuse "that is not the real path of a folder"
[ -d .git ] && [ ! -L .git ] || refuse "the folder has no .git directory of its own"
[ ! -e .git/commondir ] && [ ! -e .git/objects/info/alternates ] && [ ! -e .git/objects/info/http-alternates ] &&
  [ -z "$(find .git -type l 2>/dev/null | head -1)" ] || refuse "its .git leads to other data than its own"
[ ! -e .git/info/grafts ] || refuse "its .git/info/grafts changes the history that git reads"
names=$(g config --local --name-only --list 2>/dev/null) || refuse "its .git/config could not be read"
other=$(printf '%s\n' "$names" | grep -Evx "$settings" | head -1 | cut -c1-80)
[ -z "$other" ] || refuse "its .git/config sets $other, which this script does not judge"
[ "$(g rev-parse --show-toplevel 2>/dev/null)" = "$folder" ] || refuse "git does not take the folder as a work tree of its own"

# from <from> to <to>, on a branch
branch=$(g symbolic-ref -q HEAD) || refuse "no branch is checked out"
[ "$(head_commit)" = "$from" ] || refuse "it is not at commit $from"
g cat-file -e "$to^{commit}" 2>/dev/null || refuse "it does not hold commit $to"
g merge-base --is-ancestor "$from" "$to" 2>/dev/null ||
  refuse "commit $to does not follow from commit $from in the history it holds"
changes=$(g diff-tree -r --no-renames --ignore-submodules=none "$from" "$to") || refuse "the two commits could not be compared"
! grep -Eq '^:(160000 |[0-7]+ 160000 )' <<< "$changes" || refuse "commit $to changes a submodule"

# nothing of the user's that the fast-forward would touch
marked=$(g ls-files -v) || refuse "its index could not be read"
! grep -q '^[a-zS]' <<< "$marked" || refuse "git is told to overlook changes in some of its files (assume-unchanged or skip-worktree)"
changed=$(g status --porcelain=v1 --untracked-files=no --ignore-submodules=all 2>/dev/null) || refuse "its files could not be compared"
[ -z "$changed" ] || refuse "its files are not those of commit $from: it holds changes that are not committed"
way=$(in_the_way | head -1 | cut -c1-200)
[ -z "$way" ] || refuse "commit $to adds a file where $way stands"

now=$({ command ls -di .git; printf '%s\n' "$folder" "$branch" "$from" "$to"; } | g hash-object --stdin) ||
  refuse "its state could not be read"
if [ "$mode" = check ]; then echo "$now"; exit 0; fi
[ "$token" = "$now" ] || refuse "its checkout or its branch is not the one that was checked"

g merge --ff-only --no-overwrite-ignore --quiet "$to" 2>&1
if [ "$(head_commit)" = "$to" ]; then echo "updated: $folder is at $to"; exit 0; fi
echo "git did not finish: the files in $folder may not match its version; git status there shows what differs"
exit 4
