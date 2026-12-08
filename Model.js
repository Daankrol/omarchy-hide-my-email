.pragma library

// Pure helpers for the panel, kept apart from QML so tests/model.test.js can
// run them under node.

var EMAIL_RE = /^[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9.-]{1,190}$/

function isEmail(value) {
  return typeof value === "string" && EMAIL_RE.test(value)
}

// What the label the user typed becomes: one line, no control characters,
// at most 80 characters.
function cleanLabel(value) {
  return String(value || "").replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim().slice(0, 80)
}

function clip(value, max) {
  return String(value === undefined || value === null ? "" : value).slice(0, max)
}

function cleanAlias(item) {
  if (!item || typeof item !== "object" || !isEmail(item.email)) return null
  return {
    id: clip(item.id, 128),
    email: item.email,
    label: clip(item.label, 80),
    note: clip(item.note, 400),
    active: item.active !== false,
    created: Number(item.created) || 0,
    copied: item.copied === true
  }
}

// bin/hme's JSON, checked and bounded. Anything unreadable is an error.
function parseResult(text) {
  var raw = String(text || "").trim()
  if (raw.length > 4 * 1024 * 1024) return { state: "error", error: "response too large" }
  var data
  try { data = JSON.parse(raw) } catch (e) { return { state: "error", error: raw ? clip(raw, 200) : "no answer from hme" } }
  if (!data || typeof data !== "object") return { state: "error", error: "unexpected answer from hme" }
  var state = data.state === "ok" || data.state === "login" ? data.state : "error"
  var result = { state: state, error: clip(data.error, 300), account: clip(data.account, 254), timeout: state === "error" && data.timeout === true }
  if (Array.isArray(data.aliases)) {
    result.aliases = []
    for (var i = 0; i < data.aliases.length && result.aliases.length < 2000; i++) {
      var a = cleanAlias(data.aliases[i])
      if (a) result.aliases.push(a)
    }
  } else result.aliases = []
  result.alias = data.alias ? cleanAlias(data.alias) : null
  if (state === "ok" && data.alias && !result.alias) return { state: "error", error: "invalid address from hme", aliases: [], alias: null, account: "", timeout: false }
  return result
}

// Addresses whose label, note or address contain every word of the query,
// best first: a label that starts with the query beats one that contains it.
function filterAliases(aliases, query, limit) {
  var list = Array.isArray(aliases) ? aliases : []
  var words = cleanLabel(query).toLowerCase().split(" ").filter(function(w) { return w !== "" })
  if (words.length === 0) return list.slice(0, limit)
  var q = words.join(" ")
  var scored = []
  for (var i = 0; i < list.length; i++) {
    var a = list[i]
    var hay = (a.label + " " + a.note + " " + a.email).toLowerCase()
    var ok = true
    for (var w = 0; w < words.length; w++) if (hay.indexOf(words[w]) < 0) { ok = false; break }
    if (!ok) continue
    var label = a.label.toLowerCase()
    var score = label === q ? 0 : (label.indexOf(q) === 0 ? 1 : (label.indexOf(q) >= 0 ? 2 : 3))
    scored.push({ a: a, s: score, i: i })
  }
  scored.sort(function(x, y) { return x.s - y.s || x.i - y.i })
  return scored.slice(0, limit).map(function(x) { return x.a })
}

