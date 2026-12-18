## Problem

第 7 輪 verify（issue #64，comment 7839273276）留下 9 列：
- 安裝紀錄的路徑與讀檔路徑裡的 NUL 會被系統呼叫截斷。
- 單獨的 `~` 被展開成家目錄並掃描。
- clone-roots 把 U+2028 這類字元也當成換行。
- git 續行之後的縮排被算進值。
- replacement refs 讓已刪除的 commit 看起來還在。
- URL 的 userinfo 沒有驗證。
- 名稱含換行的檔名會讓清單多一項。
- 兩項測試不夠完整。

## Root Cause

NUL 只在 clone-roots 那一處擋了，其他進入系統呼叫的路徑沒有；分行用的是 Swift 的換行字元集合，不是檔案的位元組；幾處語法細節沒有照 git 與 RFC 3986。

## Proposed Solution

- 所有進入檔案系統呼叫的路徑排除 NUL。
- `~` 不展開。
- 只以 LF 分行。
- 照 git 跳過值開頭的空白。
- 設 `GIT_NO_REPLACE_OBJECTS=1`。
- 驗證 userinfo。
- 含控制字元的名稱不列出，另加一行計數。
- 補完整兩項測試。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift, Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift, README.md
  - New: (none)
  - Removed: (none)
