# fixture 文件

規範 §5.6 的範例碼（文件裡的範例不是注入點）：

```tsx
<div dangerouslySetInnerHTML={{ __html: sanitizeHtml(content) }} />
```
