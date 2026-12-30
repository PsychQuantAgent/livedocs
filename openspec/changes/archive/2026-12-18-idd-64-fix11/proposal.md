## Problem

第 11 輪 verify（issue #64，comment 7842258517）留下 4 列：
- `CLAUDE_CONFIG_DIR` 是相對路徑時，默默改讀 `~/.claude`。
- 單獨的 CR git 當成空白，parser 沒有。
- 數字超過 `Int` 範圍的版號被判為無法比較。
- 列舉資料夾讀到一半失敗時，回傳不完整的清單。

## Root Cause

設定目錄的解析把非絕對路徑與沒設定當成同一種情形；parser 的空白只認空格與 tab；版號每段轉成 `Int`；`readdir` 回傳空值時沒有分辨讀完與失敗。

## Proposed Solution

- 規格寫明安裝紀錄的位置，非絕對路徑不讀任何紀錄。
- 行首、header 名稱與引號之間、值裡把單獨的 CR 當空白（用 git 2.55.0 實測過；form feed 不是空白）。
- 版號每段去掉前導零後依位數與數字比較。
- `readdir` 失敗就拒絕請求；列舉可注入，供測試使用。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, README.md
  - New: (none)
  - Removed: (none)
