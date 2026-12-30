# LiveDocs

<!-- BEGIN vs-context7 (generated: compare_context7.py --emit-readme --write — do not hand-edit) -->
![Per-library latest-version freshness on 6 fast-moving libraries: LiveDocs returns the current release on 6/6; context7's default match on 0/6 (freshness only, context7 wins on coverage).](docs/assets/vs-context7-freshness.svg)

_**Latest-version freshness**, 6 fast-moving libraries · captured 2026-07-02 · **measured, not asserted**: freshness of the *default match* only — context7 wins on doc coverage and can carry the current version in a lower-ranked entry (as with react here; both conceded, not measured), the libraries are forward-selected fast-movers, and LiveDocs is the registry by construction. Data + method: [`evals/look-up`](https://github.com/PsychQuantAgent/livedocs/tree/main/evals/look-up)._
<!-- END vs-context7 -->

A **Claude Code plugin** for primary-source-first, always-latest documentation.

context7 is a pre-built, periodically-recrawled, lossy vector index. LiveDocs instead
auto-discovers each library's canonical machine-readable source on demand and reads it live.
It can reach raw primary content and the exact latest version, which a pre-built index can't.

## Install

Two slash commands in Claude Code:

```
/plugin marketplace add PsychQuantAgent/claude-code-logos
/plugin install livedocs@claude-code-logos
```

**Moved (2026-11):** the plugin is now installed from the [`claude-code-logos`](https://github.com/PsychQuantAgent/claude-code-logos) marketplace, which includes this repository as a git submodule pinned to a release tag. This repository no longer holds a marketplace of its own. If you installed `livedocs@livedocs-marketplace`, switch once:

```
/plugin marketplace remove livedocs-marketplace
/plugin marketplace add PsychQuantAgent/claude-code-logos
/plugin install livedocs@claude-code-logos
```

Removing the old marketplace also uninstalls the copy that came from it. macOS only; the plugin's wrapper downloads the MCP server binary from this repository's GitHub Releases.

**Or just paste this to your AI and it'll set it up for you:**

```
Install the "livedocs" Claude Code plugin (source: https://github.com/PsychQuantAgent/livedocs).
Run  /plugin marketplace add PsychQuantAgent/claude-code-logos  then  /plugin install livedocs@claude-code-logos
```

After installing, just ask your usual documentation/version questions — the bundled
`look-up` skill routes each one to the right tool automatically. (LiveDocs is a network-only
plugin; its MCP server is signed + notarized and distributed through the `claude-code-logos` marketplace.)

## Why this exists

The ecosystem is moving toward machine-discoverable primary sources (`llms.txt`, package
registries, OpenAPI). Live probing of 25 popular docs hosts (2026-06-30) found about 88%
already ship `llms.txt`, and the rest resolve deterministically via package registries. That
makes a pre-built index increasingly redundant for the head of the distribution, and it's a
source LiveDocs can read verbatim.

## Discovery chain (primary-source-first)

1. `llms.txt` / `llms-full.txt`. The LLM-designed index/full dump, probed across root,
   `/docs/`, and full-variant paths, with a soft-404 guard (a real hit is `200` +
   `text/plain` + non-trivial size; many hosts answer `200`/`404` with an HTML shell).
2. Package registry. npm (`registry.npmjs.org/<pkg>/latest`), PyPI (`pypi.org/pypi/<pkg>/json`),
   and 7 more: the exact latest version plus changelog / repo / docs URLs, deterministically, no
   scraping. Version pinning supported.
3. Repo. GitHub README / CHANGELOG / releases (raw).
4. Local copy, for a repository the web cannot read (a private plugin's docs). Given
   `repo: "owner/name"`, `resolve_source` requests the GitHub page anonymously; when it is not
   readable it lists the local copies of that exact repository instead — an installed Claude Code
   plugin first, else a git clone under the folders you listed (see below). Read-only, no network
   access to the copy, no credentials.
5. Introspection (`introspect`). Read directly from the machine or installed artifact: an
   OpenAPI / GraphQL schema, an installed CLI's `--help`, or an installed R package's version
   (`kind:"r-pkg"`, read-only). This is the local half of a version check. For a target that has
   both a web-latest and an installed version, the `look-up` skill reconciles them and answers
   from the installed version; the web-latest only gates the upgrade.
6. Fallback. context7 / web, always labeled low-fidelity.

Results are ranked fidelity-first, then freshness. An ETag cache revalidates unchanged sources
cheaply without ever serving stale content; it's bounded (LRU + byte budget) so a long session
can't grow it without limit.

Every outbound fetch is validated (v0.7.0): an `http(s)` scheme allowlist plus a host classifier
that rejects loopback / link-local / private / metadata targets — re-checked on each redirect hop
and against DNS resolution — so a prompt-injection in fetched docs can't steer a request at an
internal address. Response bodies are streamed under a size ceiling (bounds the decompressed size,
defeating gzip bombs), and returned text is stripped of control / ANSI / bidi characters.

## Tools

| Tool | Purpose |
|------|---------|
| `resolve_source` | Ranked primary sources for a library (`library`+`ecosystem` and/or `docs_url`), or for a GitHub repository (`repo:"owner/name"`; a repository the web cannot read is answered with its local copies). `fetch_top:true` also returns the top result's raw content in the same call (one round-trip instead of resolve→fetch), except when the top result is a local copy: then call `fetch_docs` on its address. |
| `fetch_docs` | Raw verbatim text of a source URL, or of a file in a local copy (`local+plugin://…`, `local+clone://…`; a folder returns its entry names). |
| `latest_version` | Latest released version + changelog/repo, from the registry (9 ecosystems; version pinning on npm/pypi/crates/go/rubygems with a `pin_honored` signal). |
| `introspect` | OpenAPI / GraphQL schema, an installed CLI's `--help`, an installed R package's version (`kind:"r-pkg"`), or the effective language-runtime version of the current project (`kind:"runtime"`, Python/Node/Go/Rust/Java/.NET/Swift/R; `javascript` aliases to node). Read-only. |

The plugin also has a hook: the first time in a session that Claude is about to fetch the Claude
Code or Claude API documentation with `curl`, `wget` or WebFetch, it refuses the call once and points
to livedocs. Details: [plugin README](plugins/livedocs/README.md#reminder-hook).

## Private repositories (local copies)

A plugin whose repository is private ships documentation the web cannot serve. livedocs reads it
from the copy already on your machine, without publishing anything and without your credentials:

- `resolve_source{repo:"owner/name"}` lists each local copy as a `localCopy` source. Its `local`
  object says which copy (`<plugin>@<marketplace>` or the clone folder), its version (installed
  version or `HEAD`), and the remote as of the last sync: for a plugin, the version your local
  marketplace listing gives (as of the last marketplace update); for a clone, the commit its
  upstream named and whether that is ahead (as of the last fetch). `remote_newer: null` means it could
  not be told. Files are read as they are on disk, so in a clone you work in they can hold changes
  that are not in the commit named. `repository_folder` is the folder of the repository that the copy's root is, as its
  marketplace gives it now (`""`: all of the repository, `null`: unknown).
- Installed plugins are found from Claude Code's own records: in `$CLAUDE_CONFIG_DIR` when it is
  an absolute path, in `~/.claude` when it is not set or is empty. Any other value (a relative
  path) means no installed plugin is found, rather than the records of another configuration.
  If those records cannot be read, there is simply no local copy. The repository a
  plugin comes from is the one its marketplace lists now: Claude Code's install record does not
  say where a plugin was installed from, so an install made before the marketplace changed that
  plugin's source cannot be told apart. A plugin counts
  only when its marketplace records name the repository it comes from — a source of `.` or `./…`
  is the marketplace's own repository (a `github` or `git` marketplace source), a `github` source
  names its `repo`, a `url` or `git-subdir` source its GitHub `url`; any other kind names none —
  and only when it has one install folder and a version: several installations in different
  folders are skipped, since which one applies depends on the project.
- Clones are looked for only in the folders listed in `$XDG_CONFIG_HOME/livedocs/clone-roots`
  (else `~/.config/livedocs/clone-roots`): one folder per line, used exactly as written (a line
  ends at a line feed; spaces, tabs and every other character are part of the name; a line of
  only spaces or tabs, or one holding a NUL, is skipped), `#` at the start makes a comment, and
  `~/` is your home (`~` alone is not expanded). A listed folder counts if it is a clone, otherwise its direct subfolders that are clones
  (hidden ones included); nothing deeper is searched, a symbolic link in a listed folder never
  leads to a clone elsewhere, `.git` must be a real folder, and a clone that is your home folder
  (or contains it) is never used. `origin` is read as git reads its config, and only
  `https://`, `ssh://` and `git@github.com:` URLs on `github.com` match. Without that file no
  clone is looked for.
- To look a clone up, the MCP server runs git only to read `HEAD`, the commit `origin`'s tracking
  branch names and how far that is ahead, pointed at that clone's own `.git` (never a repository above it), with an environment of only
  `PATH`, `HOME`, `TMPDIR` and the locale, without your global or system git config and without
  fetching anything. git is not run at all for a clone whose data may come from elsewhere — a
  partial clone, a config with `include` or a worktree config, alternates, `commondir`, or any
  symbolic link or more than 100,000 entries inside `.git` — so its version and remote state are
  unknown. When git does run, a `HEAD` whose commit is missing leaves the version unknown, and an
  upstream that is not a branch of `origin` leaves only the remote state unknown.
- `fetch_docs` takes `local+plugin://<plugin>@<marketplace>/<path>` or
  `local+clone://<owner>/<name>/<path>`. The copy is located again on every call, without any
  network request (whether the repository is readable on the web does not matter here); the path must
  stay inside the copy after symbolic links are resolved, no component may start with `.`
  (`.git`, `.env`, …), and the file that is opened is checked again after opening. Only regular
  files (at most 10,000,000 bytes, UTF-8) and folders are read; a folder returns its entry names,
  with `/` only on real subfolders (links are not followed); a name that cannot be shown as written
  (a control character, a line separator, or anything the text sanitizing would change) is not
  listed but counted, so every listed name reads back the same entry. Text is sanitized like fetched web
  content.
- The MCP server never updates a copy. When the remote is newer, the `look-up` skill asks you first
  and runs the update only if you agree; afterwards it looks the copy up again and answers from the
  version that is there. For a clone the skill runs its own script: a fast-forward to the commit your
  last fetch brought, without fetching. The script looks first and refuses, before anything is
  changed, a clone with changes that are not committed, one whose `.git/config` sets anything beyond a
  short list of plain settings, and an update that changes a submodule or adds a file where something
  stands. It runs nothing the clone holds and no hook file, but the rest of your own git configuration
  applies: its content filters (Git LFS may download) and its `hook.<name>` commands run. When git
  begins and does not finish, the skill says that the files may not match the version.
- A clone whose `origin` has several urls, and a plugin its marketplace lists twice, are
  not used: which repository they hold is not certain.

## Architecture

- `LiveDocsCore`. Dependency-free discovery logic (candidate generation, soft-404 classification,
  registry parsing, ranking). Network is injected via the `HTTPClient` protocol, so the engine is
  unit-tested without a server or the network.
- `CheLiveDocsMCP`. A thin MCP stdio shell over the engine.

The fuzzy "which library is this?" decision belongs to the calling agent (the `look-up`
skill); these tools take concrete inputs and do deterministic work.

## Develop

```bash
swift test     # unit tests (pure logic + engine via injected HTTP fakes)
swift build    # builds the MCP executable
```

CI runs `swift build` + `swift test` and the Python unit suite on every push/PR (#48).
`scripts/release.sh` gates the release on a green `swift test`, a version-source match
against the tag, and Developer ID signing + notarization.

### Skill eval (`evals/look-up/`)

A Python harness that measures whether the `look-up` skill actually *fires a LiveDocs query*
for varied end-user prompts and answers currently — the trigger reliability the whole product
depends on. The oracle is rot-proof by design (version cases fetch the registry at eval time rather
than hardcoding a fact), and it's statistical (N runs, rate thresholds).

```bash
pip install -r evals/look-up/requirements.txt
python3 -m pytest evals/look-up/tests/     # 72 harness unit tests (no API calls)
python3 evals/look-up/run_eval.py --dry-run
python3 evals/look-up/run_eval.py --runs 5 # live baseline (real `claude -p` calls)
```

The same directory carries the **vs-context7 freshness comparison** — a dated, honest
head-to-head (registry = neutral ground truth) whose numbers the wiki homepage cites:

```bash
python3 evals/look-up/compare_context7.py                    # table + tally
python3 evals/look-up/compare_context7.py --verify-live      # exit 1 if the registry drifted past the snapshot
python3 evals/look-up/compare_context7.py --check-staleness  # exit 1 if the snapshot is over its age budget
```

See [`evals/look-up/README.md`](evals/look-up/README.md) for the design of both, and
the [Testing wiki page](https://github.com/PsychQuantAgent/livedocs/wiki/Testing) for the full
suite breakdown (307 tests: 235 Swift + 72 Python).

Status: shipped (v0.8.0; engine features below shipped v0.7.0, the skill's `look-up` rename +
explicit invocation landed in v0.8.0). 9-ecosystem registry resolution, version pinning (npm/pypi/crates/go/rubygems), OpenAPI/GraphQL/CLI +
installed-R + language-runtime introspection (Python/Node/Go/Rust/Java/.NET/Swift/R, `javascript` aliased to node, active-toolchain
authoritative), bounded ETag revalidation cache, SSRF-guarded + size-capped fetch, the
`look-up` skill (per-question has-local/web-only classification + detect/offer version
reconciliation), and a measured vs-context7 freshness comparison cited on the homepage.
Signed+notarized release, marketplace distribution.

Design boundary (what LiveDocs is and isn't for): [docs/wiki/Primary-Source-Spectrum.md](docs/wiki/Primary-Source-Spectrum.md).

Wiki: <https://github.com/PsychQuantAgent/livedocs/wiki>, mirrored 1:1 from `docs/wiki/` via `scripts/sync-wiki.sh` (edit `docs/wiki/`, then run the script).
Positioning (vs context7): [docs/positioning.md](docs/positioning.md).
