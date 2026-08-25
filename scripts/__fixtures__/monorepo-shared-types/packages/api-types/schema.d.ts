export interface paths {
  "/v1/ping": { get: { responses: { 200: { content: { "application/json": unknown } } } } }
}
export interface components { schemas: Record<string, unknown> }
