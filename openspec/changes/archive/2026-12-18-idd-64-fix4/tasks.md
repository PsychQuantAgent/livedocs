## 1. 測試（先寫、先看到失敗）

- [x] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：marketplace 清單把同一個 plugin 列兩次（來源不同）時沒有本機副本；標記 `spec-example: local-copy-source / unreadable records yield no copy`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Installed plugins are found by repository identity from local records）
- [x] 1.2 同檔：檔首帶 BOM 的設定找得到、兩個 `url` 的 origin 找不到；標記 `spec-example: local-copy-source / origin values`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [x] 1.3 同檔：只設 `partialclonefilter`、`objects/info/http-alternates` 存在、`.git` 裡有讀不到的檔案，三種都不跑 git；標記 `spec-example: local-copy-source / data outside the clone`；驗證同 1.1（Requirement: A local-copy source states which copy it is and the remote as of the last sync）
- [x] 1.4 同檔：根目錄下以 U+0301 開頭的檔名讀得到；`../other-plugin/secret.md` 有真的檔案時仍被拒、`/etc/hosts` 在副本內有同名檔時仍回 `outsideRoot`；標記 `spec-example: local-copy-source / path boundary cases`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `Sources/LiveDocsCore/LocalCopy.swift`、`Sources/LiveDocsCore/GitConfig.swift`：同名 plugin、多個 url、BOM、`.git` 可讀性、位元組切位址；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Installed plugins are found by repository identity from local records；Requirement: Clones are found only under roots the user listed；Requirement: A local-copy source states which copy it is and the remote as of the last sync；Requirement: fetch_docs reads a local copy only inside its root）

## 3. skill、文件與整體驗證

- [x] 3.1 `plugins/livedocs/skills/look-up/SKILL.md` 補更新失敗的分支；`README.md` 同步；驗證：讀過兩處文字與 requirement 一致（Requirement: The look-up skill routes private repository documentation to local copies）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [x] 3.2 [after: 2.1, 3.1] `swift test` 全部通過；驗證：結束碼 0
