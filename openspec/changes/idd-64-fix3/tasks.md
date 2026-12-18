## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：同一目錄兩筆紀錄、版號 `0.1.0` 與 `0.2.0` 時沒有本機副本；標記 `spec-example: local-copy-source / unreadable records yield no copy`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [ ] 1.2 同檔：port 不是數字、`.git/config` 是連結、`.git/config` 超過 1,000,000 bytes 三列找不到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [ ] 1.3 同檔：兩個列出的根目錄各有一個匹配的 clone，取檔案順序在前的；同一根目錄兩個匹配的子資料夾，取名稱在前的；標記 `spec-example: local-copy-source / clone order`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [ ] 1.4 同檔：`GitConfig.parse` 讀出的 origin 以 U+0008 結尾；標記 `spec-example: local-copy-source / escapes in origin`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [ ] 1.5 同檔：空的 `[include]`、`worktreeConfig = true`、`.git/objects` 是連結三種 clone，版本與遠端狀態為 nil、假的 git 沒被呼叫；標記 `spec-example: local-copy-source / data outside the clone`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.6 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：remote `other` 的分支被 fetch 對應到 `refs/remotes/origin/` 時回 nil；標記 `spec-example: local-copy-source / upstream kinds`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.7 同檔：環境帶 `GIT_SHALLOW_FILE` 與 `GIT_GRAFT_FILE` 時，`ProcessGitInfo.environment` 不含它們，upstream 計數仍是 2；標記 `spec-example: local-copy-source / inherited git variables`；驗證同 1.6（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.8 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`LocalPath.isInside` 把 U+00E9 與 `e`+U+0301 拼法的同名目錄當成不同；標記 `spec-example: local-copy-source / byte-wise root`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5, 1.8] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：版號一致、port 驗證、逐位元組路徑比較、`.git` 的連結與項目數、worktree config、空 `include` section；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 2.2 [after: 1.6, 1.7] `Sources/CheLiveDocsMCP/GitInfo.swift`：最小環境、upstream 的 remote 名稱；驗證：`swift test --filter GitInfoTests` 全過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 3. skill、文件與整體驗證

- [ ] 3.1 `plugins/livedocs/skills/look-up/SKILL.md` 改為以 argv 或單引號傳 `local.copy`；`README.md` 同步；驗證：讀過兩處文字與 requirement 一致（Requirement: The look-up skill routes private repository documentation to local copies）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [ ] 3.2 [after: 2.1, 2.2, 3.1] `swift test` 全部通過；驗證：結束碼 0
