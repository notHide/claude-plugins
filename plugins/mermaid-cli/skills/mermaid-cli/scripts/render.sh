#!/bin/sh
set -eu
[ "$#" -eq 2 ] || { echo "用法: render.sh INPUT.mmd|- OUTPUT.svg|png|pdf" >&2; exit 2; }
root=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)
config="$root/config.json"
[ -s "$config" ] || { echo "缺少配置或配置为空: $config" >&2; exit 1; }
command -v mmdc >/dev/null || { echo "找不到全局 mmdc" >&2; exit 1; }

# 检查并传递同一份源码，避免文件被二次读取或按 Markdown 解析。
exec node -e '
const fs = require("node:fs");
const [config, input, output] = process.argv.slice(1);
function fail(msg) { console.error(msg); process.exit(2); }
if (!/\.(svg|png|pdf)$/.test(output) || output.startsWith("-"))
  fail("输出须为 .svg、.png 或 .pdf 文件");
if (input !== "-" && (!/\.(mmd|mermaid)$/.test(input) || input.startsWith("-")))
  fail("请输入 .mmd、.mermaid 文件或 -");
const path = require("node:path");
if (fs.lstatSync(output, { throwIfNoEntry: false }))
  fail("输出文件或链接已存在: " + output);
const lines = fs.readFileSync(input === "-" ? 0 : input, "utf8")
  .replace(/\r\n?/g, "\n").trimStart().split("\n");
// 只检查第一条有效行，保留正文中的 --- 连线和缩进。
const start = lines.findIndex(line => !/^\s*(?:%%|$)/.test(line));
const first = lines[start]?.trim();
if (!first || /^---(?:\s|$)/.test(first) || /%%\s*\{/.test(lines.join("\n")))
  fail("请提供非空 Mermaid 源码，移除 YAML 前置区和内联指令");
const settings = JSON.parse(fs.readFileSync(config, "utf8"));
// 与目标同卷，渲染成功后用硬链接原子创建，拒绝并发出现的文件或链接。
const dir = fs.mkdtempSync(path.dirname(output) + "/.mermaid-");
try {
  let active = config;
  if (first === "mindmap") {
    // mindmap 解析器会将图种后的空格识别为节点缩进。
    lines[start] = first;
    active = path.join(dir, "config.json");
    fs.writeFileSync(active, JSON.stringify({ ...settings, layout: "tidy-tree" }),
      { flag: "wx", mode: 0o600 });
  }
  const staged = path.join(dir, "diagram" + path.extname(output));
  const result = require("node:child_process").spawnSync("mmdc",
    ["-c", active, "-i", "-", "-o", staged],
    { input: lines.join("\n"), stdio: ["pipe", "inherit", "inherit"] });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    process.exitCode = result.status ?? 1;
  } else {
    const file = fs.lstatSync(staged);
    if (!file.isFile() || !file.size) throw new Error("输出为空或不是普通文件");
    fs.linkSync(staged, output);
  }
} finally {
  fs.rmSync(dir, { recursive: true, force: true });
}
' -- "$config" "$1" "$2"
