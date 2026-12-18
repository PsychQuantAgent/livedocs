## Problem

這次 run 第 2 輪 verify（issue #64，comment 7846161850）留下 6 列：
- 家目錄沒有搜尋權限時，`realpath` 與 `fileExists` 都失敗，clone 仍被採用。
- SCP 形式把帳號 `git` 也當成不分大小寫。
- 分支名稱經過 `String` 再傳回 git，非 UTF-8 的名稱會變掉。
- 探測請求不帶 `Cookie` 沒有在傳輸層驗證；實測 ephemeral session 會送出先前收到的 cookie。
- 清單排序的測試沒有區分目錄結尾的 `/`。
- 清單中途失敗的測試可能只讀到 `.`。

## Root Cause

家目錄的備援只看「存在」，把「查不到」當成不存在；SCP 前綴整段轉小寫；upstream 的查詢需要把分支名稱傳回 git；HTTP client 沿用 ephemeral session 的 cookie 與憑證儲存；兩個測試的資料不足以區分。

## Proposed Solution

- 以 `lstat` 的 errno 區分「確定不存在」與「查不到」。
- SCP 的帳號精確比對、主機不分大小寫。
- 以 `for-each-ref` 的 `%(HEAD)` 找目前分支的 upstream remote，不傳分支名稱。
- HTTP client 不存不送 cookie、不用已存的憑證。
- 補強兩個清單測試。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/HTTPClient.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - New: (none)
  - Removed: (none)
