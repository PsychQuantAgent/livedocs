## Problem

第 1 輪 verify（issue #64 的 verify 報告，comment 7834286926）指出 `local-copy-source` 的實作有 13 個缺陷：讀檔的路徑檢查與實際開檔之間有空隙，讀檔沒有硬性的位元組上限；clone 掃描會跟著子資料夾的 symbolic link 離開使用者列出的資料夾；partial clone 的 `git rev-list` 可能向遠端補抓物件；`fetch_docs` 的 plugin 位址不檢查 plugin 有沒有來源 repo；多筆安裝紀錄時取第一筆；origin 的解析不照 git 的設定語法；相對路徑的判定太寬；`@{upstream}` 可能是本機分支；非字串的 `repo` 被當成沒給；look-up skill 的更新指令沒有指定資料夾；兩個帶標記的測試沒有照 Example 建資料，探測的測試分不出狀態碼。

## Root Cause

第一版的規格只寫了「結果要在根目錄內」，沒有寫「檢查與讀取要針對同一個檔案」，也沒寫 git 指令能讀到哪些資料；實作照字面做到了規格，邊界外的行為就沒有被規定。另外幾項是規格寫了範圍（`./` 相對路徑、https 與 ssh 形式），實作的判定比規格寬或窄。

## Proposed Solution

把缺的性質寫進規格，再照規格改程式：

- 讀檔：解析出實際路徑後開檔，最後一段不跟隨 symbolic link、不會卡在 FIFO 上；開檔後以這個已開檔案的實際路徑再檢查一次在根目錄內、沒有以 `.` 開頭的段；只讀一般檔案與資料夾；檔案最多讀到上限加一個 byte；資料夾清單判斷子項型態時不跟隨 symbolic link。
- clone：候選的實際路徑必須是列出的資料夾本身或它的直屬子資料夾；`.git` 必須是真的資料夾；以 `.` 開頭的子資料夾也算候選；origin 照 git 設定的語法讀；只認 github.com 的 https、ssh 與 `git@github.com:` 形式。
- git：partial clone 不跑任何 git 指令（版本與遠端狀態都是未知）；git 指令不讀全域與系統設定、不做延遲抓取；upstream 必須是 `refs/remotes/origin/` 底下的遠端追蹤分支，否則遠端狀態是未知。
- plugin：`fetch_docs` 只接受 `resolve_source` 也會列出的 plugin（marketplace 紀錄認得出它的來源 repo）；同一個 plugin 有多筆安裝紀錄而指向不同目錄時不列；marketplace 的字串 source 只有 `.` 或 `./` 開頭才算相對路徑。
- `repo` 不是字串時回錯誤（JSON `null` 當成沒給）。
- look-up skill：clone 的更新指令指定 `local.copy` 這個資料夾，更新之後重新 `resolve_source`，引用新的版本。

ASSUMPTION: 多筆安裝紀錄只在指向同一個目錄時採用。第 1 輪修正計畫寫的是「同專案的紀錄優先」，但安裝紀錄裡哪個欄位代表專案沒有公開格式，照它挑可能挑錯；不列是比較保守的結果。

## Non-Goals

- `resolve_source{fetch_top:true}` 讀本機副本的內容（維持現狀：top 是本機副本時 `top_content` 缺，agent 用 `fetch_docs`）。
- worktree 與 submodule（`.git` 是檔案）的 clone。

## Success Criteria

- `local-copy-source` 每一條改到的 requirement 都有對應的 Example，每個 Example 都有帶標記的測試，`swift test` 全部通過。
- 第 2 輪 verify 沒有 Blocking。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Sources/CheLiveDocsMCP/ProcessRunner.swift, Sources/CheLiveDocsMCP/Server.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/LiveDocsCoreTests/LocalCopyEngineTests.swift, Tests/CheLiveDocsMCPTests/LocalCopyToolTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: Sources/LiveDocsCore/GitConfig.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Removed: (none)
