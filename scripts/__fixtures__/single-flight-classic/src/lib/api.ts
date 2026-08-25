// fixture：文件 §5.3 參考實作的寫法（布林旗標 + 等待佇列）
// 期望：判定為「已實作 refresh-on-401 + 單航道」——舊版靠命名清單也能過，
// 這個 fixture 的用途是確保改成形狀比對之後**沒有退步**
import axios from 'axios'

export const api = axios.create({ baseURL: '/api', withCredentials: true })

let isRefreshing = false
let waiters: Array<(ok: boolean) => void> = []

const flush = (ok: boolean) => {
  waiters.forEach((w) => w(ok))
  waiters = []
}

export async function ensureFresh(): Promise<boolean> {
  if (isRefreshing) {
    return new Promise((resolve) => {
      waiters.push(resolve)
    })
  }
  isRefreshing = true
  try {
    await api.post('/auth/refresh')
    flush(true)
    return true
  } catch {
    flush(false)
    return false
  } finally {
    isRefreshing = false
  }
}
