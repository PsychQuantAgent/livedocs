## Context

livedocs 的來源目前都是網路上的東西（registry、llms.txt、repo 網址）或本機的版本資訊（已安裝套件、CLI、語言執行環境）。`fetch_docs` 經 `HTTPClient` 只接受 http(s)，SSRF 防護在 `URLSafety`。私有 repo 匿名讀取回 404，所以一個 repo 為私有的 plugin，它安裝在本機的文件 livedocs 讀不到。

使用者 2026-12-18 定案的方向（issue #64 的 Decision comment）：遠端讀不到才讀本機；先讀已安裝的 plugin，沒有才找 clone；本機較舊時照 look-up 版本協調先問要不要更新；判斷遠端較新只用本機資訊；clone 只在使用者設定裡列出的資料夾找；本機副本由 `resolve_source` 當成一種來源列出、`fetch_docs` 再讀它的檔案。

## Goals / Non-Goals

**Goals:**

- 給 `resolve_source` 一個 `repo`，遠端讀不到時列出本機副本，並寫明是哪一份、哪一版、上次同步時的遠端。
- `fetch_docs` 讀本機副本的檔案，邊界與網頁來源一樣嚴。
- look-up skill 知道什麼時候走這條路、怎麼協調版本。

**Non-Goals:**

- 不用任何帳號或 `gh` 認證讀私有 repo；不 fetch、不更新本機副本。
- 不自動掃描常見資料夾找 clone。
- 不改 `docs_url` 的語意；不支援 GitHub 以外的託管。
- 不支援 `.git` 是檔案的 worktree 與 submodule（只認 `.git` 資料夾）。

## Decisions

### repo 用新參數，不沿用 docs_url

`docs_url` 現在的語意是「去這個 host 探 llms.txt」（`DiscoveryEngine.resolveSources`）。讓它同時代表 GitHub repo，會改變現在傳 `https://github.com/...` 的呼叫者得到的結果。新增選填的 `repo`（`owner/name`）只影響有傳它的呼叫。

### 遠端讀不讀得到，看 github.com 上的 repo 頁面

匿名 GET `https://github.com/<owner>/<name>`：2xx 算讀得到，其他狀態或連線失敗算讀不到。不用 `api.github.com`，因為未認證的 API 每小時只有 60 次，用完會把公開 repo 誤判成讀不到。其他狀態（429、5xx）也算讀不到：多列一個本機副本不會比不列更不安全，呼叫端仍會看到它是本機副本。

### 兩種本機位址：local+plugin 與 local+clone

discuss 的結論寫成 `local+github://owner/name/<路徑>`。寫規格時發現同一個 repo 可以有好幾個 plugin 裝在本機（marketplace 的多個 plugin 都用相對路徑 source），而每個安裝目錄只是那個 plugin 的子樹，不是 repo 的根。一個 repo 對應不到唯一的根，所以位址分成兩種：`local+plugin://<plugin>@<marketplace>/<路徑>`（根是那個 plugin 的安裝目錄）、`local+clone://<owner>/<name>/<路徑>`（根是 clone 的資料夾）。兩種位址都是 `resolve_source` 列出的來源 url，`fetch_docs` 收到時重新定位，不收任意檔案系統路徑。

### clone 根目錄放在 XDG 設定檔，不用環境變數

MCP server 由 plugin 的 `.mcp.json` 啟動，使用者改不到那裡的環境，plugin 更新也會蓋掉。設定檔放 `$XDG_CONFIG_HOME/livedocs/clone-roots`（沒設時 `~/.config/livedocs/clone-roots`），一行一個資料夾。只找列出的資料夾本身與下一層，不往下遞迴，讀的範圍由使用者決定、成本固定。

### 定位器在 LiveDocsCore，git 資訊由 MCP 層注入

定位（讀 Claude Code 的紀錄檔、讀 clone 的 `.git/config`、讀檔與邊界檢查）都是純檔案操作，放在 `LiveDocsCore`，測試可以用暫存資料夾直接驗。clone 的 `HEAD` 與「遠端是否較新」要跑 `git`，`LiveDocsCore` 不跑外部程式，所以透過協定 `GitInfoReading` 注入；MCP 層用既有的 `ProcessRunner` 實作，只跑唯讀的 `git rev-parse HEAD` 與 `git rev-list --count HEAD..@{upstream}`。

### plugin 安裝目錄必須在 plugin cache 之內

`installed_plugins.json` 的 `installPath` 來自 Claude Code 的內部檔。只採用 `realpath` 之後落在 `<Claude 目錄>/plugins/cache/` 之內、而且存在的路徑，避免一筆壞掉或被竄改的紀錄讓 livedocs 去讀任意位置。Claude 目錄是 `$CLAUDE_CONFIG_DIR`，沒設時 `~/.claude`。

### 本機副本來源多一個 local 物件

`resolve_source` 的每個來源目前有 `kind`、`url`、`fidelity`、`freshness`、`version`、`title`。`localCopy` 來源另外帶 `local`：`{"copy": ..., "version": ..., "remote_version": ... 或 null, "remote_newer": true | false | null, "as_of": "last marketplace update" | "last fetch"}`。`remote_newer` 是 `null` 代表判斷不了，不是「沒有較新」。其他種類的來源不帶這個欄位，輸出不變。

## Implementation Contract

**行為**

- `resolve_source{repo: "owner/name"}`：repo 頁面 2xx → 列 `repoReadme`（url 是 repo 頁面），不找本機；否則 → 每個找到的本機副本列一個 `localCopy`（`fidelity: high`），先已安裝的 plugin（同一個 repo 可能多個），沒有才 clone（取一個）。`repo` 格式不對 → 工具錯誤，訊息寫出 `owner/name`。沒傳 `repo` → 不碰定位器，輸出與現在相同。
- `fetch_docs{url: "local+plugin://p@m/路徑" | "local+clone://o/n/路徑"}`：重新定位副本；路徑的 `realpath` 必須是根或在根之內；檔案上限 10,000,000 bytes；非 UTF-8 拒絕；內容走 `TextSanitize.forModel` 與 `truncateUTF8`（同網頁）；資料夾回傳一層的名稱，排序、資料夾加 `/`、不含 `.` 開頭、最多 500 個。找不到副本 → 錯誤寫出位址。其他 url → 原本的 HTTP 路徑。

**介面**

- `DiscoveryRequest.repo: String?`；`DiscoveryEngine.init(http:localCopies:)`，`localCopies` 預設 `nil`（沒有定位器時 `repo` 只做遠端那一半）。
- `SourceKind.localCopy`；`DiscoverySource` 加選填的 `local: LocalCopy?`。
- `LocalCopy`（`kind`、`copy`、`root`、`version`、`remoteVersion`、`remoteNewer: Bool?`、`asOf`、`address`）。
- 協定 `LocalCopyLocating`：`copies(ofRepo:) -> [LocalCopy]`、`installedPlugin(name:marketplace:) -> LocalCopy?`、`clone(ofRepo:) -> LocalCopy?`。實作 `LocalCopyLocator(claudeDir:cloneRootsFile:home:git:)`。
- 協定 `GitInfoReading`：`head(of:) -> String?`、`commitsBehindUpstream(of:) -> Int?`。
- `LocalCopyReader.read(address:locator:maxBytes:) throws -> String`：邊界檢查、讀檔或列資料夾。

**失敗模式**

- Claude Code 紀錄檔缺、壞、形狀不對 → 沒有本機副本，`resolve_source` 照樣回其他來源，不拋錯。
- clone-roots 檔不存在 → 不找 clone，不拋錯。
- `fetch_docs` 的本機位址出界、太大、非 UTF-8、找不到副本 → 工具錯誤（`isError`），訊息寫原因與位址，不回傳任何檔案內容。

**驗收**

- `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：用暫存資料夾建 Claude 目錄、marketplace、clone，逐條驗規格的 Example（身分比對、紀錄壞掉、clone 查找、plugin 優先、版本比較、路徑邊界、資料夾清單、sanitize、找不到副本）。
- `Tests/LiveDocsCoreTests/EngineTests.swift` 或新檔：用假的 HTTP client 與假的定位器驗 `repo` 的列出條件與「沒傳 repo 不碰定位器」。
- `Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift`：`repo` 格式驗證、`local` 物件的 JSON 形狀。
- `swift test` 全過。

**範圍**

- 內：上列程式、測試、look-up skill、README、兩個工具的描述。
- 外：任何網路認證、自動更新、GitHub 以外的 host、worktree 與 submodule、`version-reconciliation` 規格本身（本 change 只引用它的不變式）。

## Risks / Trade-offs

- [讀本機檔案是外洩管道] → 只讀兩種根（plugin cache 內的安裝目錄、使用者列出的 clone），`realpath` 檢查、symlink 出界拒絕、大小上限，每條都有測試。
- [Claude Code 內部檔格式改變] → 讀不懂就當成沒有本機副本；功能安靜地退回現在的行為，不會讓 resolve 壞掉。
- [身分比對寫錯會讀到別的 repo] → `owner/name` 精確比對、不分大小寫，測試涵蓋相似名稱與相對路徑 source、github 物件 source。
- [匿名探測 github.com 會讓 GitHub 知道查了哪個 repo 名稱] → 不帶帳號、不讀內容；只有呼叫端主動傳 `repo` 時才發生。
- [多個 plugin 來自同一個 repo 時列出多個來源] → 每個寫明是哪一個 plugin，由 agent 選；比硬挑一個更不會讀錯。
