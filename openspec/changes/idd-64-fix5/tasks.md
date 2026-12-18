## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`~/code `（尾端空白）與 `~/code` 都有 clone 時，列出前者找到前者；`.git/config` 是資料夾時找不到；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.2 同檔：`worktreeConfig = false` 的 clone 不跑 git；標記 `spec-example: local-copy-source / data outside the clone`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.3 同檔：沒有分隔 `/` 的 plugin 與 clone 位址被拒為格式錯誤，帶 `/` 的根目錄位址列出項目；標記 `spec-example: local-copy-source / address separators`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.4 同檔：`git` 來源的 marketplace 正向案例移到 identity 測試；標記 `spec-example: local-copy-source / identity comparisons`；驗證同 1.1（Requirement: Installed plugins are found by repository identity from local records）

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：clone-roots 不去空白、位址分隔必要、`worktreeConfig` 看有無；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Clones are found only under roots the user listed；Requirement: A local-copy source states which copy it is and the remote as of the last sync；Requirement: fetch_docs reads a local copy only inside its root）

## 3. skill、文件與整體驗證

- [ ] 3.1 `plugins/livedocs/skills/look-up/SKILL.md` 補版本未知的分支；`README.md` 寫明 clone-roots 一行照原樣、來源取自目前清單的限制；驗證：讀過兩處文字與 requirement 一致（Requirement: The look-up skill routes private repository documentation to local copies；Requirement: Installed plugins are found by repository identity from local records）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [ ] 3.2 [after: 2.1, 3.1] `swift test` 全部通過；驗證：結束碼 0
