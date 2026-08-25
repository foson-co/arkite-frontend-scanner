// fixture：註解陷阱——本檔只在「註解」提到 @arkite/api-client 與 axios.create，
// 不是 client（實測 ark-connect stores/auth.ts、ark-crm AuthRedirectGate.tsx 的形狀）。
// 偵測若用裸字串比對會把本檔誤認成第二支 client。
// 由 @arkite/api-client onUnauthorized 觸發 'auth:logout' 事件；不要在這裡 axios.create(。
export const session = { userId: null as string | null }
