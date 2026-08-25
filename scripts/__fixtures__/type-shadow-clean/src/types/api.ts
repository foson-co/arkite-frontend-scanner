import type { components } from './api.generated'

// 全部別名到生成物 —— 這是 §5.21 的正確終點，一個都不該報
export type NotificationSettings = components['schemas']['NotificationSettings']
export type ApiKeyResponse = components['schemas']['ApiKeyResponse']
export type AuthResponse = components['schemas']['AuthResponse']
export type UserInfo = components['schemas']['UserInfo']
