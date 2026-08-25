// fixture:宣告「禁用」的註解不可被判成「在用」(ark-crew/forge types/api.ts 實例)。
/** 標準分頁外殼(禁 limit/offset)。 */
export interface Page<T> { items: T[]; page: number; page_size: number; total: number }
