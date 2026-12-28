# claude-plugins

notHide's Claude Code plugins, published as one marketplace. Each plugin lives in its own folder under `plugins/`.

| Plugin | What it does |
| --- | --- |
| [usage-line](plugins/usage-line) | A row under the prompt: model, effort, context fill against the autocompact threshold, and the 5-hour and weekly limits with their reset countdowns |
| [less-slop](plugins/less-slop) | Adds the rules in its `prompt.md` to the context of every session (`SessionStart` hook) and every subagent (`SubagentStart` hook, needs `jq`). It does not use `prompt.compose`, which the built-in sec-default mod skips on machines with managed settings. Edit `prompt.md` to change the rules |
| [mermaid-cli](plugins/mermaid-cli) | Writes Mermaid source and checks its syntax, renders it live in HTML reports, and exports SVG, PNG or PDF with the global mmdc command only on request |

## Install

In a Claude Code terminal session:

```
/plugin install usage-line --marketplace notHide/claude-plugins
/plugin install less-slop --marketplace notHide/claude-plugins
/plugin install mermaid-cli --marketplace notHide/claude-plugins
```

Answer `y` to add the marketplace, then pick the user scope. Each plugin is active at once and in every later session. less-slop adds its rules when a session starts, resumes, is cleared or compacts, so an open session gets them at the next of those.

Or from a shell:

```sh
claude plugin marketplace add notHide/claude-plugins
claude plugin install usage-line@notHide
claude plugin install less-slop@notHide
claude plugin install mermaid-cli@notHide
```

## Update

```sh
claude plugin marketplace update notHide
claude plugin update usage-line@notHide
claude plugin update less-slop@notHide
claude plugin update mermaid-cli@notHide
```

Then run `/reload-plugins` in an open session.

## mermaid-cli

The installed skill is `mermaid-cli:mermaid-cli`. Claude Code uses it by default for every diagram type Mermaid CLI supports. It skips the skill only when you explicitly ask it to.

What it produces depends on the request:

- By default, only Mermaid source. `check.sh` checks the syntax without rendering or writing a file.
- For HTML reports, Mermaid source in the page, rendered in the browser.
- SVG, PNG or PDF files only when you explicitly ask for an export.

Install Node.js, then install the global `mmdc` command with `npm install -g @mermaid-js/mermaid-cli@12.2.0`.

`html.sh` and `render.sh` read `{"layout":"elk","look":"neo","theme":"redux-color"}` from `config.json`. Only `mindmap` uses `tidy-tree` for the layout. It keeps `neo` and `redux-color`.

Run these from the repository root. To check a `.mmd` file, every `mermaid` block in a Markdown file, or standard input (`-`):

```sh
plugins/mermaid-cli/skills/mermaid-cli/scripts/check.sh notes.md
```

It exits with 1 for a syntax error and 3 if it cannot check, for example because `mmdc` is missing or the diagram is ZenUML.

To export a file, with both filenames unused:

```sh
printf '%s\n' 'flowchart LR' '  A[Request] --> B[Response]' > example.mmd
plugins/mermaid-cli/skills/mermaid-cli/scripts/render.sh example.mmd example.svg
```

For HTML reports, write each diagram as Mermaid source in `<pre class="mermaid">` and run `html.sh` on the file:

```sh
plugins/mermaid-cli/skills/mermaid-cli/scripts/html.sh report.html
```

It adds a script that renders the diagrams in the browser with Mermaid JS from jsDelivr, using the same `config.json` and the Mermaid version that `mmdc` uses. It changes the file only if every diagram renders. Viewing the report needs network access. ZenUML and Font Awesome icons work only with `render.sh`.

## Develop

Run a plugin from its folder instead of the installed copy:

```sh
claude --plugin-dir plugins/usage-line
claude plugin validate plugins/usage-line
claude plugin test plugins/usage-line
```

usage-line uses Claude Code's function-hooks API (early access), so it needs a recent Claude Code; it was built against 2.1.295.

## Adding a plugin

1. Put it in `plugins/<name>/`, with its own `.claude-plugin/plugin.json`.
2. Add `{ "name": "<name>", "source": "./plugins/<name>", "description": "..." }` to `plugins` in `.claude-plugin/marketplace.json`.
3. `claude plugin validate .` and `claude plugin validate plugins/<name>`.
