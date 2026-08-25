// fixture：全專案「提到」dangerouslySetInnerHTML / innerHTML 的地方都不是注入點（issue #20）
// 期望：§5.6 判為「無 HTML 注入點」，不得因為註解裡寫了規範就 fail
import { useRef } from 'react'

export function ImportRunsTab({ fileName, reason }: { fileName: string; reason: string }) {
  const ref = useRef<HTMLDivElement>(null)
  // 「哪一份檔」的唯一線索。由 React 轉義，不得用 dangerouslySetInnerHTML
  const snapshot = ref.current?.innerHTML // 純讀取，不是注入
  const same = ref.current?.innerHTML === snapshot // 比較，不是賦值
  return (
    <div ref={ref} data-same={String(same)}>
      {/* 檔名與原因都可能含 <script> 之類字元 —— 一律交給 React 轉義，不得用 dangerouslySetInnerHTML */}
      <span>{fileName}</span>
      <span>{reason}</span>
    </div>
  )
}
