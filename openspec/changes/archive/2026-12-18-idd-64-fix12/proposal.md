## Problem

第 12 輪 verify（issue #64，comment 7842607244）的第 1、3、4 列（第 2 列經維護者確認不成立）：
- `[remote.x "origin"]` 底下的 `promisor = true` 沒被認出，仍會對 partial clone 執行 git。
- `missing commit` 與 `replaced commit` 的測試用 `git init`，不是 Example 寫的 clone。
- 沒有測試確認版本查詢不讀使用者與系統的 git 設定。

## Root Cause

parser 遇到引號 subsection 時，把名稱裡的點留在 section 裡；git 則以完整鍵切開（第一個點之前是 section）。兩個測試沿用了 `git init` 的寫法；設定隔離只檢查了繼承的變數。

## Proposed Solution

- header 名稱含點又有引號 subsection 時，依 git 的方式切開 section 與 subsection（`git config -f --list` 實測）。
- 兩個測試改成 clone 之後在 clone 裡 commit。
- 新增測試：家目錄的 `.gitconfig` 與 `GIT_CONFIG_GLOBAL`、`GIT_CONFIG_SYSTEM` 都指向壞設定時，仍讀得到 HEAD。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/GitConfig.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - New: (none)
  - Removed: (none)
