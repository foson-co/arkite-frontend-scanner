// fixture：真的有注入點、且全專案沒有 sanitize 能力（issue #20 的正向對照）
// 期望：§5.6 判為不合格
export function Preview({ userInput }: { userInput: string }) {
  return <div dangerouslySetInnerHTML={{ __html: userInput }} />
}
