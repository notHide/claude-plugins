#!/bin/sh
set -eu
[ "$#" -eq 1 ] || { echo "用法: check.sh INPUT.mmd|INPUT.md|-" >&2; exit 2; }
skip() { echo "未校验: $1" >&2; exit 3; }
command -v node >/dev/null || skip "找不到 node"
mmdc=$(command -v mmdc) || skip "找不到全局 mmdc"

# 只调用 Mermaid 的语法解析，不渲染，不写入任何文件。
exec node -e '
const fs = require("node:fs");
const { pathToFileURL } = require("node:url");
const [mmdc, input] = process.argv.slice(1);
function exit(code, msg) { console.error(msg); process.exit(code); }
if (input !== "-" && (!/\.(mmd|mermaid|md|markdown)$/.test(input) || input.startsWith("-")))
  exit(2, "请输入 .mmd、.mermaid、.md、.markdown 文件或 -");
let text;
try {
  text = fs.readFileSync(input === "-" ? 0 : input, "utf8").replace(/\r\n?/g, "\n");
} catch (error) {
  exit(2, error.message);
}

// Markdown 取出全部 mermaid 代码块，其他输入整体视为一张图。
function blocks(markdown) {
  const found = [];
  let open;
  markdown.split("\n").forEach((line, i) => {
    // 围栏可位于列表或引用中，先去掉引用标记。
    const body = line.replace(/^(?:\s*>)+ ?/, "");
    const fence = body.match(/^\s*(`{3,}|~{3,})\s*(.*)$/);
    if (!open) {
      if (fence) open = { mark: fence[1], mermaid: /^\{?\.?mermaid\b/i.test(fence[2]), line: i + 1, lines: [] };
    } else if (fence && !fence[2].trim() && fence[1][0] === open.mark[0] && fence[1].length >= open.mark.length) {
      if (open.mermaid) found.push(open);
      open = undefined;
    } else {
      open.lines.push(body);
    }
  });
  if (open?.mermaid) exit(1, `第 ${open.line} 行的 mermaid 代码块没有结束围栏`);
  return found.map(({ line, lines }) => ({ line, source: lines.join("\n") }));
}
const diagrams = /\.(md|markdown)$/.test(input) ? blocks(text) : [{ source: text }];
if (!diagrams.length) exit(1, "没有找到 mermaid 代码块");

(async () => {
  let browser;
  let results;
  try {
    const cli = require("node:module").createRequire(fs.realpathSync(mmdc));
    const { default: puppeteer } = await import(pathToFileURL(cli.resolve("puppeteer")).href);
    browser = await puppeteer.launch({ headless: "shell" });
    const page = await browser.newPage();
    await page.addScriptTag({ path: require("node:path").join(cli.resolve("mermaid"), "../mermaid.js") });
    results = await page.evaluate(async sources => {
      mermaid.initialize({ startOnLoad: false });
      const output = [];
      for (const source of sources) {
        try {
          output.push({ type: (await mermaid.parse(source)).diagramType });
        } catch (error) {
          output.push({ error: error?.message ?? String(error) });
        }
      }
      return output;
    }, diagrams.map(({ source }) => source));
  } catch (error) {
    // 环境问题与语法错误使用不同的退出码。
    console.error("未校验: " + error.message);
    process.exitCode = 3;
    return;
  } finally {
    await browser?.close();
  }
  results.forEach(({ type, error }, i) => {
    const { line, source } = diagrams[i];
    const name = `第 ${i + 1} 张图` + (line ? `（第 ${line} 行）` : "");
    if (!error) {
      console.log(`${name}: 语法正确，图种 ${type}`);
    } else if (/^\s*(?:%%.*\s+)*zenuml\b/.test(source)) {
      console.error(`${name}: 未校验，不支持检查 ZenUML`);
      process.exitCode ??= 3;
    } else {
      console.error(`${name}: ${error}`);
      process.exitCode = 1;
    }
  });
})();
' -- "$mmdc" "$1"
