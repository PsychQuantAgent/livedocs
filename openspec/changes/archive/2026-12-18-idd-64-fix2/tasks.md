## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：identity 表加 `{"source": "github"}`、`npm` 帶 url、`git-subdir` 三列；標記 `spec-example: local-copy-source / identity comparisons`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [x] 1.2 同檔：marketplace source 是 `directory`、key 含空白、紀錄沒有版號，三種都沒有本機副本；標記 `spec-example: local-copy-source / unreadable records yield no copy`；驗證同 1.1（Requirement: Installed plugins are found by repository identity from local records）
- [x] 1.3 同檔：引號加註解、`\` 續行、結尾 `\b` 三種 origin 寫法的找到與否；標記 `spec-example: local-copy-source / origin values`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.4 同檔：`[include]`、`[includeIf …]`、`objects/info/alternates` 三種 clone 找得到、版本與遠端狀態為 nil、假的 git 沒被呼叫；標記 `spec-example: local-copy-source / data outside the clone`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.5 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：外層 repo 有 commit、內層資料夾的 `.git` 是空資料夾，`ProcessGitInfo` 對內層回 nil；標記 `spec-example: local-copy-source / no other repository`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.6 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：`.` 加 U+0301 開頭的檔名被拒、也不出現在清單；標記 `spec-example: local-copy-source / path boundary cases`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [x] 1.7 同檔：經由測試掛勾在解析後、開檔前把 `references` 換成指向根目錄外的連結，請求被拒；標記 `spec-example: local-copy-source / replaced between check and open`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [x] 1.8 同檔：`éééé` 以 `max_bytes` 5 讀出是 `éé` 加上截斷說明；`LocalPath.readAll` 對 100 byte 的檔以上限 10 只讀 10 byte；標記 `spec-example: local-copy-source / truncated local content`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [x] 1.9 `Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift`：經由 `execute(name:args:)` 對 `fetch_docs` 送本機位址，成功讀到檔案內容；拿掉 `testMalformedRepoArgument` 重複的標記；標記 `spec-example: local-copy-source / path boundary cases`；驗證：`swift test --filter LocalCopyToolTests` 通過（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.6, 1.7, 1.8] `Sources/LiveDocsCore/LocalCopy.swift` 與 `Sources/LiveDocsCore/GitConfig.swift`：source 種類驗證、key 與版號檢查、clone 根目錄綁定、include／alternates 不跑 git、位元組的隱藏判斷、測試掛勾、`\b`；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: Clones are found only under roots the user listed；Requirement: fetch_docs reads a local copy only inside its root）
- [x] 2.2 [after: 1.5] `Sources/CheLiveDocsMCP/GitInfo.swift`：以 `GIT_DIR`／`GIT_WORK_TREE` 指定 clone 的 `.git`；驗證：`swift test --filter GitInfoTests` 全過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 3. skill、文件與整體驗證

- [x] 3.1 `plugins/livedocs/skills/look-up/SKILL.md` 寫明 `local.copy` 當成一個引數（加引號）；`README.md` 同步 source 種類、include／alternates 與 `fetch_docs` 不看遠端；驗證：讀過兩處文字與 requirement 一致（Requirement: The look-up skill routes private repository documentation to local copies）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [x] 3.2 [after: 2.1, 2.2, 3.1] `swift test` 全部通過；驗證：結束碼 0
