## Problem

第 3 輪 verify（issue #64，comment 7835325257）留下 6 個 Blocking 與 6 個 In-scope fix。git 仍有三條路讀到 clone 以外的資料：`.git` 裡的 symbolic link、`config.worktree`、繼承的 `GIT_*` 變數。路徑比較用的是 Swift 文字的等價關係。skill 的雙引號擋不住 shell 展開。`.git/config` 的讀取限制沒寫進規格。upstream 只看 ref 前綴。URL 的 port 沒驗證。同一目錄的多筆紀錄版號沒比對。空的 `include` section 被忽略。兩項行為沒有直接的測試。

## Root Cause

前兩輪逐條補上 git 讀外部資料的管道，但 git 讀資料的路不只那幾條。路徑以 Swift `String` 比較，而 `String` 依 Unicode 等價判斷相同。

## Proposed Solution

- git 讀外部資料的路整類關掉：
  - `.git` 裡任何一處是 symbolic link，或項目超過 100,000 個，就不跑 git。
  - worktree config 存在時不跑。
  - 子程序只帶最小的環境變數。
  - upstream 要同時是 remote `origin`、ref 也在 `refs/remotes/origin/` 底下。
- 路徑一律逐位元組比較。
- skill 改為以 argv 傳路徑，或使用單引號跳脫。
- `.git/config` 的限制寫進規格。
- port 必須是數字。
- 同一目錄的多筆紀錄，版號必須一致。
- 空的 `include` section 也算。
- 補 `\b` 與 clone 選取順序的測試。

## Non-Goals

- `fetch_docs` 回報讀到的副本與版本（#65）。

## Success Criteria

- 每個新的 Example 都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有 Blocking。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/LocalCopy.swift, Sources/LiveDocsCore/GitConfig.swift, Sources/CheLiveDocsMCP/GitInfo.swift, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift, plugins/livedocs/skills/look-up/SKILL.md, README.md
  - New: (none)
  - Removed: (none)
