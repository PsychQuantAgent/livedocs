## 1. 測試（新行為的測試先看到失敗；既有行為的測試把行為鎖住）

- [ ] 1.1 `Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift`：`resolve_source` 的 schema 中 `repo` 的型別允許字串與 null；標記 `spec-example: local-copy-source / repo in the schema`；驗證：`swift test --filter LocalCopyToolTests` 實作前失敗、實作後通過（Requirement: Local copies are listed only for a named repository that cannot be read remotely）
- [ ] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`~/` 加 U+0301 開頭的資料夾找得到 clone；clone-roots 路徑含 NUL 時找不到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.3 同檔：`[remote "origin" ]` 的 header 找不到；標記 `spec-example: local-copy-source / origin values`；驗證同 1.2（Requirement: Clones are found only under roots the user listed）
- [ ] 1.4 同檔：`standard` 依 `XDG_CONFIG_HOME` 與 `HOME` 選設定檔路徑；標記 `spec-example: local-copy-source / clone-roots location`；驗證同 1.2（Requirement: Clones are found only under roots the user listed）
- [ ] 1.5 同檔：名稱含 U+202E 的檔案不列出並計數；換行名稱的計數改新的文字；標記 `spec-example: local-copy-source / names the sanitization would change` 與 `spec-example: local-copy-source / names with control characters`；驗證同 1.2（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.6 同檔：不存在的 plugin 加 NUL 的位址拒為格式錯誤；標記 `spec-example: local-copy-source / NUL before lookup`；驗證同 1.2（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [ ] 2.1 [after: 1.2, 1.3, 1.4, 1.5, 1.6] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：header、清單名稱、位元組判斷、NUL；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 2.2 [after: 1.1] `Sources/CheLiveDocsMCP/Server.swift`：schema 的 `repo` 型別；驗證：`swift test --filter LocalCopyToolTests` 全過（Requirement: Local copies are listed only for a named repository that cannot be read remotely）

## 3. 文件與整體驗證

- [ ] 3.1 `README.md` 同步清單略過無法照原樣顯示的名稱；驗證：讀過與 requirement 一致（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 3.2 [after: 2.1, 2.2, 3.1] `swift test` 全部通過；驗證：結束碼 0
