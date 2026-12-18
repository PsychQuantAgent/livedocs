## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：四種 `CLAUDE_CONFIG_DIR` 對應的紀錄目錄，相對路徑時 `~/.claude` 裡的安裝也找不到；標記 `spec-example: local-copy-source / plugin records location`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [x] 1.2 同檔：origin values 新增 header 內的 CR 與值結尾的 form feed 兩列；標記 `spec-example: local-copy-source / origin values`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.3 同檔：每一列的位元組由 parser 與 `git config -f` 各讀一次，結果相同且等於表中的值；標記 `spec-example: local-copy-source / blanks as git reads them`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.4 同檔：版號比較新增超過 `Int` 範圍與前導零兩列；標記 `spec-example: local-copy-source / plugin version comparison`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.5 同檔：注入讀到第一個項目後就失敗的列舉，請求被拒；同一個請求用實際的列舉則列得出來；標記 `spec-example: local-copy-source / listing that fails partway`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：設定目錄可為空、CR 的空白規則、任意長度的版號、列舉失敗即拒絕；驗證：`swift test --filter LocalCopyTests` 全過（四個 Requirement 同上）
- [x] 2.2 [after: 2.1] `README.md` 寫明 `CLAUDE_CONFIG_DIR` 的三種情形；驗證：README 的那一行與規格一致
- [x] 2.3 [after: 2.2] `swift test` 全部通過；驗證：結束碼 0
