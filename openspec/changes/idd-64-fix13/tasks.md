## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：檢出名為 `feature` 加 U+00A0 的分支、追蹤落後兩個 commit 的 `origin/main` 時，落後數是 2；標記 `spec-example: local-copy-source / upstream kinds`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：data outside the clone 補只設 `partialClone = origin` 的一列；標記 `spec-example: local-copy-source / data outside the clone`；驗證：`swift test --filter LocalCopyTests` 通過，且拿掉 `isPartialClone` 的 extensions 分支時失敗（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.3 同檔：以 `mkdir` 建立 `äa` 與 `a`、U+0308、`x` 兩個 clone，找到的是後者；標記 `spec-example: local-copy-source / clone order`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.4 同檔：家目錄路徑含 NUL 時找不到 clone，同一份設定用正常的家目錄則找得到；標記 `spec-example: local-copy-source / home that cannot be placed`；驗證同 1.3（Requirement: Clones are found only under roots the user listed）
- [ ] 1.5 同檔：`order/` 的清單依位元組順序；標記 `spec-example: local-copy-source / listing in byte order`；驗證同 1.3（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.3, 1.4, 1.5] `Sources/CheLiveDocsMCP/GitInfo.swift`、`Sources/LiveDocsCore/LocalCopy.swift`：git 輸出只去最後的換行、兩處排序改位元組順序、家目錄含 NUL 時不採用 clone；驗證：`swift test` 全過（三個 Requirement 同上）
- [ ] 2.2 [after: 2.1, 1.2] `swift test` 全部通過；驗證：結束碼 0
