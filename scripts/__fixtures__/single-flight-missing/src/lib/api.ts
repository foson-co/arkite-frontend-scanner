// fixture：有 refresh，但**沒有**任何 in-flight 去重——每次 401 都各自打一次 refresh。
// token rotation 下第二個請求會拿舊 token 撲空（§5.3 條件 2 不滿足）。
// 期望：判定為「未偵測到單航道的常見形狀」。
// 這是反例，用來確保形狀比對沒有寬到把什麼都放行。
import axios from 'axios'

export const api = axios.create({ baseURL: '/api', withCredentials: true })

// 注意：這裡也有一個 module-scope 變數與 ??=，但它與 refresh 無關（純 memo），
// 不可因為「檔案裡有 ??=」就誤判成單航道。
let cachedConfig: Record<string, string> | null = null
export function config(): Record<string, string> {
  cachedConfig ??= { locale: 'zh-TW' }
  return cachedConfig
}

export async function ensureFresh(): Promise<boolean> {
  const r = await api.post('/auth/refresh')
  return r.status === 200
}
