## 1. 測試（先寫、先看到失敗）

- [ ] 1.1 `Tests/LiveDocsCoreTests/LocalCopyTests.swift`：clone-roots 一行是 `~/code` 加 NUL 加 `/elsewhere` 時找不到 clone；標記 `spec-example: local-copy-source / clone lookup cases`；驗證：`swift test --filter LocalCopyTests` 實作前失敗、實作後通過（Requirement: Clones are found only under roots the user listed）
- [ ] 1.2 同檔：引號內有前導空白的 origin 找不到；標記 `spec-example: local-copy-source / origin values`；驗證同 1.1（Requirement: Clones are found only under roots the user listed）
- [ ] 1.3 同檔：marketplace 改過來源後，舊 repo 找不到、新 repo 找到同一個安裝目錄與版號；標記 `spec-example: local-copy-source / listing changed after install`；驗證同 1.1（Requirement: Installed plugins are found by repository identity from local records）
- [ ] 1.4 同檔：經過根目錄外再回到根目錄內的連結鏈讀到根目錄內的檔案；標記 `spec-example: local-copy-source / path boundary cases`；驗證同 1.1（Requirement: fetch_docs reads a local copy only inside its root）
- [ ] 1.5 `Tests/CheLiveDocsMCPTests/GitInfoTests.swift`：刪掉 HEAD 的 commit 物件後版本為 nil；標記 `spec-example: local-copy-source / missing commit`；驗證：`swift test --filter GitInfoTests` 實作前失敗、實作後通過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `Sources/LiveDocsCore/LocalCopy.swift`：NUL 的行略過、URL 比對不去空白；驗證：`swift test --filter LocalCopyTests` 全過（Requirement: Clones are found only under roots the user listed）
- [ ] 2.2 [after: 1.5] `Sources/CheLiveDocsMCP/GitInfo.swift`：以 `HEAD^{commit}` 讀版本；驗證：`swift test --filter GitInfoTests` 全過（Requirement: A local-copy source states which copy it is and the remote as of the last sync）

## 3. skill、文件與整體驗證

- [ ] 3.1 `plugins/livedocs/skills/look-up/SKILL.md` 寫明本機副本跳過 `latest_version`；`README.md` 註明 `fetch_top` 的例外、分開寫不跑 git 與 upstream 無法比較；驗證：讀過兩處文字與 requirement 一致（Requirement: The look-up skill routes private repository documentation to local copies）
  - spectra-exclude: local-copy-source / A private plugin's references are read locally | the skill is prose the model follows; a test can only check that words exist in the file, not that the model routes by them
- [ ] 3.2 [after: 2.1, 2.2, 3.1] `swift test` 全部通過；驗證：結束碼 0
