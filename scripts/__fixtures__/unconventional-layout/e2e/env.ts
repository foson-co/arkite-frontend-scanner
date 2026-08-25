// fixture:e2e 測試用的 env helper——沒有 zod,字母序在 src/ 之前。
// 偵測若「head -1 再驗內容」會撿到本檔然後誤判整段 fail(ark-museum/web 實例)。
export const E2E_BASE = "http://localhost:5173"
