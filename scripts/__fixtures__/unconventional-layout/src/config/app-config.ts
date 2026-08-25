// fixture：env 驗證檔不叫 env.ts、也不在任何已知目錄——必須被內容 fallback 找到。
// 寫法比照 ark-finance / ark-museum 實況：parse 的是物件字面值，不是 env 本體。
import { z } from 'zod'

const schema = z.object({
  VITE_API_URL: z.string().url(),
})

export const cfg = schema.parse({
  VITE_API_URL: import.meta.env.VITE_API_URL,
})
