#!/usr/bin/env bash
# =============================================================================
# Ark 前端架構合規檢查腳本
# 腳本版本: 2026-08-25a（回報誤判時請附這個標記，五個 package 的版本號不是本腳本的版本）
# 依據: FRONTEND-STANDARDS.md（§ 編號對應 v1.5.0；§ 轉址表見 FRONTEND-ARCHITECTURE-REVIEW.md）
#
# ── 偵測原則（v1.4.6 起，issue #6；v1.5.1 起含位置，issue #8）──
# **比對行為與形狀，不比對命名，也不比對位置。** §5.2 的目錄結構為【建議】，
# lib/ 與 monorepo 共用層皆合規——目錄慣例不可作為偵測前提，否則陌生慣例的專案
# 會「空過」（根本沒被驗卻顯示 pass，比誤判更難察覺）。 規範規定的是行為，變數名 / script 名 / CI job 名 / 檔名
# 幾乎都是各專案自取的。以命名清單當偵測條件有兩個對稱的壞處：
#   ① 做對了但用別的命名的專案拿不到 pass（→ 專案為了討好 grep 而改名，改動毫無價值）
#   ② 用清單內的命名做錯的專案反而矇混過關
# 偵測不到時的措辭一律是「未偵測到常見形狀，請人工確認」，不可斷言「未實作」——
# 靜態比對有極限，把極限講明是這支腳本的義務（同一個教訓見 §2.1 v1.4.5 的 React 19 掃描）。
#
# 用法:
#   ./scripts/check-compliance.sh /path/to/project [web-subdir]
#
# 範例:
#   ./scripts/check-compliance.sh ~/workspace/ark-crm
#   ./scripts/check-compliance.sh ~/workspace/ark-harvest web
#   ./scripts/check-compliance.sh ~/workspace/ark-rendoc-web web
# =============================================================================

set -euo pipefail

# --summary-markdown：改跑快照生成器（輸出 §2–§4 事實層表格，取代手工維護）
# ⚠️ 這個模式需要同目錄的 generate-snapshot.sh，而**本檔是設計成可以單獨存在的**
# （公開版與 vendored 用法都只帶這一個檔，見 issue #28）。找不到姊妹腳本時要講清楚
# 是「這個模式在此不可用」，不能讓 exec 噴 No such file——那會被讀成腳本壞了。
if [ "${1:-}" = "--summary-markdown" ]; then
  _SNAP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/generate-snapshot.sh"
  if [ ! -f "$_SNAP" ]; then
    echo "--summary-markdown 需要 generate-snapshot.sh（艦隊盤點工具），這份安裝不含該檔。" >&2
    echo "合規檢查本身不受影響：scripts/check-compliance.sh <專案目錄> [前端子目錄]" >&2
    exit 2
  fi
  exec "$_SNAP" "${2:-}"
fi

PROJECT_DIR="${1:?用法: $0 <project-dir> [web-subdir] | --summary-markdown [fleet-root]}"
WEB_SUBDIR="${2:-}"  # ark-harvest 和 ark-rendoc-web 的前端在 web/ 子目錄

# 如果有 web 子目錄，前端路徑在裡面
if [ -n "$WEB_SUBDIR" ]; then
  FE_DIR="$PROJECT_DIR/$WEB_SUBDIR"
else
  FE_DIR="$PROJECT_DIR"
fi

# ── 前置檢查：FE_DIR 必須真的是一個前端專案目錄（issue #7）──
# 各專案的前端子目錄並不一致（專案根 / web / frontend / apps/<name>），第二個參數一給錯，
# 舊版會在第 2 段的 `TS_VER=$(node -e "…require('$FE_DIR/package.json')…")` 因 set -e 靜默中止：
# 沒有結果摘要、沒有錯誤訊息，連「這個目錄不存在」都不會講。
# 更糟的是 exit code 撞號——正常結束是 `exit $FAIL`，所以 exit 1 的意思是「1 項未通過」，
# 而那種中止**也是 exit 1**，CI 分不出「跑完、1 項不合格」與「死在第 2 段、其餘 21 段沒跑」。
EXIT_USAGE=99 # 保留給「用法／環境錯誤」，與 $FAIL 區隔；CI 應把它視為 job 失敗而非合規問題
# 掃描一律 prune 掉：node_modules、隱藏目錄（.claude/worktrees、.git 的舊副本會讓報告
# 指向非原始碼路徑）、以及 __fixtures__——測試素材是「刻意寫錯的程式碼」，被當成真實
# 程式碼掃進來會反過來汙染受檢結果（本腳本自己的 fixture 就當場這樣汙染過 producer 自檢）。
if [ ! -d "$PROJECT_DIR" ]; then
  echo "❌ 專案目錄不存在: $PROJECT_DIR" >&2
  exit "$EXIT_USAGE"
fi
# 正規化成絕對路徑。多處檢查用 `node -e "require('$FE_DIR/package.json')"`，而 node 的
# require 對「不以 ./ 開頭的相對路徑」會當成套件名去 node_modules 找 ⇒ 傳相對路徑進來時
# 第 2 段就靜默中止（與傳錯 subdir 同一個症狀，但前置檔案檢查抓不到，因為 shell 的
# [ -f ] 吃相對路徑沒問題）。統一轉絕對路徑，兩種輸入都可用。
PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
if [ -n "$WEB_SUBDIR" ]; then FE_DIR="$PROJECT_DIR/$WEB_SUBDIR"; else FE_DIR="$PROJECT_DIR"; fi
if [ ! -f "$FE_DIR/package.json" ]; then
  {
    echo "❌ 找不到 $FE_DIR/package.json"
    echo "   ⇒ 前端目錄不對，**合規檢查沒有執行**（不是「不合格」）"
    echo "   用法: $0 <project-dir> [web-subdir]"
    CANDIDATES=$(cd "$PROJECT_DIR" 2>/dev/null && find . -maxdepth 3 \
      \( -name node_modules -o -name __fixtures__ -o -name '.?*' \) -prune -o -name package.json -print 2>/dev/null |
      sed -e 's|^\./||' -e 's|package\.json$||' -e 's|/$||' -e 's|^$|.|' | sort -u | head -10)
    if [ -n "$CANDIDATES" ]; then
      echo "   這個專案實際帶 package.json 的位置："
      while IFS= read -r c; do
        if [ "$c" = "." ]; then
          echo "     $0 $PROJECT_DIR   （前端在專案根，不帶第二個參數）"
        else
          echo "     $0 $PROJECT_DIR $c"
        fi
      done <<<"$CANDIDATES"
    fi
  } >&2
  exit "$EXIT_USAGE"
fi

PASS=0
WARN=0
FAIL=0

pass() { echo "  ✅  $1"; PASS=$((PASS + 1)); }
warn() { echo "  ⚠️  $1"; WARN=$((WARN + 1)); }
fail() { echo "  ❌  $1"; FAIL=$((FAIL + 1)); }

# ── 受檢者類型判定（issue #7）──
# 這支腳本原本假設受檢者一定是 app，於是 library 型 repo 會拿到一批假 fail
# （arkite-frontend 自己就是：packages/* + tsup，沒有任何進入點，被判「找不到 src 或 apps」
# 「缺 env.ts 的 Zod schema」「找不到 vite.config」「@arkite-ui/core 未安裝」——四條都不適用）。
# 這與 #6 是同一類病：**假設了受檢者的形狀**，只是這次假設的是「一定是 app」而非「一定叫某個名字」。
# 判定看的同樣是行為特徵（有沒有 app 進入點），不是專案叫什麼。
detect_project_type() {
  local d="$1" sub e
  [ -f "$d/index.html" ] && { echo app; return; }
  ls "$d"/next.config.* "$d"/vite.config.* >/dev/null 2>&1 && { echo app; return; }
  for e in src/main.tsx src/main.ts src/index.tsx app/layout.tsx app/page.tsx pages/_app.tsx; do
    [ -f "$d/$e" ] && { echo app; return; }
  done
  # monorepo root：任一子專案有進入點就算 app（apps/* 型專案的既有行為不變）
  for sub in "$d"/apps/*/ "$d"/packages/*/; do
    [ -d "$sub" ] || continue
    if [ -f "${sub}index.html" ] || [ -f "${sub}src/main.tsx" ] || [ -f "${sub}src/main.ts" ] ||
      ls "${sub}"vite.config.* "${sub}"next.config.* >/dev/null 2>&1; then
      echo app
      return
    fi
  done
  # 有 packages/ 卻沒有任何進入點 ⇒ package 發布型 repo
  [ -d "$d/packages" ] && { echo library; return; }
  # 單一 package 的 library（arkite-ui 型）：沒有 packages/，但 package.json 帶**發布特徵**。
  # 舊版只認「有 packages/ 卻沒進入點」這一種 monorepo 形狀 ⇒ 從 repo root 直接發布的
  # library 會落到下面的 `echo app`，然後被 5 個 app 專屬檢查判 fail
  # （Zod 未安裝、env.ts 缺 schema、找不到 vite.config…）。
  # **與 issue #7 的 4 個假 fail 是同一個病**：假設了受檢者的形狀。
  # 判的是形狀不是命名：有 main/module/exports 其一 + files + 非 private ⇒ 這是要發出去的東西。
  if [ -f "$d/package.json" ] && node -e "
const p = require('$d/package.json')
process.exit((p.main || p.module || p.exports) && p.files && !p.private ? 0 : 1)" 2>/dev/null; then
    echo library
    return
  fi
  echo app # 判不出來時維持舊行為，不要因為看不懂就放寬
}
PROJECT_TYPE=$(detect_project_type "$FE_DIR")
[ "$PROJECT_TYPE" = library ] && echo "（受檢者類型：library —— 發布型 package，app 專屬段落不適用）"

echo "======================================"
echo " Ark 前端架構合規檢查"
echo " 專案: $PROJECT_DIR"
echo " 前端: $FE_DIR"
echo "======================================"
echo ""

# ── 巢狀 monorepo 的中間層（如 anvil-one：FE=web/apps/admin、PROJECT=anvil-one，設定檔在 web/）──
# 不逐層往上找的話，中間層放 lockfile / config 的專案會噴一整排假 fail。
LAYERS=()
_d="$FE_DIR"
for _ in 1 2 3 4 5; do
  LAYERS+=("$_d")
  [ "$(cd "$_d" 2>/dev/null && pwd)" = "$(cd "$PROJECT_DIR" 2>/dev/null && pwd)" ] && break
  _d="$(dirname "$_d")"
done
[[ " ${LAYERS[*]} " == *" $PROJECT_DIR "* ]] || LAYERS+=("$PROJECT_DIR")

# 在 FE_DIR → PROJECT_DIR 的各層找第一個存在的檔案，找到就印出路徑
find_up() {
  local rel="$1" layer
  for layer in "${LAYERS[@]}"; do
    if [ -e "$layer/$rel" ]; then printf '%s' "$layer/$rel"; return 0; fi
  done
  return 1
}

# CI 定義檔——**不要只認 GitLab**（issue #27，arkite-admin-starter 實測）。
# 艦隊裡有 GitHub 上的 consumer（arkite-admin-starter 是對外的 template，CI 在
# `.github/workflows/`）。舊版硬編 `.gitlab-ci.yml` 的後果不只是「少驗一項」：
# §5.13 變成**永久 fail**、§5.23.0 變成**永久無法評估**，而受檢者**無論怎麼改都消不掉**。
# 那讓「先非阻擋、訂日期轉阻擋」的導入路徑從一開始就走不到終點——
# **一個永遠綠不了的 gate 會訓練人忽略紅燈**，在範本 repo 裡尤其糟，因為那個習慣也會被複製。
#
# 回傳所有找得到的 CI 定義檔（可能多份 workflow），呼叫端一律對整批做內容比對。
ci_files() {
  local layer f
  for layer in "${LAYERS[@]}"; do
    [ -f "$layer/.gitlab-ci.yml" ] && printf '%s\n' "$layer/.gitlab-ci.yml"
    if [ -d "$layer/.github/workflows" ]; then
      for f in "$layer"/.github/workflows/*.yml "$layer"/.github/workflows/*.yaml; do
        [ -f "$f" ] && printf '%s\n' "$f"
      done
    fi
  done
  return 0
}
CI_FILES_ALL="$(ci_files)"

# 對整批 CI 定義檔做內容比對；任一份命中即算數。
ci_grep() {
  local re="$1" f
  [ -n "$CI_FILES_ALL" ] || return 1
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -qE "$re" "$f" 2>/dev/null && return 0
  done <<<"$CI_FILES_ALL"
  return 1
}

# CI 幾乎都用 npm script 別名呼叫工具（`pnpm format:check`，不是 `prettier --check`）。
# 只認字面工具名是同一個老毛病的第八次：**比對命名，不比對行為**。
# arkite-admin-starter 的 `format:check` 就是 `prettier --check .`，舊版判它「沒有格式閘門」——
# 受檢者已經做對了事，卻因為呼叫時用了自己取的名字而被判不合格。
# 這裡把 regex 擴張成「原命令 ∪ 指向該命令的 script 別名」，再交給呼叫端比對。
ci_behavior_re() {
  local re="$1" names="" layer k body line
  for layer in "${LAYERS[@]}"; do
    [ -f "$layer/package.json" ] || continue
    while IFS= read -r line; do
      k=${line%%$'\001'*}
      body=${line#*$'\001'}
      [ -n "$k" ] || continue
      if grep -qE "$re" <<<"$body" 2>/dev/null; then
        names="${names:+$names|}$(printf '%s' "$k" | sed 's/[.[\*^$+?(){}|]/\\&/g')"
      fi
    done < <(node -e '
const s = require(process.argv[1]).scripts || {}
for (const [k, v] of Object.entries(s)) console.log(k + "\u0001" + String(v).replace(/\n/g, " "))
' "$layer/package.json" 2>/dev/null || true)
  done
  if [ -n "$names" ]; then
    printf '%s' "$re|(pnpm|npm run|yarn)[[:space:]]+($names)([[:space:]]|\$)"
  else
    printf '%s' "$re"
  fi
}

# 取出命中 <regex> 的那個 job 區塊，供呼叫端判斷閘門是不是被 allow_failure 放行。
# GitLab 的 job 是頂層 key；GitHub 的 job 縮排在 `jobs:` 下兩格（`steps:` 在四格，不可當切割點）。
# 若 workflow 用非慣例縮排而切不出區塊，會退化成整份檔案——那只會讓判斷偏向 warn，不會誤放行。
ci_job_block() {
  local re="$1" f jobre
  [ -n "$CI_FILES_ALL" ] || return 1
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -qE "$re" "$f" 2>/dev/null || continue
    case "$f" in
      */.github/workflows/*) jobre='^  [a-zA-Z_][a-zA-Z0-9_.-]*:[[:space:]]*$' ;;
      *) jobre='^[a-zA-Z_][a-zA-Z0-9_.-]*:[[:space:]]*$' ;;
    esac
    awk -v jobre="$jobre" -v re="$re" '
      $0 ~ jobre { if (hit) { print buf; exit } buf = $0; hit = 0; next }
      { buf = buf "\n" $0 }
      $0 ~ re { hit = 1 }
      END { if (hit) print buf }
    ' "$f" 2>/dev/null || true
    return 0
  done <<<"$CI_FILES_ALL"
  return 1
}

# 閘門是否被放行：GitLab 是 allow_failure、GitHub 是 continue-on-error。
SOFT_GATE_RE='allow_failure:[[:space:]]*true|continue-on-error:[[:space:]]*true'

# ── 1. Package Manager ──
echo "1. Package Manager (pnpm)"
if find_up "pnpm-lock.yaml" >/dev/null; then
  pass "pnpm-lock.yaml 存在"
else
  fail "pnpm-lock.yaml 不存在"
fi
if [ -f "$FE_DIR/package-lock.json" ]; then
  fail "package-lock.json 不應存在（應使用 pnpm）"
fi

# ── 2. TypeScript 版本 ──
echo "2. TypeScript 版本 (>=5.6)"
TS_VER=$(node -e "const p=require('$FE_DIR/package.json'); console.log((p.devDependencies||{}).typescript||'')" 2>/dev/null)
if echo "$TS_VER" | grep -qE '5\.[6-9]|5\.[1-9][0-9]'; then
  pass "TypeScript $TS_VER"
elif [ -n "$TS_VER" ]; then
  fail "TypeScript $TS_VER (需要 >=5.6)"
else
  fail "未找到 TypeScript 依賴"
fi

# ── 3. 目錄結構 ──
echo "3. 目錄結構"
# 找程式碼根目錄。**不要只認 src/ 與 apps/**（issue #27，arkite-admin-starter 實測）：
# Next.js App Router 有兩種官方支援的佈局，`src/app/` 與**根層 `app/`**，後者沒有 src/。
# 舊版對根層佈局判「找不到 src 或 apps 目錄」——那是把「艦隊現有專案的形狀」當成唯一合法形狀，
# 與 !33 的「單一 package library 被當 app」是同一類（§偵測原則：比對形狀，不比對位置）。
SRC_DIR=""
for _cand in src apps app pages lib; do
  [ -d "$FE_DIR/$_cand" ] && { SRC_DIR="$FE_DIR/$_cand"; break; }
done
if [ -n "$SRC_DIR" ]; then
  pass "程式碼根目錄存在（${SRC_DIR#"$FE_DIR"/}）"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：程式碼在 packages/*，無 app 進入點，本段不適用）"
else
  fail "找不到程式碼根目錄（找過 src / apps / app / pages / lib）"
fi

# ── 4. 狀態管理 ──
echo "4. 狀態管理"
if grep -q '"zustand"' "$FE_DIR/package.json" 2>/dev/null; then
  pass "Zustand 已安裝"
elif grep -rql "createContext\|useContext" "$SRC_DIR" 2>/dev/null; then
  pass "使用 React Context"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：狀態管理由 consumer 決定，本段不適用）"
else
  warn "未偵測到狀態管理方案"
fi

# ── 5. 表單驗證 (Zod) ──
echo "5. 表單驗證 (Zod)"
# ⚠️ 必須看 dependencies，不能 grep 整個 package.json：`"zod"` 出現在 keywords、
# description、甚至 files 都會誤中。2026-08-24 實測——**producer 自己就是這樣假過的**：
# packages/config 的 keywords 有 "zod"（它刻意 duck-type 不相依 zod，見 createEnv），
# 而這一段判它「Zod 已安裝」。與 §5.3 用裸字串誤中註解是同一個教訓。
_declares_zod() { # $1=package.json
  node -e "
const p = require('$1')
const d = { ...(p.dependencies || {}), ...(p.devDependencies || {}), ...(p.peerDependencies || {}) }
process.exit(d.zod || d['@arkite/config'] ? 0 : 1)" 2>/dev/null
}
ZOD_FOUND=""
for _pj in "$FE_DIR"/package.json "$FE_DIR"/packages/*/package.json "$FE_DIR"/apps/*/package.json; do
  [ -f "$_pj" ] || continue
  _declares_zod "$_pj" && { ZOD_FOUND="$_pj"; break; }
done
if [ -n "$ZOD_FOUND" ]; then
  pass "Zod 已安裝（或經 @arkite/config 引入）"
elif [ "$PROJECT_TYPE" = library ]; then
  # 元件庫不擁有表單驗證——schema 屬應用層，consumer 自己帶。
  # 硬要求 library 相依 zod，等於逼它把一個它不使用的套件塞進 peerDependencies。
  pass "（library 型專案：表單驗證屬應用層，本段不適用）"
else
  fail "Zod 未安裝"
fi

# ── 6. 認證安全 (httpOnly Cookie) ──
echo "6. 認證安全"
# 檢查 API client 是否走 cookie 認證（直接 withCredentials 或 @arkite/api-client cookie mode）
# 偵測分兩路取聯集（§5.2 裁定為【建議】後，目錄慣例不可作為偵測前提——issue #8）：
#   ① 路徑慣例候選（services/ 三分法與 lib/ 的四條已知位置，快）
#   ② 內容特徵候選：建立 HTTP client 的行為簽名（axios.create / @arkite/api-client），
#      放哪個目錄都找得到——core/http.ts、api/client.ts 等未知慣例不再漏
# 找原始檔的 find 一律排除 test / d.ts / 生成物；xargs 後面補 /dev/null 防空輸入 hang。
# prune 含 `arkite`：vendored 上游副本（ark-crm / ark-connect / anvil-one 的 packages/arkite/*，
# §5.23）是 @arkite/* 的原始碼，不是這個 app 的程式碼——掃進來會把 createApiClient.ts
# 誤認成 app 的第二支 client（2026-08-16 實測 ark-crm）。
list_source_ts() { # $1=起點
  find "$1" \( -name node_modules -o -name __fixtures__ -o -name dist -o -name .next \
    -o -name tests -o -name __tests__ -o -name e2e -o -name arkite -o -name '.?*' \) -prune -o \
    \( -name '*.ts' -o -name '*.tsx' \) ! -name '*.test.*' ! -name '*.spec.*' \
    ! -name '*.d.ts' ! -name '*.generated.ts' ! -name '*.gen.ts' -print 2>/dev/null
}
# §5.6 的注入點掃描用：比 list_source_ts 廣（.innerHTML 也出現在純 .js / .html），
# 但同樣排除生成物與測試檔。**打包產物一定要剝**：minified vendor bundle 滿是
# `x.innerHTML=y`，那是 React 的實作不是受檢者的注入點。除了 dist/.next，還要含
# `out/`（Next.js static export）、`dist-ssr/`、`*.min.js`，以及 Capacitor / Ionic 的
# 原生殼——ark-museum `apps/field` 的 §5.6 ❌ 全部來自 `ios/App/App/public/assets/*.js`
# 與 `ios/DerivedData/…`（`npx cap sync` 複製進去的 web build），src/ 裡一處注入點都沒有。
# **不含 .md/.mdx**——文件裡的範例碼不是注入點，本 repo 自己的 FRONTEND-STANDARDS.md §5.6 就寫著
# `<div dangerouslySetInnerHTML={{ __html: sanitizeHtml(content) }} />`（issue #20）。
list_source_web() { # $1=起點
  find "$1" \( -name node_modules -o -name __fixtures__ -o -name dist -o -name .next \
    -o -name build -o -name out -o -name dist-ssr -o -name storybook-static -o -name coverage \
    -o -name ios -o -name android -o -name Pods -o -name DerivedData -o -name www \
    -o -name tests -o -name __tests__ -o -name e2e -o -name '.?*' \) -prune -o \
    \( -name '*.ts' -o -name '*.tsx' -o -name '*.js' -o -name '*.jsx' -o -name '*.mjs' -o -name '*.cjs' \
    -o -name '*.html' -o -name '*.vue' -o -name '*.svelte' \) \
    ! -name '*.test.*' ! -name '*.spec.*' ! -name '*.min.js' -print 2>/dev/null
}
# 排序規則：路徑候選在前（今日 11/11 專案的 client 都在這四條位置，維持既有的「第一支」選擇），
# 內容候選只補「路徑沒涵蓋」的新慣例——不能 sort -u：字母序會讓內容誤中檔擠掉真 client。
# 內容 pattern 用 import 形式（from/require），不用裸字串：ark-connect stores/auth.ts 與
# ark-crm AuthRedirectGate.tsx 都只在**註解**提到 @arkite/api-client（2026-08-16 實測），
# 裸字串比對會把它們誤認成 client——與 §5.3 段「先剝註解」是同一個教訓。
PATH_CLIENTS=$(find "$FE_DIR" \( -name node_modules -o -name __fixtures__ -o -name '.?*' \) -prune -o \( -path "*/services/api/client.ts" -o -path "*/services/src/api.ts" -o -path "*/services/api.ts" -o -path "*/lib/api.ts" \) -print 2>/dev/null || true)
# 兩段式：先便宜 grep 撈候選，再逐檔剝整行註解確認（與 §5.3 段同一招）——
# 「不要在這裡 axios.create(」這種註解句不剝掉就會被算成第二支 client（fixture 已鎖）。
# library 型 repo 不做內容發現：producer 的 packages/api-client **原始碼本身**就有
# axios.create，那是 client 的實作不是 app 的 client，掃進來會被當受檢對象。
CONTENT_CLIENTS=""
[ "$PROJECT_TYPE" != library ] && CONTENT_CLIENTS=$(list_source_ts "$FE_DIR" |
  xargs grep -lE "axios\.create\(|from ['\"]@arkite/api-client|require\(['\"]@arkite/api-client" /dev/null 2>/dev/null |
  while IFS= read -r c; do
    sed -e '/^[[:space:]]*\/\//d' -e '/^[[:space:]]*\*/d' -e '/^[[:space:]]*\/\*/d' "$c" 2>/dev/null |
      grep -qE "axios\.create\(|from ['\"]@arkite/api-client|require\(['\"]@arkite/api-client" && printf '%s\n' "$c"
  done || true)
EXTRA_CLIENTS=$(printf '%s\n' "$CONTENT_CLIENTS" | grep -v '^$' | while IFS= read -r c; do
  printf '%s\n' "$PATH_CLIENTS" | grep -qxF "$c" || printf '%s\n' "$c"
done || true)
ALL_API_CLIENTS=$(printf '%s\n%s\n' "$PATH_CLIENTS" "$EXTRA_CLIENTS" | grep -v '^$' || true)
API_CLIENT=$(printf '%s\n' "$ALL_API_CLIENTS" | head -1)
API_CLIENT_COUNT=$(printf '%s\n' "$ALL_API_CLIENTS" | grep -c . || true)
if [ -n "$API_CLIENT" ]; then
  # 靜默截斷會讓「多 app monorepo 只有一支合規」看起來像全部合規——把偵測範圍講明
  if [ "${API_CLIENT_COUNT:-0}" -gt 1 ]; then
    warn "找到 $API_CLIENT_COUNT 支 API client，本段只驗第一支（${API_CLIENT#"$FE_DIR"/}）：其餘請人工確認或分別對每個 app 執行本腳本"
  fi
  if grep -qE '"@capacitor/core"|"react-native"' "$FE_DIR/package.json" 2>/dev/null; then
    # 行動 App（§5.3 行動端例外）：Bearer + 平台安全儲存，不適用 cookie
    if grep -q "Bearer" "$API_CLIENT" 2>/dev/null; then
      pass "Bearer token（行動 App，§5.3 行動端例外）"
    else
      fail "行動 App API client 未見 Bearer 認證（§5.3 行動端例外）"
    fi
  elif grep -q "withCredentials.*true" "$API_CLIENT" 2>/dev/null; then
    pass "withCredentials: true"
  elif grep -qE "mode: *['\"]cookie['\"]" "$API_CLIENT" 2>/dev/null; then
    pass "httpOnly cookie（via @arkite/api-client cookie mode）"
  else
    fail "API client 缺少 withCredentials: true / cookie mode"
  fi
  # 只抓「存/讀」token（setItem/getItem）；removeItem 是遷移清理，屬合規行為
  if grep -qE "localStorage\.(setItem|getItem)\([^)]*[tT]oken|ACCESS_TOKEN_KEY|REFRESH_TOKEN_KEY" "$API_CLIENT" 2>/dev/null; then
    fail "API client 仍使用 localStorage 存/讀 token"
  else
    pass "未使用 localStorage 存 token"
  fi

  # ── refresh-on-401（§3.2 鐵律 / §5.3「Refresh 單航道」）──
  # v1.3.16 留的 follow-up：access token JWT 只活 30 分，cookie 遷移若沒接 refresh，
  # 症狀是「每 30 分鐘被登出」（ark-finance #20 的病）。
  #
  # ⚠️ 必須先剝掉註解再比對：ark-crew / ark-forge 的 client 只在**註解**裡提到
  # @arkite/api-client、anvil-one 的註解寫著「No refreshUrl is set」——直接 grep 原始檔會全部誤判成合格。
  # 只刪整行註解，不做行內剝除——`s://.*::` 會把 'https://…' 這種 URL 也切斷
  CLIENT_CODE=$(sed -e '/^[[:space:]]*\/\//d' -e '/^[[:space:]]*\*/d' -e '/^[[:space:]]*\/\*/d' "$API_CLIENT" 2>/dev/null || true)
  # ⚠️ 用 here-string，不要用 `printf | grep -q`：grep -q 命中就提早退出，
  # printf 收到 SIGPIPE 而失敗，在 `set -o pipefail` 下整條 pipeline 回非 0
  # → 大檔案（如 finance 的 3851 行 client）會被誤判成「沒匹配」。
  has() { grep -qE "$1" <<<"$CLIENT_CODE"; }

  # ── 單航道（in-flight 去重）：比對形狀，不比對變數命名 ──
  # §5.3 正文規定的是三個行為條件，**沒有任何一條規定命名**；isRefreshing 只出現在
  # 文件的參考實作裡。舊版直接把那份範例碼的變數名撿來當偵測條件
  # （isRefreshing|refreshPromise|pendingRefresh|failedQueue|refreshQueue），
  # 導致 ark-vault 兩個 app 都正確實作了單航道，只因變數叫 refreshing 被判「未見單航道」
  # → 他們為了過檢查而改名（arkite-frontend issue #6）。那種改名對正確性零貢獻。
  #
  # 改認三種形狀，任一成立即算：
  #   ① 共享 promise：某識別名 X 出現 `X ??=` / `X = X ||` / `if (!X) X =`，
  #      且 X 在檔內被重複使用，並有 `.finally(` 或 `X = null` 或 `await/return X`
  #   ② 等待佇列：push 進陣列 → shift/forEach 取出 → resolve（文件參考實作的 waiters 模式）
  #   ③ 跨分頁鎖：navigator.locks.request(（ark-vault web 的做法，比單純 module 變數更強）
  #
  # ① 需要「同一個識別名出現兩次以上」的反向引用，grep -E 做不到（-P 在 BSD grep 也沒有），
  # 故用 awk 逐行收候選識別名、最後回頭數出現次數。
  has_single_flight() {
    awk '
      { lines[NR] = $0; buf = buf $0 "\n" }
      {
        if (match($0, /[A-Za-z_][A-Za-z0-9_]*[ \t]*\?\?=/)) {
          s = substr($0, RSTART, RLENGTH); sub(/[ \t]*\?\?=/, "", s); cand[s] = 1
        }
        if (match($0, /[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*(\|\||\?\?)/)) {
          s = substr($0, RSTART, RLENGTH); sub(/[ \t]*=.*/, "", s); cand[s] = 1
        }
        if (match($0, /if[ \t]*\([ \t]*![ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*\)/)) {
          s = substr($0, RSTART, RLENGTH)
          sub(/^if[ \t]*\([ \t]*![ \t]*/, "", s); sub(/[ \t]*\)$/, "", s); cand[s] = 1
        }
      }
      END {
        for (id in cand) {
          # 必須被重複使用：只有「宣告 + 一次賦值」不算共用同一個 in-flight
          tmp = buf
          if (gsub("[^A-Za-z0-9_]" id "[^A-Za-z0-9_]", "", tmp) < 2) continue
          # 且必須看得出它裝的是 promise。否則任何 memo 都會中：
          #   let cachedConfig = null; cachedConfig ??= { … }; return cachedConfig
          # 形狀跟單航道一模一樣，但跟 refresh 無關（fixture single-flight-missing 鎖住這條）
          eviden = 0
          for (i = 1; i <= NR; i++) {
            L = lines[i]
            if ((L ~ (id "[^A-Za-z0-9_]") || L ~ (id "$")) &&
                L ~ /Promise|\.then\(|\.finally\(|await |async /) eviden = 1
          }
          if (!eviden) continue
          # 且必須真的被等待或被清理——注意不能只查全檔有沒有 `.finally(` 或 `X = null`：
          # `let cfg = null` 這種宣告行自己就長那樣，會讓任何 `cfg ??= …` 都誤判成單航道。
          # 故逐行要求 .finally / .then / await / return 與該識別名出現在同一行。
          for (i = 1; i <= NR; i++) {
            L = lines[i]
            if (L ~ (id "[^A-Za-z0-9_].*\\.(finally|then)\\(") ||
                L ~ ("(await|return)[ \t]+" id "[^A-Za-z0-9_]") ||
                L ~ ("(await|return)[ \t]+" id "$")) exit 0
          }
        }
        exit 1
      }
    ' <<<"$CLIENT_CODE" && return 0
    has "push\(" && has "shift\(\)|forEach" && has "resolve" && return 0
    has "navigator\.locks\.request\(" && return 0
    return 1
  }
  if has "from ['\"]@arkite/api-client|require\(['\"]@arkite/api-client" && has "mode: *['\"]cookie['\"]"; then
    # cookie mode 自帶 refresh queue；bearer mode 則要自己給 refreshUrl（anvil-one 未設）
    pass "refresh-on-401 由 @arkite/api-client cookie mode 提供（§3.2）"
  elif has "refreshUrl"; then
    pass "refresh-on-401 已設定 refreshUrl（§3.2）"
  elif has "/auth/refresh|refreshSession|refreshToken\("; then
    # 有 refresh，再看有沒有做單航道（token rotation 下並發 401 必須排隊等同一次）
    if has_single_flight; then
      pass "自建 client 已實作 refresh-on-401 + 單航道（§5.3）"
    else
      warn "自建 client 有 refresh，但未偵測到單航道的常見形狀（共享 promise / 等待佇列 / Web Lock）：請人工確認 —— token rotation 下並發 401 會撲空/迴圈（§5.3；規範規定行為不規定命名，換個寫法可能只是本腳本看不出來）"
    fi
  elif has "location\.(href|replace|assign)[^\n]*login|navigate\(['\"]/login|router\.(push|replace)\(['\"]/login"; then
    # ark-finance #20 / ark-museum-web 的簽名：401 直接踢回 /login，沒有先嘗試 refresh
    fail "API client 於 401 直接導向 /login 但未見 refresh：access token 一過期就被登出（§3.2 鐵律）"
  else
    warn "未偵測到 refresh-on-401（§3.2 鐵律）：若 refresh 寫在此檔以外請人工確認，否則 access token 過期即登出"
  fi
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：不含應用層 API client，本段不適用）"
else
  warn "找不到 API client 檔案"
fi

# ── 7. XSS 防護（§5.6；2026-08-15 改為條件式）──
# 舊版無條件要求「裝 DOMPurify + 有 sanitize.ts」，結果是：
#   ①沒有任何 HTML 注入點的專案（ark-crew / ark-forge）被判 fail，只好裝一個永遠沒被呼叫的套件；
#   ②真正該擋的「有注入點卻沒 sanitize」反而檢查不到（裝了就過）。
# 改為以注入點為準：有 dangerouslySetInnerHTML / .innerHTML = 才要求 sanitize。
echo "7. XSS 防護"
SANITIZE_FILE=$(find "$FE_DIR" \( -name node_modules -o -name __fixtures__ -o -name '.?*' \) -prune -o -name "sanitize.ts" -print 2>/dev/null | head -1 || true)
HAS_DOMPURIFY=$(grep -rl '"dompurify"' "$FE_DIR"/package.json "$FE_DIR"/packages/*/package.json "$FE_DIR"/apps/*/package.json 2>/dev/null | head -1 || true)
[ -z "$HAS_DOMPURIFY" ] && [ -n "$SANITIZE_FILE" ] && grep -q "@arkite/utils" "$SANITIZE_FILE" 2>/dev/null && HAS_DOMPURIFY="$SANITIZE_FILE"
# 找注入點（排除 node_modules、生成物、測試檔與文件——
# 測試裡的 `document.body.innerHTML = '<div id="root"></div>'` 是固定字串的 setup，不是注入點）
#
# 三道收緊，每道都對應 issue #20 的實測誤報：
#   ① **必須是賦值**才算注入點，對齊本段開頭註解早就宣告的意圖（「有 dangerouslySetInnerHTML
#      / .innerHTML = 才要求 sanitize」）。舊版是裸字串比對，
#      連 `const snapshot = el.innerHTML`（純讀取）與 `el.innerHTML === x`（比較）都算注入點。
#   ② 只掃程式碼副檔名（見 list_source_web），不掃 .md——文件裡的範例碼不是注入點。
#   ③ 再逐檔剝整行註解確認（第四次撞同一根釘子）。ark-vault `apps/web` 全專案僅有的
#      兩處 dangerouslySetInnerHTML 都在「**不得**用 dangerouslySetInnerHTML」的註解裡，
#      卻讓整個 app 被判 §5.6 不合格——專案越照規範在註解裡寫明禁用，就越容易被判不合規。
#      JSX 的 `{/* ... */}` 也要剝，那正是 ark-vault ImportRunsTab.tsx 的形狀。
INJECTION_RE='dangerouslySetInnerHTML[[:space:]]*=|\.innerHTML[[:space:]]*\+?=([^=]|$)'
INJECTION_SITES=$(list_source_web "$FE_DIR" |
  xargs grep -lE "$INJECTION_RE" /dev/null 2>/dev/null |
  while IFS= read -r f; do
    # here-string，不要用 `sed | grep -q`：grep -q 命中即退出會讓 sed 收到 SIGPIPE，
    # 在 `set -o pipefail` 下整條 pipeline 回非 0 ⇒ 大檔案的真注入點會被靜默漏掉
    FILE_CODE=$(sed -e '/^[[:space:]]*\/\//d' -e '/^[[:space:]]*\*/d' -e '/^[[:space:]]*\/\*/d' \
      -e '/^[[:space:]]*{\/\*/d' -e '/^[[:space:]]*<!--/d' "$f" 2>/dev/null || true)
    grep -qE "$INJECTION_RE" <<<"$FILE_CODE" && printf '%s\n' "$f"
  done || true)
if [ -z "$INJECTION_SITES" ]; then
  pass "無 HTML 注入點（dangerouslySetInnerHTML / innerHTML），§5.6 不適用"
elif [ -n "$HAS_DOMPURIFY" ]; then
  # 有注入點也有 sanitize 能力，再抽查注入點附近是否真的呼叫 sanitize
  if grep -rq --exclude-dir=node_modules "sanitizeHtml\|DOMPurify.sanitize" "$FE_DIR" 2>/dev/null; then
    pass "有注入點，且已使用 sanitizeHtml / DOMPurify.sanitize（§5.6）"
  else
    fail "有 dangerouslySetInnerHTML/innerHTML 但全專案找不到 sanitize 呼叫（§5.6）"
  fi
else
  fail "有 dangerouslySetInnerHTML/innerHTML 卻未具備 sanitize 能力（DOMPurify / @arkite/utils，§5.6）"
fi

# ── 8. Secret 偵測 ──
echo "8. Secret 偵測"
PRE_COMMIT="$(find_up '.pre-commit-config.yaml' || echo "$PROJECT_DIR/.pre-commit-config.yaml")"
if [ -f "$PRE_COMMIT" ] && grep -q "detect-secrets" "$PRE_COMMIT" 2>/dev/null; then
  pass "detect-secrets hook 已配置"
else
  fail "缺少 detect-secrets pre-commit hook"
fi
if [ -f "$PROJECT_DIR/.secrets.baseline" ]; then
  pass ".secrets.baseline 存在"
else
  fail ".secrets.baseline 不存在"
fi

# ── 9. 環境變數 Zod 驗證 ──
echo "9. 環境變數 Zod 驗證"
# 2026-08-16 全艦隊實測（issue #8 後的位置無關化）：11 個前端的 env 檔**全都叫 env.ts**，
# 變的只有目錄（utils/ lib/ config/ config/src/）——所以錨定檔名、不錨定路徑（同 sanitize.ts 的做法）。
# 寫法有三種，任一算合規：z.object schema、@arkite/config 的 createEnv、
# envSchema.parse({ VITE_X: import.meta.env.VITE_X })——注意 parse 的是**物件字面值**不是 env 本體，
# 簽名不能寫成 parse(import.meta.env)（實測全艦隊零命中）。
# 沒有任何 env.ts 時退而求其次：找「同檔含 (z.object|createEnv) 與 (import.meta.env|process.env)」。
# 口徑與 generate-snapshot.sh 的 env 偵測一致（§維護規則第 3 條），改任一邊都要同步。
# 遍歷**所有** env.ts 候選、取第一個帶驗證簽名的——不能 head -1 再驗：
# ark-museum/web 有 e2e/env.ts（無 zod，字母序在 src/ 前），head -1 撿到它就誤判整段 fail。
ENV_FILE=""
while IFS= read -r cand; do
  [ -n "$cand" ] || continue
  if grep -qE "z\.object|createEnv|@arkite/config" "$cand" 2>/dev/null; then ENV_FILE="$cand"; break; fi
done < <(find "$FE_DIR" \( -name node_modules -o -name __fixtures__ -o -name arkite -o -name '.?*' \) -prune -o -name "env.ts" -print 2>/dev/null)
if [ -z "$ENV_FILE" ]; then
  ENV_FILE=$(list_source_ts "$FE_DIR" | xargs grep -lE "z\.object|createEnv" /dev/null 2>/dev/null |
    xargs grep -lE "import\.meta\.env|process\.env" /dev/null 2>/dev/null | head -1 || true)
fi
if [ -n "$ENV_FILE" ] && grep -qE "z\.object|createEnv|@arkite/config" "$ENV_FILE" 2>/dev/null; then
  pass "環境變數經 Zod 驗證（${ENV_FILE#"$FE_DIR"/}）"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：不讀執行期環境變數，env schema 由 consumer 端定義，本段不適用）"
else
  fail "未偵測到環境變數驗證點（找任意位置的 env.ts、或同檔含 zod/createEnv 與 env 存取的檔案）：環境變數必須經 schema 驗證（§5.4）"
fi

# ── 10. ESLint 配置 ──
echo "10. ESLint 配置"
ESLINT_CONFIG=$(find "$FE_DIR" -maxdepth 1 -name "eslint.config.*" 2>/dev/null | head -1)
if [ -n "$ESLINT_CONFIG" ]; then
  pass "ESLint Flat Config 格式"
  if grep -q "no-explicit-any.*error" "$ESLINT_CONFIG" 2>/dev/null; then
    pass "no-explicit-any: error"
  elif grep -q "no-explicit-any.*warn" "$ESLINT_CONFIG" 2>/dev/null; then
    warn "no-explicit-any: warn (應為 error)"
  elif grep -q "@arkite/ui/eslint-config\|@arkite-ui/core/eslint-config\|createEslintConfig" "$ESLINT_CONFIG" 2>/dev/null; then
    pass "no-explicit-any: error (via 共享 eslint-config)"
  else
    fail "no-explicit-any 未配置"
  fi
else
  if find "$FE_DIR" -maxdepth 1 -name ".eslintrc*" 2>/dev/null | grep -q .; then
    fail "使用 Legacy ESLint 配置（應遷移至 Flat Config）"
  else
    fail "找不到 ESLint 配置"
  fi
fi

# ── 11. Pre-commit Hooks ──
echo "11. Pre-commit Hooks"
if find_up ".husky" >/dev/null; then
  pass "Husky 已配置"
else
  fail "Husky 未配置"
fi
# lint-staged 可能宣告在中間層或 root 的 package.json（巢狀 monorepo 常見）
LS_PKG=""
for _layer in "${LAYERS[@]}"; do
  if [ -f "$_layer/package.json" ] && grep -q "lint-staged" "$_layer/package.json" 2>/dev/null; then
    LS_PKG="$_layer/package.json"; break
  fi
done
if [ -n "$LS_PKG" ]; then
  pass "lint-staged 已配置"
  if grep -q "max-warnings 0\|max-warnings=0" "$LS_PKG" 2>/dev/null; then
    pass "lint-staged 使用 --max-warnings 0"
  else
    warn "lint-staged 缺少 --max-warnings 0"
  fi
else
  fail "lint-staged 未配置"
fi

# ── 12. Vite 配置（Next.js 專案不適用，§5.19.7） ──
echo "12. Vite 配置"
NEXT_CONFIG=$(find "$FE_DIR" -maxdepth 1 -name "next.config.*" 2>/dev/null | head -1 || true)
if [ -n "$NEXT_CONFIG" ]; then
  pass "（Next.js 專案，Vite 配置不適用，見 §5.19.7）"
  VITE_SKIP=1
else
  VITE_SKIP=0
fi
VITE_CONFIG=$(find "$FE_DIR" -maxdepth 1 -name "vite.config.*" 2>/dev/null | head -1)
if [ -z "$VITE_CONFIG" ] && [ -d "$FE_DIR/apps" ]; then
  # monorepo: 檢查 apps 下
  VITE_CONFIG=$(find "$FE_DIR/apps" -maxdepth 2 -name "vite.config.*" 2>/dev/null | head -1)
fi
ALL_VITE=$(find "$FE_DIR" \( -name node_modules -o -name __fixtures__ -o -name '.?*' \) -prune -o -name "vite.config.*" -print 2>/dev/null)
if [ "$VITE_SKIP" = "1" ]; then
  :  # Next.js 專案已在上方 pass
elif [ -n "$ALL_VITE" ]; then
  if echo "$ALL_VITE" | xargs grep -lq "sourcemap.*false" 2>/dev/null; then
    pass "sourcemap: false"
  else
    warn "未明確設定 sourcemap: false"
  fi
  if echo "$ALL_VITE" | xargs grep -lq "manualChunks" 2>/dev/null; then
    pass "manualChunks 已配置"
  else
    fail "缺少 manualChunks 配置"
  fi
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：以 tsup 打包，不需 vite.config，§5.19.7 同理）"
else
  fail "找不到 vite.config"
fi

# ── 13. Git 工作流程 ──
echo "13. Git 工作流程 (Conventional Commits)"
# --no-merges：合併 commit（"Merge branch 'x' into 'main'"）本來就不是 Conventional Commits 格式，
# 而走 MR 流程的專案在預設分支上最近一筆幾乎永遠是 merge commit ⇒ 舊版對所有人都誤報一次
LAST_COMMIT=$(cd "$PROJECT_DIR" && git log --oneline --no-merges -1 2>/dev/null || echo "")
if echo "$LAST_COMMIT" | grep -qE "^[a-f0-9]+ (feat|fix|docs|style|refactor|test|chore|build|ci|perf|revert)"; then
  pass "最近 commit 符合 Conventional Commits"
else
  warn "最近 commit 可能不符合格式: $LAST_COMMIT"
fi

# ── 14. CI/CD ──
echo "14. CI/CD 前端檢查"
if [ -n "$CI_FILES_ALL" ]; then
  # 比對 CI 實際「跑了什麼命令」，不比對 job 名（issue #6 的同一個病，而且更沒道理：
  # job 名 100% 是各專案自取的，規範從未指定；job 叫 lint:web 會被舊版判成沒跑 lint）
  if ci_grep '(eslint|(pnpm|npm run|yarn|npx)[^#]*\blint\b)' ||
     ci_grep '(tsc\b|--noEmit|type-?check)'; then
    pass "CI 有跑前端 lint/typecheck 命令"
  else
    fail "CI 未見 lint 或 typecheck 命令（找的是實際命令，非 job 名）"
  fi
  if ci_grep '((pnpm|npm run|yarn|npx)[^#]*\bbuild\b|vite build|next build|tsup)'; then
    pass "CI 有跑前端 build 命令"
  else
    warn "CI 未見 build 命令（找的是實際命令，非 job 名）"
  fi
else
  fail "找不到 CI 定義（找過 .gitlab-ci.yml 與 .github/workflows/*.yml）"
fi

# ── 15. @arkite-ui/core ──
echo "15. @arkite-ui/core"
if grep -q '"@arkite-ui/core"' "$FE_DIR/package.json" 2>/dev/null; then
  UI_VER=$(node -e "const p=require('$FE_DIR/package.json'); console.log((p.dependencies||{})['@arkite-ui/core']||'')" 2>/dev/null)
  pass "@arkite-ui/core $UI_VER"
elif grep -q '"@arkite/ui"' "$FE_DIR/package.json" 2>/dev/null; then
  UI_VER=$(node -e "const p=require('$FE_DIR/package.json'); console.log((p.dependencies||{})['@arkite/ui']||'')" 2>/dev/null)
  warn "仍使用舊套件名 @arkite/ui ${UI_VER}（應遷移至 @arkite-ui/core，見行動計畫 #15）"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：不直接依賴 UI 套件，本段不適用）"
else
  fail "@arkite-ui/core 未安裝"
fi

# ── 16. Prettier ──
echo "16. Prettier 格式化"
PRETTIER_CONFIG=$(find "$FE_DIR" -maxdepth 1 -name ".prettierrc*" 2>/dev/null | head -1)
if [ -n "$PRETTIER_CONFIG" ]; then
  if grep -q "printWidth.*100\|\"printWidth\": 100" "$PRETTIER_CONFIG" 2>/dev/null; then
    pass "printWidth: 100"
  elif grep -q "@arkite/ui/prettier-config\|@arkite-ui/core/prettier-config" "$PRETTIER_CONFIG" 2>/dev/null; then
    pass "printWidth: 100 (via 共享 prettier-config)"
  else
    warn "printWidth 不是 100"
  fi
else
  warn "找不到 .prettierrc"
fi

# ── 17. 分頁 API ──
echo "17. 分頁 API"
# 掃全部源碼而非只掃 */services/api/*.ts（issue #8 後續）：lib/ 慣例的專案在舊版是
# 「無 service 檔案需檢查」**空過**——ark-museum 36/36 裡這條從沒真的驗過。
# 2026-08-16 實測：全艦隊 services/api 之外零命中（擴大掃描不會新增 warn），
# 但生成物 schema.d.ts 內含 limit/offset 參數定義 6 處——list_source_ts 已排除生成物與測試。
# 候選逐檔剝整行註解再確認（第三次撞同一根釘子）：ark-crew / ark-forge 的
# `/** 標準分頁外殼（禁 limit/offset）。 */` 是在**宣告禁用**，不剝註解會被判成在用。
PAGE_HITS=$(list_source_ts "$FE_DIR" |
  xargs grep -lE 'limit.*offset|[?&]limit=' /dev/null 2>/dev/null |
  while IFS= read -r f; do
    sed -e '/^[[:space:]]*\/\//d' -e '/^[[:space:]]*\*/d' -e '/^[[:space:]]*\/\*/d' "$f" 2>/dev/null |
      { grep -qE 'limit.*offset|[?&]limit=' && printf '%s\n' "$f"; } || true
  done || true)
if [ -n "$PAGE_HITS" ]; then
  warn "仍使用 limit/offset 參數（應改為 page/page_size）：$(printf '%s\n' "$PAGE_HITS" | head -1 | sed "s|^$FE_DIR/||") 等 $(printf '%s\n' "$PAGE_HITS" | grep -c .) 檔"
else
  pass "未偵測到 limit/offset 參數（全源碼掃描，符合 page/page_size 規範）"
fi

# ── 18. Config 自主定義（§5.5 / §5.11：不從 @arkite/ui import） ──
echo "18. Config 自主定義"
ESLINT_LOCAL=$(find "$FE_DIR" -maxdepth 1 -name "eslint.config.*" 2>/dev/null | head -1)
# ⚠️ 只算**從套件** import 的共享 config，不算相對路徑（issue：arkite-ui 誤報）。
# arkite-ui 自己就是 `createEslintConfig` 的提供者，它的 eslint.config.js 寫的是
# `import { createEslintConfig } from './src/configs/eslint.js'`——那是它的原始碼。
# 舊版只認函式名，把提供者判成「使用共享 config」：**提供者用自己的東西不叫依賴別人**。
# 與 §5.3 用裸字串誤中註解同型（第七次）。
if [ -n "$ESLINT_LOCAL" ] && grep -qE "from[[:space:]]+['\"]@arkite(-ui/core|/ui)/eslint-config|require\(['\"]@arkite(-ui/core|/ui)/eslint-config" "$ESLINT_LOCAL" 2>/dev/null; then
  warn "ESLint 使用共享 eslint-config（§5.5 決策：各專案自行定義，應改為本地 config）"
else
  pass "ESLint config 為本地定義（符合 §5.5）"
fi
PRETTIER_LOCAL=$(find "$FE_DIR" -maxdepth 1 -name ".prettierrc*" 2>/dev/null | head -1)
if [ -n "$PRETTIER_LOCAL" ] && grep -q "@arkite/ui/prettier-config\|@arkite-ui/core/prettier-config" "$PRETTIER_LOCAL" 2>/dev/null; then
  warn "Prettier 使用共享 prettier-config（§5.11 決策：各專案自行定義，應改為本地 config）"
else
  pass "Prettier config 為本地定義（符合 §5.11）"
fi

# ── 19. OpenAPI 型別生成（§5.18，初期為建議） ──
echo "19. OpenAPI 型別生成"
# 比對「有沒有生成流程與生成物」，不比對特定 script 名與檔名（issue #6，ark-vault 實例）：
#   ① script 名放寬為 gen…types 的形狀 —— ark-vault 叫 gen:api-types，不含字面 "gen:types"
#   ② 搜尋範圍含 workspace root 與 packages/* —— 生成物放共用 package
#      （packages/api-types/schema.d.ts）給 web/field 兩個 app 共用，是**一份契約、一個生成點**，
#      比每個 app 各放一份 api.generated.ts 更正確；舊版只在 <app>/ 底下 find，看不到它
#   ③ 生成物以 openapi-typescript 的產物特徵（export interface/type paths）判定，不限檔名
GEN_PKGJSONS=$(
  for layer in "${LAYERS[@]}"; do
    ls "$layer"/package.json "$layer"/packages/*/package.json "$layer"/apps/*/package.json 2>/dev/null || true
  done | sort -u
)
GEN_SCRIPT=""
if [ -n "$GEN_PKGJSONS" ]; then
  GEN_SCRIPT=$(printf '%s\n' "$GEN_PKGJSONS" | xargs grep -lE '"gen[:_-]?(api[:_-]?)?types?[^"]*"[[:space:]]*:' 2>/dev/null | head -1 || true)
fi
if [ -n "$GEN_SCRIPT" ]; then
  pass "型別生成 script 已配置（§5.18）"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：不綁定特定後端 OpenAPI spec，§5.18 不適用）"
else
  warn "未偵測到型別生成 script（找 gen…types 形狀，已含 workspace root 與 packages/*）；若你的生成入口另有其名請人工確認（§5.18）"
fi
GEN_ARTIFACT=""
for layer in "${LAYERS[@]}"; do
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    # openapi-typescript 的產物一定有 paths 這個頂層型別；檔名叫什麼都可以
    if grep -qE '^export (interface|type) paths' "$f" 2>/dev/null; then GEN_ARTIFACT="$f"; break; fi
    case "$f" in */api.generated.ts) GEN_ARTIFACT="$f"; break ;; esac
    # ⚠️ 用 -prune 而不是 -not -path：後者只過濾輸出，find 仍會走進 node_modules，
    # 在 LAYERS 逐層掃描下慢到會讓整支腳本看起來像卡死。
    # 同時 prune 掉隱藏目錄——.claude/worktrees、.git 的副本會讓報告指向非原始碼路徑。
  done < <(find "$layer" -maxdepth 6 \
    \( -name node_modules -o -name dist -o -name .next -o -name __fixtures__ -o -name '.?*' \) -prune -o \
    \( -name "*.generated.ts" -o -name "schema.d.ts" -o -name "*.gen.ts" \) -print 2>/dev/null)
  if [ -n "$GEN_ARTIFACT" ]; then break; fi
done
if [ -n "$GEN_ARTIFACT" ]; then
  pass "OpenAPI 型別生成物已簽入：${GEN_ARTIFACT#"$PROJECT_DIR"/}（§5.18）"
elif [ "$PROJECT_TYPE" = library ]; then
  pass "（library 型專案：無 OpenAPI 生成物，§5.18 不適用）"
else
  warn "未偵測到 OpenAPI 型別生成物（找 export interface paths 的產物，不限檔名，已含 packages/*）（§5.18）"
fi

# ── §5.21：手寫型別覆蓋生成 schema（issue #25，ark-harvest 回報）──
# §5.18 的生成物有 CI 逐位元組把關，但那只擋得住「生成物被改壞」。**手寫型別檔是繞過契約的後門**：
# 只要有人在旁邊手寫一個同名 interface，前端就能對著幻想的 schema 寫程式，而且 tsc 完全不會抱怨。
#
# ark-harvest 的實況：`SettingsPage` 的 13 個通知開關有 10 個接到後端不存在的欄位
# （手寫 `run_failed` vs 契約 `notify_run_failed`）。使用者切換 → UI 顯示成功 →
# PUT 的欄位被 Pydantic（extra=ignore）丟棄 → 設定永遠沒生效，全程沒有任何錯誤。
# 該專案當時的合規分數是 39/0/0。
#
# ⚠️ **這條只能 warn，不能 fail**（§23.8：假陽性淹沒真訊號比零命中更糟）。同名 ≠ bug——
# 實測 ark-rendoc-web 的 `AuthResponse`：手寫 `{ user: AuthUserInfo }` vs 生成
# `{ user: components["schemas"]["UserInfo"] }`，形狀其實是對的，只是用了自己的別名。
# 那是「目前無害但結構脆弱」（後端加欄位時手寫那份不會知道），不是 bug。
# 光 ark-harvest 一家就有 50 個命中，做成 fail 會直接擋掉整個專案。
#
# 兩層判準，第二層依回報者建議**降一級只當附註**（它是啟發式，會配錯）：
#   第一層｜精確同名 → warn
#   第二層｜`X` ↔ `XResponse` 等後綴配對 → 只列數字請人工確認
# **已別名到生成物的一律不算**（`export type X = components['schemas']['Y']` 是正確終點）。
if [ -n "$GEN_ARTIFACT" ]; then
  SHADOW=$(node - "$FE_DIR" "$GEN_ARTIFACT" <<'NODE' 2>/dev/null || true
const fs = require('fs'), path = require('path')
const [feDir, genPath] = process.argv.slice(2)
const read = (f) => { try { return fs.readFileSync(f, 'utf8') } catch { return '' } }

// 生成物的 components.schemas 名稱。schema 名剛好在 `schemas:` 再縮排一層
// （openapi-typescript 固定 4 空白）——量詞放寬成 \s{2,8} 會把巢狀欄位名也算進來
// （ark-harvest 實測 397 → 959）。
const gen = read(genPath)
const schemas = new Set()
const head = /^(\s*)schemas:\s*\{/m.exec(gen)
if (head) {
  const rest = gen.slice(head.index + head[0].length)
  const end = new RegExp('^' + head[1] + '\\};', 'm').exec(rest)
  const block = end ? rest.slice(0, end.index) : rest
  const key = new RegExp('^' + head[1] + '    ([A-Za-z_][\\w]*)\\s*:', 'gm')
  let m
  while ((m = key.exec(block))) schemas.add(m[1])
}
if (!schemas.size) process.exit(0)

const PRUNE = new Set(['node_modules', 'dist', '.next', 'build', 'out', 'dist-ssr',
  'storybook-static', 'coverage', 'tests', '__tests__', 'e2e', '__fixtures__'])
const own = []
;(function walk(dir, depth = 0) {
  if (depth > 8) return
  let entries
  try { entries = fs.readdirSync(dir, { withFileTypes: true }) } catch { return }
  for (const e of entries) {
    const full = path.join(dir, e.name)
    if (e.isDirectory()) {
      if (!PRUNE.has(e.name) && !e.name.startsWith('.')) walk(full, depth + 1)
      continue
    }
    if (!/\.tsx?$/.test(e.name) || /\.(test|spec)\./.test(e.name) || /\.d\.ts$/.test(e.name)) continue
    if (path.resolve(full) === path.resolve(genPath)) continue
    const re = /^export\s+(interface|type)\s+([A-Za-z_][\w]*)\b([^\n]*)/gm
    let m
    while ((m = re.exec(read(full)))) {
      // 已別名到生成物 → 這就是正確終點，不報
      if (m[1] === 'type' && /=\s*(components|paths|operations)\s*\[/.test(m[3])) continue
      own.push(m[2])
    }
  }
})(feDir)

const exact = [...new Set(own.filter((n) => schemas.has(n)))]
const exactSet = new Set(exact)
const SUFFIX = ['Response', 'Request', 'Out', 'Read', 'Create', 'Update']
const near = [...new Set(own.filter((n) => !exactSet.has(n) && SUFFIX.some((s) => schemas.has(n + s))))]
process.stdout.write([exact.length, near.length, exact.slice(0, 3).join('、')].join('\t'))
NODE
  )
  SHADOW_EXACT=$(printf '%s' "$SHADOW" | cut -f1)
  SHADOW_NEAR=$(printf '%s' "$SHADOW" | cut -f2)
  SHADOW_SAMPLE=$(printf '%s' "$SHADOW" | cut -f3)
  case "$SHADOW_EXACT" in '' | *[!0-9]*) SHADOW_EXACT=0 ;; esac
  case "$SHADOW_NEAR" in '' | *[!0-9]*) SHADOW_NEAR=0 ;; esac
  NEAR_NOTE=""
  [ "$SHADOW_NEAR" -gt 0 ] && NEAR_NOTE="；另有 $SHADOW_NEAR 個 X↔XResponse 形狀的疑似配對（啟發式，可能誤配，請人工確認）"
  # ── 存量債的 ratchet（§5.21.1；移植自 arkite-backend §23.8）──
  # 一個 78 命中的 WARN 是**死訊號**：它永遠不會變狀態，分不出「新增的債」與「存量的債」，
  # 於是沒人動它，而新債就混在裡面看不見。實測 ark-finance 78 / ark-harvest 50 / ark-connect 41
  # ——正是後端當年被 122 個 naive datetime 命中時的同一個形狀。
  #
  # 改判「有沒有變多」而不是「是不是零」：專案放一份基準檔，
  #   > 基準 → FAIL（存量債可以慢慢還，**但不准長大**）
  #   = 基準 → PASS
  #   < 基準 → WARN（還掉了但基準沒跟著降，請調低——否則新債會躲在這段餘裕裡）
  #   無檔案 / 無此 key / JSON 壞掉 → 退回原本的全量 WARN（沒設定的專案行為不變）
  #
  # ⚠️ 與後端的一處**刻意差異**：先找 `$FE_DIR` 再找 `$PROJECT_DIR`。後端一個 repo 一個 app，
  # 前端有 monorepo——ark-vault 的 apps/web 與 apps/field 命中數不同（3 與 1），
  # 一份 repo 根目錄的基準檔容納不了兩個。
  BASELINE_FILE=""
  for _b in "$FE_DIR/.compliance-baseline.json" "$PROJECT_DIR/.compliance-baseline.json"; do
    [ -f "$_b" ] && { BASELINE_FILE="$_b"; break; }
  done
  SHADOW_BASE=""
  if [ -n "$BASELINE_FILE" ]; then
    SHADOW_BASE=$(node -e "
const j = require('$BASELINE_FILE')
const v = j['handwritten_schema_shadows']
process.stdout.write(Number.isInteger(v) && v >= 0 ? String(v) : '')" 2>/dev/null || true)
    case "$SHADOW_BASE" in '' | *[!0-9]*) SHADOW_BASE="" ;; esac
  fi
  BASELINE_REL="${BASELINE_FILE#"$PROJECT_DIR"/}"
  if [ -n "$SHADOW_BASE" ]; then
    if [ "$SHADOW_EXACT" -gt "$SHADOW_BASE" ]; then
      fail "手寫型別與生成 schema 同名的數量變多了：$SHADOW_EXACT > 基準 ${SHADOW_BASE}（${BASELINE_REL}）。存量債可以慢慢還，但不准長大——新增的那些請改為 export type X = components['schemas']['X']（§5.21）"
    elif [ "$SHADOW_EXACT" -eq "$SHADOW_BASE" ]; then
      pass "手寫型別同名數 ${SHADOW_EXACT}＝基準（${BASELINE_REL}），存量債在控制內（§5.21）${NEAR_NOTE}"
    else
      warn "手寫型別同名數已降到 ${SHADOW_EXACT}，低於基準 ${SHADOW_BASE}——請把 $BASELINE_REL 的 handwritten_schema_shadows 調低到 ${SHADOW_EXACT}，否則新債會躲在這段餘裕裡（§5.21）"
    fi
  elif [ "$SHADOW_EXACT" -gt 0 ]; then
    warn "有 $SHADOW_EXACT 個手寫型別與生成的 schema 同名（$SHADOW_SAMPLE 等）${NEAR_NOTE}。同名不等於有 bug，但手寫那份不會跟著契約走——建議改為 export type X = components['schemas']['X']；數量大時可先用 .compliance-baseline.json 鎖住不再長大（§5.21）"
  elif [ "$SHADOW_NEAR" -gt 0 ]; then
    pass "無與生成 schema 同名的手寫型別（§5.21）${NEAR_NOTE#；}"
  else
    pass "無手寫型別覆蓋生成 schema（§5.21）"
  fi
fi

# ── 20. 測試（§5.17，初期為建議） ──
echo "20. 測試"
# ⚠️ **不可重用 §5.18 的 GEN_PKGJSONS**（issue #18）。那份候選刻意含祖先層的 sibling
# `apps/*`，因為「一份 OpenAPI 契約給多個 app 共用」本來就對；但測試不是同一回事——
# sibling app 的 Vitest 證明不了受檢 app 的 API service / auth refresh / RBAC 有被測。
# ark-museum 實例：稽核 `apps/web`（只有 Playwright e2e、無 test script）時，
# 因為 `apps/field` 有 Vitest 而拿到兩個 pass，最終報表 36/36「100% 合規」。
# 這是 ownership／scope 問題，不是命名問題（#6 是命名、#8 是位置，這是第三種）。
#
# 候選依「誰擁有這份測試」分兩級：
#   own（可 pass）—— 受檢單位自己、它底下的 apps/* 與 packages/*，
#                     以及它用 workspace: 協定宣告依賴的共用 package。
#                     注意「它底下的 apps/*」而非「祖先層的 apps/*」：FE_DIR 是
#                     workspace root 時那些 app 就是受檢對象；FE_DIR 是某個 app 時
#                     祖先層的 apps/* 才是 sibling，一律不納入。
#   ws（只能 warn）—— 祖先層的 workspace root。它證明的是「這個 workspace 有測試」，
#                     不是「受檢 app 被測了」，依 §5.17 措辭規則只能請人工確認。
TEST_OWN_PKGJSONS=$(
  ls "$FE_DIR"/package.json "$FE_DIR"/apps/*/package.json "$FE_DIR"/packages/*/package.json 2>/dev/null || true
)
# 受檢單位用 workspace: 協定宣告的依賴 → 對應回各層 packages/* 的實體
if [ -f "$FE_DIR/package.json" ]; then
  WS_DEPS=$(node -e "
const p=require('$FE_DIR/package.json');
const all={...(p.dependencies||{}),...(p.devDependencies||{})};
for (const [k,v] of Object.entries(all)) if (String(v).startsWith('workspace:')) console.log(k)
" 2>/dev/null || true)
  while IFS= read -r dep; do
    [ -n "$dep" ] || continue
    for layer in "${LAYERS[@]}"; do
      for cand in "$layer"/packages/*/package.json; do
        [ -f "$cand" ] || continue
        node -e "process.exit(require('$cand').name === '$dep' ? 0 : 1)" 2>/dev/null &&
          TEST_OWN_PKGJSONS="$TEST_OWN_PKGJSONS
$cand"
      done
    done
  done <<<"$WS_DEPS"
fi
TEST_OWN_PKGJSONS=$(printf '%s\n' "$TEST_OWN_PKGJSONS" | grep -v '^$' | sort -u || true)
TEST_WS_PKGJSONS=$(
  { for layer in "${LAYERS[@]}"; do ls "$layer"/package.json 2>/dev/null || true; done; } |
    grep -v '^$' | sort -u | while IFS= read -r pj; do
      printf '%s\n' "$TEST_OWN_PKGJSONS" | grep -qxF "$pj" || printf '%s\n' "$pj"
    done || true
)
# 例外：workspace root 的 test script **明確委派**到受檢單位時（`pnpm --filter web test`），
# 那份 script 就是受檢單位的證據，升格為 own。只認明確點名，不認 `pnpm -r test` 這種
# 全域委派——後者證明的仍是「workspace 有測試」，回到 warn 那一級。
APP_PKG_NAME=$(node -e "process.stdout.write(require('$FE_DIR/package.json').name||'')" 2>/dev/null || true)
APP_DIR_BASE=$(basename "$FE_DIR")
_root_delegates_to_app() { # $1=package.json 路徑
  local script n pat
  script=$(node -e "const p=require('$1');process.stdout.write((p.scripts||{}).test||'')" 2>/dev/null || true)
  [ -n "$script" ] || return 1
  for n in "$APP_PKG_NAME" "$APP_DIR_BASE"; do
    [ -n "$n" ] || continue
    pat=$(printf '%s' "$n" | sed 's/[][\.*^$/]/\\&/g')
    printf '%s\n' "$script" |
      grep -qE -- "--filter[ =]+['\"]?(\./)?${pat}(['\"]|[[:space:]]|\$)" && return 0
  done
  return 1
}
while IFS= read -r pj; do
  [ -n "$pj" ] || continue
  if _root_delegates_to_app "$pj"; then
    TEST_OWN_PKGJSONS="$TEST_OWN_PKGJSONS
$pj"
    TEST_WS_PKGJSONS=$(printf '%s\n' "$TEST_WS_PKGJSONS" | grep -vxF "$pj" || true)
  fi
done <<<"$TEST_WS_PKGJSONS"
TEST_OWN_PKGJSONS=$(printf '%s\n' "$TEST_OWN_PKGJSONS" | grep -v '^$' | sort -u || true)
# ⚠️ xargs 收到空輸入時仍會跑一次 grep，補 /dev/null 讓它永遠有第二個檔案參數
_has_test_framework() { # $1=換行分隔的 package.json 清單
  [ -n "$1" ] || return 1
  printf '%s\n' "$1" | grep -v '^$' |
    xargs grep -lE '"(vitest|jest|@playwright/test)"' /dev/null 2>/dev/null | grep -q .
}
_has_test_script() { # $1=換行分隔的 package.json 清單
  [ -n "$1" ] || return 1
  while IFS= read -r pj; do
    [ -n "$pj" ] || continue
    node -e "
const p=require('$pj');const s=(p.scripts||{}).test||'';
process.exit(s && !/no test specified/i.test(s) ? 0 : 1)" 2>/dev/null && return 0
  done <<<"$1"
  return 1
}
if _has_test_framework "$TEST_OWN_PKGJSONS"; then
  pass "測試框架已安裝（§5.17）"
elif _has_test_framework "$TEST_WS_PKGJSONS"; then
  warn "workspace 有測試框架，但受檢單位與其依賴的共用 package 沒有——sibling app 的測試不算數（§5.17，請人工確認）"
else
  warn "未偵測到測試框架（vitest / jest / playwright，已含受檢單位底下與其依賴的共用 package）（§5.17）"
fi
if _has_test_script "$TEST_OWN_PKGJSONS"; then
  pass "test script 已配置（§5.17）"
elif _has_test_script "$TEST_WS_PKGJSONS"; then
  warn "workspace root 有 test script，但受檢單位與其依賴的共用 package 沒有——sibling app 的不算數（§5.17，請人工確認）"
else
  warn "未偵測到可執行的 test script（已含受檢單位底下與其依賴的共用 package）（§5.17）"
fi

# ── 21. Docker 部署（§5.20；nginx server_name 在 gateway repo，屬人工檢查項） ──
echo "21. Docker 部署"
DOCKERFILES=$(find "$PROJECT_DIR" -maxdepth 3 \( -name node_modules -o -name __fixtures__ -o -name '.?*' \) -prune -o -name "Dockerfile*" -print 2>/dev/null)
if [ -n "$DOCKERFILES" ]; then
  if echo "$DOCKERFILES" | xargs grep -lE "^(ARG|ENV) +NPM_TOKEN" 2>/dev/null | grep -q .; then
    fail "Dockerfile 用 ARG/ENV 傳 NPM_TOKEN（會留在 image layer，§5.20 應改用 BuildKit secret）"
  elif echo "$DOCKERFILES" | xargs grep -l "NPM_TOKEN" 2>/dev/null | grep -q .; then
    if echo "$DOCKERFILES" | xargs grep -l -- "--mount=type=secret" 2>/dev/null | grep -q .; then
      pass "NPM_TOKEN 走 BuildKit secret（--mount=type=secret）"
    else
      warn "Dockerfile 引用 NPM_TOKEN 但未見 --mount=type=secret（§5.20）"
    fi
  else
    pass "Dockerfile 未直接引用 NPM_TOKEN"
  fi
else
  pass "（無 Dockerfile 需檢查）"
fi
# .yaml 也要認：舊版只找 *.yml，用 docker-compose.yaml 的專案整段被靜默跳過。
#
# ⚠️ **掃全部 compose 檔，不是 `find | head -1` 挑一份**（issue #22）。舊版兩個毛病：
#   ① `find` 的回傳順序不保證 ⇒ 多份 compose 的專案（base / dev / prod 是常見配置）
#      拿到的是擲骰子的結論，換一台 runner 同一份 code 可能翻面。
#   ② 語意也錯：named volume 通常宣告在 **base** 檔、bind mount 在 **dev override** 檔，
#      只看一份必然對不起來。ark-rendoc-web 實測：`docker-compose.yml` 的 web service
#      兩項都做對了（`web_node_modules:/app/node_modules` + `memory: 512M`），卻因為
#      挑中 `docker-compose.dev.yml` 而拿到兩個假警告。
#   同型的 `find | head -1` 剛在 arkite-backend §17（Dockerfile 選擇）修掉，這是第二例。
COMPOSE_FILES=$(find "$PROJECT_DIR" -maxdepth 1 \( -name "docker-compose*.yml" -o -name "docker-compose*.yaml" -o -name "compose*.yml" -o -name "compose*.yaml" \) 2>/dev/null | sort || true)
if [ -n "$COMPOSE_FILES" ]; then
  COMPOSE_COUNT=$(printf '%s\n' "$COMPOSE_FILES" | grep -c .)
  # ⚠️ bind mount 要限定在**前端目錄**底下（issue #22 建議 3）：ark-rendoc-web 的
  # `docker-compose.dev.yml` 只 override 後端 `api` service，它的 `./src:/app/src`
  # 掛的是 uvicorn 的 Python 原始碼，跟 node_modules 一點關係都沒有。
  # 前端就是受檢者自己（FE_DIR == PROJECT_DIR）時無從區分，退回原本的寬鬆比對。
  FE_REL="${FE_DIR#"$PROJECT_DIR"/}"
  if [ "$FE_REL" != "$FE_DIR" ] && [ -n "$FE_REL" ]; then
    FE_ESC=$(printf '%s' "$FE_REL" | sed 's/[][\.*^$]/\\&/g')
    SRC_MOUNT_RE="\./${FE_ESC}/[^:]*src:/"
  else
    SRC_MOUNT_RE="\./[^:]*src:/"
  fi
  # 任一份滿足即算數——三個條件各自可能落在不同檔案
  _compose_any() { printf '%s\n' "$COMPOSE_FILES" | xargs grep -lE "$1" /dev/null 2>/dev/null | grep -q .; }
  if _compose_any "$SRC_MOUNT_RE"; then
    if _compose_any "node_modules:/"; then
      pass "node_modules 有 named volume 保護（掃描 $COMPOSE_COUNT 份 compose）"
    else
      warn "compose 有前端 src bind mount 但無 node_modules named volume（§5.20 volume mount 陷阱；已掃描全部 $COMPOSE_COUNT 份）"
    fi
  else
    pass "（無前端 src bind mount，不需 node_modules named volume）"
  fi
  # memory limit 針對 dev 型 compose（esbuild optimization）
  if _compose_any "Dockerfile\.dev"; then
    if _compose_any "memory:"; then
      pass "memory limit 已設定（掃描 $COMPOSE_COUNT 份 compose）"
    else
      warn "dev compose 未設 memory limit（esbuild 需 >= 512M，§5.20；已掃描全部 $COMPOSE_COUNT 份）"
    fi
  else
    pass "（非 dev compose，不強制 memory limit）"
  fi
else
  pass "（無 docker-compose 需檢查）"
fi

# ── 22. Frontend CI npm 授權 + build scripts（§5.22；pnpm 硬化通案，初期為 warn） ──
echo "22. Frontend CI npm 授權 + build scripts (§5.22)"
NPMRC_FILE="$FE_DIR/.npmrc"
if [ -f "$NPMRC_FILE" ]; then
  if grep -qE '_authToken=\$\{?NPM_TOKEN' "$NPMRC_FILE" 2>/dev/null; then
    warn "committed .npmrc 內含 _authToken=\${NPM_TOKEN}：新版 pnpm 不展開 committed .npmrc 的環境變數 → 401；token 應於 CI before_script 寫入 user-level ~/.npmrc（§5.22）"
  else
    pass "committed .npmrc 未把 token 展開寫死（§5.22）"
  fi
else
  pass "（無 committed .npmrc 需檢查）"
fi
# pnpm 11+ 對 ignored build scripts（esbuild postinstall）改判 fatal。
# 解法（§5.22，2026-08-15 實測校正）:CI 釘 pnpm 10.28.2（別用 @latest）
#   + **pnpm-workspace.yaml** 的 onlyBuiltDependencies:（.npmrc 那個寫法 pnpm 10.28.2 讀不到）
if [ -f "$FE_DIR/package.json" ]; then
  NEEDS_BUILD=$(node -e "const p=require('$FE_DIR/package.json');const d={...(p.dependencies||{}),...(p.devDependencies||{})};process.stdout.write(d.vite||d.esbuild?'1':'')" 2>/dev/null || echo "")
  if [ -n "$NEEDS_BUILD" ]; then
    # 生效位置：pnpm-workspace.yaml（前端目錄或專案根）
    WS_OK=""
    for ws in "$FE_DIR/pnpm-workspace.yaml" "$PROJECT_DIR/pnpm-workspace.yaml"; do
      [ -f "$ws" ] && grep -qE "^onlyBuiltDependencies:" "$ws" 2>/dev/null && WS_OK="$ws"
    done
    if [ -n "$WS_OK" ]; then
      pass "pnpm-workspace.yaml 已放行 esbuild build script（§5.22）"
    elif [ -f "$FE_DIR/.npmrc" ] && grep -qE "onlyBuiltDependencies\[\]=" "$FE_DIR/.npmrc" 2>/dev/null; then
      # 目前 CI 釘 10.28.2，esbuild 靠平台專屬 optional package 仍拿得到 binary（僥倖非設計）；
      # 升 pnpm 11 即 fatal，故先 warn，2026-09-30 後轉 fail（§5.22）
      warn "放行設定只寫在 .npmrc：pnpm 10.28.2 實測讀不到（install 仍印 Ignored build scripts），須改寫到 pnpm-workspace.yaml（§5.22；2026-09-30 後轉 fail）"
    else
      warn "缺 pnpm-workspace.yaml 的 onlyBuiltDependencies: esbuild：pnpm 封鎖 esbuild postinstall → pnpm 11+ 為 fatal（§5.22）"
    fi
    if ci_grep "pnpm@latest"; then
      warn "CI 用 corepack prepare pnpm@latest：pnpm 11+ 對 ignored builds fatal，應 pin 版本（如 pnpm@10.28.2，§5.22）"
    # ⚠️ 舊版 regex 結尾多一個空白（"pnpm@[0-9]+ "），行尾就是 `corepack prepare pnpm@10` 時
    # 完全不匹配 → 只釘 major 的專案靜默逃過這條。改以「非數字非點」或行尾收邊。
    elif ci_grep "corepack prepare pnpm@[0-9]+([^.0-9]|$)"; then
      warn "CI 的 pnpm 版本只釘到 major（pnpm@10）：仍是移動標靶，應釘到 patch（§5.22）"
    fi
    # 舊寫法殘留檢查（規範前三版曾在這三個位置之間來回改錯）
    if node -e "const p=require('$FE_DIR/package.json');process.exit(p.pnpm&&p.pnpm.onlyBuiltDependencies?0:1)" 2>/dev/null; then
      warn "package.json 的 pnpm.onlyBuiltDependencies 新版 pnpm 已不讀，應改用 pnpm-workspace.yaml（§5.22）"
    fi
  fi
fi

# ── 23. 套件來源（§5.23；2026-08-15 決策：權威 registry = 公開 npmjs） ──
echo "23. 套件來源 (§5.23)"
if [ -f "$NPMRC_FILE" ]; then
  if grep -qE "^@arkite-ui:registry=" "$NPMRC_FILE" 2>/dev/null; then
    warn "committed .npmrc 仍把 @arkite-ui 映射到 GitLab registry：@arkite-ui/core 的權威來源已改為公開 npmjs（sha512 integrity、consumer 零 token），該行應刪除（§5.23）"
  else
    pass "@arkite-ui 未被 registry 映射覆蓋（走公開 npmjs，§5.23）"
  fi
  if grep -qE "^@arkite:registry=" "$NPMRC_FILE" 2>/dev/null; then
    pass "@arkite/* 映射到 GitLab 私有 registry（§5.23：內部 infra 的正確位置）"
  fi
fi
# vendored @arkite/*（ark-crm / ark-connect / anvil-one 模式）
if node -e "
const p=require('$FE_DIR/package.json');const d={...(p.dependencies||{}),...(p.devDependencies||{})};
process.exit(Object.entries(d).some(([k,v])=>/^@arkite\//.test(k)&&/^workspace:/.test(v))?0:1)" 2>/dev/null; then
  warn "@arkite/* 為 vendored（workspace:*）：與 producer 無對帳機制。當初 vendored 的理由（CI token 401）已不成立——CI 改用 CI_JOB_TOKEN 即可，可改回 registry 版本號（§5.23 / §D.10）"
fi

# CI 的 npm 認證方式（§5.22 更正版：用 CI_JOB_TOKEN，不要 deploy token）
if ci_grep "packages/npm/:_authToken"; then
  # 兩種寫法都要認：直接內插 `_authToken=${CI_JOB_TOKEN}`，以及 printf '%s' "${CI_JOB_TOKEN}"。
  # 用「同一行同時出現 _authToken 與該變數」判斷，比對精確的內插語法穩健。
  if ci_grep "_authToken.*CI_JOB_TOKEN|CI_JOB_TOKEN.*_authToken"; then
    pass "CI 用 CI_JOB_TOKEN 讀私有 registry（§5.22）"
  elif ci_grep "_authToken.*NPM_TOKEN|NPM_TOKEN.*_authToken"; then
    warn "CI 用 deploy token（NPM_TOKEN）讀私有 registry：改用 CI_JOB_TOKEN 即可，allowlist 已在 foson.co group 設好，改完可移除該 CI variable（§5.22 / §D.10）"
  fi
fi

# ── 24. 供應鏈稽核閘門（§5.23.0）──
# 2026-08-24 新增。由來是一個我們自己造成的不對稱：後端每個專案都有 pip-audit，
# 前端沒有對應閘門——實測 9 個專案裡 6 個有 pip-audit、只有 2 個有 pnpm audit。
# 而這週前端兩個最大的安全發現（issue #19 的 dompurify XSS、#24 的 react-router
# 未認證 RCE）**都來自那兩家碰巧有在跑的**，不是被規範抓到的。
#
# ⚠️ 認**實際命令**不認 job 名：job 叫 frontend-audit / audit / security-javascript
# 都可以，那是各專案自取的名字（§偵測原則：比對行為，不比對命名）。
echo "24. 供應鏈稽核閘門 (§5.23.0)"
AUDIT_RE="$(ci_behavior_re "pnpm[[:space:]]+audit")"
if [ -z "$CI_FILES_ALL" ]; then
  warn "找不到 CI 定義（.gitlab-ci.yml 或 .github/workflows/*.yml），無法確認是否有 pnpm audit 閘門（§5.23.0）"
elif ci_grep "$AUDIT_RE"; then
  # 有閘門，再看是不是還掛著 allow_failure——只在同一個 job 區塊內判斷
  # ⚠️ 要取**整個 job 區塊**，不能在命中當下就輸出——`allow_failure` 通常寫在
  # `script:` 後面，命中時還沒讀到。做法：緩衝整個區塊，遇到下一個 job 或 EOF 才決定要不要輸出。
  AUDIT_JOB=$(ci_job_block "$AUDIT_RE" || true)
  if printf '%s' "$AUDIT_JOB" | grep -qE "$SOFT_GATE_RE"; then
    warn "有 pnpm audit 閘門但被放行（allow_failure / continue-on-error）（§5.23.0：起步可以，但要訂拿掉的日期；存量弱點請用 .compliance-baseline.json 鎖住，不要靠 allow_failure 長期遮蔽）"
  else
    pass "CI 有 pnpm audit 閘門且為必過（§5.23.0）"
  fi
else
  warn "CI 沒有 pnpm audit 閘門（§5.23.0）：後端每個專案都有 pip-audit，前端這個不對稱讓 issue #19（dompurify XSS）與 #24（react-router 未認證 RCE）都是靠個別專案的好習慣才被發現，不是被規範抓到的。樣板見 §5.23.0"
fi

# ── 25. CI 格式閘門（§5.11.0）──
# 2026-08-24 新增。由來：arkite-ui 累積了 206 個不合格式的檔案，而它的 prettier
# config 與 lint-staged **都是對的**。兩者都只跑到「被碰過」的檔案——沒被碰過的
# 永遠不會被發現。實測全艦隊 11 個專案，這個閘門有 0 個。
#
# ⚠️ 認**實際命令**不認 job 名（§偵測原則：比對行為，不比對命名）。
# `prettier --check` 與 `prettier -c` 都算；`--write` 不算（那是修，不是檢查）。
echo "25. CI 格式閘門 (§5.11.0)"
FMT_RE="$(ci_behavior_re "prettier[^|&;]*(--check|[[:space:]]-c([[:space:]]|$))")"
if [ -z "$CI_FILES_ALL" ]; then
  warn "找不到 CI 定義（.gitlab-ci.yml 或 .github/workflows/*.yml），無法確認是否有 prettier --check 閘門（§5.11.0）"
elif ci_grep "$FMT_RE"; then
  # 取整個 job 區塊再看 allow_failure（同 §5.23.0 的做法：`allow_failure` 通常在 script 後面）
  FMT_JOB=$(ci_job_block "$FMT_RE" || true)
  if printf '%s' "$FMT_JOB" | grep -qE "$SOFT_GATE_RE"; then
    warn "有 prettier --check 閘門但被放行（allow_failure / continue-on-error）（§5.11.0：起步可以，但要訂拿掉的日期；存量漂移請先一次性 reformat）"
  else
    pass "CI 有 prettier --check 閘門且為必過（§5.11.0）"
  fi
else
  warn "CI 沒有 prettier --check 閘門（§5.11.0）：config 對、lint-staged 也對，仍然會累積不合格式的檔案——兩者都只跑到被碰過的檔案。arkite-ui 因此累積了 206 個（2026-08-24 全艦隊實測：這個閘門有 0 個）"
fi

# ── 結果 ──
TOTAL=$((PASS + WARN + FAIL))
echo ""
echo "======================================"
echo " 結果: $PASS 通過 / $WARN 警告 / $FAIL 未通過 (共 $TOTAL 項)"
echo ""
if [ "$FAIL" -eq 0 ] && [ "$WARN" -eq 0 ]; then
  echo " 🎉 100% 合規"
elif [ "$FAIL" -eq 0 ]; then
  echo " ✅ 基本合規（有 $WARN 項建議改善）"
else
  echo " ⚠️  有 $FAIL 項未通過，需要修復"
fi
echo "======================================"

exit "$FAIL"
