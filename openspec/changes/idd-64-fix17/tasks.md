## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：更新指令的 Example 加上「同一 commit 的另一份 clone」與「子模組更新會失敗」兩列，被拒的情形都比對 `origin/main`；標記 `spec-example: local-copy-source / update command acts on the named clone`；驗證：實作前失敗、實作後通過（Requirement: The look-up skill routes private repository documentation to local copies）
- [ ] 1.2 同檔：upstream 的分支名稱以 U+0301 開頭時，落後數是 2；標記 `spec-example: local-copy-source / upstream kinds`；驗證：實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 1.3 `Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift`：skill 依序寫出四種形狀，URL 規則裡依序寫出 GitHub、docs_url、API schema 的路由；標記 `spec-example: explicit-doc-lookup / Argument-shape classification`；驗證：實作前失敗、實作後通過（Requirement: Explicit invocation routes deterministically by argument shape）

## 2. 實作

- [ ] 2.1 [after: 1.2] `Sources/CheLiveDocsMCP/GitInfo.swift`：upstream 的前綴以位元組比對；驗證：1.2 的測試通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [ ] 2.2 [after: 1.1, 1.3] `plugins/livedocs/skills/look-up/SKILL.md`：更新前記下 `.git` 的目錄編號、指令核對它並略過子模組、失敗時以版本判斷、GitHub URL 先查 `repo`；驗證：1.1 與 1.3 的測試通過（Requirement: The look-up skill routes private repository documentation to local copies；Requirement: Explicit invocation routes deterministically by argument shape）
- [ ] 2.3 [after: 2.1, 2.2] 全部測試通過；驗證：兩個測試套件結束碼 0
