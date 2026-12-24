## MODIFIED Requirements

### Requirement: Clones are found only under roots the user listed

When no installed plugin of the repository is found, the system SHALL look for git clones of it only under the directories listed in the clone-roots file: `$XDG_CONFIG_HOME/livedocs/clone-roots`, or `~/.config/livedocs/clone-roots` when `XDG_CONFIG_HOME` is not set or is not an absolute path. The file SHALL hold one directory per line — a line ends at a line feed (U+000A), a carriage return right before it is dropped, and every other character, U+2028 LINE SEPARATOR included, belongs to the line — used as written (spaces and tabs are part of the name, nothing is trimmed); lines that are empty or hold only spaces and tabs, lines starting with `#`, and lines holding a NUL character (which a system call would cut short) SHALL be ignored, the last before any file-system call; a leading `~/` (the bytes `~` and `/`) SHALL be expanded to the home directory (a line that is only `~` is not expanded), and whether a line starts with `#` or `/` SHALL be judged by its first byte; a line that is not an absolute path after expansion SHALL be ignored. A listed directory SHALL count as a clone when it contains a `.git` entry that is a directory and not a symbolic link; otherwise each of its direct subdirectories, including those whose names start with `.`, SHALL count when it contains such a `.git` directory and its real path, compared byte for byte, is a direct child of the listed directory's real path, so that a symbolic link inside a listed directory never leads to a clone elsewhere; no deeper directory SHALL be searched. A clone whose `.git/config` is a symbolic link, is not a regular file, or holds more than 1,000,000 bytes SHALL NOT be used. The `origin` remote SHALL be read from `.git/config` as bytes, so that bytes outside ASCII (a comment written in another encoding, for one) do not make the file invalid, following git's configuration syntax: a carriage return that is not followed by a line feed counted as a blank at the start of a line, between a section name and its quoted subsection, and in a value, but not after a key, where only spaces and tabs are blanks (other control characters, a form feed included, are not blanks), section names and keys compared case-insensitively, a section name holding a dot before a quoted subsection split as git splits it (the part before the first dot is the section; the rest of the name, lowercased, then a dot and the quoted subsection, is the subsection, so that `[remote.x "origin"]` is the remote `x.origin`), a key followed only by the end of its line or by `=` (anything else after it, a comment included, makes the file invalid), the subsection name `origin` exactly (a quoted subsection is followed directly by `]`, as git requires), blanks at the start of a value skipped (also after a continued line), quoted values unquoted, the escapes `\"`, `\\`, `\n`, `\t` and `\b` (a backspace character) applied, a line ending in `\` continued, comments after `#` or `;` outside quotes ignored, and a UTF-8 byte order mark at the start of the file ignored. A clone whose `origin` has more than one `url` SHALL NOT be used: git fetches from the first, so which repository the clone holds is not certain. A clone SHALL match when that url names the host `github.com` (compared case-insensitively) in one of three forms — `https://` or `ssh://` with optional user information made only of letters, digits and `-._~!$&'()*+,;=:%`, and an optional port made of digits only, or `git@github.com:` — followed by `<owner>/<name>` with or without `.git` and nothing after it (a trailing `/` does not match), and `<owner>/<name>` equals the looked-up repository compared case-insensitively; any other scheme or host SHALL NOT match. When the clone-roots file does not exist, or its path holds a NUL character, the system SHALL NOT look for clones anywhere. A clone whose real path is the home directory or contains it SHALL NOT be used, so that listing the home directory never makes the whole home readable. When several clones match, the first SHALL be taken in file order, then in name order of the subdirectories. The root of a clone SHALL be the real path validated when the clone was found, its `.git/config` SHALL be read through that real path, and a clone whose path no longer resolves to that real path after the read SHALL NOT be used. A directory that another local process replaces while a call is running is outside what this requirement guards.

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

##### Example: clone order

| Clone-roots file | Matching clones | Found clone |
| --- | --- | --- |
| `~/b` then `~/a` | `<home>/a/private-tools` and `<home>/b/private-tools` | `<home>/b/private-tools` |
| `~/code` | `<home>/code/zeta` and `<home>/code/alpha` | `<home>/code/alpha` |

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

### Requirement: A local-copy source states which copy it is and the remote as of the last sync

A `localCopy` source SHALL report, beside the fields every source has, which copy it is and its version, and the remote's state as of the last sync, determined from local data only and without network access. For an installed plugin: the copy is `<plugin>@<marketplace>`, its version is the installed version, the remote version is the version the marketplace's local plugin list gives for that plugin, and the remote is newer when that version is greater when compared as dot-separated numbers of any size (each part by its value, leading zeros ignored, with no upper limit). For a clone: the copy is the clone directory, its version is the commit `HEAD` names when that commit exists in the clone (otherwise the version is unknown), and the remote is newer when the upstream of the checked-out branch belongs to the remote `origin` (its remote is `origin` and its ref is under `refs/remotes/origin/`) and `git rev-list --count HEAD..@{upstream}` reports more than zero. Git SHALL be run only on data of the clone itself: with the clone's own `.git` directory named explicitly so that no other repository is found, without fetching missing objects, without replacement objects (`refs/replace/`), without the user's global or system git configuration, and with an environment holding only `PATH`, `HOME`, `TMPDIR`, the locale variables and the git variables this capability sets, so that no inherited git variable reaches it. Git SHALL NOT be run at all for a partial clone (a clone whose configuration sets `promisor` or `partialclonefilter` on a remote, or names `extensions.partialClone`), for a clone whose configuration contains an `include` or `includeIf` section, for a clone whose object store lists alternates (`.git/objects/info/alternates` or `.git/objects/info/http-alternates`), for a clone whose `.git` holds a `commondir` file (which points git at another repository's data), for a clone whose configuration has an `extensions.worktreeConfig` entry with any value, false included, or whose `.git` holds `config.worktree`, or for a clone whose `.git` contains a symbolic link anywhere, an entry that cannot be read or whose kind cannot be told, or more than 100,000 entries; the version and remote state of such a clone are unknown. When the remote state cannot be determined (no marketplace version, no upstream, an upstream that is not a remote-tracking branch of `origin`, a partial clone, a clone with an `include`, alternates, `commondir`, a worktree config or a symbolic link inside `.git`, a `.git` that is not a repository, a version that is not dot-separated numbers), the source SHALL report it as unknown rather than as not newer. The `fidelity` of a `localCopy` source SHALL be `high`.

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
