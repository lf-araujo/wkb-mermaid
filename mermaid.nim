## wkb-mermaid -- Mermaid diagrams in org src blocks, drawn by nimaid
## (https://github.com/ghazalialshafi/nimaid: pure Nim, no browser).
##
##   #+begin_src mermaid :file flow.png
##   flowchart LR
##     A[Start] --> B{Works?} -->|Yes| C[Ship]
##   #+end_src
##
## C-c C-c draws the diagram into `:file` (.png, .svg or .gif, by extension)
## and writes the [[file:...]] link below the block, where the editor shows
## it. A diagram that does not parse shows nimaid's error instead. The block
## runs as a job in the bash session (wkb-babel's registerBlockCommand), so it
## never holds up the editor, and run-all, run-stale and `:cache yes` work as
## for any block. A theme goes in the diagram (%%{init: {"theme": "dark"}}%%)
## or, for every diagram, in config.nim: setOpt("gMermaidTheme", "dark").
##
## nimaid runs as its command-line tool, not linked into the editor: it is a
## large library, and a separate process keeps a crash in it out of the editor.

import wkbcore
import wkbbabel/settings
import std/[os, osproc, strutils]

var
  gMermaidTool* = "nimaid"   ## the nimaid command (a path, or a name on PATH)
  gMermaidFont* = ""         ## a TrueType font for the text; "" finds DejaVu Sans
  gMermaidTheme* = ""        ## default | dark | forest | neutral | base; "" = the diagram's
  gMermaidScale* = 2         ## pixels per unit for PNG/GIF (2 = sharp on a HiDPI screen)
  foundFont = ""             ## gMermaidFont's default, looked up once
  fontLooked = false

const delimiter = "WKB_MERMAID_EOF"

proc findFont(): string =
  ## DejaVu Sans, which nimaid is made for. A release build of nimaid has it
  ## built in; one built by nimble needs the file.
  if gMermaidFont.len > 0: return gMermaidFont
  if fontLooked: return foundFont
  fontLooked = true
  if findExe("fc-match").len > 0:
    try:
      let (o, code) = execCmdEx("fc-match -f '%{file}' 'DejaVu Sans'")
      if code == 0 and o.strip.toLowerAscii.endsWith("dejavusans.ttf") and fileExists(o.strip):
        foundFont = o.strip
        return foundFont
    except CatchableError: discard
  for f in ["/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/usr/share/fonts/TTF/DejaVuSans.ttf",
            "/usr/share/fonts/dejavu/DejaVuSans.ttf",
            "/usr/local/share/fonts/DejaVuSans.ttf",
            "/opt/homebrew/share/fonts/DejaVuSans.ttf",
            getHomeDir() / "Library/Fonts/DejaVuSans.ttf",
            getHomeDir() / ".local/share/fonts/DejaVuSans.ttf",
            "C:/Windows/Fonts/DejaVuSans.ttf"]:
    if fileExists(f):
      foundFont = f
      break
  foundFont

proc findTool(): string =
  ## gMermaidTool on PATH, else where package-install put it: the nimble bin
  ## folder, which the editor's PATH may not include.
  if gMermaidTool != "nimaid" or findExe("nimaid").len > 0: return gMermaidTool
  let nimbleDir = getEnv("NIMBLE_DIR", getHomeDir() / ".nimble")
  let exe = nimbleDir / "bin" / addFileExt("nimaid", ExeExt)
  if fileExists(exe): exe else: gMermaidTool

proc mermaidScript*(code: string; st: RunSettings; docDir: string;
                    tool = "nimaid"; font = ""): string =
  ## The bash that draws `code` into the block's `:file`. Pure (the tool and
  ## font are passed in), for the tests.
  if st.fileOut.len == 0:
    return "echo 'Error: a mermaid block needs :file, e.g. :file diagram.png (.svg, .gif)'\n"
  var args = ""
  if font.len > 0: args.add " --font=" & quoteShell(font)
  if gMermaidTheme.len > 0: args.add " --theme=" & quoteShell(gMermaidTheme)
  if gMermaidScale > 0 and gMermaidScale != 2: args.add " --scale=" & $gMermaidScale
  let tool = quoteShell(tool)
  # In a subshell: the cd and the temp file do not leak into the bash session
  # that other blocks share. Paths are the org file's, as for any block.
  result = "(\n"
  if not st.remote:
    result.add "cd " & quoteShell(docDir) & " || exit\n"
    if st.dir.len > 0: result.add "cd " & quoteShell(st.dir) & " || exit\n"
  result.add "if ! command -v " & tool & " >/dev/null 2>&1; then\n" &
    "  echo 'Error: nimaid not found -- nimble install https://github.com/ghazalialshafi/nimaid" &
    " (or a release binary on PATH; or setOpt(\"gMermaidTool\", \"/path/to/nimaid\"))'\n" &
    "  exit\nfi\n"
  result.add "src=$(mktemp) || exit\n"
  result.add "cat > \"$src\" <<'" & delimiter & "'\n" & code & "\n" & delimiter & "\n"
  let outp = quoteShell(st.fileOut)
  result.add "mkdir -p \"$(dirname " & outp & ")\"\n"
  result.add "msg=$(" & tool & args & " \"$src\" " & outp & " 2>&1) || " &
    "echo \"Error: ${msg#nimaid: $src: }\"\n"
  result.add "rm -f \"$src\"\n)\n"

proc drawBlock(code: string; st: RunSettings; docDir: string): string =
  mermaidScript(code, st, docDir, findTool(), findFont())

proc extend*(app: var App) =
  registerBlockCommand("mermaid", drawBlock)
  registerOption("gMermaidTool", gMermaidTool)
  registerOption("gMermaidFont", gMermaidFont)
  registerOption("gMermaidTheme", gMermaidTheme)
  registerOption("gMermaidScale", gMermaidScale)
