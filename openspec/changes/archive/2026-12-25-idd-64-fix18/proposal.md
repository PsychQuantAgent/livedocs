## Problem

上一次 run 第 3 輪 verify（issue #64，comment 7901945819）留下 11 列。較嚴重的都在 skill 的 clone 更新指令：等待使用者確認期間換了分支、改了 upstream、加了 `commondir`，或 shell 開了實體路徑模式，更新就會作用在使用者沒有同意的對象上。

## Root Cause

`git pull` 依執行當下的分支、upstream、remote 與 hook 行事，使用者同意的內容沒有寫進指令；每輪補一個條件，下一輪就有另一個設定漏掉。

## Proposed Solution

- 使用者同意的是「這個資料夾從 commit X 到 commit Y」：`resolve_source` 對 clone 回報 Y（上次 fetch 時 upstream 的 commit，已在 clone 裡），skill 附的腳本只做這個快轉：不 fetch、不讀 upstream、不執行 clone 裡的任何東西、不動子模組、不覆寫不屬於 X 的檔案；拒絕時分支、commit 與檔案都和原來一樣。
- clone 自己的 `.git/config` 用封閉的允許清單判斷；使用者自己的 git 設定照常生效，文字照實寫。
- 更新後只認 `local.copy` 相同的那一份。
- 來源多回報 `repository_folder`，GitHub 網址對應到副本裡的檔案時照它算。
- 規格寫明共用的 HTTP client 不保存 cookie 是不帶 `repo` 時唯一的差異。
- skill 的文字測試補上 API schema 的對應與本機副本的規則。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，全部測試通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source, explicit-doc-lookup
- Affected code:
  - New: plugins/livedocs/skills/look-up/scripts/update-clone.sh, Tests/CheLiveDocsMCPTests/GitTestCase.swift, Tests/CheLiveDocsMCPTests/UpdateCloneTests.swift
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/CheLiveDocsMCP/GitInfo.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md, Tests/CheLiveDocsMCPTests/GitInfoTests.swift, Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - Removed: (none)
