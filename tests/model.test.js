// Run: node tests/model.test.js
const fs = require("fs")
const path = require("path")
const vm = require("vm")
const assert = require("assert")

const source = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8").replace(/^\.pragma library\s*$/m, "")
const M = {}
vm.createContext(M)
vm.runInContext(source, M)

let passed = 0
function test(name, fn) { try { fn(); passed++ } catch (e) { console.error("FAIL " + name); throw e } }

const a = (email, label, extra) => Object.assign({ id: "x", email, label, note: "", active: true, created: 1 }, extra || {})

test("garbage is an error", () => {
  assert.strictEqual(M.parseResult("").state, "error")
  assert.strictEqual(M.parseResult("Traceback ...").state, "error")
  assert.strictEqual(M.parseResult("[1,2]").state, "error")
})

test("login state passes through", () => {
  assert.strictEqual(M.parseResult('{"state":"login","error":"x"}').state, "login")
})

test("invalid addresses are dropped, markup labels stay plain data", () => {
  const r = M.parseResult(JSON.stringify({ state: "ok", aliases: [
    a("not an email", "x"),
    a('<img src="https://example.invalid/t">@x', "y"),
    a("abc.def_12@icloud.com", '<img src="https://example.invalid/t">'),
  ] }))
  assert.strictEqual(r.aliases.length, 1)
  assert.strictEqual(r.aliases[0].label, '<img src="https://example.invalid/t">')
})

test("labels and lists are bounded", () => {
  const many = []
  for (let i = 0; i < 2500; i++) many.push(a(`a${i}@icloud.com`, "x".repeat(500)))
  const r = M.parseResult(JSON.stringify({ state: "ok", aliases: many }))
  assert.strictEqual(r.aliases.length, 2000)
  assert.strictEqual(r.aliases[0].label.length, 80)
})

test("an ok answer with a bad new alias is an error", () => {
  assert.strictEqual(M.parseResult('{"state":"ok","alias":{"email":"nope"}}').state, "error")
  assert.strictEqual(M.parseResult('{"state":"ok","alias":{"email":"n@icloud.com","label":"x"}}').alias.email, "n@icloud.com")
})

test("cleanLabel makes one bounded line", () => {
  assert.strictEqual(M.cleanLabel("  Net\nflix\t "), "Net flix")
  assert.strictEqual(M.cleanLabel("y".repeat(200)).length, 80)
  assert.strictEqual(M.cleanLabel(undefined), "")
})

test("filter ranks label prefix above contains above other fields", () => {
  const list = [a("1@icloud.com", "My Netflix"), a("2@icloud.com", "Other", { note: "netflix account" }), a("3@icloud.com", "Netflix NL"), a("4@icloud.com", "Bol")]
  const r = M.filterAliases(list, "netflix", 10).map(x => x.email)
  assert.strictEqual(JSON.stringify(r), JSON.stringify(["3@icloud.com", "1@icloud.com", "2@icloud.com"]))
  assert.strictEqual(M.filterAliases(list, "", 2).length, 2)
  assert.strictEqual(JSON.stringify(M.filterAliases(list, "net nl", 10).map(x => x.email)), JSON.stringify(["3@icloud.com"]))
})

test("a timeout answer is recognised, and only as an error", () => {
  const r = M.parseResult('{"state":"error","timeout":true,"command":"new","error":"iCloud did not answer within 45 seconds"}')
  assert.strictEqual(r.state, "error")
  assert.strictEqual(r.timeout, true)
  assert.strictEqual(M.parseResult('{"state":"ok","timeout":true,"aliases":[]}').timeout, false)
  assert.strictEqual(M.parseResult('{"state":"error","timeout":"yes"}').timeout, false)
  assert.ok(!M.parseResult("").timeout)
})

console.log(`${passed} tests passed`)
