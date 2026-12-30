## Problem

這次 run 第 1 輪 verify（issue #64，comment 7845808809）留下 4 列：
- git 輸出去頭尾空白時，連分支名稱結尾的 U+00A0 也去掉。
- clone 的子目錄用 Swift 的字串比較排序，不是位元組順序。
- 家目錄路徑含 NUL 時仍交給 `fileExists`。
- 沒有只設 `extensions.partialClone` 的測試。

## Root Cause

輸出處理用了 `whitespacesAndNewlines`；排序沿用 `String` 的比較（依 Unicode 標準等價）；家目錄的備援檢查沒有先看 NUL；partial clone 的測試沒有涵蓋 extensions 那一支。資料夾清單的排序有同樣的字串比較問題。

## Proposed Solution

- git 輸出只去掉最後一個換行。
- clone 的子目錄與資料夾清單都依 UTF-8 位元組排序。
- 家目錄路徑含 NUL 時不採用 clone。
- 補上 `extensions.partialClone` 一列並做突變檢查。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - New: (none)
  - Removed: (none)
