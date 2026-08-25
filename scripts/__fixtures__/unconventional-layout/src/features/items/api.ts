// fixture：limit/offset 用在 services/api/ 之外——舊版第 17 段完全掃不到這裡（空過）。
import { http } from '../../core/http'

export function listItems(l: number, o: number) {
  return http.get(`/items?limit=${l}&offset=${o}`)
}
