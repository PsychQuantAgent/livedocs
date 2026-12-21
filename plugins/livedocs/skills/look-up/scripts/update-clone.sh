#!/bin/bash
# Fast-forward one git clone from the commit it is at to a commit it already holds, or refuse.
#
#   update-clone.sh check  <folder> <from> <to>           would the script take it on? prints a token
#   update-clone.sh update <folder> <from> <to> <token>   fast-forward the clone from <from> to <to>
#
# The look-up skill runs `check` before it asks the user and `update` after the user agreed. What the
# user agrees to is in the arguments: this folder, from this commit to that one. The token stands for
# the checkout `check` saw (its .git directory and its branch).
#
# The script does not fetch: <to> came with an earlier fetch. Nothing the clone holds is run: not its
# hook files, and its .git/config may set only the names in `settings` below. The user's own git
# configuration applies as in any git command they run: hooks and content filters defined there do run,
# and a filter such as Git LFS may download the files it manages.
#
# Exit status:
#   0   check: a token was printed; update: the clone is at <to>
#   3   refused: the branch, its commit and every file are as they were (git may have noted the
#       attempt in ORIG_HEAD)
#   4   git stopped partway: the files may not match the version
#   64  wrong arguments
set -u -o pipefail
export LC_ALL=C

usage() { echo "usage: update-clone.sh check <folder> <from> <to> | update <folder> <from> <to> <token>"; exit 64; }
refuse() { echo "refused, the clone is as it was: $1"; exit 3; }

case "${1:-}:$#" in check:4 | update:5) ;; *) usage ;; esac
mode=$1 folder=$2 from=$3 to=$4 token=${5:-}
commit='^([0-9a-f]{40}|[0-9a-f]{64})$'
[[ $from =~ $commit && $to =~ $commit ]] || usage

# What a clone's own configuration may set: what `git clone` writes, and names that make git run
# nothing and read nothing else in a fast-forward. A closed list: any other name is refused.
settings='core\.(repositoryformatversion|filemode|bare|logallrefupdates|ignorecase|precomposeunicode)'
settings+='|remote\..*\.(url|fetch|gh-resolved)|branch\..*\.(remote|merge|vscode-merge-base)'
settings+='|submodule\.active|submodule\..*\.(url|active)|user\.(name|email)'

for name in "${!GIT_@}"; do unset "$name"; done
export GIT_TERMINAL_PROMPT=0 GIT_NO_REPLACE_OBJECTS=1
g() { git -c core.hooksPath=/dev/null "$@"; }
# the commit of the checked-out branch, by its marker: the name HEAD could also be a tag's
head_commit() { g for-each-ref --format='%(HEAD)%(objectname)' refs/heads/ 2>/dev/null | sed -n 's/^\*//p'; }
# every file that differs from the version, those git ignores included, as one line
files() { g status --porcelain=v1 --untracked-files=all --ignored --ignore-submodules=all 2>/dev/null | g hash-object --stdin; }

# the folder itself, by its real path, with a .git of its own
cd -P -- "$folder" 2>/dev/null && [ "$PWD" = "$folder" ] || refuse "that is not the real path of a folder"
[ -d .git ] && [ ! -L .git ] || refuse "the folder has no .git directory of its own"
[ ! -e .git/commondir ] && [ ! -e .git/objects/info/alternates ] && [ ! -e .git/objects/info/http-alternates ] &&
  [ -z "$(find .git -type l 2>/dev/null | head -1)" ] || refuse "its .git leads to other data than its own"
names=$(g config --local --name-only --list 2>/dev/null) || refuse "its .git/config could not be read"
other=$(printf '%s\n' "$names" | grep -Evx "$settings" | head -1 | cut -c1-80)
[ -z "$other" ] || refuse "its .git/config sets $other, which this script does not judge"
[ "$(g rev-parse --show-toplevel 2>/dev/null)" = "$folder" ] || refuse "git does not take the folder as a work tree of its own"

branch=$(g symbolic-ref -q HEAD) || refuse "no branch is checked out"
[ "$(head_commit)" = "$from" ] || refuse "it is not at commit $from"
g cat-file -e "$to^{commit}" 2>/dev/null || refuse "it does not hold commit $to"
g merge-base --is-ancestor "$from" "$to" || refuse "it has commits of its own, so that it cannot be fast-forwarded"

now=$({ command ls -di .git; printf '%s\n' "$folder" "$branch" "$from" "$to"; } | g hash-object --stdin) ||
  refuse "its state could not be read"
if [ "$mode" = check ]; then echo "$now"; exit 0; fi
[ "$token" = "$now" ] || refuse "its checkout or its branch is not the one that was checked"

before=$(files) || refuse "its files could not be compared"
# by default git writes over ignored files; with merge.autoStash it would move the user's changes away
g merge --ff-only --no-autostash --no-overwrite-ignore --quiet "$to" 2>&1
if [ "$(head_commit)" = "$to" ]; then echo "updated: $folder is at $to"; exit 0; fi
if [ "$(head_commit)" = "$from" ] && after=$(files) && [ "$after" = "$before" ]; then refuse "git did not fast-forward it"; fi
echo "stopped partway: the files in $folder may not match its version; git status there shows what differs"
exit 4
