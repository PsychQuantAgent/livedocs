## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`[core]` 裡有 `bare # note` 時找不到 clone；標記 `spec-example: local-copy-source / origin values`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.2 同檔：`alpha.md`、`alphabet.md` 以 `max_bytes` 12 列出時只有 `alpha.md` 與截斷說明；標記 `spec-example: local-copy-source / listing cut at whole names`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.3 同檔：可讀不可搜尋的資料夾列出時兩個項目都計數、不列出；標記 `spec-example: local-copy-source / entries whose kind cannot be told`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.4 同檔：含 `0xFF` 的路徑位元組解碼為 nil；標記 `spec-example: local-copy-source / path bytes that are not UTF-8`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.5 同檔：NUL 位址的測試改用計數定位器，斷言查找次數為零；標記 `spec-example: local-copy-source / NUL before lookup`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：整行截斷、鍵後的規則、無損解碼、`fstatat` 失敗計數；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 2.2 [after: 2.1] `swift test` 全部通過；驗證：結束碼 0
