## 1. 測試

- [x] 1.1 `Tests/CheLiveDocsMCPTests/UpdateCloneTests.swift`（共用的 git 輔助移到 `GitTestCase.swift`）：以腳本本身跑三個 Example 的每一列；標記 `spec-example: local-copy-source / update takes the clone to the commit agreed on`、`update refuses and leaves the clone as it was`、`update that git stops partway`；每一列都比對檔案內容與拒絕的原因；驗證：測試通過，且逐一拿掉腳本的每個條件時對應的列失敗（Requirement: The look-up skill routes private repository documentation to local copies）
- [x] 1.2 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`、`Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：clone 的 `remoteVersion` 是 upstream 的 commit，沒有 upstream 時未知；副本是 repo 的哪個資料夾；標記 `spec-example: local-copy-source / clone upstream comparison`、`where a copy sits in its repository`；驗證：實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.3 `Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift`：本機副本的規則與 API schema 的對應都寫在 skill 裡；標記 `spec-example: local-copy-source / local copy rules in the skill`、`spec-example: explicit-doc-lookup / Argument-shape classification`、`finding a page of a repository in a local copy`；驗證：實作前失敗、實作後通過（Requirement: Explicit invocation routes deterministically by argument shape）

## 2. 實作

- [x] 2.1 [after: 1.2] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/CheLiveDocsMCP/GitInfo.swift`：git 查詢一次回報 upstream 的 commit 與落後數，clone 的來源帶 `remote_version`，每個來源帶 `repository_folder`；驗證：1.2 的測試通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 2.2 [after: 1.1, 1.3] `plugins/livedocs/skills/look-up/scripts/update-clone.sh`、`plugins/livedocs/skills/look-up/SKILL.md`、`README.md`：更新腳本、詢問前後的兩次呼叫、更新後只認同一份副本、在副本裡找檔案；驗證：1.1 與 1.3 的測試通過（Requirement: The look-up skill routes private repository documentation to local copies；Requirement: Explicit invocation routes deterministically by argument shape；Requirement: Local copies are listed only for a named repository that cannot be read remotely）
- [x] 2.3 [after: 2.1, 2.2] 全部測試通過；驗證：兩個測試套件結束碼 0
