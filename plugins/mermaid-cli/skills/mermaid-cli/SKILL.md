---
name: mermaid-cli
description: 生成流程图、架构图、时序图、类图、状态图、ER 图、甘特图等 Mermaid CLI 支持的所有图种时，默认优先使用此 Skill，只有用户明确要求禁用时才停用。默认只输出 Mermaid 源码并校验语法。生成含图的 HTML 报告或网页时，在 HTML 中保留 Mermaid 源码并由浏览器实时渲染。只有用户明确要求导出图片、SVG、PNG 或 PDF 时，才通过官方 mmdc 渲染文件。
---

# Mermaid CLI 制图

先判断图种。凡 Mermaid CLI 支持的图，默认优先使用本 Skill。用户明确要求不用时，停用本 Skill，按用户指定方式处理。

## 选择输出方式

| 用户的要求 | 输出 | 脚本 |
| --- | --- | --- |
| 画图，未指定格式，或图写入 Markdown 文档 | Mermaid 源码 | `check.sh` 校验语法 |
| HTML 报告或网页 | HTML 中的 Mermaid 源码，由浏览器渲染 | `html.sh` |
| 明确要求导出图片、SVG、PNG 或 PDF | 对应格式的文件 | `render.sh` |

用户没有明确要求导出时，不运行 `render.sh` 或 `mmdc`，不生成图片文件，也不要因为图较复杂或便于预览而自行导出。

以下示例的脚本路径在 Claude Code 加载本 Skill 时会自动填入实际目录。若其中仍有未展开的变量，请改用本 `SKILL.md` 所在目录的绝对路径。

## Mermaid 源码（默认）

在回复中用 `mermaid` 代码块给出源码。用户要求写入文件时，写入指定的 Markdown 或 `.mmd` 文件。不要加入 YAML 前置区、内联指令或主题配置。

交付前运行 `check.sh` 校验语法。它只解析源码，不渲染，不写入文件。只传一个参数：标准输入 `-`、`.mmd`、`.mermaid` 或 Markdown 文件。传入 Markdown 文件时检查其中所有 `mermaid` 代码块。

```sh
check="${CLAUDE_SKILL_DIR}/scripts/check.sh"
"$check" - <<'MERMAID'
flowchart LR
  A[请求] --> B[响应]
MERMAID
```

- 退出码 0：语法正确，交付源码。
- 退出码 1：源码有错误，按提示修改后重新校验。
- 退出码 2：参数或输入文件有误，修正后重试。
- 退出码 3：缺少 `mmdc`、浏览器无法启动或图种为 ZenUML，无法校验。直接交付源码，并说明未经校验。不要为了校验而安装 `mmdc`。

## HTML 报告

HTML 报告、网页中的图默认保留 Mermaid 源码，由浏览器加载 Mermaid JS 实时渲染，不嵌入 SVG。

浏览器不能渲染 ZenUML 和 Font Awesome 图标，离线时也无法加载 Mermaid JS。ZenUML 改用 `sequenceDiagram`，Font Awesome 图标直接移除。报告需要离线查看或页面禁止加载 jsDelivr 时，向用户说明限制，询问是否改为嵌入 SVG，用户同意后才用 `render.sh` 生成。

1. 每张图写成一个 `<pre class="mermaid">`，内容为 Mermaid 源码。源码中的 `&` 写为 `&amp;`，`<` 写为 `&lt;`，`<br>` 可直接使用。不要自行编写 Mermaid 的加载或初始化代码。
2. 图块不能放在 `display:none` 的容器中，否则无法计算尺寸。
3. 写完后运行 `html.sh`，只传报告路径。脚本直接修改该文件。

```html
<pre class="mermaid">
flowchart LR
  A[请求] --> B{鉴权}
  B -->|通过| C[处理]
</pre>
```

```sh
html="${CLAUDE_SKILL_DIR}/scripts/html.sh"
"$html" "报告.html"
```

`html.sh` 在 `</body>` 前写入渲染代码，使用同一份 `config.json`（思维导图同样改用 `tidy-tree`）、与 `mmdc` 相同的 Mermaid 版本和主题字体，再用浏览器逐张渲染检查。全部通过才修改文件，失败时报告第几张图出错，原文件不变。

修改图时直接编辑 `<pre class="mermaid">` 中的源码，然后重新运行 `html.sh`。渲染代码会被替换，不会重复写入。打开报告需要联网，无法加载时页面显示 Mermaid 源码。

## 导出 SVG、PNG、PDF

仅在用户明确要求导出时使用本节。通过 `scripts/render.sh` 生成文件，不直接运行 `mmdc`，因为它不会自动加载主题配置。

在任意工作目录执行以下示例。先确认输出目录可写、文件名未占用。按用户要求的格式选择 .svg、.png 或 .pdf，只说导出图片而未指定格式时用 SVG。

```sh
render="${CLAUDE_SKILL_DIR}/scripts/render.sh"
printf '%s\n' 'flowchart LR' '  A[请求] --> B[响应]' > "示例 流程.mmd"
"$render" "示例 流程.mmd" "示例 流程.svg"
printf '%s\n' 'sequenceDiagram' '  Client->>Server: Request' '  Server-->>Client: Response' > "时序.mmd"
"$render" - "时序.svg" < "时序.mmd"
test -s "示例 流程.svg" && test -s "时序.svg"
```

生成思维导图时，用缩进表示根节点和子节点的层级。

```sh
render="${CLAUDE_SKILL_DIR}/scripts/render.sh"
printf '%s\n' 'mindmap' '  root((项目计划))' '    开发' '    测试' > "思维导图.mmd"
"$render" "思维导图.mmd" "思维导图.svg"
test -s "思维导图.svg"
```

只传两个位置参数。输入可用 .mmd、.mermaid 或标准输入 `-`。从 Markdown 提取单个 Mermaid 代码块的正文，去掉围栏。不要加入 YAML 前置区、内联指令或额外参数。保留用户原稿，另存纯图源码。使用标准输入时也要先把源码保存为 `.mmd`，再从该文件重定向输入，失败时保留源码。

## 安装和配置

`html.sh` 和 `render.sh` 需要全局 `mmdc`。执行 `command -v mmdc` 和 `mmdc --version` 检查。缺少命令时，确认 Node.js、npm 和全局 bin 路径，在获准安装后运行 `npm install -g @mermaid-js/mermaid-cli@12.2.0`，再核对路径和版本。

这两个脚本每次都读取本 Skill 目录下的 `config.json`，文件中的三项配置保持不变。

```json
{"layout":"elk","look":"neo","theme":"redux-color"}
```

仅在生成思维导图（`mindmap`）时，脚本自动将本次渲染的 `layout` 覆盖为 `tidy-tree`，仍使用 `look=neo` 和 `theme=redux-color`。其他图种完整使用原配置。

## 验收和排错

- 源码：`check.sh` 退出码为 0，或已说明未经校验。
- HTML：`html.sh` 退出码为 0。
- 导出文件：确认退出码为零，文件非空，SVG 根元素为 svg 且含预期节点或消息，PNG/PDF 用文件类型及内容检查。交付输出路径及可复用源码。禁止跳过配置或把旧文件当作成功结果。

导出失败时保留 `.mmd` 源码，报告源码路径和具体错误，检查配置是否完整。输入语法、输出目录或 Puppeteer 浏览器依赖等问题修复后，仍通过脚本重试。
