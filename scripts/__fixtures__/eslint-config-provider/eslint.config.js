// fixture：提供者用自己的原始碼（相對路徑）——arkite-ui 的實況，不可判成違規。
// 舊版只認函式名 `createEslintConfig`，把提供者也一起判了。
import { createEslintConfig } from './src/configs/eslint.js'

export default createEslintConfig({ ignores: ['dist/'] })
