// 舊版 DOM 寫法：賦值與累加賦值都必須算注入點
export function render(el, userInput) {
  el.innerHTML = userInput
  el.innerHTML += userInput
}
