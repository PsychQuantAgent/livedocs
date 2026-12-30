## Problem

第 4 輪 verify（issue #64，comment 7835585056）留下 8 列：
- 有多個 `url` 的 `origin` 取了最後一個，git fetch 卻用第一個。
- marketplace 裡同名的 plugin 取了第一筆。
- 規格沒有列出 `partialclonefilter` 與 `http-alternates` 兩個不跑 git 的條件。
- `.git` 裡讀不到的檔案沒有擋。
- 檔首帶 BOM 的設定會讓 clone 消失。
- 位址以 Swift 的字切開。
- skill 沒有更新失敗的分支。
- 兩個邊界測試不能區分拒絕的原因。

## Root Cause

身分不明的紀錄（多個 url、同名的 plugin）被取其中一筆，而不是當成判斷不了；規格與程式各漏寫了幾個條件；位址仍有一處用 Swift 文字的語意切開。

## Proposed Solution

- 多個 `url`、同名 plugin 一律不採用。
- 兩個條件寫進規格。
- `.git` 的掃描加上可讀性檢查。
- 忽略檔首 BOM。
- 位址以位元組 `0x2F` 切開。
- skill 補上失敗的分支。
- 補上能區分拒絕原因的測試資料。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: (none)
  - Removed: (none)
