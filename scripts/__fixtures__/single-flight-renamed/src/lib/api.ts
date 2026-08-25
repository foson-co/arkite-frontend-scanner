// fixture：單航道做對了，但變數命名不在任何清單上（issue #6 的 ark-museum 情境）
// 期望：判定為「已實作 refresh-on-401 + 單航道」
import axios from 'axios'

export const api = axios.create({ baseURL: '/api', withCredentials: true })

let refreshing: Promise<void> | null = null

async function rotate(): Promise<void> {
  await api.post('/auth/refresh')
}

export function ensureFresh(): Promise<void> {
  refreshing ??= rotate().finally(() => {
    refreshing = null
  })
  return refreshing
}
