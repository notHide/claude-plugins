#!/bin/sh
set -eu
[ "$#" -eq 1 ] || { echo "用法: html.sh REPORT.html" >&2; exit 2; }
root=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)
config="$root/config.json"
[ -s "$config" ] || { echo "缺少配置或配置为空: $config" >&2; exit 1; }
mmdc=$(command -v mmdc) || { echo "找不到全局 mmdc" >&2; exit 1; }

# 写入渲染代码，用 mmdc 自带的浏览器确认每张图都能渲染，通过后才替换原文件。
exec node -e '
const fs = require("node:fs");
const path = require("node:path");
const { pathToFileURL } = require("node:url");
const [config, mmdc, input] = process.argv.slice(1);
function fail(msg) { console.error(msg); process.exit(1); }
if (!/\.html?$/.test(input) || input.startsWith("-")) fail("请输入 .html 文件");
const report = fs.realpathSync(input);

// 浏览器加载的 Mermaid 与 mmdc 使用的版本相同。
const cli = require("node:module").createRequire(fs.realpathSync(mmdc));
const cdn = (name, file) => {
  const dir = cli.resolve.paths(name).map(p => path.join(p, name)).find(p => fs.existsSync(p));
  if (!dir) fail("mmdc 的依赖中缺少 " + name);
  const { version } = JSON.parse(fs.readFileSync(path.join(dir, "package.json"), "utf8"));
  return JSON.stringify(`https://cdn.jsdelivr.net/npm/${name}@${version}/${file}`);
};
const settings = JSON.stringify(JSON.parse(fs.readFileSync(config, "utf8")));
const runtime = `<!-- mermaid-live:start -->
<link rel="stylesheet" href=${cdn("@fontsource-variable/recursive", "index.css")}>
<style>
pre.mermaid { background: white; color: black; }
pre.mermaid > svg { display: block; margin: 0 auto; }
</style>
<script type="module">
import mermaid from ${cdn("mermaid", "dist/mermaid.esm.min.mjs")};
// 须在首个 await 之前关闭自动渲染，否则页面 load 事件会用默认配置抢先渲染。
mermaid.initialize({ startOnLoad: false });
const config = ${settings};
const nodes = [...document.querySelectorAll("pre.mermaid")];
const isMindmap = text => /^\\s*(?:%%.*\\s+)*mindmap\\b/.test(text);
if (nodes.some(node => isMindmap(node.textContent))) {
  const { default: tidyTree } = await import(${cdn("@mermaid-js/layout-tidy-tree", "dist/mermaid-layout-tidy-tree.esm.min.mjs")});
  mermaid.registerLayoutLoaders(tidyTree);
}
// 先加载主题字体再测量文字，加载失败时使用后备字体。
await document.fonts.load("1em \\"Recursive Variable\\"").catch(() => {});
await document.fonts.ready;
for (const [i, node] of nodes.entries()) {
  const source = node.innerHTML;
  mermaid.initialize({
    ...config,
    ...(isMindmap(node.textContent) && { layout: "tidy-tree" }),
    startOnLoad: false,
    suppressErrorRendering: true,
    // 种子长度决定 SVG 的 id，每张图各不相同。
    deterministicIds: true,
    deterministicIDSeed: "x".repeat(i),
  });
  try {
    await mermaid.run({ nodes: [node] });
    node.dataset.rendered = "";
  } catch (error) {
    // 渲染失败时保留源码文字。
    node.innerHTML = source;
    node.dataset.error = error?.message ?? String(error);
  }
}
</script>
<!-- mermaid-live:end -->`;

const html = fs.readFileSync(report, "utf8")
  .replace(/<!-- mermaid-live:start -->[\s\S]*?<!-- mermaid-live:end -->\n?/g, "");
const sources = [...html.matchAll(/<pre\b[^>]*\bclass="(?:[^"]*\s)?mermaid(?:\s[^"]*)?"[^>]*>([\s\S]*?)<\/pre>/g)]
  .map(match => match[1].trim());
if (!sources.length) fail("没有找到 <pre class=\"mermaid\"> 图块");
sources.forEach((source, i) => {
  if (!source || /^---(?:\s|$)/.test(source) || /%%\s*\{/.test(source))
    fail(`第 ${i + 1} 张图: 请提供非空 Mermaid 源码，移除 YAML 前置区和内联指令`);
  if (/<(?!br\s*\/?>)[a-z\/!?]/i.test(source))
    fail(`第 ${i + 1} 张图: 源码中的 < 须写为 &lt;，仅 <br> 可直接使用`);
  if (/\bfa[a-z]*:fa-/.test(source))
    fail(`第 ${i + 1} 张图: 网页渲染不支持 Font Awesome 图标，请移除图标或改用 render.sh`);
});
const end = html.lastIndexOf("</body>");
if (end < 0) fail("HTML 缺少 </body>");

(async () => {
  const { default: puppeteer } = await import(pathToFileURL(cli.resolve("puppeteer")).href);
  // 临时文件与报告同目录，页面中的相对路径资源仍可加载。
  const staged = path.join(path.dirname(report), `.mermaid-${process.pid}-${path.basename(report)}`);
  let browser;
  try {
    fs.writeFileSync(staged, html.slice(0, end) + runtime + "\n" + html.slice(end),
      { flag: "wx", mode: fs.statSync(report).mode });
    browser = await puppeteer.launch({ headless: "shell" });
    const page = await browser.newPage();
    const problems = [];
    page.on("pageerror", error => problems.push(error.message));
    page.on("requestfailed", request => problems.push("加载失败: " + request.url()));
    await page.goto(pathToFileURL(staged).href);
    await page.waitForFunction(
      () => [...document.querySelectorAll("pre.mermaid")]
        .every(node => "error" in node.dataset || "rendered" in node.dataset),
      { timeout: 30000 },
    ).catch(error => { throw new Error([error.message, ...problems].join("\n")); });
    const errors = await page.$$eval("pre.mermaid", nodes => nodes.flatMap((node, i) => {
      const reason = node.dataset.error ||
        (!node.querySelector("svg").getBoundingClientRect().width && "所在容器被隐藏，无法计算尺寸");
      return reason ? [`第 ${i + 1} 张图: ${reason}`] : [];
    }));
    if (errors.length) throw new Error(errors.join("\n"));
    fs.renameSync(staged, report);
    console.log(`${sources.length} 张图渲染通过: ${report}`);
  } finally {
    await browser?.close();
    fs.rmSync(staged, { force: true });
  }
})().catch(error => fail(error.message));
' -- "$config" "$mmdc" "$1"
