#!/bin/bash
# Take one git clone from the commit it is at to a commit it already holds, or change nothing.
#
#   update-clone.sh check  <folder> <from> <to>           may it be done? prints a token for the clone as it is now
#   update-clone.sh update <folder> <from> <to> <token>   fast-forward the clone from <from> to <to>
#
# The look-up skill runs `check` before it asks the user and `update` after the user agreed. What the
# user agrees to is in the arguments: this folder, from this commit to that one. Nothing else decides
# what happens: no network (the commit came with an earlier fetch), no upstream or remote setting, no
# hook, no submodule, no GIT_* variable. The token stands for the checkout itself (its .git directory
# and its branch), so that a folder that changed hands while the user was deciding is refused.
#
# Exit status: 0 done; 3 refused, nothing changed; 4 git stopped partway, so that the files may not
# match the version; 64 wrong arguments. The line it prints says which, and why.
set -u
export LC_ALL=C

usage() { echo "usage: update-clone.sh check <folder> <from> <to> | update <folder> <from> <to> <token>"; exit 64; }
refuse() { echo "refused, nothing changed: $1"; exit 3; }

case "${1:-}:$#" in check:4 | update:5) ;; *) usage ;; esac
mode=$1 folder=$2 from=$3 to=$4 token=${5:-}
commit='^([0-9a-f]{40}|[0-9a-f]{64})$'
[[ $from =~ $commit && $to =~ $commit ]] || usage

for name in "${!GIT_@}"; do unset "$name"; done
export GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
g() {
  git -c core.hooksPath=/dev/null -c core.fsmonitor=false \
      -c protocol.allow=never -c gc.auto=0 -c maintenance.auto=false "$@"
}
# the commit of the checked-out branch, by its marker: the name HEAD could also be a tag's
head_commit() { g for-each-ref --format='%(HEAD)%(objectname)' refs/heads/ 2>/dev/null | sed -n 's/^\*//p'; }
# what differs from the version, as one line
files() { g status --porcelain=v1 --ignore-submodules=all 2>/dev/null | g hash-object --stdin; }

# the folder itself, by its real path, with a .git of its own
cd -P -- "$folder" 2>/dev/null && [ "$PWD" = "$folder" ] || refuse "that is not the real path of a folder"
[ -d .git ] && [ ! -L .git ] || refuse "the folder has no .git directory of its own"
[ ! -e .git/commondir ] && [ -z "$(find .git -type l 2>/dev/null | head -1)" ] ||
  refuse "its .git leads to another repository's data"
[ "$(g rev-parse --show-toplevel 2>/dev/null)" = "$folder" ] &&
  [ "$(g rev-parse --absolute-git-dir 2>/dev/null)" = "$folder/.git" ] ||
  refuse "git does not take the folder as a work tree of its own"

branch=$(g symbolic-ref -q HEAD) || refuse "no branch is checked out"
[ "$(head_commit)" = "$from" ] || refuse "it is not at commit $from"
g cat-file -e "$to^{commit}" 2>/dev/null || refuse "it does not hold commit $to"
g merge-base --is-ancestor "$from" "$to" || refuse "it has commits of its own, so that it cannot be fast-forwarded"

now=$({ command ls -di .git; printf '%s\n' "$folder" "$branch" "$from" "$to"; } | g hash-object --stdin)
[ -n "$now" ] || refuse "its state could not be read"
if [ "$mode" = check ]; then echo "$now"; exit 0; fi
[ "$token" = "$now" ] || refuse "another checkout or branch is there than when it was checked"

before=$(files)
g merge --ff-only --no-squash --no-autostash --quiet "$to" 2>&1
if [ "$(head_commit)" = "$to" ]; then echo "updated: $folder is at $to"; exit 0; fi
if [ "$(head_commit)" = "$from" ] && [ "$(files)" = "$before" ]; then refuse "git could not fast-forward it"; fi
echo "stopped partway: the files in $folder may not match its version; git status there shows what differs"
exit 4
