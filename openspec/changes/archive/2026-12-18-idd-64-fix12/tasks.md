## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：五種 header 的完整鍵名由 parser 與 `git config -f --name-only --list` 各讀一次，結果相同且等於表中的值；標記 `spec-example: local-copy-source / keys as git names them`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [x] 1.2 同檔：data outside the clone 新增 `[remote.x "origin"]` 帶 `promisor = true` 一列，git 呼叫次數為零；標記 `spec-example: local-copy-source / data outside the clone`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.3 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：`testMissingCommit` 與 `testReplacedCommit` 改成 clone 之後在 clone 裡 commit；標記沿用；驗證：`swift test --filter GitInfoTests` 通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.4 同檔：家目錄的 `.gitconfig`、`GIT_CONFIG_GLOBAL`、`GIT_CONFIG_SYSTEM` 都指向壞設定時，版本仍是 HEAD 的 commit，傳給 git 的環境帶 `GIT_CONFIG_NOSYSTEM=1` 與 `GIT_CONFIG_GLOBAL=/dev/null`；標記 `spec-example: local-copy-source / user and system git configuration`；驗證：`swift test --filter GitInfoTests` 通過，且拿掉 `GIT_CONFIG_GLOBAL` 那一行時失敗（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `Sources/LiveDocsCore/GitConfig.swift`：名稱含點又有引號 subsection 的 header 依 git 的方式切開；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Clones are found only under roots the user listed）
- [x] 2.2 [after: 2.1, 1.3, 1.4] `swift test` 全部通過；驗證：結束碼 0
