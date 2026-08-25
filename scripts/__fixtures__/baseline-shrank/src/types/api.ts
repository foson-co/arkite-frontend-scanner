import type { components } from './api.generated'

// ① 精確同名 —— 這就是 ark-harvest 那個 bug 的形狀：
//    手寫寫 run_failed，契約是 notify_run_failed，PUT 上去被 Pydantic 靜默丟棄
export interface NotificationSettings {
  email_notifications: boolean
  run_failed: boolean
}

// ② 後綴配對 —— 手寫叫 ApiKey，生成的叫 ApiKeyResponse。名稱不同，第一層抓不到
export interface ApiKey {
  id: string
  scopes: string[]
}

// ③ 已別名到生成物 —— 這是正確終點，不可報
export type AuthResponse = components['schemas']['AuthResponse']

// ④ 陷阱：`email_notifications` 是生成物裡 NotificationSettings 的**巢狀欄位名**，
//    不是 schema 名。schema 名的抽取若用寬鬆量詞（\s{2,8}）會把巢狀欄位一起撈進來，
//    這個宣告就會被誤判成第五個「同名」。ark-harvest 實測 397 → 959 就是這個 bug。
export type email_notifications = boolean
