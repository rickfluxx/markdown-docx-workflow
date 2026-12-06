# Markdown Workflow

按需调用的 Markdown 写作与 Pandoc Word 转换工作流。以 Markdown 直接可读为基础，提供统一写作规范与 DOCX 转换，支持章节编号校验、图表排版及自动交叉引用跳转，并兼顾通过 Markdown 阅读器导出 PDF。

通过技能选择器显式调用：Codex 使用 `$markdown-workflow`，ChatGPT 使用 `@` 选择“Markdown Workflow”。默认生成标准 Markdown，自动引用和 Word 转换分别由用户明确要求后启用。Word 转换配套 Lua、参考模板和 GB/T 7714—2015 CSL，支持自动引用编号的点击跳转。

## 1 本地安装与调用

将整个项目目录安装为 `markdown-workflow`，放入客户端支持的本地技能目录。当前官方文档列出的用户技能目录为 `~/.agents/skills/`；本项目在当前桌面环境中使用 `~/.codex/skills/markdown-workflow` 目录联接读取已有仓库。不同版本的发现位置可能不同，以技能选择器中实际出现的条目为准，不要在多个扫描目录重复安装同名技能。

目录内直接包含 `SKILL.md`，不能只复制该文件。Windows 可使用目录联接指向已有仓库，避免维护两份转换资源；其他环境也可复制完整项目。修改文件后客户端通常会检测更新；已加载旧规则的会话可要求重新读取技能，未发现更新时再重启客户端。

`agents/openai.yaml` 已设置 `allow_implicit_invocation: false`，本项目按显式调用使用，无需在全局自定义指令或 `AGENTS.md` 中重复粘贴写作规则。

| 使用环境 | 调用方式与范围 |
|---|---|
| Codex | 在技能选择器中选择，或使用 `$markdown-workflow` |
| ChatGPT 桌面端 Chat / Work | 输入 `@`，从可用列表选择“Markdown Workflow”；列表未出现时，不能只凭输入名称假定已加载 |
| 本地 Word 转换 | 需要运行环境能访问本项目文件、用户文稿和 Pandoc |
| 网页端、手机端或云端任务 | 本地目录联接不会同步到这些环境；跨环境分发可打包为插件，转换仍需另行提供程序和资源 |

Codex 调用示例：

```text
使用 $markdown-workflow 写一份项目方案，不需要参考文献。
使用 $markdown-workflow 撰写研究报告，按需设置附录。
使用 $markdown-workflow 撰写研究报告，启用图表交叉引用和文献管理。
使用 $markdown-workflow 将这份 Markdown 转为 Word。
```

ChatGPT 中先通过 `@` 选择技能，再输入同样的任务要求。选择技能只表示加载规则，不代表启用所有扩展。

仅写作时输出 Markdown；仅要求自动图表引用或文献管理时，生成相应 Markdown 和必要配套文件，不自动运行 Pandoc。只有明确要求“转为 Word”“生成 DOCX”等才执行转换。普通 Markdown 阅读器不一定显示自动引用模式的最终编号。

关于调用方式和本地技能范围，参见 [官方技能说明](https://learn.chatgpt.com/codex/build-skills)。

## 2 目录与维护

```text
SKILL.md                         技能入口与规则路由
agents/openai.yaml               显式调用设置
references/writing-rules.md      唯一写作规则来源
references/word-conversion.md    转换命令、参数与验证
assets/pandoc/                  七个配套转换资源
examples/                       两种完整示例及附件
```

写作规范只维护在 [writing-rules.md](references/writing-rules.md)，转换说明只维护在 [word-conversion.md](references/word-conversion.md)。原 `md转word.txt` 已合并到转换说明，不再维护 TXT 副本。

原仓库根目录的七个转换资源已整体移至 `assets/pandoc/`，Lua 和模板内容保持原版本。原来的 `-d defaults.yaml` 路径需要改为实际的 `assets/pandoc/defaults.yaml`。

## 3 转换示例

依赖 Pandoc 3.x；已有工作流基于 3.9.0.2 验证。字体及 Word 可视化排版取决于本机环境。单纯写作不需要 Word 或 Pandoc。

在项目根目录打开 PowerShell：

```powershell
Set-Location examples
pandoc standard.md -o standard.docx -d ../assets/pandoc/defaults.yaml
pandoc automatic.md -o automatic.docx -d ../assets/pandoc/defaults.yaml --bibliography=references.bib
```

标准示例展示手工编号；自动示例展示图、表、公式及参考文献联合自动引用。配套文献为可核实的经典书目，示例数据均为演示内容，不作为研究证据。生成的 Word/PDF 被 Git 忽略。

若需文献管理与手工图表组合，只对正文文献使用 `[@key]` 和独立书目库；若只需图表交叉引用，则使用手工文献或不设参考文献，不传书目库参数。更多参数见 [转换说明](references/word-conversion.md)。

## 4 能力范围

- 标题在 Markdown 生成阶段手工编号，转换端校验并保留。
- 普通表格自动宽度 75%～100%，数值列居中；短文本自动居中可通过显式文本对齐覆盖。
- 手工引用保持可读文本；自动图表、公式及文献引用在 Word 中生成内部超链接。
- 生成过程不添加目录、目录占位符、页眉、页脚或页码；摘要使用独立样式。用户可在 Word 中自行管理目录。
- 本项目不是通用 PDF 排版引擎；PDF 由所用 Markdown 阅读器或另行配置的引擎导出。
