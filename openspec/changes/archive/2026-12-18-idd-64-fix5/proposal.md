## Problem

第 5 輪 verify（issue #64，comment 7838789570）留下 7 列：
- clone-roots 的一行被去掉空白，可能指到另一個沒被列出的資料夾。
- marketplace 改過來源之後，舊的安裝會被當成新 repo 的副本。
- 少了分隔 `/` 的位址也被當成根目錄讀。
- skill 更新後若查不到本機副本，就沒有版本可以引用。
- 值為 false 的 `worktreeConfig` 與規格的寫法不一致。
- 缺兩項測試。

## Root Cause

讀 clone-roots 時沿用了一般設定檔的習慣，去掉了空白。安裝紀錄本來就沒有記下安裝時的來源，規格卻寫得像能分辨。位址的分隔沒有寫成必要條件。

## Proposed Solution

- clone-roots 的一行照原樣使用。
- 規格寫明來源 repo 取自 marketplace 目前的清單，以及這項限制。
- 少了分隔 `/` 的位址視為格式錯誤。
- skill 補上版本寫未知的分支。
- `worktreeConfig` 只要出現就不跑 git。
- 補上兩項測試。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: (none)
  - Removed: (none)
