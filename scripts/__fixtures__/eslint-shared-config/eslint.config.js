// fixture：真的從**套件** import 共享 config —— §5.5 要抓的就是這個
import { createEslintConfig } from '@arkite-ui/core/eslint-config'

export default createEslintConfig({ ignores: ['dist/'] })
