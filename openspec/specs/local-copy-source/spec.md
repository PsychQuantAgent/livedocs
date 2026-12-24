# local-copy-source Specification

## Purpose

When a GitHub repository cannot be read anonymously (typically because it is private), the documentation it ships is often already on the user's machine as an installed Claude Code plugin or a git clone. This capability lists such a local copy as a source and reads its files without making anything public, without network access to the copy, and without the user's credentials.

## Requirements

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


<!-- @trace
source: idd-64-fix18
updated: 2026-12-25
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Tests/CheLiveDocsMCPTests/GitTestCase.swift
  - Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift
  - Tests/CheLiveDocsMCPTests/UpdateCloneTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
  - plugins/livedocs/skills/look-up/scripts/update-clone.sh
-->

---
### Requirement: Installed plugins are found by repository identity from local records

The system SHALL find installed plugins of a repository only from records already on the machine, without network access, in the Claude Code configuration directory — `$CLAUDE_CONFIG_DIR` when it is an absolute path, `~/.claude` when it is not set or is empty, and none at all when it is set to anything else, so that the records of another configuration are never read in its place: the marketplace list (`known_marketplaces.json`) gives each marketplace's source repository, from a source object with `source` `github` and a `repo`, or with `source` `git` and a GitHub `url` (any other source means no repository); the marketplace's own plugin list (`.claude-plugin/marketplace.json` inside the marketplace's local directory) gives each plugin's source, where the string `.` or a string starting with the bytes `./` means the marketplace's repository, any other string means no repository, an object with `source` `github` and a `repo` means that repository, an object with `source` `url` or `git-subdir` and a GitHub `url` means the repository the url names, and any other object means no repository; the installed-plugin record (`installed_plugins.json`) gives each installed plugin's install directory and version. The source repository SHALL be taken from the marketplace's current listing: the installed-plugin record does not name the repository a plugin was installed from, so an installation made before the listing changed that plugin's source is attributed to the new source, and this case cannot be told from local records. Repository identity SHALL be compared as `owner/name`, case-insensitively and exactly, never as a substring of a URL. Paths SHALL be compared byte for byte, never as Unicode-equivalent text. The version SHALL be the one in the installed-plugin record. An install path holding a NUL character SHALL NOT be used, since a system call would read only the part before it. An install directory SHALL be used only when it exists and its real path lies strictly inside the plugin cache directory of those records (the cache directory itself is not an install directory). When a plugin's installed-plugin record lists several installations whose install directories differ, or that share one directory but give different versions, the plugin SHALL yield no local copy, because which installation Claude Code uses in a project is not recorded in a published format. A plugin whose source repository cannot be determined SHALL yield no local copy, for `resolve_source` and for `fetch_docs` alike. An installed-plugin key whose plugin or marketplace part is not made of letters, digits, `.`, `_` and `-` (or is `.` or `..`), and an installed-plugin record without a non-empty string version, SHALL yield no local copy. A plugin whose name appears more than once in its marketplace's plugin list SHALL yield no local copy. A record that is missing, unreadable, or not in the expected shape SHALL yield no local copy and SHALL NOT make `resolve_source` fail.

#### Scenario: A plugin from a relative source belongs to its marketplace's repository

- **WHEN** a marketplace whose source is `example-org/private-tools` lists a plugin with source `./plugin`, and that plugin is installed
- **THEN** looking up `example-org/private-tools` finds that installed plugin

##### Example: identity comparisons

| Looked-up repo | Marketplace source repo | Plugin source | Found |
| --- | --- | --- | --- |
| `example-org/private-tools` | `example-org/private-tools` | `./plugin` | yes |
| `Example-Org/Private-Tools` | `example-org/private-tools` | `./plugin` | yes |
| `example-org/private-tools` | `example-org/private-tools-extra` | `./plugin` | no |
| `example-org/private` | `example-org/private-tools` | `./plugin` | no |
| `example-org/docs-repo` | `example-org/market` | `{"source": "github", "repo": "example-org/docs-repo"}` | yes |
| `example-org/market` | `example-org/market` | `{"source": "github", "repo": "example-org/docs-repo"}` | no |
| `example-org/private-tools` | `example-org/private-tools` | `.` | yes |
| `example-org/private-tools` | `example-org/private-tools` | `plugins/tools` | no |
| `example-org/private-tools` | `example-org/private-tools` | `./` followed by U+0301 and `plugin` | yes |
| `example-org/private-tools` | `example-org/market` | `{"source": "url", "url": "https://github.com/example-org/private-tools/"}` (a trailing `/`) | no |
| `example-org/private-tools` | `example-org/private-tools` | `../tools` | no |
| `example-org/private-tools` | `example-org/market` | `{"source": "github"}` | no |
| `example-org/private-tools` | `example-org/market` | `{"source": "npm", "url": "https://github.com/example-org/private-tools"}` | no |
| `example-org/private-tools` | `example-org/market` | `{"source": "git-subdir", "url": "https://github.com/example-org/private-tools.git", "path": "plugin"}` | yes |
| `example-org/private-tools` | `example-org/market` | `{"source": "url", "url": "https://github.com/example-org/private-tools.git"}` | yes |
| `example-org/private-tools` | `example-org/market` | `{"source": "url", "url": " https://github.com/example-org/private-tools.git"}` (a leading space) | no |
| `example-org/private-tools` | `{"source": "git", "url": "https://github.com/example-org/private-tools.git"}` (the marketplace's source) | `./plugin` | yes |

##### Example: unreadable records yield no copy

| Record state | Result |
| --- | --- |
| `installed_plugins.json` missing | no local copy, no error |
| `installed_plugins.json` is not JSON | no local copy, no error |
| `known_marketplaces.json` has no entry for the plugin's marketplace | no local copy, no error |
| install directory does not exist | no local copy, no error |
| install directory's real path is outside the plugin cache directory | no local copy, no error |
| install directory is the plugin cache directory itself | no local copy, no error |
| two installations of the plugin with different install directories | no local copy, no error |
| the marketplace's source is `{"source": "directory", "path": …}` and the plugin's source is `./plugin` | no local copy, no error |
| the installed-plugin key is `docs plugin@example-market` (a space in the name) | no local copy, no error |
| the installed-plugin record has no version | no local copy, no error |
| the install path holds a NUL character, and the path before it is a real install directory | no local copy, no error |
| the marketplace's plugin list names the plugin twice, with different sources | no local copy, no error |
| two records of the plugin with the same install directory and the versions `0.1.0` and `0.2.0` | no local copy, no error |

##### Example: listing changed after install

- **GIVEN** `docs-plugin@example-market` installed at `0.3.0` while its marketplace listed it from `example-org/old-tools`, and the marketplace's listing then changed that plugin's source to `example-org/new-tools`
- **WHEN** the local copies of `example-org/old-tools` and of `example-org/new-tools` are looked up
- **THEN** `example-org/old-tools` finds none, and `example-org/new-tools` finds the same install directory with version `0.3.0`

##### Example: plugin records location

| Environment | Directory of the plugin records |
| --- | --- |
| `HOME=/h`, `CLAUDE_CONFIG_DIR=/c` | `/c` |
| `HOME=/h`, no `CLAUDE_CONFIG_DIR` | `/h/.claude` |
| `HOME=/h`, `CLAUDE_CONFIG_DIR` set to the empty string | `/h/.claude` |
| `HOME=/h`, `CLAUDE_CONFIG_DIR=relative` | none: no installed plugin is found, even when `/h/.claude` holds one |


<!-- @trace
source: idd-64-fix11
updated: 2026-12-18
code:
  - README.md
  - Sources/LiveDocsCore/GitConfig.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
-->

---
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


<!-- @trace
source: idd-64-fix16
updated: 2026-12-20
code:
  - Sources/LiveDocsCore/GitConfig.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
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


<!-- @trace
source: idd-64-fix18
updated: 2026-12-25
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Tests/CheLiveDocsMCPTests/GitTestCase.swift
  - Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift
  - Tests/CheLiveDocsMCPTests/UpdateCloneTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
  - plugins/livedocs/skills/look-up/scripts/update-clone.sh
-->

---
### Requirement: fetch_docs reads a local copy only inside its root

`fetch_docs` SHALL accept the addresses `local+plugin://<plugin>@<marketplace>/<relative path>` and `local+clone://<owner>/<name>/<relative path>`. For each request it SHALL locate the copy again (the installed plugin named, or the clone of the repository named under the clone-roots) and SHALL NOT read any path that was not reached through that copy's root. A plugin address SHALL be accepted only for an installed plugin whose source repository its marketplace's records give, whether or not that repository can be read remotely; reading SHALL make no network request. The real path of the target, with every symbolic link resolved, SHALL be the root or lie inside the root, compared byte for byte; a path whose real path lies outside the root, directly or through a symbolic link, SHALL be refused. A chain of links that passes outside the root and ends inside it reads the file it ends at, which is inside the root. A path any of whose `/`-separated components has `.` as its first byte — in the request, or in the real path of the target relative to the root — SHALL be refused, so that `.git` (whose configuration can hold credentials in a remote URL), `.env` and similar files are never read. The check and the read SHALL concern the same file: the target SHALL be opened without following a symbolic link in its last component and without waiting on a special file, and the path of the opened file SHALL again be the root or lie inside it and be free of components whose first byte is `.`, or the request is refused. Only a regular file or a directory SHALL be read; any other kind of file SHALL be refused. An address holding a NUL character SHALL be refused as malformed before any copy is looked up. A file SHALL be read up to 10,000,000 bytes plus one, and a file holding more than 10,000,000 bytes SHALL be refused. A file that is not valid UTF-8 SHALL be refused. A readable file's content SHALL pass through the same sanitization and byte truncation as fetched web content. When the target is a directory, the result SHALL be the names of its entries one level deep, with a trailing `/` on entries that are directories themselves, sorted by the UTF-8 bytes of each listed name, its trailing `/` included (so `a.md` comes before `a/`) (a symbolic link is listed without `/` and not followed), without names whose first byte is `.`, without names that hold a control character (U+0000 to U+001F, or U+007F) or a line or paragraph separator (U+2028, U+2029), or that the sanitization of fetched content would change — such names are counted on a line of their own, so that every listed name reads back the same entry — and at most 500 names followed by a line giving how many names were not listed. An entry whose kind cannot be told (its status cannot be read) SHALL be counted with the names that cannot be shown. A listing longer than `max_bytes` SHALL be cut after a whole line, never inside a name, and followed by the truncation note. A real path, or the path of an opened file, that is not valid UTF-8 SHALL make the request refused rather than be decoded with replacement characters. A directory whose entries cannot all be read SHALL make the request refused rather than listed in part. In a plugin address the first `/` byte (0x2F) after the scheme ends the copy part; in a clone address the second `/` byte after the scheme does. An address without that `/` byte SHALL be refused as malformed; a copy's root is addressed with that `/` and an empty path. Addresses are cut at bytes, so a path whose first name starts with a combining mark is read like any other. An address for a copy that cannot be found SHALL be refused with an error naming the address. Addresses with any other scheme SHALL keep the existing behavior.

#### Scenario: Paths that leave the copy are refused

- **WHEN** `fetch_docs` is given a local address whose path leaves the copy's root
- **THEN** the request is refused and nothing outside the root is read

##### Example: path boundary cases

| Path after the copy prefix | Expected |
| --- | --- |
| `references/guide.md` | content of that file |
| `references/` | entry names of that directory |
| (empty) | entry names of the copy's root |
| `../other-plugin/secret.md` | refused |
| `references/link-out` (symbolic link to a file outside the root) | refused |
| `references/link-in` (symbolic link to a file inside the root) | content of the linked file |
| `/etc/hosts` | refused |
| `.git/config` | refused |
| `references/.env` | refused |
| `references/link-git` (symbolic link inside the root to `.git/config`) | refused |
| `big.bin` (larger than 10,000,000 bytes) | refused |
| `image.png` (not UTF-8) | refused |
| `pipe` (a named pipe) | refused, without waiting for a writer |
| `references/guide.md` followed by a NUL character and `.txt` | refused as malformed |
| `references/link-round` (a link to a link outside the root that points back to `references/guide.md`) | content of `references/guide.md` |
| a file at the root whose name starts with U+0301 COMBINING ACUTE ACCENT | content of that file |
| `references/` followed by a name made of `.`, U+0301 COMBINING ACUTE ACCENT and `env` | refused |

##### Example: directory listing

- **GIVEN** a copy root containing `README.md`, `.claude-plugin/`, `references/`, `skills/` and `docs-link` (a symbolic link to `references/`)
- **WHEN** `fetch_docs` is given the copy's root address
- **THEN** the result lists `README.md`, `docs-link`, `references/` and `skills/`, in that order, and not `.claude-plugin/`

##### Example: listing limit

- **GIVEN** a directory `many/` in the copy holding the 501 files `f000.md` to `f500.md`
- **WHEN** `fetch_docs` is given the address of `many/`
- **THEN** the result lists `f000.md` to `f499.md` and then the line `(1 more entries not listed)`

##### Example: content is sanitized

- **GIVEN** a file in the copy containing an ANSI escape sequence and a right-to-left override character
- **WHEN** `fetch_docs` reads it
- **THEN** the result does not contain those characters

##### Example: unknown copy

- **GIVEN** no installed plugin `missing-plugin@example-market`
- **WHEN** `fetch_docs` is given `local+plugin://missing-plugin@example-market/README.md`
- **THEN** the request is refused with an error naming that address

##### Example: plugin without a source repository

- **GIVEN** an installed plugin `loose-plugin@example-market` whose marketplace has no entry in `known_marketplaces.json`
- **WHEN** `fetch_docs` is given `local+plugin://loose-plugin@example-market/README.md`
- **THEN** the request is refused with an error naming that address, and nothing in the plugin's install directory is read

##### Example: replaced between check and open

- **GIVEN** `references/guide.md` inside the copy, and a directory `elsewhere/` outside the copy that also holds a `guide.md`
- **WHEN** after the path is resolved and before the file is opened, `references` is replaced by a symbolic link to `elsewhere`
- **THEN** the request is refused and the content of `elsewhere/guide.md` is not returned

##### Example: truncated local content

- **GIVEN** a file in the copy holding `éééé` (8 bytes in UTF-8)
- **WHEN** `fetch_docs` reads it with `max_bytes` = 5
- **THEN** the result is `éé` followed by the same truncation note fetched web content gets, and holds no part of a third `é`

##### Example: byte-wise root

- **GIVEN** a copy root whose name ends in `é` written as U+00E9, and outside it a directory of the same name written as `e` followed by U+0301 COMBINING ACUTE ACCENT
- **WHEN** the containment of a path in the second directory is checked against the first
- **THEN** the path is outside the root

##### Example: address separators

| Address | Expected |
| --- | --- |
| `local+plugin://docs-plugin@example-market/` | entry names of the copy's root |
| `local+plugin://docs-plugin@example-market` | refused as malformed |
| `local+clone://example-org/private-tools/` | entry names of the clone's root |
| `local+clone://example-org/private-tools` | refused as malformed |

##### Example: names with control characters

- **GIVEN** a directory `odd/` in the copy holding `a.md` and a file whose name holds a line feed
- **WHEN** `fetch_docs` is given the address of `odd/`
- **THEN** the result is `a.md` and then the line `(1 entry not listed: its name cannot be shown as written)`

##### Example: names the sanitization would change

- **GIVEN** a directory `odd/` in the copy holding `a.md` and a file whose name holds U+202E RIGHT-TO-LEFT OVERRIDE
- **WHEN** `fetch_docs` is given the address of `odd/`
- **THEN** the result is `a.md` and then the line `(1 entry not listed: its name cannot be shown as written)`

##### Example: NUL before lookup

- **GIVEN** no installed plugin `missing-plugin@example-market`
- **WHEN** `fetch_docs` is given `local+plugin://missing-plugin@example-market/a` followed by a NUL character
- **THEN** the request is refused as malformed, not as an unknown copy

##### Example: listing cut at whole names

- **GIVEN** a directory `cut/` in the copy holding `alpha.md` and `alphabet.md`
- **WHEN** `fetch_docs` lists `cut/` with `max_bytes` = 12
- **THEN** the result starts with the line `alpha.md`, holds no part of `alphabet.md`, and ends with a truncation note

##### Example: entries whose kind cannot be told

- **GIVEN** a directory `shut/` in the copy that can be read but not searched, holding `a.md` and the directory `sub/`
- **WHEN** `fetch_docs` lists `shut/`
- **THEN** no name is listed and the line `(2 entries not listed: their names cannot be shown as written)` follows

##### Example: path bytes that are not UTF-8

| Step whose result cannot be decoded as UTF-8 | Expected |
| --- | --- |
| the bytes `/a` followed by `0xFF`, given to the path decoder | no path |
| the real path of `references/guide.md` | the request is refused and no content is returned |
| the path of the opened `references/guide.md` | the request is refused and no content is returned |

##### Example: listing that fails partway

- **GIVEN** a directory `references/` in the copy whose reading fails right after a name that would be listed has been read
- **WHEN** `fetch_docs` lists `references/`
- **THEN** the request is refused and no listing is returned

##### Example: listing in byte order

- **GIVEN** a directory `order/` in the copy holding `a.md`, the directory `a`, `äa.md` (`ä` precomposed, U+00E4) and `a`, U+0308, `x.md`
- **WHEN** `fetch_docs` lists `order/`
- **THEN** the lines are `a.md`, `a/`, `a`, U+0308, `x.md`, and `äa.md`, in that order


<!-- @trace
source: idd-64-fix14
updated: 2026-12-19
code:
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/LiveDocsCore/HTTPClient.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
-->

---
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

<!-- @trace
source: idd-64-fix18
updated: 2026-12-25
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Tests/CheLiveDocsMCPTests/GitTestCase.swift
  - Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift
  - Tests/CheLiveDocsMCPTests/UpdateCloneTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
  - plugins/livedocs/skills/look-up/scripts/update-clone.sh
-->