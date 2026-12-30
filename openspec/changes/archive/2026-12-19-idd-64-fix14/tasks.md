## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift`：正式的 HTTP client 不存不送 cookie、沒有憑證儲存，經傳輸層替身的 GET 只帶 `User-Agent`；標記 `spec-example: local-copy-source / anonymous client`；驗證：`swift test --filter LocalCopyEngineTests` 實作前失敗、實作後通過（Requirement: Local copies are listed only for a named repository that cannot be read remotely）
- [x] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`GIT@github.com:` 找不到、`git@GitHub.com:` 找得到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [x] 1.3 同檔：home that cannot be placed 的四列，含放在無法搜尋的資料夾裡的家目錄；標記 `spec-example: local-copy-source / home that cannot be placed`；驗證同 1.2（Requirement: Clones are found only under roots the user listed）
- [x] 1.4 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：只存在 `packed-refs`、名稱含 `0xFF` 的分支落後兩個 commit 時判得出 2；標記 `spec-example: local-copy-source / upstream kinds`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.5 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：清單含 `a.md` 與目錄 `a`，依位元組順序；中途失敗的列舉在一個會列出的名稱之後才失敗；標記 `spec-example: local-copy-source / listing in byte order`、`spec-example: local-copy-source / listing that fails partway`；驗證：`swift test --filter LocalCopyTests` 通過（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `Sources/LiveDocsCore/HTTPClient.swift`、`Sources/LiveDocsCore/LocalCopy.swift`、`Sources/CheLiveDocsMCP/GitInfo.swift`：關掉 cookie 與憑證儲存、SCP 帳號精確比對、家目錄以 errno 區分、upstream 以 `%(HEAD)` 查；驗證：`swift test` 全過（四個 Requirement 同上）
- [x] 2.2 [after: 2.1, 1.5] `swift test` 全部通過；驗證：結束碼 0
