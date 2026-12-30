## Problem

上一次 run 第 3 輪 verify（issue #64，comment 7846512333）留下 4 列：
- look-up skill 的 `git -C <副本> pull` 會受繼承的 `GIT_DIR` 影響，可能更新到別的 repository。
- 不執行 git 的條件沒有看 subsection，`[extensions "tools"] worktreeConfig` 也會讓版本變成未知。
- 分支還沒有 commit、又有名為 `HEAD` 的 tag 時，版本報成那個 tag 的 commit。
- 沒有 `ssh://` 形式 origin 的正向測試。

## Root Cause

`git -C` 只改工作目錄，不清掉 git 的 repository 專屬變數；設定檢查只比對 section 與 key；`HEAD^{commit}` 走 git 的短名稱查找，分支沒有 commit 時會落到 `refs/tags/HEAD`。

## Proposed Solution

- skill 給一行固定的更新指令：清掉 `git rev-parse --local-env-vars` 列出的變數、進到副本、確認頂層後才 pull；以測試實際執行這一行。
- 設定檢查改以完整鍵判斷。
- 在分支上時以 `%(HEAD)` 標記取 commit，detached 才用 `HEAD`。
- 補 `ssh://` 的測試。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，`swift test` 全部通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source
- Affected code:
  - Modified: Sources/LiveDocsCore/GitConfig.swift, Sources/CheLiveDocsMCP/GitInfo.swift, plugins/livedocs/skills/look-up/SKILL.md, Tests/LiveDocsCoreTests/LocalCopyTests.swift, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - New: (none)
  - Removed: (none)
