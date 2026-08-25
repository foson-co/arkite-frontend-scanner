# Ark 前端合規檢查器（公開版）

這是 Ark 前端規範的合規檢查腳本。**它判定的對象包含使用它的你**，所以它
連同自己的測試一起公開——你要能自己驗證「判我的那把尺有沒有被改壞」。

- 來源：`foson.co/arkite-frontend`（私有）
- 對應版本：**scanner-2026-08-25**（`235c01af`）
- 授權：MIT

## 用法

```bash
bash scripts/check-compliance.sh <專案目錄> [前端子目錄]
```

只需要 `bash`、`node` 與 coreutils，**沒有任何 repo 內部依賴**——單獨複製
`scripts/check-compliance.sh` 也能跑。

退出碼是**未通過的項數**；**99 保留給「檢查沒有執行」**（例如前端目錄給錯）。
不要把 99 當成 99 項失敗，也不要把它當成通過——那是「這次沒驗到」。

## 在 GitHub Actions 裡當閘門

```yaml
- name: Ark frontend compliance
  run: |
    git clone --depth 1 --branch scanner-2026-08-25 \
      https://github.com/foson-co/arkite-frontend-scanner.git /tmp/ark-scanner
    bash /tmp/ark-scanner/scripts/check-compliance.sh "$GITHUB_WORKSPACE"
```

**釘 tag，不要釘分支。** 有新的 `scanner-*` tag 時，用獨立的 PR 升版並在那個
PR 裡確認分數變化——每個 tag 的註解都寫著預期的影響。

## 自我驗證

```bash
bash scripts/test-compliance.sh   # 85 條斷言
```

每條斷言都對應一次真實踩過的誤判，不是為了湊覆蓋率。

## 這份公開版少了什麼

上游還有幾支艦隊盤點與對帳報表的腳本，那些不在這裡：consumer 不會跑它們，
它們也不影響判定。gate 本體（`check-compliance.sh`）與上游**位元相同**。

## 註解為什麼指名道姓

腳本裡的註解會直接寫「哪個專案、什麼時候、錯在哪」。那是刻意的：同一類錯誤
（比對命名與位置，而不是比對行為）已經反覆犯過八次，擋得住反覆的正是那些
指名的紀錄。抽掉名字的版本沒有人會信，也就擋不住第九次。
