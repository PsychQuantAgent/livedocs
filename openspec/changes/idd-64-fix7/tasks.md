## 1. 測試（新行為的測試先看到失敗；既有行為的測試把行為鎖住）

- [ ] 1.1 `Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift`：探測的替身記錄所有請求的方法、網址與 header，斷言只有一筆不帶 `Authorization`、`Cookie` 的 GET；標記 `spec-example: local-copy-source / anonymous probe answers`；驗證：`swift test --filter LocalCopyEngineTests` 通過（Requirement: Local copies are listed only for a named repository that cannot be read remotely）
- [ ] 1.2 `Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift`：同一 repo 的兩個已安裝 plugin 經工具列出兩個位址，各自讀到自己的 `README.md`；標記 `spec-example: local-copy-source / two installed plugins of one repository`；驗證：`swift test --filter LocalCopyToolTests` 通過（Requirement: Local copies are listed only for a named repository that cannot be read remotely）
- [ ] 1.3 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：安裝路徑含 NUL 而前段是真的安裝目錄時沒有本機副本；標記 `spec-example: local-copy-source / unreadable records yield no copy`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [ ] 1.4 同檔：`~` 而家目錄有直屬 clone 時找不到；U+2028 的資料夾名稱照原樣；userinfo 有空白的 origin 找不到、合法的 userinfo 與 port 找得到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證同 1.3（Requirement: Clones are found only under roots the user listed）
- [ ] 1.5 同檔：反斜線續行到縮排的下一行的 origin 找得到；標記 `spec-example: local-copy-source / origin values`；驗證同 1.3（Requirement: Clones are found only under roots the user listed）
- [ ] 1.6 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：HEAD 的 commit 被 `git replace` 取代、原物件刪掉後版本為 nil；標記 `spec-example: local-copy-source / replaced commit`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.7 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：含 NUL 的讀檔路徑被拒為格式錯誤；標記 `spec-example: local-copy-source / path boundary cases`；驗證同 1.3（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.8 同檔：名稱含換行的檔案不列出，另有一行計數；標記 `spec-example: local-copy-source / names with control characters`；驗證同 1.3（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [ ] 2.1 [after: 1.3, 1.4, 1.5, 1.7, 1.8] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：NUL、`~`、LF 分行、值開頭空白、userinfo、控制字元的名稱；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 2.2 [after: 1.6] `Sources/CheLiveDocsMCP/GitInfo.swift`：`GIT_NO_REPLACE_OBJECTS=1`；驗證：`swift test --filter GitInfoTests` 全過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 3. 文件與整體驗證

- [ ] 3.1 `README.md` 同步 clone-roots 的分行與 `~`、清單略過控制字元名稱；驗證：讀過與 requirement 一致（Requirement: Clones are found only under roots the user listed）
- [ ] 3.2 [after: 2.1, 2.2, 3.1] `swift test` 全部通過；驗證：結束碼 0
