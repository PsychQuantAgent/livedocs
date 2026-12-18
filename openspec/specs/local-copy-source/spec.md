# local-copy-source Specification

## Purpose

When a GitHub repository cannot be read anonymously (typically because it is private), the documentation it ships is often already on the user's machine as an installed Claude Code plugin or a git clone. This capability lists such a local copy as a source and reads its files without making anything public, without network access to the copy, and without the user's credentials.

## Requirements

### Requirement: Local copies are listed only for a named repository that cannot be read remotely

`resolve_source` SHALL accept an optional `repo` argument of the form `owner/name`, where each part consists of letters, digits, `.`, `_` and `-` and neither part is `.` or `..`; any other value SHALL be rejected with an error naming the expected form. When `repo` is given, the system SHALL request `https://github.com/<owner>/<name>` anonymously through the same guarded HTTP client as every other fetch. When that request returns a 2xx status, the system SHALL list the repository page as a `repoReadme` source and SHALL NOT look for a local copy. When it returns any other status or fails, the system SHALL look for local copies of that repository and list each one found as a `localCopy` source. When `repo` is not given, the system SHALL NOT look for local copies and its output SHALL be the same as before this capability existed.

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
| `example-org` | error naming the form `owner/name` |
| `example-org/private-tools/extra` | error naming the form `owner/name` |
| `../private-tools` | error naming the form `owner/name` |
| `example-org/private tools` | error naming the form `owner/name` |


<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
### Requirement: Installed plugins are found by repository identity from local records

The system SHALL find installed plugins of a repository only from records already on the machine, without network access: the marketplace list (`known_marketplaces.json`) gives each marketplace's source repository; the marketplace's own plugin list (`.claude-plugin/marketplace.json` inside the marketplace's local directory) gives each plugin's source, where a relative path means the marketplace's repository and a `github` object means the repository it names; the installed-plugin record (`installed_plugins.json`) gives each installed plugin's install directory and version. Repository identity SHALL be compared as `owner/name`, case-insensitively and exactly, never as a substring of a URL. The version SHALL be the one in the installed-plugin record. An install directory SHALL be used only when it exists and its real path lies strictly inside the plugin cache directory of those records (the cache directory itself is not an install directory). A record that is missing, unreadable, or not in the expected shape SHALL yield no local copy and SHALL NOT make `resolve_source` fail.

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

##### Example: unreadable records yield no copy

| Record state | Result |
| --- | --- |
| `installed_plugins.json` missing | no local copy, no error |
| `installed_plugins.json` is not JSON | no local copy, no error |
| `known_marketplaces.json` has no entry for the plugin's marketplace | no local copy, no error |
| install directory does not exist | no local copy, no error |
| install directory's real path is outside the plugin cache directory | no local copy, no error |
| install directory is the plugin cache directory itself | no local copy, no error |


<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
### Requirement: Clones are found only under roots the user listed

When no installed plugin of the repository is found, the system SHALL look for git clones of it only under the directories listed in the clone-roots file: `$XDG_CONFIG_HOME/livedocs/clone-roots`, or `~/.config/livedocs/clone-roots` when `XDG_CONFIG_HOME` is not set. The file SHALL hold one directory per line; empty lines and lines starting with `#` SHALL be ignored; a leading `~/` SHALL be expanded to the home directory; a line that is not an absolute path after expansion SHALL be ignored. A listed directory SHALL count as a clone when it contains a `.git` directory, and otherwise its direct subdirectories that contain a `.git` directory SHALL count; no deeper directory SHALL be searched. A clone SHALL match when the `url` of its `origin` remote in `.git/config` names `github.com/<owner>/<name>` (https, `git@github.com:` or `ssh://` form, with or without `.git`), compared case-insensitively. When the clone-roots file does not exist, the system SHALL NOT look for clones anywhere. A clone whose real path is the home directory or contains it SHALL NOT be used, so that listing the home directory never makes the whole home readable. When several clones match, the first SHALL be taken in file order, then in name order of the subdirectories.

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
| `relative/dir` | a clone under `relative/dir` | none |
| `# ~/code` | a clone under `<home>/code` | none |
| `~/code` | the clone's origin is `git@github.com:Example-Org/private-tools.git` | `<home>/code/private-tools` |
| `~/code` | the clone's origin is `https://gitlab.com/example-org/private-tools.git` | none |
| `~` | the home directory itself is a clone of `example-org/private-tools` | none |

#### Scenario: An installed plugin is preferred to a clone

- **WHEN** both an installed plugin and a clone of the repository exist
- **THEN** only the installed plugin is listed

##### Example: plugin before clone

- **GIVEN** an installed plugin `docs-plugin@example-market` and a listed clone, both of `example-org/private-tools`
- **WHEN** the repository's local copies are looked up
- **THEN** the result is the installed plugin only


<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
### Requirement: A local-copy source states which copy it is and the remote as of the last sync

A `localCopy` source SHALL report, beside the fields every source has, which copy it is and its version, and the remote's state as of the last sync, determined from local data only and without network access. For an installed plugin: the copy is `<plugin>@<marketplace>`, its version is the installed version, the remote version is the version the marketplace's local plugin list gives for that plugin, and the remote is newer when that version is greater when compared as dot-separated numbers. For a clone: the copy is the clone directory, its version is the commit `HEAD` names, and the remote is newer when `git rev-list --count HEAD..@{upstream}` reports more than zero. When the remote state cannot be determined (no marketplace version, no upstream, a version that is not dot-separated numbers), the source SHALL report it as unknown rather than as not newer. The `fidelity` of a `localCopy` source SHALL be `high`.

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

##### Example: clone upstream comparison

| `git rev-list --count HEAD..@{upstream}` | Remote newer |
| --- | --- |
| `0` | no |
| `3` | yes |
| fails (no upstream) | unknown |


<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
### Requirement: fetch_docs reads a local copy only inside its root

`fetch_docs` SHALL accept the addresses `local+plugin://<plugin>@<marketplace>/<relative path>` and `local+clone://<owner>/<name>/<relative path>`. For each request it SHALL locate the copy again (the installed plugin named, or the clone of the repository named under the clone-roots) and SHALL NOT read any path that was not reached through that copy's root. The real path of the target SHALL be the root or lie inside the root; a path that leaves the root, directly or through a symbolic link, SHALL be refused. A path any of whose components starts with `.` — in the request, or in the real path of the target relative to the root — SHALL be refused, so that `.git` (whose configuration can hold credentials in a remote URL), `.env` and similar files are never read. A file larger than 10,000,000 bytes SHALL be refused. A file that is not valid UTF-8 SHALL be refused. A readable file's content SHALL pass through the same sanitization and byte truncation as fetched web content. When the target is a directory, the result SHALL be the names of its entries one level deep, sorted, with a trailing `/` on directories, without names starting with `.`, and at most 500 names. An address for a copy that cannot be found SHALL be refused with an error naming the address. Addresses with any other scheme SHALL keep the existing behavior.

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

##### Example: directory listing

- **GIVEN** a copy root containing `README.md`, `.claude-plugin/`, `references/` and `skills/`
- **WHEN** `fetch_docs` is given the copy's root address
- **THEN** the result lists `README.md`, `references/` and `skills/`, in that order, and not `.claude-plugin/`

##### Example: content is sanitized

- **GIVEN** a file in the copy containing an ANSI escape sequence and a right-to-left override character
- **WHEN** `fetch_docs` reads it
- **THEN** the result does not contain those characters

##### Example: unknown copy

- **GIVEN** no installed plugin `missing-plugin@example-market`
- **WHEN** `fetch_docs` is given `local+plugin://missing-plugin@example-market/README.md`
- **THEN** the request is refused with an error naming that address


<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->

---
### Requirement: The look-up skill routes private repository documentation to local copies

The look-up skill SHALL treat a question about the documentation of a named GitHub repository as `has-local` when the repository cannot be read remotely, call `resolve_source` with `repo`, and read the listed `localCopy` source with `fetch_docs`. The local copy SHALL be the answer, following the defer-to-local invariant of the `version-reconciliation` capability; when the source reports the remote as newer, the skill SHALL ask the user whether to update the local copy before answering, and the update SHALL be run by the agent only after the user confirms; the MCP server SHALL NOT update anything. When the remote state is unknown, the skill SHALL say so instead of claiming the copy is current.

No executable check: the skill is prose that the model follows; a test can only check that words exist in the file, not that the model routes by them.

#### Scenario: A private plugin's references are read locally

- **WHEN** the user asks what an installed private plugin's references say
- **THEN** the skill reads them through a `localCopy` source and answers from them, asking about an update first if the remote is newer

<!-- @trace
source: idd-64-local-copy-source
updated: 2026-12-18
code:
  - README.md
  - Sources/CheLiveDocsMCP/GitInfo.swift
  - Sources/CheLiveDocsMCP/Server.swift
  - Sources/LiveDocsCore/DiscoveryEngine.swift
  - Sources/LiveDocsCore/DiscoverySource.swift
  - Sources/LiveDocsCore/LocalCopy.swift
  - Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift
  - Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - plugins/livedocs/skills/look-up/SKILL.md
-->