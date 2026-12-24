## Problem

第 10 輪 verify（issue #64，comment 7842018177）留下 4 列：
- URL 比對默默去掉尾端的 `/`。
- 整份 git 設定被要求必須是 UTF-8。
- marketplace 的 `./` 以 Swift 的字判斷。
- 非 UTF-8 路徑的測試沒有驗證到請求被拒。

## Root Cause

URL 比對做了規格沒有寫的正規化；設定檔沿用文字讀取，git 卻是以位元組讀；解碼點寫死在讀檔流程裡，測試無法注入。

## Proposed Solution

- URL 不去尾端 `/`。
- 設定檔以位元組解析，每個位元組對應一個字元。
- `./` 以位元組判斷。
- 讀檔的兩個解碼點改成可注入的參數，測試注入解碼失敗的結果。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift
  - New: (none)
  - Removed: (none)
