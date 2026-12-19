## Problem

這次 run 第 1 輪 verify（issue #64，comment 7870492337）留下 6 列：
- 更新 clone 之前沒有確認資料夾仍是使用者同意的那一個。
- 設定檔裡的 NUL 讓 git 與 parser 讀出不同的鍵，`include` 會漏過檢查。
- 更新失敗時，上次 fetch 的紀錄仍可能改變，規格卻寫什麼都不變。
- 列不出 git 的變數時，更新指令在 bash 裡照樣往下執行。
- 以私有 repo 的 GitHub URL 明確呼叫 skill 時，不會查本機副本。
- 五種 git 不這樣讀的設定只用替身測過。

## Root Cause

更新指令只核對「是不是某個工作樹的頂層」；parser 保留 NUL，git 以 C 字串截斷；`pull` 先 fetch 再判斷能否快轉；`unset $(…)` 的結果不反映內層指令；URL 路由只認 `docs_url`。

## Proposed Solution

- `local.copy` 報 clone 的實際路徑；指令核對路徑、頂層與 `HEAD`。
- 含 NUL 的設定檔視為無效。
- 規格與 skill 分開寫檔案與遠端紀錄的狀態。
- 先取得變數清單再清除。
- GitHub repository 頁面的 URL 走 `resolve_source{repo}`。
- 以真實 clone 測五種設定。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，全部測試通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source, explicit-doc-lookup
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, plugins/livedocs/skills/look-up/SKILL.md, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - New: (none)
  - Removed: (none)
