## MODIFIED Requirements

### Requirement: Local copies are listed only for a named repository that cannot be read remotely

`resolve_source` SHALL accept an optional `repo` argument of the form `owner/name`, and its input schema SHALL declare `repo` as a string or null, where each part consists of letters, digits, `.`, `_` and `-` and neither part is `.` or `..`; any other string, and any value that is not a string, SHALL be rejected with an error naming the expected form. A JSON `null` SHALL be treated as `repo` not given. When `repo` is given, the system SHALL request `https://github.com/<owner>/<name>` anonymously through the same guarded HTTP client as every other fetch. That client SHALL neither store nor send cookies and SHALL use no stored credentials, so that no request it makes, the probe included, carries an `Authorization` or `Cookie` header its caller did not set. When that request returns a 2xx status, the system SHALL list the repository page as a `repoReadme` source and SHALL NOT look for a local copy. When it returns any other status or fails, the system SHALL look for local copies of that repository and list each one found as a `localCopy` source. When `repo` is not given, the system SHALL NOT look for local copies, and its routes and the form of its output SHALL be the same as before this capability existed. The one difference for every fetch is that the shared client keeps no cookies: a site that serves a page only to a client that returns the cookie it set on the way there is not read.

#### Scenario: A readable repository is not replaced by a local copy

- **WHEN** `resolve_source` is called with `repo` and the anonymous request for the repository page returns 200
- **THEN** the result lists the repository page and contains no `localCopy` source, even if a local copy exists

##### Example: public repository with an installed copy

- **GIVEN** an installed plugin whose marketplace repository is `example-org/public-tools`, and an HTTP client that answers 200 for `https://github.com/example-org/public-tools`
- **WHEN** `resolve_source` is called with `repo` = `example-org/public-tools`
- **THEN** the result contains a `repoReadme` source with url `https://github.com/example-org/public-tools` and no source of kind `localCopy`

#### Scenario: An unreadable repository is answered from its local copy

- **WHEN** `resolve_source` is called with `repo` and the anonymous request returns 404
- **THEN** every local copy of that repository is listed as a `localCopy` source

##### Example: private repository with an installed copy

- **GIVEN** an installed plugin `docs-plugin@example-market` whose marketplace repository is `example-org/private-tools`, and an HTTP client that answers 404 for `https://github.com/example-org/private-tools`
- **WHEN** `resolve_source` is called with `repo` = `example-org/private-tools`
- **THEN** the result contains one `localCopy` source with url `local+plugin://docs-plugin@example-market/`

##### Example: unreadable repository without a local copy

- **GIVEN** no installed plugin and no clone of `example-org/private-tools`, and an HTTP client that answers 404 for its repository page
- **WHEN** `resolve_source` is called with `repo` = `example-org/private-tools`
- **THEN** the result contains no `localCopy` source

##### Example: anonymous probe answers

In every row a local copy of `example-org/private-tools` exists, `resolve_source` is called with `repo` = `example-org/private-tools`, and the only request made is one GET for `https://github.com/example-org/private-tools` without credential headers (`Authorization`, `Cookie`).

| Answer to the request | Result |
| --- | --- |
| 200 | a `repoReadme` source, no `localCopy` source |
| 204 | a `repoReadme` source, no `localCopy` source |
| 404 | the `localCopy` source |
| 429 | the `localCopy` source |
| 500 | the `localCopy` source |
| the request fails without an answer | the `localCopy` source |

#### Scenario: A query without repo does not look locally

- **WHEN** `resolve_source` is called without `repo`
- **THEN** the local-copy locator is not consulted

##### Example: no repo argument

- **GIVEN** a locator that records every lookup
- **WHEN** `resolve_source` is called with `library` = `react` and no `repo`
- **THEN** the locator records no lookup

##### Example: malformed repo argument

| `repo` value | Expected |
| --- | --- |
| `"example-org"` | error naming the form `owner/name` |
| `"example-org/private-tools/extra"` | error naming the form `owner/name` |
| `"../private-tools"` | error naming the form `owner/name` |
| `"example-org/private tools"` | error naming the form `owner/name` |
| `5` (a number) | error naming the form `owner/name` |
| `["example-org/private-tools"]` (an array) | error naming the form `owner/name` |
| `null` | no error; treated as no `repo` |

##### Example: two installed plugins of one repository

- **GIVEN** `docs-a@example-market` and `docs-b@example-market` installed from the marketplace repository `example-org/private-tools`, each install directory holding a different `README.md`, and an HTTP client that answers 404 for the repository page
- **WHEN** `resolve_source` is called with `repo` = `example-org/private-tools`, and `fetch_docs` with each listed address followed by `README.md`
- **THEN** both copies are listed with their own addresses, and each address reads its own `README.md`

##### Example: repo in the schema

- **GIVEN** the tool definitions the server lists
- **WHEN** the `repo` property of `resolve_source`'s input schema is read
- **THEN** its type allows a string and null

##### Example: anonymous client

- **GIVEN** the guarded HTTP client the server uses
- **WHEN** its session configuration is read, and a GET without headers is made through it to a stub transport
- **THEN** cookies are neither stored nor sent, no credential storage is set, and the request reaches the transport with the header `User-Agent` only

### Requirement: A local-copy source states which copy it is and the remote as of the last sync

A `localCopy` source SHALL report, beside the fields every source has, which copy it is and its version, and the remote's state as of the last sync, determined from local data only and without network access. For an installed plugin: the copy is `<plugin>@<marketplace>`, its version is the installed version, the remote version is the version the marketplace's local plugin list gives for that plugin, and the remote is newer when that version is greater when compared as dot-separated numbers of any size (each part by its value, leading zeros ignored, with no upper limit). For a clone: the copy is the clone directory's real path, with no symbolic link in it, its version is the commit `HEAD` names when that commit exists in the clone (otherwise the version is unknown) — the commit of the checked-out branch, or the commit a detached `HEAD` holds, never a tag or another ref that is itself named `HEAD`, so that a branch without a commit yet has no version — and the remote is newer when the upstream of the checked-out branch belongs to the remote `origin` (its remote is `origin` and its ref is under `refs/remotes/origin/`, compared byte for byte) and has commits that `HEAD` lacks (`git rev-list --count`), and the remote version is the commit that upstream names, as of the last fetch, which the clone already holds. What git prints SHALL be taken as written, with only the line feed git ends its output with dropped, so that a branch whose name ends in a character Unicode counts as a blank (U+00A0, for one) is still found; the checked-out branch's name SHALL NOT be passed back to git, so that a branch whose name is not valid UTF-8 is handled like any other. Git SHALL be run only on data of the clone itself: with the clone's own `.git` directory named explicitly so that no other repository is found, without fetching missing objects, without replacement objects (`refs/replace/`), without the user's global or system git configuration, and with an environment holding only `PATH`, `HOME`, `TMPDIR`, the locale variables and the git variables this capability sets, so that no inherited git variable reaches it. Git SHALL NOT be run at all for a partial clone (a clone whose configuration sets `promisor` or `partialclonefilter` on a remote, or names `extensions.partialClone`), for a clone whose configuration contains an `include` or `includeIf` section, for a clone whose object store lists alternates (`.git/objects/info/alternates` or `.git/objects/info/http-alternates`), for a clone whose `.git` holds a `commondir` file (which points git at another repository's data), for a clone whose configuration has an `extensions.worktreeConfig` entry with any value, false included, or whose `.git` holds `config.worktree`, or for a clone whose `.git` contains a symbolic link anywhere, an entry that cannot be read or whose kind cannot be told, or more than 100,000 entries; the version and remote state of such a clone are unknown. Each setting SHALL be judged by the full key git reads — `include` and the `extensions` keys without a subsection, `includeIf` and the remote keys with one — so that a setting git does not read as one of these does not keep git from running. When the remote state cannot be determined (no marketplace version, no upstream, an upstream that is not a remote-tracking branch of `origin`, a partial clone, a clone with an `include`, alternates, `commondir`, a worktree config or a symbolic link inside `.git`, a `.git` that is not a repository, a version that is not dot-separated numbers), the source SHALL report it as unknown rather than as not newer. The source SHALL also report `repository_folder`, the folder of the repository that the copy's root is: empty for a clone and for a plugin that is its whole repository, the folder its marketplace names now for a plugin installed from one, and unknown when the marketplace's records do not settle it (a path that leaves the repository or cannot be shown as written, a `git-subdir` source without a path, a relative path in a marketplace whose own source names a `path` or whose list sets `metadata.pluginRoot`, or another kind of source that names a path). The `fidelity` of a `localCopy` source SHALL be `high`.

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

| Commits the upstream has that `HEAD` lacks | Remote newer | Remote version |
| --- | --- | --- |
| 0 | no | the upstream's commit |
| 3 | yes | the upstream's commit |
| unknown (no upstream) | unknown | unknown |

##### Example: where a copy sits in its repository

| The copy | Repository folder |
| --- | --- |
| a clone | empty |
| a plugin whose source is `.` or `./` | empty |
| a plugin whose source is `./plugin` or `./plugin/` | `plugin` |
| a plugin whose source is `./plugins/docs` | `plugins/docs` |
| a plugin whose source is `./a/../b` | unknown |
| a plugin whose source is `./a` followed by a line feed and `b` | unknown |
| a plugin with a `github` or `url` source | empty |
| a plugin with a `github` source that also names a `path` | unknown |
| a plugin with a `git-subdir` source whose path is `plugin` | `plugin` |
| a plugin with a `git-subdir` source without a path | unknown |
| a plugin whose source is `./plugin`, in a marketplace whose own source names a `path` | unknown |
| a plugin whose source is `./plugin`, in a marketplace list with a `metadata.pluginRoot` | unknown |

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

The look-up skill SHALL treat a question about the documentation of a named GitHub repository as `has-local` when the repository cannot be read remotely, call `resolve_source` with `repo`, and read the listed `localCopy` source with `fetch_docs`. For a local copy the skill SHALL NOT call `latest_version`: the `local` object's `remote_newer` is the only sign of a newer version. The local copy SHALL be the answer, following the defer-to-local invariant of the `version-reconciliation` capability; when the source reports the remote as newer, the skill SHALL ask the user whether to update the local copy before answering, and the update SHALL be run by the agent only after the user confirms; the MCP server SHALL NOT update anything. What the user agrees to for a clone SHALL be one thing: this folder (the `copy` the source reports), from the commit it is at (`version`) to the commit the last fetch brought (`remote_version`). The skill SHALL run its script `scripts/update-clone.sh` twice, and no other git command, to do it: `check` with these three before it asks, and `update` with these three and the token `check` printed after the user agreed. When `check` refuses, the skill SHALL NOT ask: it SHALL say why, and answer from the copy as it is. The script SHALL look at the clone first, refuse when a condition below does not hold, and only then begin git's fast-forward from the first commit to the second. It SHALL NOT fetch, read the branch's upstream or a remote's address, or let a `GIT_*` variable of its environment decide anything. It SHALL refuse a folder that is not given by its real path or is not the top of a work tree with a `.git` directory of its own; a clone whose `.git` holds a `commondir` file, alternates, grafts or a symbolic link; and a clone whose own configuration (`.git/config`) sets any name outside this closed list, which SHALL NOT be extended by similarity: `core.repositoryformatversion`, `core.filemode`, `core.bare`, `core.logallrefupdates`, `core.ignorecase`, `core.precomposeunicode`, `remote.<name>.url`, `remote.<name>.fetch`, `remote.<name>.gh-resolved`, `branch.<name>.remote`, `branch.<name>.merge`, `branch.<name>.vscode-merge-base`, `submodule.active`, `submodule.<name>.url`, `submodule.<name>.active`, `user.name`, `user.email` and `lfs.repositoryformatversion`. None of these makes git run a program or read other data in a fast-forward. No hook file SHALL be run, neither the clone's own nor one of a `core.hooksPath` the user has set, so that nothing the clone holds is run. The rest of the user's own git configuration SHALL apply as it does in any git command they run: content filters and `hook.<name>` commands defined there do run, and a filter such as Git LFS may download the files it manages. The script SHALL also refuse a clone that is not at the first commit on a checked-out branch, does not hold the second, or whose history does not lead from the first to the second (a commit of its own, or a shallow history); a second commit that adds, removes or moves a submodule, also when `.gitmodules` tells git to ignore changes of it; and, in `update`, a checkout (its `.git` directory and its branch) other than the one `check` saw. So that no change of the user's that git sees can be lost, it SHALL refuse a clone in which `git status` reports a tracked file, or the index, as different from the first commit (submodule entries aside, which the fast-forward does not touch), or in which git is told to overlook such a difference (assume-unchanged or skip-worktree), and one in which anything but a folder stands where the second commit adds a file or a folder on the way to it, whether git ignores it or not. What the user's own content filters or line-ending settings leave out of git (notebook outputs that a filter strips, for one) is not such a change and is replaced where the second commit changes the file, as in any update with git. Files that are not tracked, and those of submodules, SHALL otherwise stay as they are. `check` SHALL exit 0 when it printed a token, and `update` only when the clone is at the second commit. Both SHALL exit 3 when they refused, before anything was changed. `update` SHALL exit 4 when git began the fast-forward and did not finish it, whether or not a file was changed, so that the files may not match the version; wrong arguments SHALL exit 64. The skill SHALL report which of these happened, SHALL after 4 say that the files may not match the version, and SHALL NOT try another way to update. An `update` that ended with any other status but 64, or was stopped (by a time limit, for one), SHALL be reported as after 4 and SHALL NOT be run again; a `check` that ended with any status but 0 or 3 SHALL be reported as a check that could not be made, and the skill SHALL NOT ask. What another process does between the script's checks and its fast-forward is outside what this requirement guards. The folder SHALL be written inside single quotes with each `'` written as `'\''`, never inside double quotes, where the shell would still expand `$` and backquotes. After running an update, of a plugin or of a clone, and whether or not it failed, the skill SHALL call `resolve_source` again and answer from the source whose `local.copy` is the copy it chose, at the version it now reports. When that call lists the repository page instead, the skill SHALL say the copy's version is unknown; when it lists other copies but not that one, or nothing, the skill SHALL say that the copy is no longer listed, and SHALL NOT present another copy as the updated one. A failed plugin update SHALL be reported as failed, with the version the copy reports, and no claim about its files. When the remote state is unknown, the skill SHALL say so instead of claiming the copy is current.

The script is checked by running it. The routing is prose that the model follows: a test checks that the skill states these rules, not that the model follows them.

#### Scenario: A private plugin's references are read locally

- **WHEN** the user asks what an installed private plugin's references say
- **THEN** the skill reads them through a `localCopy` source and answers from them, asking about an update first if the remote is newer

##### Example: local copy rules in the skill

- **GIVEN** the text of the look-up skill
- **WHEN** its rules for a private repository's documentation are read in order
- **THEN** they say: call `resolve_source` with `repo` and read the `localCopy` source; make no `latest_version` call; on `remote_newer` true ask the user before updating, unless the script's `check` refuses; update only after the user confirms; when declined or refused, or on false, answer from the copy as it is; on null say the remote state is unknown

##### Example: update takes the clone to the commit agreed on

The clone is at commit X, its last fetch brought commit Y one commit ahead, which changes one file and adds others, its folder's name holds a space and a `'`, and `GIT_DIR`, `GIT_WORK_TREE` and `GIT_INDEX_FILE` in the environment name another clone. The user's git configuration sets `submodule.recurse` and `merge.autoStash`. `check` and then `update` are run for that folder, X and Y. In every row both exit 0, the clone is at Y with the files of Y and no difference from it, its `origin/main` has not moved, and the other clone is unchanged.

| Also true of the clone |
| --- |
| nothing else |
| the branch's upstream was changed, after `check`, to a branch of another repository |
| `origin` names an address that does not exist |
| a `post-merge` hook file is installed (it does not run) |
| the user's `core.hooksPath` names a folder with a `post-merge` hook file (it does not run) |
| a submodule that Y does not change holds a local change, and its own configuration defines a content filter and a file monitor (its files stay as they are, and neither program runs) |
| files that are not tracked, one of them ignored, stand where Y has nothing (they stay) |

##### Example: update refuses before it changes anything

As above, except for what the row says. In every row the script exits 3, and the clone's `HEAD`, `origin/main` and the content of every file, and the other clone, are as they were.

| Situation | Refused by |
| --- | --- |
| the folder is a subdirectory of the clone | `check` |
| the folder is a symbolic link to the clone | `check` |
| the folder is written with a trailing `/` | `check` |
| the folder has no `.git` directory | `check` |
| `.git` is a file that names the clone's data elsewhere | `check` |
| `.git` is an empty directory, and the folder is inside another clone that is at X and holds Y | `check` |
| `.git` holds a `commondir` file | `check` |
| `.git` holds a symbolic link | `check` |
| `.git/objects/info/alternates` exists | `check` |
| `.git/info/grafts` makes a commit of the clone's own an ancestor of Y | `check` |
| `.git/config` defines a content filter, and a file of Y uses it (its program does not run) | `check` |
| `.git/config` defines a hook (its program does not run) | `check` |
| `.git/config` has an `include` | `check` |
| `.git/config` names another work tree | `check` |
| the clone is at a commit other than X | `check` |
| the clone does not hold Y | `check` |
| the clone has a commit of its own on top of X, and is said to be at that commit | `check` |
| `HEAD` is detached at X | `check` |
| Y moves a submodule to another commit | `check` |
| Y moves a submodule to another commit, and `.gitmodules` has `ignore = all` for it | `check` |
| Y puts a file in the place of a submodule | `check` |
| a tracked file has a local change | `check` |
| a tracked file has a local change that is staged | `check` |
| a tracked file was deleted | `check` |
| a folder with a tracked file was replaced by a symbolic link to a copy of it | `check` |
| a tracked file has a local change and is marked assume-unchanged | `check` |
| a tracked file has a local change and is marked skip-worktree | `check` |
| an untracked file stands where Y adds one | `check` |
| a file that git ignores stands where Y adds one | `check` |
| a symbolic link to another folder stands where Y adds a folder with a file | `check` |
| after `check`, another clone at X that also holds Y was put in the folder's place | `update` |
| after `check`, another branch at X was checked out | `update` |
| after `check`, the branch got a commit of its own | `update` |
| after `check`, a content filter was defined in `.git/config` | `update` |
| after `check`, the clone was moved and the folder made a symbolic link to it | `update` |
| after `check`, a tracked file was changed | `update` |

##### Example: update that git does not finish

In every row the script exits 4 and says that the files may not match the version.

| After `check` | What git did |
| --- | --- |
| another git process holds the lock of the branch (`.git/refs/heads/main.lock`) | wrote the files, and could not move the branch |
| another git process holds the index (`.git/index.lock`) | nothing |
