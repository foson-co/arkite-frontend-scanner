// fixture：沒有 index.html、沒有 vite.config、沒有 src/main.tsx——不是 app。
// 也沒有 packages/ —— 舊版偵測只認那一種 library 形狀，會把這裡判成 app，
// 然後用 Zod / env.ts / vite.config 等 app 專屬檢查判 fail（issue #7 的同型）。
//
// keywords 裡刻意放了 "zod"：舊版 §5 用 `grep '"zod"'` 掃整個 package.json，
// 會把 keyword 當成「已安裝」——producer 自己就是這樣假過的。
export const Button = () => null
