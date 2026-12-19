## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：從 SKILL.md 抽出更新指令，在 bash 與 zsh 下跑 Example 的七列；標記 `spec-example: local-copy-source / update command acts on the named clone`；驗證：實作前失敗、實作後通過（Requirement: The look-up skill routes private repository documentation to local copies）
- [ ] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`[include "path` 加 NUL 的設定不採用 clone、git 呼叫次數為零，並確認 git 把它讀成 `include.path`；標記 `spec-example: local-copy-source / origin values`；驗證：實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.3 同檔：經 symlink 列出的根目錄，`copy` 是實際路徑；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.4 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：五種設定各附加到真實 clone，經定位器與正式的 git 查詢讀到 `HEAD` 的 commit；標記 `spec-example: local-copy-source / settings that are none of these`；驗證：測試通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 2. 實作

- [ ] 2.1 [after: 1.2, 1.3] `Sources/LiveDocsCore/GitConfig.swift`、`Sources/LiveDocsCore/LocalCopy.swift`：含 NUL 的設定無效、`copy` 報實際路徑；驗證：1.2 與 1.3 的測試通過（Requirement: Clones are found only under roots the user listed）
- [ ] 2.2 [after: 1.1] `plugins/livedocs/skills/look-up/SKILL.md`：更新指令、失敗時的說法、GitHub URL 的路由；驗證：1.1 的測試通過，路由文字與 `explicit-doc-lookup` 的 Example 一致（Requirement: The look-up skill routes private repository documentation to local copies；Requirement: Explicit invocation routes deterministically by argument shape）
- [ ] 2.3 [after: 2.1, 2.2, 1.4] 全部測試通過；驗證：兩個測試套件結束碼 0
