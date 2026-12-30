## Problem

第 6 輪 verify（issue #64，comment 7839038753）留下 8 列：
- 含 NUL 的 clone-roots 行會被系統呼叫截斷。
- 規格寫「經過 symlink 離開根目錄就拒絕」，程式卻只檢查終點。
- clone 的 HEAD 沒有確認真的指到存在的 commit。
- GitHub URL 比對時去掉了引號內的空白。
- skill 沒寫明本機副本要跳過 `latest_version`。
- 缺 marketplace 改過來源的測試。
- README 有兩處不精確。

## Root Cause

輸入在交給系統呼叫之前，沒有排除 NUL；規格的文字比程式實際保證的範圍大；版本只解析了 ref，沒有確認物件存在。

## Proposed Solution

- 含 NUL 的行直接略過。
- 規格改寫成保證終點，並補連結鏈的測試。
- 以 `HEAD^{commit}` 確認 commit 存在。
- URL 比對不去空白。
- skill 跳過 `latest_version`。
- 補上兩項測試，修正 README。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: (none)
  - Removed: (none)
