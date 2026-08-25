#!/usr/bin/env bash
# =============================================================================
# check-compliance.sh 自身的測試（issue #7）
#
# 為什麼需要這支：合規腳本過去沒有任何機制保證它是對的——沒有 CI job、沒有測試，
# 改壞了只能等 consumer 實跑後回報。issue #6 一次就撈出 2 條回報 + 6 條同類問題，
# 其中 `corepack prepare pnpm@[0-9]+ ` 那個結尾多空白的 regex 已經靜默失效不知多久。
#
# 每個斷言都對應一條真實踩過的誤判，不是為了湊覆蓋率。
#
# 用法: ./scripts/test-compliance.sh
# 退出: 0 = 全過；1 = 有斷言失敗
# =============================================================================

set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$DIR/check-compliance.sh"
FIX="$DIR/__fixtures__"

OK=0
NG=0
ok() {
  echo "  ✅  $1"
  OK=$((OK + 1))
}
ng() {
  echo "  ❌  $1"
  echo "      $2"
  NG=$((NG + 1))
}

# 跑受檢腳本，永遠不讓它的 exit code 中斷測試（它正常結束時 exit $FAIL）
run() {
  OUT=$(bash "$CHECK" "$@" 2>&1)
  RC=$?
  return 0
}

has() { # <描述> <字串>
  if grep -qF -- "$2" <<<"$OUT"; then ok "$1"; else ng "$1" "輸出中找不到：$2"; fi
}
hasnt() { # <描述> <字串>
  if grep -qF -- "$2" <<<"$OUT"; then ng "$1" "輸出中不該出現：$2"; else ok "$1"; fi
}
exits() { # <描述> <期望 exit code>
  if [ "$RC" = "$2" ]; then ok "$1"; else ng "$1" "exit code 期望 $2，實際 $RC"; fi
}

echo "======================================"
echo " check-compliance.sh 自身測試"
echo "======================================"

echo ""
echo "1. §5.3 單航道：認形狀，不認命名（issue #6）"
run "$FIX/single-flight-renamed"
has "任意命名（refreshing）仍判為單航道" "單航道（§5.3）"
run "$FIX/single-flight-classic"
has "文件參考實作（isRefreshing + waiters）不退步" "單航道（§5.3）"
run "$FIX/single-flight-missing"
has "無去重的實作判為未偵測到" "未偵測到單航道的常見形狀"
hasnt "無去重的實作不可誤判為合格" "已實作 refresh-on-401 + 單航道"

echo ""
echo "2. §5.18 monorepo：生成物放共用 package（issue #6）"
run "$FIX/monorepo-shared-types" apps/web
has "gen:api-types 這種命名認得出來" "型別生成 script 已配置"
has "packages/* 底下的生成物找得到" "生成物已簽入"
hasnt "隱藏目錄裡的舊副本不可被當成生成物" ".worktree-copy"

echo ""
echo "3. 受檢者類型：library 型 repo 不套 app 專屬檢查（issue #7）"
run "$FIX/library-repo"
has "判定為 library" "受檢者類型：library"
hasnt "不因無進入點而 fail" "找不到 src 或 apps 目錄"
hasnt "不要求 vite.config" "找不到 vite.config"
hasnt "不要求 @arkite-ui/core" "@arkite-ui/core 未安裝"
hasnt "不要求 env.ts 的 Zod schema" "環境變數缺少 Zod schema 驗證"

echo ""
echo "4. 前置檢查：前端目錄不對時不可靜默中止（issue #7）"
run "$FIX/single-flight-renamed" web # 這個 subdir 不存在
exits "傳錯 web-subdir 用保留碼 99（不與 \$FAIL 撞號）" 99
has "明說檢查沒有執行，不是不合格" "合規檢查沒有執行"
has "列出實際可用的前端目錄" "package.json 的位置"
run "$FIX/does-not-exist-at-all"
exits "專案目錄不存在也用 99" 99

echo ""
echo "4b. 位置無關偵測：陌生目錄慣例不可漏、註解陷阱不可誤中（issue #8 後續）"
run "$FIX/unconventional-layout"
has "client 在 core/http.ts 仍被內容特徵找到" "withCredentials: true"
has "任意命名單航道（renewGate）仍判合格" "單航道（§5.3）"
hasnt "不再因目錄陌生而找不到 client" "找不到 API client 檔案"
has "env 驗證檔不叫 env.ts 也找得到（內容 fallback）" "環境變數經 Zod 驗證"
hasnt "e2e/env.ts 誘餌（無 zod、字母序在前）不可害整段誤判 fail" "未偵測到環境變數驗證點"
has "limit/offset 在 services/api/ 之外也抓得到（舊版空過）" "limit/offset 參數"
hasnt "只在註解提到 client 的檔不可被算成第二支" "找到 2 支 API client"
run "$FIX/monorepo-shared-types" apps/web
hasnt "「禁 limit/offset」的註解不可被判成在用" "仍使用 limit/offset"

echo ""
echo "4c. §5.6 注入點：只算賦值，且註解與文件不算（issue #20）"
run "$FIX/xss-comment-only"
has "註解／文件／打包產物都不算注入點" "無 HTML 注入點"
hasnt "不得因註解裡寫「不得用 dangerouslySetInnerHTML」而 fail" "找不到 sanitize 呼叫"
hasnt "原生殼 ios/、dist-ssr/、out/、*.min.js 的 bundle 不可算成注入點" "卻未具備 sanitize 能力"
run "$FIX/xss-real-injection"
has "真的賦值（JSX + el.innerHTML =／+=）仍抓得到" "卻未具備 sanitize 能力"

echo ""
echo "4d. §5.17 測試：sibling app 不得替受檢 app 過關（issue #18）"
run "$FIX/dual-app-monorepo" apps/web
has "sibling 的 Vitest 不算受檢 app 的" "未偵測到測試框架"
has "sibling 的 test script 也不算" "未偵測到可執行的 test script"
run "$FIX/dual-app-monorepo" apps/field
has "自己有 Vitest 的 app 仍 pass" "測試框架已安裝"
has "自己有 test script 的 app 仍 pass" "test script 已配置"
run "$FIX/dual-app-delegating-root" apps/web
has "root 明確 --filter 委派到受檢 app 時可 pass" "測試框架已安裝"
has "委派的 test script 算受檢 app 的" "test script 已配置"


echo ""
echo "4h. §5.20 compose：掃全部，不是 find 挑一份（issue #22）"
# 舊版 `find | head -1` 有兩個毛病：順序不保證（換台 runner 結論會翻面），
# 且語意錯——named volume 通常在 base 檔、bind mount 在 dev override，只看一份必然對不起來。
# fixture 照 ark-rendoc-web 的實況擺：前端兩項都在 base，dev 檔只 override 後端 api service。
run "$FIX/compose-split" web
has "前端設定在 base 檔也算數" "node_modules 有 named volume 保護"
has "memory limit 在 base 檔也算數" "memory limit 已設定"
hasnt "後端的 ./src bind mount 不可判成前端缺 named volume" "無 node_modules named volume"
hasnt "不可因為挑錯檔而說沒有 memory limit" "未設 memory limit"
# 反例：真的缺就要真的報，收緊不能收成永遠不報
run "$FIX/compose-missing-volume" web
has "真的缺 named volume 仍要報" "無 node_modules named volume"
has "真的缺 memory limit 仍要報" "未設 memory limit"

echo ""
echo "4i. §5.21 手寫型別覆蓋生成 schema（issue #25）"
# ark-harvest 的實況：手寫 `NotificationSettings.run_failed` vs 契約 `notify_run_failed`，
# PUT 上去被 Pydantic（extra=ignore）靜默丟棄 ⇒ 13 個通知開關有 10 個永遠沒生效，
# 而該專案當時的合規分數是 39/0/0。手寫型別檔是繞過契約的後門，tsc 完全不會抱怨。
run "$FIX/type-shadow"
has "精確同名要報，且只算 1 個" "有 1 個手寫型別與生成的 schema 同名"
has "點名到具體的型別" "NotificationSettings"
has "後綴配對只當附註（ApiKey ↔ ApiKeyResponse）" "1 個 X↔XResponse"
has "附註要講明是啟發式" "可能誤配"
hasnt "已別名到生成物的不可誤報（AuthResponse）" "AuthResponse"
# ⚠️ 上面那句「只算 1 個」同時鎖住 schema 名的抽取縮排：fixture 裡的
# `export type email_notifications` 對應的是生成物的**巢狀欄位名**，不是 schema 名。
# 抽取若用寬鬆量詞會把它算成第二個同名（ark-harvest 實測 schema 數 397 → 959）。
run "$FIX/type-shadow-clean"
has "全部別名化就該乾淨過關" "無手寫型別覆蓋生成 schema"
hasnt "乾淨的專案不可出現任何 §5.21 警告" "手寫型別與生成的 schema 同名"

echo ""
echo "4j. §5.21 存量債的 ratchet（移植自 arkite-backend §23.8）"
# 一個 78 命中的 WARN 是死訊號：永遠不變狀態，分不出「新增的債」與「存量的債」。
# 改判「有沒有變多」——四種狀態各一個 fixture，命中數固定為 1。
run "$FIX/baseline-equal"
has "＝基準 → pass（存量債在控制內）" "存量債在控制內"
run "$FIX/baseline-grew"
has "＞基準 → fail（不准長大）" "數量變多了：1 > 基準 0"
run "$FIX/baseline-shrank"
has "＜基準 → warn（請把基準調低）" "請把 .compliance-baseline.json"
has "warn 要講明調低到多少" "調低到 1"
run "$FIX/baseline-broken"
has "JSON 壞掉 → 退回原本的全量 warn，行為不變" "有 1 個手寫型別與生成的 schema 同名"
hasnt "JSON 壞掉不可誤判成超出基準" "數量變多了"
# 沒有基準檔的專案行為必須完全不變
run "$FIX/type-shadow"
has "無基準檔 → 維持原本的全量 warn" "有 1 個手寫型別與生成的 schema 同名"

echo ""
echo "4k. §5.23.0 供應鏈稽核閘門（後端有 pip-audit、前端沒有的不對稱）"
# 9 個受檢專案裡 6 個有 pip-audit、只有 2 個有 pnpm audit。而 issue #19（dompurify XSS）
# 與 #24（react-router 未認證 RCE）都來自那兩家碰巧有在跑的，不是被規範抓到的。
run "$FIX/audit-gate"
has "有閘門且必過 → pass" "有 pnpm audit 閘門且為必過"
hasnt "job 名不叫 audit 也要認得（比對命令不比對命名）" "沒有 pnpm audit 閘門"
run "$FIX/audit-gate-allow-failure"
has "仍掛 allow_failure → warn" "但被放行"
hasnt "掛了 allow_failure 不可判成必過" "且為必過"
run "$FIX/audit-gate-missing"
has "完全沒有閘門 → warn" "沒有 pnpm audit 閘門"
hasnt "有 pip-audit 不算數（那是後端的）" "有 pnpm audit 閘門且為必過"

echo ""
echo "4l. 單一 package 的 library 不可被當成 app（arkite-ui 型）"
# 舊版偵測只認「有 packages/ 卻沒進入點」這一種 library 形狀，從 repo root 直接發布的
# 元件庫會落到 `echo app`，然後被 5 個 app 專屬檢查判 fail——與 issue #7 同型。
run "$FIX/single-package-library"
has "以發布特徵判為 library" "受檢者類型：library"
hasnt "不因無進入點而 fail" "找不到 vite.config"
has "表單驗證屬應用層，library 不適用" "表單驗證屬應用層"
hasnt "不要求 library 相依 zod" "Zod 未安裝"
has "env schema 由 consumer 定義" "env schema 由 consumer 端定義"
# ⚠️ 同一個 fixture 也鎖住 Zod 檢查不可 grep 整個 package.json：
# 它的 keywords 裡有 "zod"，舊版會判成「Zod 已安裝」——producer 自己就是這樣假過的。
hasnt "keywords 裡的 zod 不可被當成已安裝" "Zod 已安裝（或經 @arkite/config 引入）"

echo ""
echo "4m. §5.5 共享 eslint-config：只算套件 import，不算相對路徑"
# arkite-ui 自己就是 createEslintConfig 的提供者，它的 eslint.config.js 是
# `from './src/configs/eslint.js'`——那是它的原始碼。舊版只認函式名，
# 把提供者判成「使用共享 config」：提供者用自己的東西不叫依賴別人。
run "$FIX/eslint-shared-config"
has "從套件 import 仍要抓得到" "使用共享 eslint-config"
run "$FIX/eslint-config-provider"
has "提供者用相對路徑不算違規" "ESLint config 為本地定義"
hasnt "不可因為出現 createEslintConfig 就判違規" "使用共享 eslint-config"

echo ""
echo "4o. §5.11.0 CI 格式閘門（config 對 + lint-staged 對 ≠ repo 是格式化過的）"
# arkite-ui 累積了 206 個不合格式的檔案，而它的 prettier config 與 lint-staged 都是對的。
# 兩者都只跑到「被碰過」的檔案。2026-08-24 實測：全艦隊 11 個專案，這個閘門有 0 個。
run "$FIX/format-gate"
has "有閘門且必過 → pass" "有 prettier --check 閘門且為必過"
hasnt "job 名不叫 format 也要認得（比對命令不比對命名）" "沒有 prettier --check 閘門"
run "$FIX/format-gate-allow-failure"
has "短旗標 -c 也要認得，且 allow_failure → warn" "但被放行"
hasnt "掛了 allow_failure 不可判成必過" "且為必過"
run "$FIX/format-gate-missing"
has "只有 --write 不算閘門（那是修，不是檢查）" "沒有 prettier --check 閘門"

echo ""
echo "4p. GitHub 上的 consumer 也要能被評估（issue #27）"
# arkite-admin-starter 是對外的範本 repo，CI 在 .github/workflows/、Next.js App Router
# 用根層 app/ 而沒有 src/。舊版硬編 `.gitlab-ci.yml` 與 `src|apps`，實測 13/7/9，
# 其中 **2 項受檢者無論怎麼改都消不掉**。那讓「先非阻擋、訂日期轉阻擋」的導入路徑
# 從一開始就走不到終點——一個永遠綠不了的 gate 只會訓練人忽略紅燈。
# 這與 !33 修掉的「library 形狀被當成缺陷」是同一類：偵測只認得艦隊現有專案的形狀。
run "$FIX/github-ci"
has "根層 app/（無 src/）是合法的 App Router 佈局" "程式碼根目錄存在"
hasnt "不可再判找不到程式碼根目錄" "找不到程式碼根目錄"
has ".github/workflows 也算 CI 定義（lint/typecheck）" "CI 有跑前端 lint/typecheck 命令"
has ".github/workflows 也算 CI 定義（build）" "CI 有跑前端 build 命令"
# `pnpm audit --prod` / `pnpm format:check`：受檢者做對了事，只是用自己取的別名呼叫。
# 只認字面工具名，就是第八次「比對命名，不比對行為」。
has "npm script 別名要解析：format:check = prettier --check" "有 prettier --check 閘門且為必過"
has "pnpm audit 閘門在 GitHub workflow 裡也要認得" "有 pnpm audit 閘門且為必過"
run "$FIX/github-ci-soft-gate"
# GitHub 的放行關鍵字是 continue-on-error。只認 allow_failure 會把掛著放行的閘門
# 判成「必過」——那比沒閘門更糟，因為看板是綠的。
has "continue-on-error 等同 allow_failure（audit）" "有 pnpm audit 閘門但被放行"
has "continue-on-error 等同 allow_failure（format）" "有 prettier --check 閘門但被放行"
hasnt "被放行的閘門不可判成必過" "且為必過"

echo ""
echo "5. 相對路徑也要能跑（node require 的坑）"
# `node -e "require('<相對路徑>/package.json')"` 會把不以 ./ 開頭的路徑當套件名去 node_modules
# 找 ⇒ 第 2 段靜默中止。前置的 [ -f ] 檢查抓不到（shell 吃相對路徑沒問題）。
# 注意：受檢腳本正常結束時 exit $FAIL，fixture 本來就有未通過項 ⇒ 不能用 && 串接
OUT=$(cd "$DIR/.." && bash scripts/check-compliance.sh scripts/__fixtures__/single-flight-renamed 2>&1 || true)
has "相對路徑受檢會跑完，不會停在第 2 段" "結果:"

echo ""
echo "6. 正常受檢不可回傳保留碼"
run "$FIX/single-flight-renamed"
if [ "$RC" != "99" ]; then ok "正常受檢的 exit code 是未通過項數，不是 99"; else ng "正常受檢的 exit code" "不該是 99"; fi

echo ""
echo "======================================"
echo " 結果: $OK 通過 / $NG 失敗"
echo "======================================"
[ "$NG" -eq 0 ] || exit 1
