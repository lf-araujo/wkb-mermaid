## test_mermaid -- the bash a mermaid block runs: it draws the diagram into
## `:file` relative to the org file, reports a parse error as an "Error" line
## (so babel shows it instead of a link), asks for :file when there is none,
## and says how to install nimaid when it is missing. Drawing needs nimaid
## (WKB_NIMAID, PATH or ~/.nimble/bin); without it those checks are skipped.
import std/[os, osproc, strutils]
include "../mermaid.nim"

proc runBash(script: string): string =
  let f = getTempDir() / "wkb_test_mermaid.sh"
  writeFile(f, script)
  execProcess("bash", args = [f], options = {poUsePath, poStdErrToStdOut})

let dir = getTempDir() / "wkb_test_mermaid"
removeDir(dir)
createDir(dir)
let flow = "flowchart LR\n  A[Start] --> B{Works?}\n  B -->|Yes| C[Ship]"

block needs_file:
  let s = mermaidScript(flow, RunSettings(lang: "mermaid"), dir)
  doAssert runBash(s).startsWith("Error: a mermaid block needs :file"), runBash(s)

block tool_missing:
  let s = mermaidScript(flow, RunSettings(lang: "mermaid", fileOut: "x.png"), dir,
                        tool = "wkb-no-such-nimaid")
  let o = runBash(s)
  doAssert o.startsWith("Error: nimaid not found"), o

block quoting:
  # a diagram line that looks like the heredoc's end, quotes and $vars stay text
  let s = mermaidScript("flowchart LR\n  A[\"$HOME 'x'\"] --> B", RunSettings(lang: "mermaid", fileOut: "q.svg"), dir)
  doAssert "<<'WKB_MERMAID_EOF'" in s

let tool = block:
  var t = getEnv("WKB_NIMAID")
  if t.len == 0: t = findTool()
  if t.len > 0 and (fileExists(t) or findExe(t).len > 0): t else: ""
if tool.len == 0:
  echo "test_mermaid: nimaid not installed -- drawing skipped"
else:
  let font = findFont()
  block draws_relative_to_the_org_file:
    let s = mermaidScript(flow, RunSettings(lang: "mermaid", fileOut: "figs/flow.png"), dir, tool, font)
    let o = runBash(s)
    doAssert "Error" notin o, o
    doAssert fileExists(dir / "figs" / "flow.png"), "drawn under the org file's folder: " & o
    doAssert readFile(dir / "figs" / "flow.png")[1 .. 3] == "PNG"
  block svg_and_dir:
    createDir(dir / "sub")
    let s = mermaidScript("pie title Pets\n  \"Dogs\" : 3\n  \"Cats\" : 2", RunSettings(lang: "mermaid",
                          fileOut: "pets.svg", dir: "sub"), dir, tool, font)
    discard runBash(s)
    doAssert "<svg" in readFile(dir / "sub" / "pets.svg")
  block parse_error_is_an_error_line:
    let s = mermaidScript("flowchart LR\n  A -->", RunSettings(lang: "mermaid", fileOut: "bad.png"), dir, tool, font)
    let o = runBash(s).strip
    doAssert o.startsWith("Error: ") and "arse error" in o, o
    doAssert "/tmp" notin o, "the temp file's name is trimmed: " & o
  echo "drawing ok (", tool, ")"
removeDir(dir)
echo "mermaid ok"
