## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：從 SKILL.md 抽出更新指令那一行，在 bash 與 zsh 下帶著指向另一個 clone 的 `GIT_DIR`、`GIT_WORK_TREE`、`GIT_INDEX_FILE` 執行，只有指定的 clone 被更新；對子目錄執行時失敗且不更新；標記 `spec-example: local-copy-source / update command acts on the named clone`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: The look-up skill routes private repository documentation to local copies）
- [x] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：五種 git 不認的設定都照常執行 git、讀得到版本；標記 `spec-example: local-copy-source / settings that are none of these`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.3 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：what HEAD names 的三列；標記 `spec-example: local-copy-source / what HEAD names`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.4 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`ssh://` 形式的 origin 找得到 clone；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：`swift test --filter LocalCopyTests` 通過，且從允許的 scheme 拿掉 `ssh` 時失敗（Requirement: Clones are found only under roots the user listed）

## 2. 實作

- [x] 2.1 [after: 1.1] `plugins/livedocs/skills/look-up/SKILL.md`：clone 的更新改成一行固定的指令；驗證：1.1 的測試通過（Requirement: The look-up skill routes private repository documentation to local copies）
- [x] 2.2 [after: 1.2, 1.3] `Sources/LiveDocsCore/GitConfig.swift`、`Sources/CheLiveDocsMCP/GitInfo.swift`：完整鍵判斷、`HEAD` 的 commit 由標記取得；驗證：1.2 與 1.3 的測試通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 2.3 [after: 2.1, 2.2, 1.4] `swift test` 全部通過；驗證：結束碼 0
