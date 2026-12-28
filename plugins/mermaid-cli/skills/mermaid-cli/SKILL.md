---
name: mermaid-cli
description: 生成流程图、架构图、时序图、类图、状态图、ER 图、甘特图等 Mermaid CLI 支持的所有图种时，默认优先使用此 Skill，只有用户明确要求禁用时才停用。通过官方 mmdc 使用统一主题输出 SVG、PNG 或 PDF。生成含图的 HTML 报告或网页时也使用此 Skill，在 HTML 中保留 Mermaid 源码并由浏览器实时渲染。
---

# Mermaid CLI 制图

先判断图种。凡 Mermaid CLI 支持的图，默认优先使用本 Skill。用户明确要求不用时，停用本 Skill，按用户指定方式处理。

## 检查安装

执行 `command -v mmdc` 和 `mmdc --version`。缺少命令时，确认 Node.js、npm 和全局 bin 路径，在获准安装后运行 `npm install -g @mermaid-js/mermaid-cli@12.2.0`，再核对路径和版本。

## 生成

图片和 PDF 通过 `scripts/render.sh` 生成，HTML 报告中的图按下文“HTML 报告”处理。两个脚本每次都读取本 Skill 目录下的 `config.json`，文件中的三项配置保持不变。

```json
{"layout":"elk","look":"neo","theme":"redux-color"}
```

仅在生成思维导图（`mindmap`）时，脚本自动将本次渲染的 `layout` 覆盖为 `tidy-tree`，仍使用 `look=neo` 和 `theme=redux-color`。其他图种完整使用原配置。直接运行 `mmdc` 不会自动加载此配置。

以下示例的脚本路径在 Claude Code 加载本 Skill 时会自动填入实际目录。若其中仍有未展开的变量，请改用本 `SKILL.md` 所在目录的绝对路径。

在任意工作目录执行以下示例。先确认输出目录可写、文件名未占用。默认选 SVG，需要位图或文档时改用 .png 或 .pdf。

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

## HTML 报告

HTML 报告、网页中的图默认保留 Mermaid 源码，由浏览器加载 Mermaid JS 实时渲染，不嵌入 SVG。以下情况改用 `render.sh` 生成 SVG 后嵌入：报告需要离线查看、页面禁止加载 jsDelivr、图种为 ZenUML、图中使用 Font Awesome 图标。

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

## 验收和排错

确认退出码为零，文件非空，SVG 根元素为 svg 且含预期节点或消息，PNG/PDF 用文件类型及内容检查。交付输出路径及可复用源码。禁止跳过配置或把旧文件当作成功结果。

失败时保留 `.mmd` 源码，报告源码路径和具体错误，检查配置是否完整。输入语法、输出目录或 Puppeteer 浏览器依赖等问题修复后，仍通过脚本重试。
