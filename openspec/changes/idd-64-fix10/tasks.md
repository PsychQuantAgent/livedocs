## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：plugin 來源 `./` 加 U+0301 開頭時找得到；標記 `spec-example: local-copy-source / identity comparisons`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [x] 1.2 同檔：origin 尾端有 `/` 時找不到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.3 同檔：註解含 `0xE9` 位元組的設定仍找得到 clone；標記 `spec-example: local-copy-source / origin values`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.4 同檔：注入無法解碼的解析結果與開檔路徑，兩者的請求都被拒；標記 `spec-example: local-copy-source / path bytes that are not UTF-8`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：URL 不去 `/`、位元組解析設定、位元組判斷 `./`、可注入的解碼點；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [x] 2.2 [after: 2.1] `swift test` 全部通過；驗證：結束碼 0
