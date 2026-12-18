## Problem

第 8 輪 verify（issue #64，comment 7841482222）留下 7 列：
- git 判為無效的 `[remote "origin" ]` 仍被接受。
- 清單裡的名稱經清理後可能改寫，讀不回同一個項目。
- `~/` 以 Swift 的字判斷。
- schema 不允許 `repo: null`。
- 含 NUL 的位址在定位之後才拒絕。
- clone-roots 設定檔路徑沒有檢查 NUL。
- 設定檔路徑的選擇沒有測試。

## Root Cause

幾個語法與輸入邊界仍依 Swift 文字語意或寬鬆的解析處理；清單在選出名稱之後才清理，顯示的名稱可能不是實際的名稱。

## Proposed Solution

- header 照 git 的規則。
- 清單只列出清理後不變的名稱。
- 以位元組判斷 clone-roots 的開頭。
- schema 宣告 string 或 null。
- NUL 在定位前就擋。
- 設定檔路徑檢查 NUL。
- 補上 `standard` 的測試。

## Success Criteria

- 每個新的 Example 都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Sources/CheLiveDocsMCP/Server.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift, README.md
  - New: (none)
  - Removed: (none)
