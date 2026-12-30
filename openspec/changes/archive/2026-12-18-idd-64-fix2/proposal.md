## Problem

第 2 輪 verify（issue #64，comment 7834787390）留下 5 個 Blocking 與 6 個 In-scope fix：clone 的根目錄驗證與後續使用沒有綁在一起；`git -C` 會往上層找到別的 repo，repo 內的 `include` 與 alternates 也讓 git 讀到 clone 以外的資料；規格要求 `fetch_docs` 只讀 `resolve_source` 會列出的 plugin，程式沒有這個條件；任何帶 `url` 的 source 物件都能給出來源 repo；隱藏路徑以 Swift 字素判斷，`.` 加組合字元的檔名逃得過；不合法的安裝紀錄 key 與沒有版號的紀錄也會被列出；git 設定的 `\b` 解錯；look-up skill 的更新指令沒說路徑要當成一個引數；幾個測試沒有獨立觸發它要驗的分支。

## Root Cause

修正輪 1 的規格把保證寫得比程式能做到的寬（「`resolve_source` 會列出的 plugin」、「只讀 clone 裡的資料」），而程式只做到其中一部分；source 的種類與路徑的位元組判斷，規格與程式都沒有寫到這個細節。

## Proposed Solution

依維護者的決定（comment 7834892052）：

- 規格把 `fetch_docs` 的 plugin 條件改成「marketplace 紀錄認得出來源 repo」，不看遠端，讀檔不連網。
- clone 的根目錄以找到時驗證過的實際路徑為準，`.git/config` 從那裡讀、讀完再確認；呼叫途中被另一個本機程序替換的目錄寫明不在範圍內。
- git 以 `GIT_DIR`／`GIT_WORK_TREE` 指定 clone 自己的 `.git`；設定有 `include`／`includeIf` 或物件庫有 alternates 時不跑 git。
- source 物件依種類驗證：marketplace 認 `github`＋`repo` 與 `git`＋GitHub `url`；plugin 認 `github`＋`repo`、`url`／`git-subdir`＋GitHub `url`。
- 隱藏路徑以位元組判斷；安裝紀錄 key 兩段必須是合法位址字元、版號必須是非空字串；`\b` 解成退格字元；skill 寫明路徑要加引號。
- 補測試：解析與開檔之間被換成連結（測試用掛勾）、讀檔上限、本機內容的 UTF-8 截斷、工具路徑成功讀檔；拿掉重複標記。

## Non-Goals

- `fetch_docs` 回報這次讀到的副本與版本（另開 issue 追蹤）。
- 防護呼叫途中被另一個本機程序替換的目錄（要整條路徑以已開啟的目錄逐段開，維護者決定不做）。

## Success Criteria

- 每條改到的 requirement 的每個新 Example 都有帶標記、在修正前失敗的測試；`swift test` 全部通過。
- 下一輪 verify 沒有 Blocking。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift, Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: (none)
  - Removed: (none)
