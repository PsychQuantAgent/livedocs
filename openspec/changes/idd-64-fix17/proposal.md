## Problem

這次 run 第 2 輪 verify（issue #64，comment 7870716204）留下 5 列：
- 等待確認期間換入同一 commit 的另一份 clone 時，更新會作用在它上面。
- 子模組更新失敗時，`pull` 回報失敗，主 repo 卻已經更新，skill 會說「沒有更新」。
- 私有 repo 的 GitHub 內頁 URL 會被 github.com 的站級文件擋在本機查找之前。
- 分支名稱以組合字元開頭的 upstream 被判成未知。
- 更新指令的測試沒有確認被拒的副本連 `origin/main` 都沒變。

## Root Cause

路徑與 commit 認不出是哪一份 checkout；`pull` 的結束碼混了子模組的結果；站級文件的回應不代表某個 repo 的頁面讀得到；前綴用了 Swift 的文字比較。

## Proposed Solution

- 詢問前記下 `.git` 的目錄編號，更新時核對。
- `--no-recurse-submodules`，失敗時以版本判斷。
- repository 底下的 GitHub URL 一律先查 `repo`。
- 前綴以位元組比對。
- 補強測試，並為 `explicit-doc-lookup` 的 Example 補上測試。

## Success Criteria

- 每個新的 Example 列都有帶標記的測試，全部測試通過。
- 下一輪 verify 沒有阻擋合併的 finding。

## Impact

- Affected specs: local-copy-source, explicit-doc-lookup
- Affected code:
  - New: Tests/CheLiveDocsMCPTests/LookUpSkillTests.swift
  - Modified: Sources/CheLiveDocsMCP/GitInfo.swift, plugins/livedocs/skills/look-up/SKILL.md, Tests/CheLiveDocsMCPTests/GitInfoTests.swift
  - Removed: (none)
