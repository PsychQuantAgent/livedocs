## MODIFIED Requirements

### Requirement: A local-copy source states which copy it is and the remote as of the last sync

A `localCopy` source SHALL report, beside the fields every source has, which copy it is and its version, and the remote's state as of the last sync, determined from local data only and without network access. For an installed plugin: the copy is `<plugin>@<marketplace>`, its version is the installed version, the remote version is the version the marketplace's local plugin list gives for that plugin, and the remote is newer when that version is greater when compared as dot-separated numbers of any size (each part by its value, leading zeros ignored, with no upper limit). For a clone: the copy is the clone directory's real path, with no symbolic link in it, its version is the commit `HEAD` names when that commit exists in the clone (otherwise the version is unknown) — the commit of the checked-out branch, or the commit a detached `HEAD` holds, never a tag or another ref that is itself named `HEAD`, so that a branch without a commit yet has no version — and the remote is newer when the upstream of the checked-out branch belongs to the remote `origin` (its remote is `origin` and its ref is under `refs/remotes/origin/`, compared byte for byte) and `git rev-list --count HEAD..@{upstream}` reports more than zero. What git prints SHALL be taken as written, with only the line feed git ends its output with dropped, so that a branch whose name ends in a character Unicode counts as a blank (U+00A0, for one) is still found; the checked-out branch's name SHALL NOT be passed back to git, so that a branch whose name is not valid UTF-8 is handled like any other. Git SHALL be run only on data of the clone itself: with the clone's own `.git` directory named explicitly so that no other repository is found, without fetching missing objects, without replacement objects (`refs/replace/`), without the user's global or system git configuration, and with an environment holding only `PATH`, `HOME`, `TMPDIR`, the locale variables and the git variables this capability sets, so that no inherited git variable reaches it. Git SHALL NOT be run at all for a partial clone (a clone whose configuration sets `promisor` or `partialclonefilter` on a remote, or names `extensions.partialClone`), for a clone whose configuration contains an `include` or `includeIf` section, for a clone whose object store lists alternates (`.git/objects/info/alternates` or `.git/objects/info/http-alternates`), for a clone whose `.git` holds a `commondir` file (which points git at another repository's data), for a clone whose configuration has an `extensions.worktreeConfig` entry with any value, false included, or whose `.git` holds `config.worktree`, or for a clone whose `.git` contains a symbolic link anywhere, an entry that cannot be read or whose kind cannot be told, or more than 100,000 entries; the version and remote state of such a clone are unknown. Each setting SHALL be judged by the full key git reads — `include` and the `extensions` keys without a subsection, `includeIf` and the remote keys with one — so that a setting git does not read as one of these does not keep git from running. When the remote state cannot be determined (no marketplace version, no upstream, an upstream that is not a remote-tracking branch of `origin`, a partial clone, a clone with an `include`, alternates, `commondir`, a worktree config or a symbolic link inside `.git`, a `.git` that is not a repository, a version that is not dot-separated numbers), the source SHALL report it as unknown rather than as not newer. The `fidelity` of a `localCopy` source SHALL be `high`.

#### Scenario: An installed plugin behind its marketplace

- **WHEN** the installed version is older than the marketplace's listed version
- **THEN** the source reports the remote as newer and names both versions

##### Example: plugin version comparison

| Installed version | Marketplace version | Remote newer |
| --- | --- | --- |
| `0.3.0` | `0.3.0` | no |
| `0.3.0` | `0.4.0` | yes |
| `0.10.0` | `0.9.0` | no |
| `0.3.0` | absent | unknown |
| `0.3.0` | `latest` | unknown |
| `1.99999999999999999999.0` | `1.100000000000000000000.0` | yes |
| `0.010.0` | `0.10.0` | no |

##### Example: clone upstream comparison

| `git rev-list --count HEAD..@{upstream}` | Remote newer |
| --- | --- |
| `0` | no |
| `3` | yes |
| fails (no upstream) | unknown |

##### Example: upstream kinds

| Upstream of the checked-out branch in a real clone | Remote newer |
| --- | --- |
| `origin/main`, which the last fetch moved two commits ahead | yes |
| `origin/main`, with nothing new | no |
| the local branch `main` | unknown |
| a branch of the remote `other` whose fetch maps it under `refs/remotes/origin/` | unknown |
| `origin/main`, two commits ahead, for the checked-out branch `feature` followed by U+00A0 (no branch is named `feature`) | yes |
| `origin/main`, two commits ahead, for a checked-out branch whose name holds the byte `0xFF` (recorded only in `packed-refs`) | yes |
| the branch of `origin` named U+0301 and `x`, two commits ahead | yes |
| none | unknown |

##### Example: partial clone

- **GIVEN** a listed clone of `example-org/private-tools` whose `.git/config` sets `promisor = true` on `[remote "origin"]`
- **WHEN** its local copies are looked up
- **THEN** the clone is found with version unknown and remote state unknown, and no git command is run

##### Example: data outside the clone

| The listed clone of `example-org/private-tools` | Version and remote state | git run |
| --- | --- | --- |
| its `.git/config` has `[include]` with `path = ../shared.config` | unknown | no |
| its `.git/config` has `[includeIf "gitdir:~/"]` with `path = ../shared.config` | unknown | no |
| `.git/objects/info/alternates` exists | unknown | no |
| `.git/commondir` exists | unknown | no |
| its `.git/config` has an empty `[include]` section | unknown | no |
| its `.git/config` sets `worktreeConfig = true` in `[extensions]` | unknown | no |
| its `.git/config` sets `worktreeConfig = false` in `[extensions]` | unknown | no |
| `.git/objects` is a symbolic link to another object store | unknown | no |
| `.git/config.worktree` exists, without `worktreeConfig` set | unknown | no |
| `.git` holds more entries than the limit (100,000) | unknown | no |
| its `.git/config` sets only `partialclonefilter = blob:none` on `[remote "origin"]` | unknown | no |
| `.git/objects/info/http-alternates` exists | unknown | no |
| a file in `.git` cannot be read by the user running the server | unknown | no |
| its `.git/config` also sets `promisor = true` under `[remote.x "origin"]` (a remote named `x.origin`) | unknown | no |
| its `.git/config` sets only `partialClone = origin` in `[extensions]` | unknown | no |

##### Example: no other repository

- **GIVEN** a git repository with a commit, and inside it a directory whose `.git` is an empty directory
- **WHEN** the commit `HEAD` names and the upstream count are read for that inner directory
- **THEN** both are unknown, not the outer repository's (whose branch is two commits behind its `origin`)

##### Example: inherited git variables

- **GIVEN** a real clone two commits behind `origin/main`, and `GIT_SHALLOW_FILE` and `GIT_GRAFT_FILE` set in the MCP server's environment
- **WHEN** its upstream count is read
- **THEN** the count is 2, unaffected by those variables

##### Example: missing commit

- **GIVEN** a real clone whose `HEAD` names a commit whose object has been removed from `.git/objects`
- **WHEN** its version is read
- **THEN** the version is unknown

##### Example: replaced commit

- **GIVEN** a real clone whose `HEAD` commit is replaced through `git replace` by another commit, and whose original `HEAD` commit object has been removed
- **WHEN** its version is read
- **THEN** the version is unknown

##### Example: user and system git configuration

- **GIVEN** a real clone, a home directory whose `.gitconfig` holds a line git cannot read, and `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` naming such a file in the MCP server's environment
- **WHEN** its version is read
- **THEN** the version is the commit `HEAD` names, and git runs with `GIT_CONFIG_NOSYSTEM=1` and `GIT_CONFIG_GLOBAL=/dev/null`

##### Example: settings that are none of these

In every row the listed clone of `example-org/private-tools` also has a valid origin, and git is run: in a real clone the version is the commit `HEAD` names.

| Also in its `.git/config` |
| --- |
| `worktreeConfig = true` in `[extensions "tools"]` |
| `partialClone = origin` in `[extensions "tools"]` |
| `promisor = true` in `[remote]` (no remote is named) |
| `path = ../shared.config` in `[include "x"]` |
| `path = ../shared.config` in `[includeIf]` (no condition) |

##### Example: what HEAD names

| A real clone in which | Version |
| --- | --- |
| the branch `main` is checked out and has a commit | that commit |
| `HEAD` is detached at a commit, and `refs/tags/HEAD` names another commit | the commit `HEAD` is detached at |
| the checked-out branch has no commit yet, and `refs/tags/HEAD` names a commit | unknown |

### Requirement: The look-up skill routes private repository documentation to local copies

The look-up skill SHALL treat a question about the documentation of a named GitHub repository as `has-local` when the repository cannot be read remotely, call `resolve_source` with `repo`, and read the listed `localCopy` source with `fetch_docs`. For a local copy the skill SHALL NOT call `latest_version`: the `local` object's `remote_newer` alone decides whether to ask about an update. The local copy SHALL be the answer, following the defer-to-local invariant of the `version-reconciliation` capability; when the source reports the remote as newer, the skill SHALL ask the user whether to update the local copy before answering, and the update SHALL be run by the agent only after the user confirms; the MCP server SHALL NOT update anything. The update command for a clone SHALL be the one the skill gives for after the user confirmed, with only its placeholders filled in, whose steps each run only when the one before succeeded: it lists git's repository-local environment variables (`git rev-parse --local-env-vars`, `GIT_DIR` and `GIT_INDEX_FILE` among them) and clears them, the list being neither empty nor the output of a failed command; enters the clone's directory (the `copy` the source reports, a real path); checks that git reports this very path as the top of its work tree (a real path, so that a path through a symbolic link is refused), that its `.git` is still the directory it was when the user was asked (the directory's number, which the skill reads with `ls -di .git` before asking), and that `HEAD` is still the `version` the source reported; and only then pulls with `--ff-only` and `--no-recurse-submodules`. No inherited variable, no enclosing repository and no directory put in the copy's place while the user was deciding, another clone at the same commit included, makes it act on another checkout. When a step before the pull fails, nothing in the copy SHALL have changed. The pull itself fetches before it finds that it cannot fast-forward, so when it fails, what the clone records of the remote MAY be newer; submodules are left as they are, so that a submodule that cannot be updated never makes a pull that updated the copy look like a failure. The directory SHALL be written inside single quotes with each `'` written as `'\''`, never inside double quotes, where the shell would still expand `$` and backquotes. After running an update, of a plugin or of a clone, and whether or not it reported a failure, the skill SHALL call `resolve_source` again and answer from the copy at the version it then reports, not the version from before. When that call lists the repository page instead, because the repository answered this time, the skill SHALL say the copy's version is unknown; when it lists nothing, the skill SHALL say that the copy is no longer there and SHALL NOT answer from it. After a reported failure the skill SHALL judge by that version, not by the failure: the same version as before means that the copy's files were not updated (what it records of the remote may still have changed); another version means that the copy is at that version now, which this update may or may not have done (the command also refuses a clone whose `HEAD` moved while the user was deciding). It SHALL say which, and SHALL NOT try another way to update. When the remote state is unknown, the skill SHALL say so instead of claiming the copy is current.

No executable check for the routing: the skill is prose that the model follows, and a test can only check that words exist in the file, not that the model routes by them. The update line is checked by running it.

#### Scenario: A private plugin's references are read locally

- **WHEN** the user asks what an installed private plugin's references say
- **THEN** the skill reads them through a `localCopy` source and answers from them, asking about an update first if the remote is newer

##### Example: update command acts on the named clone

In every row the command from the skill is run in bash and in zsh, for a clone one commit behind its origin at a path holding a space and a `'`, with the version it had when the user was asked, while, unless the row says otherwise, `GIT_DIR`, `GIT_WORK_TREE` and `GIT_INDEX_FILE` in the environment name another clone, also one commit behind. "Unchanged" covers `HEAD`, `origin/main` and the files. In every row the other clone's `HEAD`, `origin/main` and files are unchanged.

| Situation | Result |
| --- | --- |
| nothing else | the named clone is at the origin's commit |
| the directory given is a subdirectory of the named clone | the command fails; the named clone is unchanged |
| the directory given is a symbolic link to the named clone | the command fails; the named clone is unchanged |
| another repository now stands at the path | the command fails; that repository is unchanged |
| another clone at the same commit, whose origin is a fork one commit ahead, now stands at the path | the command fails; that clone is unchanged |
| the named clone had a commit of its own when the user was asked, which was undone while the user decided, so that it could fast-forward now | the command fails; the named clone is unchanged by it |
| the shell holds `GIT_DIR` read-only, so that it cannot be cleared | the command fails; the named clone is unchanged |
| listing git's variables fails, and only `GIT_DIR` names the other clone | the command fails; the named clone is unchanged |
| listing git's variables succeeds with an empty list, and only `GIT_DIR` names the other clone | the command fails; the named clone is unchanged |
| the named clone has a commit of its own, so that it cannot fast-forward | the command fails; its `HEAD` and files are unchanged, and its `origin/main` is the origin's commit |
| the clone has `submodule.recurse` on and a submodule with a local change that the update would overwrite | the named clone is at the origin's commit; the submodule's file keeps the local change |
