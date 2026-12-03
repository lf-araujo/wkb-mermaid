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
  gMermaidRepo* = "https://github.com/ghazalialshafi/nimaid"
    ## where nimaid is installed from: its newest release tag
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

proc installScript*(repo: string; nimble = "nimble"): string =
  ## Bash that installs nimaid's newest release tag (the highest vX.Y.Z) with
  ## nimble, which builds the command into its bin folder. Prints an "Error"
  ## line when it cannot. In a subshell: it changes nothing in the session.
  let r = quoteShell(repo)
  "(\n" &
  "tag=$(git ls-remote --tags --refs " & r & " 2>/dev/null | sed 's|.*refs/tags/||' |" &
  " grep -E '^v?[0-9]+(\\.[0-9]+)*$' | sort -V | tail -n 1)\n" &
  "if [ -z \"$tag\" ]; then echo 'Error: no release tag found in " & repo.replace("'", "") & "'; exit; fi\n" &
  "echo \"nimaid: installing $tag (newest release)\"\n" &
  "out=$(" & quoteShell(nimble) & " install -y " & quoteShell(repo & "@#") & "\"$tag\" 2>&1) ||" &
  " { echo \"$out\" | tail -n 3; echo \"Error: nimble could not install nimaid $tag\"; exit; }\n" &
  "echo \"nimaid $tag installed\"\n)\n"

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
  # First use: no nimaid yet -- install its newest release, then draw.
  result.add "tool=" & tool & "\n"
  result.add "nimbleBin=\"${NIMBLE_DIR:-$HOME/.nimble}/bin/nimaid\"\n"
  result.add "if ! command -v \"$tool\" >/dev/null 2>&1 && [ -x \"$nimbleBin\" ]; then tool=$nimbleBin; fi\n"
  result.add "if ! command -v \"$tool\" >/dev/null 2>&1; then\n" &
    "  if ! command -v nimble >/dev/null 2>&1; then\n" &
    "    echo 'Error: nimaid not found, and no nimble to install it -- put a nimaid release" &
    " binary on PATH, or setOpt(\"gMermaidTool\", \"/path/to/nimaid\")'\n" &
    "    exit\n  fi\n" &
    indent(installScript(gMermaidRepo), 2) &
    "  tool=$nimbleBin\n" &
    "  [ -x \"$tool\" ] || exit\n" &
    "fi\n"
  result.add "src=$(mktemp) || exit\n"
  result.add "cat > \"$src\" <<'" & delimiter & "'\n" & code & "\n" & delimiter & "\n"
  let outp = quoteShell(st.fileOut)
  result.add "mkdir -p \"$(dirname " & outp & ")\"\n"
  result.add "msg=$(\"$tool\"" & args & " \"$src\" " & outp & " 2>&1) || " &
    "echo \"Error: ${msg#nimaid: $src: }\"\n"
  result.add "rm -f \"$src\"\n)\n"

proc drawBlock(code: string; st: RunSettings; docDir: string): string =
  mermaidScript(code, st, docDir, findTool(), findFont())

proc updateNimaid(app: var App) =
  ## Install nimaid's newest release (the tool that draws mermaid blocks)
  ## with nimble, as a job in the bash session, shown in the panel. The
  ## first mermaid block also installs it when it is missing.
  let id = submitEval(app, "bash", "default", installScript(gMermaidRepo))
  app.msg = if id == 0: "mermaid: no bash session could start"
            else: "mermaid: installing nimaid's newest release (job " & $id & ")"

proc extend*(app: var App) =
  registerBlockCommand("mermaid", drawBlock)
  defcommand("mermaid-update-nimaid", "Mermaid: install nimaid's newest release", updateNimaid)
  registerOption("gMermaidRepo", gMermaidRepo)
  registerOption("gMermaidTool", gMermaidTool)
  registerOption("gMermaidFont", gMermaidFont)
  registerOption("gMermaidTheme", gMermaidTheme)
  registerOption("gMermaidScale", gMermaidScale)
