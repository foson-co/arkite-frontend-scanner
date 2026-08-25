/**
 * fixture：openapi-typescript 的產物形狀。schema 名在 `schemas:` 再縮排一層（4 空白），
 * 巢狀欄位名再縮一層——判準若用寬鬆量詞會把欄位名也當成 schema 名。
 */
export interface paths {
    "/api/settings": {
        get: operations["get_settings"];
    };
}
export interface components {
    schemas: {
        /** NotificationSettings */
        NotificationSettings: {
            email_notifications: boolean;
            notify_run_failed: boolean;
        };
        /** ApiKeyResponse */
        ApiKeyResponse: {
            id: string;
            permissions: string[];
        };
        /** UserInfo */
        UserInfo: {
            id: number;
            email: string;
        };
        /** AuthResponse */
        AuthResponse: {
            user: components["schemas"]["UserInfo"];
        };
    };
}
export interface operations {
    get_settings: {
        responses: { 200: { content: { "application/json": components["schemas"]["NotificationSettings"] } } };
    };
}
