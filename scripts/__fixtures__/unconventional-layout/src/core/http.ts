// fixture：API client 放在規範清單外的位置（core/），且單航道用任意命名。
// §5.2 為【建議】後目錄慣例不可作為偵測前提——本檔必須被「內容特徵」找到（issue #8 後續）。
import axios from 'axios'

export const http = axios.create({ baseURL: '/api', withCredentials: true })

let renewGate: Promise<void> | null = null

async function renew(): Promise<void> {
  await http.post('/auth/refresh')
}

export function ensureSession(): Promise<void> {
  renewGate ??= renew().finally(() => {
    renewGate = null
  })
  return renewGate
}
