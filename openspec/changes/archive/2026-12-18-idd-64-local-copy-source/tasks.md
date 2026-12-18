## 1. 本機副本定位與讀檔的測試（LiveDocsCore，先寫、先看到失敗）

- [x] 1.1 在 `Tests/LiveDocsCoreTests/LocalCopyTests.swift` 加測試：一個 marketplace 用相對路徑 source 與 `github` 物件 source 時，依 `owner/name` 不分大小寫精確比對找得到或找不到已安裝的 plugin，表格每一列一個斷言；標記 `spec-example: local-copy-source / identity comparisons`；驗證：`swift test --filter LocalCopyTests` 在實作前失敗、實作後通過
- [x] 1.2 同檔加測試：`installed_plugins.json` 缺、不是 JSON、marketplace 沒有紀錄、安裝目錄不存在、安裝目錄的 realpath 在 plugin cache 之外，五種都回「沒有本機副本」且不拋錯；標記 `spec-example: local-copy-source / unreadable records yield no copy`；驗證同 1.1
- [x] 1.3 同檔加測試：clone-roots 檔不存在、列出上層資料夾、列出 clone 本身、clone 在兩層以下、相對路徑、`#` 註解、`git@` 形式的 origin、非 github host，八種情況的找到與否；標記 `spec-example: local-copy-source / clone lookup cases`；驗證同 1.1
- [x] 1.4 同檔加測試：同一個 repo 同時有已安裝的 plugin 與列出的 clone 時只回 plugin；標記 `spec-example: local-copy-source / plugin before clone`；驗證同 1.1
- [x] 1.5 同檔加測試：已安裝版號與 marketplace 版號的比較（相同、較新、`0.10.0` 對 `0.9.0`、缺、非數字）得出 no / yes / no / unknown / unknown；標記 `spec-example: local-copy-source / plugin version comparison`；驗證同 1.1
- [x] 1.6 同檔加測試：用假的 `GitInfoReading` 回 `0`、`3`、失敗，clone 來源的 `remoteNewer` 是 false / true / nil；標記 `spec-example: local-copy-source / clone upstream comparison`；驗證同 1.1
- [x] 1.7 同檔加測試：`LocalCopyReader` 對檔案、資料夾、空路徑、`..` 出界、symlink 出界、symlink 在根內、絕對路徑、超過 10,000,000 bytes、非 UTF-8，九種情況的讀到或拒絕；標記 `spec-example: local-copy-source / path boundary cases`；驗證同 1.1
- [x] 1.8 同檔加測試：根目錄有 `README.md`、`.claude-plugin/`、`references/`、`skills/` 時，資料夾清單依序是 `README.md`、`references/`、`skills/`；標記 `spec-example: local-copy-source / directory listing`；驗證同 1.1
- [x] 1.9 同檔加測試：檔案含 ANSI escape 與 RTL override 字元，讀出的內容不含它們；標記 `spec-example: local-copy-source / content is sanitized`；驗證同 1.1
- [x] 1.10 同檔加測試：`local+plugin://missing-plugin@example-market/README.md` 被拒，錯誤訊息含該位址；標記 `spec-example: local-copy-source / unknown copy`；驗證同 1.1

## 2. 本機副本定位與讀檔的實作（LiveDocsCore）

- [x] 2.1 [after: 1.1, 1.2, 1.4, 1.5] 新增 `Sources/LiveDocsCore/LocalCopy.swift`：`LocalCopy`、協定 `LocalCopyLocating`、`LocalCopyLocator` 讀 Claude 目錄的 `known_marketplaces.json`、marketplace clone 的 `.claude-plugin/marketplace.json`、`installed_plugins.json`，依身分找已安裝的 plugin，版號取安裝紀錄，安裝目錄須存在且 realpath 在 `<Claude 目錄>/plugins/cache/` 內，紀錄壞掉時回空；驗證：1.1、1.2、1.4、1.5 通過（Requirement: Installed plugins are found by repository identity from local records；Decision: 定位器在 LiveDocsCore，git 資訊由 MCP 層注入）
- [x] 2.2 [after: 1.3, 1.6, 2.1] 同檔加 clone 查找：讀 clone-roots 檔（XDG 路徑、`~/` 展開、註解與相對路徑略過），只看列出的資料夾本身與下一層，比對 `.git/config` 的 origin，`GitInfoReading` 注入 HEAD 與落後 upstream 的 commit 數；沒有 plugin 時才找 clone；驗證：1.3、1.4、1.6 通過（Requirement: Clones are found only under roots the user listed；Requirement: A local-copy source states which copy it is and the remote as of the last sync；Decision: clone 根目錄放在 XDG 設定檔，不用環境變數）
- [x] 2.3 [after: 1.7, 1.8, 1.9, 1.10, 2.2] 同檔加 `LocalCopyReader`：解析 `local+plugin://` 與 `local+clone://` 位址、重新定位副本、realpath 邊界、10,000,000 bytes 上限、UTF-8、`TextSanitize.forModel` 與 `truncateUTF8`、資料夾清單（排序、`/`、不含 `.` 開頭、最多 500）、找不到副本時的錯誤；驗證：1.7 到 1.10 通過（Requirement: fetch_docs reads a local copy only inside its root）

## 3. resolve_source 與 fetch_docs 的測試（先寫、先看到失敗）

- [x] 3.1 在 `Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift` 加測試：假的 HTTP client 對 repo 頁面回 200 時只列 `repoReadme`、沒有 `localCopy`；標記 `spec-example: local-copy-source / public repository with an installed copy`；驗證：`swift test --filter LocalCopyEngineTests` 實作前失敗、實作後通過
- [x] 3.2 同檔加測試：回 404 且有已安裝的 plugin 時列出一個 `localCopy`，url 是 `local+plugin://docs-plugin@example-market/`；標記 `spec-example: local-copy-source / private repository with an installed copy`；驗證同 3.1
- [x] 3.3 同檔加測試：回 404 且沒有本機副本時沒有 `localCopy`；標記 `spec-example: local-copy-source / unreadable repository without a local copy`；驗證同 3.1
- [x] 3.4 同檔加測試：沒傳 `repo` 時記錄型的假定位器沒有被呼叫；標記 `spec-example: local-copy-source / no repo argument`；驗證同 3.1
- [x] 3.5 在 `Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift` 加測試：`repo` 的四個錯誤形式都回工具錯誤，訊息寫出 `owner/name`；並斷言 `localCopy` 來源的 JSON 帶 `local` 物件、其他來源不帶；標記 `spec-example: local-copy-source / malformed repo argument`；驗證：`swift test --filter LocalCopyToolTests` 實作前失敗、實作後通過

## 4. resolve_source 與 fetch_docs 的實作

- [x] 4.1 [after: 2.3, 3.1, 3.2, 3.3, 3.4] `DiscoveryRequest` 加 `repo`、`DiscoveryEngine.init(http:localCopies:)`、`SourceKind.localCopy`、`DiscoverySource.local`；`resolveSources` 給了 `repo` 時匿名 GET repo 頁面，2xx 列 `repoReadme`，否則列定位器找到的副本；沒傳 `repo` 時不碰定位器；驗證：3.1 到 3.4 通過，既有 `EngineTests` 不改斷言仍全過（Requirement: Local copies are listed only for a named repository that cannot be read remotely；Decision: repo 用新參數，不沿用 docs_url；Decision: 遠端讀不讀得到，看 github.com 上的 repo 頁面）
- [x] 4.2 [after: 3.5, 4.1] `Server.swift`：`resolve_source` 收 `repo` 並驗證形式、`fetch_docs` 遇到 `local+plugin://`、`local+clone://` 走 `LocalCopyReader`、`localCopy` 來源的 JSON 帶 `local` 物件、兩個工具的描述寫明新參數與位址、MCP 層以 `ProcessRunner` 實作 `GitInfoReading`（只跑 `git rev-parse HEAD` 與 `git rev-list --count HEAD..@{upstream}`）；驗證：3.5 通過，`swift test` 全過

## 5. look-up skill 與文件

- [x] 5.1 [after: 4.2] `plugins/livedocs/skills/look-up/SKILL.md` 的 has-local 加「私有 repo 的文件」：傳 `repo` 給 `resolve_source`、用 `fetch_docs` 讀 `localCopy`、遠端較新時先問要不要更新且由 agent 在同意後執行、`remote_newer` 為 null 時照實說；驗證：內容審閱（對照規格的 look-up skill requirement，No executable check；Requirement: The look-up skill routes private repository documentation to local copies）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [x] 5.2 [after: 4.2] `README.md` 寫明 `repo` 參數、兩種本機位址、clone-roots 設定檔的位置與格式、只讀本機與不用帳號；驗證：內容審閱，文中只用代稱、不含本機絕對路徑
- [x] 5.3 [after: 5.1, 5.2] 本機 CI：`swift test` 全過，新測試檔都帶 `spec-example:` 標記；驗證：`swift test` 的輸出與 `grep -r "spec-example: local-copy-source" Tests` 列出 15 個 Example

## 6. 安全審查的追加（apply 途中）

- [x] 6.1 [after: 2.3] 依背景安全審查補上兩條限制並寫進規格：`fetch_docs` 拒絕任何一段以 `.` 開頭的路徑（請求與解析後的實際路徑都檢查），clone 的 real path 等於或包含家目錄時不採用；在 1.3、1.7 的測試加對應的列（`spec-example: local-copy-source / clone lookup cases`、`spec-example: local-copy-source / path boundary cases`）；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: fetch_docs reads a local copy only inside its root；Requirement: Clones are found only under roots the user listed）
- [x] 6.2 [after: 6.1] 依 spectra-verify 的意見：安裝目錄等於 plugin cache 本身時不採用（規格與 1.2 加一列）；補定位器實際產生的位址、從 clone 讀檔與 clone 位址出界、500 個名稱上限的測試；proposal 與 design 的名稱對齊程式；`parseRepo` 移到自己的註解下；驗證：`swift test` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: fetch_docs reads a local copy only inside its root）
