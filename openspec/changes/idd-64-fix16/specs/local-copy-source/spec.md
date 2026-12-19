## MODIFIED Requirements

### Requirement: Clones are found only under roots the user listed

When no installed plugin of the repository is found, the system SHALL look for git clones of it only under the directories listed in the clone-roots file: `$XDG_CONFIG_HOME/livedocs/clone-roots`, or `~/.config/livedocs/clone-roots` when `XDG_CONFIG_HOME` is not set or is not an absolute path. The file SHALL hold one directory per line — a line ends at a line feed (U+000A), a carriage return right before it is dropped, and every other character, U+2028 LINE SEPARATOR included, belongs to the line — used as written (spaces and tabs are part of the name, nothing is trimmed); lines that are empty or hold only spaces and tabs, lines starting with `#`, and lines holding a NUL character (which a system call would cut short) SHALL be ignored, the last before any file-system call; a leading `~/` (the bytes `~` and `/`) SHALL be expanded to the home directory (a line that is only `~` is not expanded), and whether a line starts with `#` or `/` SHALL be judged by its first byte; a line that is not an absolute path after expansion SHALL be ignored. A listed directory SHALL count as a clone when it contains a `.git` entry that is a directory and not a symbolic link; otherwise each of its direct subdirectories, including those whose names start with `.`, SHALL count when it contains such a `.git` directory and its real path, compared byte for byte, is a direct child of the listed directory's real path, so that a symbolic link inside a listed directory never leads to a clone elsewhere; no deeper directory SHALL be searched. A clone whose `.git/config` is a symbolic link, is not a regular file, or holds more than 1,000,000 bytes SHALL NOT be used. The `origin` remote SHALL be read from `.git/config` as bytes, so that bytes outside ASCII (a comment written in another encoding, for one) do not make the file invalid, following git's configuration syntax: a carriage return that is not followed by a line feed counted as a blank at the start of a line, between a section name and its quoted subsection, and in a value, but not after a key, where only spaces and tabs are blanks (other control characters, a form feed included, are not blanks), section names and keys compared case-insensitively, a section name holding a dot before a quoted subsection split as git splits it (the part before the first dot is the section; the rest of the name, lowercased, then a dot and the quoted subsection, is the subsection, so that `[remote.x "origin"]` is the remote `x.origin`), a key followed only by the end of its line or by `=` (anything else after it, a comment included, makes the file invalid), the subsection name `origin` exactly (a quoted subsection is followed directly by `]`, as git requires), blanks at the start of a value skipped (also after a continued line), quoted values unquoted, the escapes `\"`, `\\`, `\n`, `\t` and `\b` (a backspace character) applied, a line ending in `\` continued, comments after `#` or `;` outside quotes ignored, and a UTF-8 byte order mark at the start of the file ignored. A file holding a NUL byte anywhere is invalid: git cuts a key's name at it, so that a name this system reads as harmless can be `include.path` to git. A clone whose `origin` has more than one `url` SHALL NOT be used: git fetches from the first, so which repository the clone holds is not certain. A clone SHALL match when that url names the host `github.com` (compared case-insensitively) in one of three forms — `https://` or `ssh://` with optional user information made only of letters, digits and `-._~!$&'()*+,;=:%`, and an optional port made of digits only, or `git@` followed by the host and `:`, the account `git` written exactly so — followed by `<owner>/<name>` with or without `.git` and nothing after it (a trailing `/` does not match), and `<owner>/<name>` equals the looked-up repository compared case-insensitively; any other scheme or host SHALL NOT match. When the clone-roots file does not exist, or its path holds a NUL character, the system SHALL NOT look for clones anywhere. A clone whose real path is the home directory or contains it SHALL NOT be used, so that listing the home directory never makes the whole home readable; when the home directory's path holds a NUL character, or its real path cannot be told while no entry on its path is known to be missing (any failure other than a missing entry, a directory that cannot be searched for one, counts as not knowing), no clone SHALL be used, and the home directory's path SHALL NOT be passed to any file-system call while it holds a NUL character. When several clones match, the first SHALL be taken in file order, then in the order of the subdirectories' names compared byte for byte as UTF-8 (not as Unicode text, under which two spellings of one name compare equal). The root of a clone SHALL be the real path validated when the clone was found, its `.git/config` SHALL be read through that real path, and a clone whose path no longer resolves to that real path after the read SHALL NOT be used. A directory that another local process replaces while a call is running is outside what this requirement guards.

#### Scenario: Without a clone-roots file no clone is found

- **WHEN** the clone-roots file does not exist and a clone of the repository is in some directory
- **THEN** no clone is listed

##### Example: clone lookup cases

| Clone-roots file | Directory layout | Found clone |
| --- | --- | --- |
| absent | `<home>/code/private-tools` is a clone of `example-org/private-tools` | none |
| `~/code` | `<home>/code/private-tools` is a clone of `example-org/private-tools` | `<home>/code/private-tools` |
| `~/code/private-tools` | that directory is the clone itself | `<home>/code/private-tools` |
| `~/code` | the clone is at `<home>/code/group/private-tools` (two levels down) | none |
| `relative/dir` | a clone at `relative/dir/private-tools`, relative to the working directory | none |
| `# ~/code` | a clone under `<home>/code` | none |
| `~/code` | the clone's origin is `git@github.com:Example-Org/private-tools.git` | `<home>/code/private-tools` |
| `~/code` | the clone's origin is `https://gitlab.com/example-org/private-tools.git` | none |
| `~` | the home directory itself is a clone of `example-org/private-tools` | none |
| `~` | the home directory is not a clone; `<home>/private-tools` is | none |
| `~/` followed by U+0301 and `code` | `<home>/` + U+0301 + `code/private-tools` is a clone | that clone |
| `<home>` written as an absolute path | the home directory itself is a clone | none |
| `# roots` and `~/code`, each line ending in CR and LF | `<home>/code/private-tools` is a clone | `<home>/code/private-tools` |
| `~/code` followed by U+2028 and `x` | `<home>/code/private-tools` and `<home>/code` + U+2028 + `x/private-tools` are both clones | the second |
| `~/code` | the clone's origin is `https://us er@github.com/example-org/private-tools` (a space in the user information) | none |
| `~/code` | the clone's origin is `https://user:token@github.com:443/example-org/private-tools.git` | `<home>/code/private-tools` |
| `~/code` | `<home>/code/.private-tools` is a clone (its name starts with `.`) | `<home>/code/.private-tools` |
| `~/code` | `<home>/code/link` is a symbolic link to a clone at `<home>/elsewhere/private-tools` | none |
| `~/code` | `<home>/code/private-tools/.git` is a symbolic link to a `.git` directory | none |
| `~/code` | the clone's config writes `[Remote "origin"]` and a quoted url with a trailing comment | `<home>/code/private-tools` |
| `~/code` | the clone's origin is `git://github.com/example-org/private-tools.git` | none |
| `~/code` | the clone's origin is `ssh://git@github.com/example-org/private-tools.git` | `<home>/code/private-tools` |
| `~/code` | `<home>/code` is a symbolic link to a directory `elsewhere`, which holds the clone `private-tools` | `elsewhere/private-tools`, its real path |
| `~/code` | the clone's origin is `GIT@github.com:example-org/private-tools.git` | none |
| `~/code` | the clone's origin is `git@GitHub.com:example-org/private-tools.git` | `<home>/code/private-tools` |
| `~/code` | the clone's origin is `git@github`, the byte `0x0E`, `com:example-org/private-tools.git` | none |
| `~/code` | the clone's origin is `https://github.com/example-org/private-tools/` (a trailing `/`) | none |
| `~/code` | the clone's origin is `https://github.com.example.net/example-org/private-tools` | none |
| `~/code` | the clone's origin is `https://github.com:x/example-org/private-tools` (a port that is not digits) | none |
| `~/code` | the clone's `.git/config` is a symbolic link to a config file inside the clone | none |
| `~/code` | the clone's `.git/config` holds more than 1,000,000 bytes | none |
| `~/code` | the clone's `.git/config` is a directory, not a regular file | none |
| `~/code` followed by a NUL character and `/elsewhere` | `<home>/code/private-tools` is a clone | none |
| `~/code/private-tools` followed by a NUL character and `/elsewhere` | that directory is a clone | none |
| `~/code ` (with a trailing space) | `<home>/code /private-tools` and `<home>/code/private-tools` are both clones | `<home>/code /private-tools` |

##### Example: origin values

| `url` line in `[remote "origin"]` | Found clone |
| --- | --- |
| `url = "https://github.com/example-org/private-tools.git" # main remote` | yes |
| `url = https://github.com/example-org/private-\` continued on the next line by `tools` | yes |
| `url = https://github.com/example-org/private-toolsx\b` (the value ends in a backspace character) | no |
| `url = https://github.com/example-org/private-tools`, in a file that starts with a UTF-8 byte order mark | yes |
| `url = https://github.com/example-org/other-tools` and then `url = https://github.com/example-org/private-tools` | no |
| `url = " https://github.com/example-org/private-tools"` (a space inside the quotes) | no |
| `url = \` continued on the next line by an indented `https://github.com/example-org/private-tools` | yes |
| `url = https://github.com/example-org/private-tools` under the header `[remote "origin" ]` (a blank after the closing quote) | no |
| `url = https://github.com/example-org/private-tools` under the header `[remote"origin"]` (no blank before the quote) | no |
| a valid origin section after a `[core ]` header (a blank before `]`) | no |
| a valid origin section, and in `[core]` a key followed directly by a comment (`bare # note`) | no |
| a valid origin section, and a comment holding the byte `0xE9` (an `é` in Latin-1, not valid UTF-8) | yes |
| `url = https://github.com/example-org/private-tools` under the header `[remote`, a carriage return, `"origin"]` | yes |
| `url = https://github.com/example-org/private-tools` followed by a form feed | no |
| a valid origin section, and a section `[include "path`, a NUL byte, `x"]` with a key of any name (git reads it as `include.path`) | no, and no git command is run |

##### Example: clone order

| Clone-roots file | Matching clones | Found clone |
| --- | --- | --- |
| `~/b` then `~/a` | `<home>/a/private-tools` and `<home>/b/private-tools` | `<home>/b/private-tools` |
| `~/code` | `<home>/code/zeta` and `<home>/code/alpha` | `<home>/code/alpha` |
| `~/code` | `<home>/code/äa` (`ä` precomposed, U+00E4) and `<home>/code/a`, U+0308, `x` | `<home>/code/a`, U+0308, `x` |

##### Example: escapes in origin

- **GIVEN** a `.git/config` whose origin line is `url = https://github.com/example-org/private-toolsx\b`
- **WHEN** it is read
- **THEN** the origin url is `https://github.com/example-org/private-toolsx` followed by U+0008 BACKSPACE

#### Scenario: An installed plugin is preferred to a clone

- **WHEN** both an installed plugin and a clone of the repository exist
- **THEN** only the installed plugin is listed

##### Example: plugin before clone

- **GIVEN** an installed plugin `docs-plugin@example-market` and a listed clone, both of `example-org/private-tools`
- **WHEN** the repository's local copies are looked up
- **THEN** the result is the installed plugin only

##### Example: clone-roots location

| Environment | clone-roots file |
| --- | --- |
| `HOME=/h`, `XDG_CONFIG_HOME=/x` | `/x/livedocs/clone-roots` |
| `HOME=/h`, no `XDG_CONFIG_HOME` | `/h/.config/livedocs/clone-roots` |
| `HOME=/h`, `XDG_CONFIG_HOME=relative` | `/h/.config/livedocs/clone-roots` |

##### Example: blanks as git reads them

| Bytes after `[remote "origin"]` and a line feed | Url read |
| --- | --- |
| a tab, `url = https://github.com/example-org/private-tools`, a carriage return, a space, a line feed | `https://github.com/example-org/private-tools` |
| a carriage return, a tab, `url = https://github.com/example-org/private-tools`, a line feed | `https://github.com/example-org/private-tools` |
| a tab, `url =`, a carriage return, `https://github.com/example-org/private-tools`, a line feed | `https://github.com/example-org/private-tools` |
| a tab, `url = https://github.com/example-org/private-tools`, a form feed, a line feed | `https://github.com/example-org/private-tools` followed by a form feed |
| a tab, `url`, a carriage return, `= https://github.com/example-org/private-tools`, a line feed | none: the file is invalid |

For each row, `git config -f <file> --get remote.origin.url` reads the same url, or refuses the file where none is read.

##### Example: keys as git names them

| Header before the line `url = u` | Key read |
| --- | --- |
| `[remote "origin"]` | `remote.origin.url` |
| `[remote.x "origin"]` | `remote.x.origin.url` |
| `[Remote.X "Origin"]` | `remote.x.Origin.url` |
| `[remote.Origin]` | `remote.origin.url` |
| `[remote.a.B]` | `remote.a.b.url` |

For each row, `git config -f <file> --name-only --list` names the same key.

##### Example: home that cannot be placed

In every row the clone-roots file lists, by absolute path, a directory that holds a clone of `example-org/private-tools`, outside the home directory.

| Home directory of the locator | Found clone |
| --- | --- |
| an existing directory | the clone |
| a path that does not exist | the clone |
| a path holding a NUL character | none |
| a directory inside a directory the server cannot search | none |

### Requirement: A local-copy source states which copy it is and the remote as of the last sync

A `localCopy` source SHALL report, beside the fields every source has, which copy it is and its version, and the remote's state as of the last sync, determined from local data only and without network access. For an installed plugin: the copy is `<plugin>@<marketplace>`, its version is the installed version, the remote version is the version the marketplace's local plugin list gives for that plugin, and the remote is newer when that version is greater when compared as dot-separated numbers of any size (each part by its value, leading zeros ignored, with no upper limit). For a clone: the copy is the clone directory's real path, with no symbolic link in it, its version is the commit `HEAD` names when that commit exists in the clone (otherwise the version is unknown) — the commit of the checked-out branch, or the commit a detached `HEAD` holds, never a tag or another ref that is itself named `HEAD`, so that a branch without a commit yet has no version — and the remote is newer when the upstream of the checked-out branch belongs to the remote `origin` (its remote is `origin` and its ref is under `refs/remotes/origin/`) and `git rev-list --count HEAD..@{upstream}` reports more than zero. What git prints SHALL be taken as written, with only the line feed git ends its output with dropped, so that a branch whose name ends in a character Unicode counts as a blank (U+00A0, for one) is still found; the checked-out branch's name SHALL NOT be passed back to git, so that a branch whose name is not valid UTF-8 is handled like any other. Git SHALL be run only on data of the clone itself: with the clone's own `.git` directory named explicitly so that no other repository is found, without fetching missing objects, without replacement objects (`refs/replace/`), without the user's global or system git configuration, and with an environment holding only `PATH`, `HOME`, `TMPDIR`, the locale variables and the git variables this capability sets, so that no inherited git variable reaches it. Git SHALL NOT be run at all for a partial clone (a clone whose configuration sets `promisor` or `partialclonefilter` on a remote, or names `extensions.partialClone`), for a clone whose configuration contains an `include` or `includeIf` section, for a clone whose object store lists alternates (`.git/objects/info/alternates` or `.git/objects/info/http-alternates`), for a clone whose `.git` holds a `commondir` file (which points git at another repository's data), for a clone whose configuration has an `extensions.worktreeConfig` entry with any value, false included, or whose `.git` holds `config.worktree`, or for a clone whose `.git` contains a symbolic link anywhere, an entry that cannot be read or whose kind cannot be told, or more than 100,000 entries; the version and remote state of such a clone are unknown. Each setting SHALL be judged by the full key git reads — `include` and the `extensions` keys without a subsection, `includeIf` and the remote keys with one — so that a setting git does not read as one of these does not keep git from running. When the remote state cannot be determined (no marketplace version, no upstream, an upstream that is not a remote-tracking branch of `origin`, a partial clone, a clone with an `include`, alternates, `commondir`, a worktree config or a symbolic link inside `.git`, a `.git` that is not a repository, a version that is not dot-separated numbers), the source SHALL report it as unknown rather than as not newer. The `fidelity` of a `localCopy` source SHALL be `high`.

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

The look-up skill SHALL treat a question about the documentation of a named GitHub repository as `has-local` when the repository cannot be read remotely, call `resolve_source` with `repo`, and read the listed `localCopy` source with `fetch_docs`. For a local copy the skill SHALL NOT call `latest_version`: the `local` object's `remote_newer` alone decides whether to ask about an update. The local copy SHALL be the answer, following the defer-to-local invariant of the `version-reconciliation` capability; when the source reports the remote as newer, the skill SHALL ask the user whether to update the local copy before answering, and the update SHALL be run by the agent only after the user confirms; the MCP server SHALL NOT update anything. The update command for a clone SHALL be the one command the skill gives, whose steps each run only when the one before succeeded: it lists git's repository-local environment variables (`git rev-parse --local-env-vars`, `GIT_DIR` and `GIT_INDEX_FILE` among them) and clears them, the list being neither empty nor the output of a failed command; enters the clone's directory (the `copy` the source reports, a real path); checks that git reports this very path as the top of its work tree (a real path, so that a path through a symbolic link is refused), and that `HEAD` is still the `version` the source reported when the user was asked; and only then pulls with `--ff-only`. No inherited variable, no enclosing repository and no directory put in the copy's place while the user was deciding makes it act on another repository. When any step fails, the copy's files and its checked-out branch SHALL be as they were; the pull itself fetches before it finds that it cannot fast-forward, so what the clone records of the remote MAY be newer. The directory SHALL be written inside single quotes with each `'` written as `'\''`, never inside double quotes, where the shell would still expand `$` and backquotes. After an update the skill SHALL call `resolve_source` again and cite the version it then reports, not the version from before the update; when that call lists no `localCopy` source (the repository answered this time), the skill SHALL say the copy's version is unknown. When the update fails, the skill SHALL say that the copy's files were not updated (and not that nothing at all changed), read the copy's version again, and answer from the copy as it is, without trying another way to update. When the remote state is unknown, the skill SHALL say so instead of claiming the copy is current.

No executable check for the routing: the skill is prose that the model follows, and a test can only check that words exist in the file, not that the model routes by them. The update line is checked by running it.

#### Scenario: A private plugin's references are read locally

- **WHEN** the user asks what an installed private plugin's references say
- **THEN** the skill reads them through a `localCopy` source and answers from them, asking about an update first if the remote is newer

##### Example: update command acts on the named clone

In every row the command from the skill is run in bash and in zsh, for a clone one commit behind its origin at a path holding a space and a `'`, with the version it had when the user was asked, while, unless the row says otherwise, `GIT_DIR`, `GIT_WORK_TREE` and `GIT_INDEX_FILE` in the environment name another clone, also one commit behind. In every row the other clone's `HEAD`, `origin/main` and files are unchanged.

| Situation | Result |
| --- | --- |
| nothing else | the named clone is at the origin's commit |
| the directory given is a subdirectory of the named clone | the command fails; the named clone is unchanged |
| the directory given is a symbolic link to the named clone | the command fails; the named clone is unchanged |
| another repository now stands at the path | the command fails; that repository is unchanged |
| the shell holds `GIT_DIR` read-only, so that it cannot be cleared | the command fails; the named clone is unchanged |
| listing git's variables fails, and only `GIT_DIR` names the other clone | the command fails; the named clone is unchanged |
| listing git's variables succeeds with an empty list, and only `GIT_DIR` names the other clone | the command fails; the named clone is unchanged |
| the named clone has a commit of its own, so that it cannot fast-forward | the command fails; its `HEAD` and files are unchanged, and its `origin/main` is the origin's commit |
