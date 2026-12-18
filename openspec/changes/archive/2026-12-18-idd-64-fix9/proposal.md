## Problem

第 9 輪 verify（issue #64，comment 7841772255）留下 5 列：
- 清單在 `max_bytes` 截斷時，可能切開一個名稱。
- 鍵後面直接接註解的寫法，git 判為無效，parser 卻接受。
- 實際路徑以有損方式解碼。
- 判斷不出型態的項目被列成普通名稱。
- NUL 測試沒有確認定位器沒被呼叫。

## Root Cause

清單整份產生後，才以位元組截斷；兩處路徑解碼用 `String(cString:)`，無效的 UTF-8 會被替換字元取代；`fstatat` 失敗與「不是資料夾」共用同一條分支。

## Proposed Solution

- 清單以整行為單位截斷。
- 鍵後面只接受行尾或 `=`。
- 路徑用 `String(validatingCString:)` 解碼，失敗就拒絕。
- `fstatat` 失敗的項目計數、不列出。
- NUL 測試用計數的定位器。

## Success Criteria

- 每個新的 Example 都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - New: (none)
  - Removed: (none)
