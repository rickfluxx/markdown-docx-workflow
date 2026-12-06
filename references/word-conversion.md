# Word 转换与验证

本文件只维护转换操作。生成规范见 [写作规则](writing-rules.md)，不再依赖全局 ChatGPT 自定义指令或旧版 TXT。

## 1 依赖与资源定位

需要 Pandoc 3.x，配套过滤器已在 Pandoc 3.9.0.2 上验证。Word 使用参考模板中的中文及西文字体，缺失字体时实际显示可能替换。单纯生成或阅读 Markdown 不需要 Pandoc。

统一配置为 Skill 根目录下的 `assets/pandoc/defaults.yaml`。配置通过 `${.}` 引用同目录 Lua、模板及 CSL；移动整个项目后仍可定位资源。

执行转换时在用户 Markdown 所在目录工作，使用配置的绝对路径，让相对图片路径和文献库按用户文档目录解析。不得把配置路径写死为某个个人目录。下面是 PowerShell 示例，实际执行时替换 Skill 的安装位置：

```powershell
$skillRoot = 'C:\path\to\markdown-workflow'
$configPath = Join-Path $skillRoot 'assets\pandoc\defaults.yaml'
pandoc input.md -o output.docx -d $configPath
```

先确认输出目标是否已有重要文件，避免无意覆盖用户成果。

## 2 四种转换组合

| 生成模式 | 转换参数 |
|---|---|
| 标准 Markdown | 使用统一配置 |
| 自动图表及公式交叉引用 | 使用统一配置 |
| 手工图表 + 自动文献管理 | 统一配置，加 `--bibliography=references.bib` |
| 自动图表及公式 + 自动文献管理 | 统一配置，加 `--bibliography=references.bib` |

自动参考文献命令：

```powershell
pandoc input.md -o output.docx -d $configPath --bibliography=references.bib
```

参考文献按需生成；配置中的 Citeproc 不代表所有文档都必须附带文献库。标准手工文献无需 BibTeX。直接使用 Markdown 阅读器导出 PDF 时不使用这份 DOCX 配置，也不能承诺解析 Pandoc 专用引用语法。

## 3 可选参数

| 参数 | 作用 |
|---|---|
| `-M caption-check=false` | 关闭图表校验警告；不关闭标题校验或自动引用标识符错误 |
| `-M equation-numbering=true` | 给所有独立公式编号；默认仅编号带标记的公式 |
| `-M equation-numbering=false` | 禁用独立公式编号，不用于需要公式自动引用的文档 |
| `-M caption-numbering=continuous` | 正文原生图表及编号公式连续计数，附录保留 A1、B1 等字母编号 |
| `-M caption-numbering=none` | 禁用原生图表自动编号，不用于依赖自动编号的图表引用 |
| `-M chapter-page-breaks=true` | 从第二个正文一级章节起另起一页 |

不使用 `--toc`、`--number-sections` 或 `-N`。目录由用户在生成后的 Word 中自行管理。

## 4 转换责任与限制

过滤顺序必须保持：

```text
paper-format.lua → table-format.lua → figure-spacing.lua → citeproc → bibliography-format.lua
```

- `paper-format.lua`：显式章节与附录编号校验、摘要识别、图表题注结构、公式及交叉引用、图片尺寸限制。手工标题和题注编号错误会警告但保留原文；缺少规范章号时暂按出现顺序编号。
- `table-format.lua`：普通 Markdown 表格按内容自适应列宽，总宽度为版心的 75%～100%；纯数值居中，表头跟随数据列。未指定对齐的短文本列可居中；文本列可用 `:---` 明确左对齐。原生表格题注属性加 `.keep-table-widths` 可保留人工列宽；合并表格默认保留布局。
- `figure-spacing.lua`：图表前后正文使用 Before Float、After Float、Between Floats。说明使用 Figure Note 或 Table Note；有说明时不再为后续正文重复设置 After Float。
- `bibliography-format.lua`：在 Citeproc 后处理书目编号与真实制表符，保留参考模板的悬挂缩进。
- `reference.docx`：字体、字号、标题大纲、版心、三线表等视觉设置。图表说明段前 9 磅、段后 12 磅；书目制表位和悬挂缩进为 24 磅。摘要不纳入默认目录。
- CSL：只负责自动文献格式，不检验来源真实性。

所有转换均不改写源 Markdown。自动图表、公式及 Citeproc 引用使用内部超链接，可 Ctrl + 单击跳转；它们不是 Word REF/SEQ 字段，Word 中编辑后不会自动重新计算引用编号，应修改源文档后重新转换。

## 5 验证与交付

1. 转换成功后检查警告。手工编号的警告需据原文判断；自动引用标识符缺失或重复会停止转换，不应忽略。验证用例可加 `--fail-if-warnings`，该选项会把普通警告也视为失败。
2. 核对标题层级、显式章号和题注，确认本地图像已嵌入；检查表格宽度、数值对齐、长表表头重复、图表说明与书目段落。
3. 自动模式下检查内部链接的每个目标书签存在；文献书目编号、条目和引用一致。必要时在 Word 中实际执行跳转。
4. 交付 Word 前，在可用环境中打开或渲染检查分页、公式、题注与对象同页、缺失字体和溢出。只有结构检查时应说明尚未进行视觉验证，不能宣称所有页面完美。
5. 不生成目录、页眉、页脚或页码。参考模板可保留相关内置样式名，样式存在本身不等于生成这些内容。
