## Why

一個 repo 為私有的 plugin，安裝後在本機的文件（例如 `references/`）livedocs 讀不到：`fetch_docs` 只接受 http(s) 網址，私有 repo 的 raw 檔匿名讀取回 404。要讓 livedocs 查得到，現在只能把文件公開，而這類文件可能有不能公開的內容。這些檔案本來就在使用者的電腦上，livedocs 應該能在不公開、不經過網路的前提下讀它們（issue #64）。

## What Changes

- `resolve_source` 新增選填參數 `repo`（`owner/name`）。給了 `repo` 時，先匿名讀一次 GitHub 上的 repo 頁面：讀得到就照現在的方式列出 repo 來源；回 404 或連不上，才列出身分對得上的本機副本，成為一種新的來源（`localCopy`）。
- 本機副本依序找：先找 Claude Code 已安裝的 plugin（從 Claude Code 在本機的 marketplace 與安裝紀錄比對 `owner/repo`），沒有才找 `$XDG_CONFIG_HOME/livedocs/clone-roots`（預設 `~/.config/livedocs/clone-roots`）列出的資料夾本身或其下一層的 git clone（`origin` 對上 `owner/repo`）。沒有設定檔就不找 clone。
- 本機副本來源寫明是哪一份（plugin `名稱@marketplace` 與安裝版號，或 clone 與 HEAD）、上次同步時的遠端（plugin：marketplace 本機紀錄的版號；clone：上次 fetch 到的 upstream），以及遠端是否較新。判斷只用本機資料，不連網、不用使用者的帳號。
- `fetch_docs` 接受 `local+plugin://<plugin>@<marketplace>/<相對路徑>` 與 `local+clone://<owner>/<name>/<相對路徑>`（`resolve_source` 列出的來源 url）：重新定位該副本，只在副本根目錄內讀檔（`realpath` 後必須仍在根目錄內、跟著 symlink 出界就拒絕、有大小上限、內容走 `TextSanitize`）；路徑指向資料夾時回傳那一層的檔名清單（有上限）。
- look-up skill（`plugins/livedocs/skills/look-up/SKILL.md`）的 has-local 加上「私有 repo 的文件」：傳 `repo` 給 `resolve_source`、用 `fetch_docs` 讀本機副本；遠端較新時照既有的版本協調先問使用者要不要更新，更新由 agent 在使用者同意後執行，MCP 不更新任何東西。
- 沒給 `repo` 的查詢、`fetch_docs` 的 http(s) 網址，行為與回傳完全不變。

## Non-Goals

- 不用使用者的 `gh` 認證或任何帳號讀私有 repo（使用者 2026-12-18 決定只用本機資訊）。
- 不在本機副本較新或較舊時自動更新或 fetch；MCP 只讀。
- 不自動掃描常見資料夾找 clone；只找使用者在設定檔列出的資料夾（使用者 2026-12-18 決定）。
- 不改 `docs_url` 的語意（它仍是「去這個 host 探 llms.txt」）。
- 不處理 GitHub 以外的託管（GitLab、Bitbucket）。

## Capabilities

### New Capabilities

- `local-copy-source`: 遠端讀不到的 repo 改由本機副本當來源——怎麼找副本、身分怎麼比對、何時列出、回報哪些欄位、`fetch_docs` 讀本機檔的邊界，以及 look-up skill 怎麼路由與協調版本。

### Modified Capabilities

(none)

## Impact

- 程式：`Sources/LiveDocsCore/DiscoverySource.swift`（新的 `SourceKind`）、`Sources/LiveDocsCore/DiscoveryEngine.swift`（`DiscoveryRequest` 的 `repo` 與 resolve 的新一條腿）、新增 `Sources/LiveDocsCore/LocalCopy.swift`（副本定位與讀檔邊界）、`Sources/CheLiveDocsMCP/Server.swift`（兩個工具的參數、描述與 `fetch_docs` 的本機分支、clone 的 git 版本資訊）。
- 測試：新增 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`、`Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift`（XCTest，與 repo 既有測試一致）。
- 文件：`plugins/livedocs/skills/look-up/SKILL.md`、`README.md`。
- 依賴：不新增套件。讀 Claude Code 的內部紀錄檔（`~/.claude/plugins/known_marketplaces.json`、`installed_plugins.json`、marketplace clone 的 `.claude-plugin/marketplace.json`），格式沒有公開保證，讀不懂時當成沒有本機副本。
- ASSUMPTION: 「遠端讀不到」以匿名 GET `https://github.com/owner/name` 回 404 或連線失敗為準；回其他狀態（例如 429、5xx）也當成讀不到、改列本機副本，因為列出本機副本不會比不列更不安全。這一點可在 review 時挑戰。
