---
name: markdown-workflow
description: 以 Markdown 直接可读为基础，提供统一写作规范与 Pandoc DOCX 转换，支持章节编号校验、图表排版及自动交叉引用跳转。
---

# Markdown Workflow

本 Skill 通过客户端技能选择器显式调用：Codex 使用 `$markdown-workflow`，ChatGPT 使用 `@` 选择“Markdown Workflow”。默认只生成或编辑标准 Markdown；启用自动引用仅改变生成语法，只有明确要求 Word 转换才执行 Pandoc。

## 工作流程

1. 写作或编辑前，完整读取 [写作规则](references/writing-rules.md)，据用户意图选择标准模式、图表交叉引用、文献管理或联合模式。否定、询问或讨论某项功能不算启用。
2. 按文档类型和明确要求决定参考文献、摘要、致谢及附录；扩展功能不改变显式章节编号。若“不要参考文献”和“启用文献管理”等要求直接冲突，先确认意图。
3. 在用户指定的工作目录生成或编辑 Markdown 和必要附件，不将用户文稿写进 Skill 安装目录。图像使用可访问的本地相对路径，不能把缺失图片或虚构文献当成完整交付。
4. 检查标题编号、题注位置、单条说明、路径和引用对应关系。参考文献和自动编号分别按照所选模式检查；不要为修复排版改写用户的研究结论。
5. 仅当用户要求 Word 转换时，读取 [转换与验证说明](references/word-conversion.md)，从本 Skill 的实际位置解析 `assets/pandoc/defaults.yaml`，保留用户文档与附件的相对位置，转换并验证。写作任务本身不授权变更全局指令、安装依赖或执行 Git 提交。

## 资源

- [标准 Markdown 示例](examples/standard.md)：可直接阅读的手工编号。
- [自动引用示例](examples/automatic.md)：自动图表、公式引用与 BibTeX 联合使用。
- `assets/pandoc/`：固定版本的 Lua、参考模板、CSL 和统一配置。使用它们转换用户文档时不编辑这些资源。
- 示例包含演示内容，`examples/references.bib` 只配合示例使用，不自动作为用户文稿的参考文献库。

技能目录和用户文档目录可能不同，所有配套资源均以实际技能目录为基准定位，不依赖特定用户名或盘符。
