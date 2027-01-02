import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"

const source = readFileSync(new URL("../DockConfig.qml", import.meta.url), "utf8")

function block(marker, open, close) {
  const start = source.indexOf(marker)
  assert.notEqual(start, -1, "missing " + marker)
  const from = source.indexOf(open, start)
  const to = source.indexOf(close, from)
  assert.notEqual(to, -1, "unterminated " + marker)
  return source.slice(from, to)
}

// The whole config JSON (pinned directory paths, folder labels, app ids) must
// never reach argv, which every local account can read via ps or /proc.
test("flushSave keeps the JSON payload out of Process.command", () => {
  const flushSave = block("function flushSave()", "{", "\n  }")
  assert.match(flushSave, /_saveProc\.payload = _pendingJson/, "payload must be handed to the process object")
  const commandStart = flushSave.indexOf("_saveProc.command = [")
  const command = flushSave.slice(commandStart, flushSave.indexOf("]", commandStart) + 1)
  assert.doesNotMatch(command, /payload/i, "argv must not carry the payload")
  assert.doesNotMatch(command, /"\$2"/, "argv must not carry a positional payload")
  assert.match(command, /"save",\s*root\.configPath\s*\]/, "argv carries only the fixed config path")
})

test("saveProc writes the payload over stdin and closes it", () => {
  const saveProc = block("property Process saveProc: Process", "{", "\n  }")
  assert.match(saveProc, /write\(payload\)/, "payload must be written to stdin")
  assert.match(saveProc, /payload = ""/, "payload must be cleared after writing")
  assert.match(saveProc, /stdinEnabled = false/, "stdin must close so the helper sees EOF")
})

test("flushSave re-arms stdin for every save", () => {
  const flushSave = block("function flushSave()", "{", "\n  }")
  assert.match(flushSave, /_saveProc\.stdinEnabled = true/, "stdin must be re-enabled before each run")
})

test("save helper writes atomically through a private temp file", () => {
  const flushSave = block("function flushSave()", "{", "\n  }")
  assert.match(flushSave, /mktemp -- "\$1\.XXXXXX"/, "helper must stage in a mktemp file")
  assert.match(flushSave, /mv -f -- "\$tmp" "\$1"/, "helper must move the staged file into place")
  assert.match(flushSave, /trap \\'rm -f -- "\$tmp"\\' EXIT/, "helper must clean up the staging file on failure")
  assert.match(flushSave, /\{ cat; printf "\\\\n"; \} > "\$tmp"/, "helper must read the payload from stdin")
})
