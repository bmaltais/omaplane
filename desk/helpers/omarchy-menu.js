// Reads Omarchy's menu with Omarchy's own code (shell/plugins/menu/MenuModel.js) and prints it as plain rows,
// one line of JSON. Nothing of the menu is copied here: a new, changed or removed entry is Omarchy's doing.
//   node omarchy-menu.js rows   OMARCHY EXTENSION LANGUAGE
//   node omarchy-menu.js guards OMARCHY EXTENSION LANGUAGE BASH FLAG
//   node omarchy-menu.js lists  OMARCHY EXTENSION LANGUAGE BASH FLAG ID...
// OMARCHY: Omarchy's folder. EXTENSION: the person's menu file. LANGUAGE: the file that names their language.
// `guards` runs the menu's `when`, `checked` and `disabled` conditions in BASH, as Omarchy's shell does.
// `lists` runs the bash lines of the submenus ID... that Omarchy fills while it runs (fonts, kernels...). The lines
// and what each row runs are Omarchy's own, read out of its Menu.qml: nothing of them is copied here.
"use strict"

const fs = require("fs")
const path = require("path")
const vm = require("vm")
const { spawn, spawnSync } = require("child_process")

const NEEDED = ["parseMenuJsonc", "mergeMenuSources", "applyTranslations", "pathFor", "nameSearchText", "guardScript"]

function text(file) {
  try {
    return fs.readFileSync(file, "utf8")
  } catch (e) {
    return null
  }
}

function load(omarchy, extension, language) {
  const model = require(path.resolve(omarchy, "shell/plugins/menu/MenuModel.js"))
  for (const name of NEEDED) {
    if (typeof model[name] !== "function") throw new Error("Omarchy's MenuModel.js has no " + name)
  }
  const shipped = text(path.join(omarchy, "default/omarchy/omarchy-menu.jsonc"))
  const defaults = shipped === null ? [] : model.parseMenuJsonc(shipped)
  if (!defaults.length) throw new Error("Omarchy's menu file cannot be read")

  // as Menu.qml has it: anything that is no language code is English, and a missing catalog changes nothing
  let code = String(text(language) || "").trim()
  if (!/^[a-z]{2,3}(-[A-Za-z]{2})?$/.test(code)) code = "en"
  let catalog = {}
  try {
    catalog = JSON.parse(text(path.join(omarchy, "default/i18n", code, "menu.json")) || "{}") || {}
  } catch (e) {
    catalog = {}
  }

  // a broken file of the person's adds nothing and keeps the rest
  const own = model.parseMenuJsonc(text(extension) || "")
  const merged = model.mergeMenuSources(model.applyTranslations(defaults, catalog), own, catalog.root && catalog.root.label)
  return { model, items: merged.items, order: merged.itemOrder, providers: providers(omarchy, code, model) }
}

// Omarchy's `providers`, the object Menu.qml holds: for each, the bash line that lists and what a row of it runs.
// It is the same kind of code as MenuModel.js and from the same folder. None of it when the file has another shape:
// each such submenu then opens Omarchy's own menu.
function providers(omarchy, code, model) {
  const source = text(path.join(omarchy, "shell/plugins/menu/Menu.qml")) || ""
  const named = source.indexOf("property var providers:")
  const start = named < 0 ? -1 : source.indexOf("({", named)
  if (start < 0) return {}
  const words = {}
  for (const one of ["en", code]) {
    try {
      Object.assign(words, JSON.parse(text(path.join(omarchy, "default/i18n", one, "shell.json")) || "{}"))
    } catch (e) {
      // the English words, or the key
    }
  }
  const around = {
    MenuModel: model,
    // as Omarchy's Util.shellQuote
    Util: { shellQuote: function (v) { return "'" + String(v || "").replace(/'/g, "'\\''") + "'" } },
    Commons: { I18n: { t: function (key) { return words[key] || key } } }
  }
  // the object ends at the first "})" up to which it can be read
  for (let end = source.indexOf("})", start); end >= 0; end = source.indexOf("})", end + 1)) {
    let script
    try {
      script = new vm.Script(source.slice(start, end + 2))
    } catch (e) {
      continue
    }
    try {
      return script.runInNewContext(around, { timeout: 1000 }) || {}
    } catch (e) {
      return {}
    }
  }
  return {}
}

const lower = function (s) { return String(s || "").toLowerCase() }

// the names and titles of `id` and of all above it
function chain(menu, id) {
  const words = []
  let at = menu.items[id]
  for (let i = 0; at && at.id !== "root" && i < 32; i++) {
    words.push(menu.model.nameSearchText(at), lower(at.title))
    at = menu.items[at.parent]
  }
  return words.join(" ")
}

// how many entries are above `entry`
function depth(items, entry) {
  let n = 0
  for (let at = items[entry.parent], i = 0; at && at.id !== "root" && i < 32; i++) {
    n++
    at = items[at.parent]
  }
  return n
}

function knows(menu, name) {
  const spec = menu.providers[name]
  return !!(spec && typeof spec.script === "string" && typeof spec.actionFor === "function")
}

function rows(menu) {
  const { model, items, order } = menu
  const out = []

  for (const id of order) {
    const entry = items[id]
    if (!entry || id === "root") continue
    // Omarchy keeps what is in a submenu of Remove out of a search that does not name Remove: these are the words
    let remove = ""
    if (items.remove && id.indexOf("remove.") === 0 && entry.parent !== "remove") {
      const titles = [model.nameSearchText(items.remove)]
      for (let at = items[entry.parent], i = 0; at && at !== items.remove && i < 32; i++) {
        titles.push(lower(at.title))
        at = items[at.parent]
      }
      remove = titles.join(" ")
    }
    out.push({
      id: id,
      kind: entry.kind,
      parent: String(entry.parent || ""),
      target: String(entry.target || ""),
      label: String(entry.label || id),
      path: model.pathFor(items, id),
      parents: lower(model.pathFor(items, entry.parent)),
      depth: depth(items, entry),
      own: model.nameSearchText(entry),
      title: lower(entry.title),
      desc: lower(entry.description),
      above: chain(menu, entry.parent),
      remove: remove,
      local: entry.localSearch === true,
      action: String(entry.action || ""),
      provider: String(entry.provider || ""),
      known: !!entry.provider && (entry.provider === "apps" || knows(menu, entry.provider)),
      when: !!entry.when,
      checked: !!entry.checked,
      disabled: !!entry.disabled
    })
  }
  return out
}

// The answers of the guards, read as Menu.qml reads them: `yes` and `no` hold "<id>:<w|c|d>".
function guards(menu, bash, flag) {
  const yes = []
  const no = []
  const script = menu.model.guardScript(menu.items)
  if (script) {
    // (on its input and not as an argument, whose length has a limit; no guard is left to read that input)
    const ran = spawnSync(bash, [flag, 'eval "$(cat)"'], { input: script, maxBuffer: 4 * 1024 * 1024, stdio: ["pipe", "pipe", "ignore"] })
    // a batch that did not finish has answered for some rows only: the answers before it stand
    if (ran.status !== 0) throw new Error("the conditions did not run to their end")
    for (const line of String(ran.stdout).split("\n")) {
      const found = /^\s*(.+:[wcd]):([01])\s*$/.exec(line)
      if (found) (found[2] === "1" ? yes : no).push(found[1])
    }
  }
  return { yes: yes, no: no }
}

// What `line` says in BASH, or null: it did not run to a good end in time. It and all it started are ended then.
function said(bash, flag, line) {
  return new Promise(function (done) {
    const child = spawn(bash, [flag, line], { detached: true, stdio: ["ignore", "pipe", "ignore"] })
    let out = ""
    let good = true
    const end = function () {
      good = false
      try { process.kill(-child.pid, "SIGKILL") } catch (e) { }
    }
    const timer = setTimeout(end, LIST_MS)
    child.stdout.on("data", function (more) {
      if (out.length > LIST_MOST) end()
      else out += more
    })
    child.on("error", function () { good = false })
    child.on("close", function (status) {
      clearTimeout(timer)
      done(good && status === 0 ? out : null)
    })
  })
}

const LIST_MS = 8000
const LIST_MOST = 1000000

// The rows of submenu `id` from the lines its provider printed, "label\tvalue\tcurrent\tother name", as
// Menu.qml's mergeProviderRows makes them. A row whose value is the current one is ticked.
function listed(menu, id, spec, printed) {
  const { model, items } = menu
  const out = []
  const taken = new Set()
  const above = chain(menu, id)
  const parents = model.pathFor(items, id)
  for (const line of printed.split("\n")) {
    const parts = line.trim().split("\t")
    const raw = parts[0] || ""
    const titled = items[id].provider === "snapshots" && model.snapshotTitleParts ? model.snapshotTitleParts(raw) : [raw, ""]
    const label = String((spec.labelFor ? spec.labelFor(titled[0]) : titled[0]) || "")
    const value = parts[1] || raw
    if (!label || !raw) continue
    let row = id + "." + model.slugify(value)
    while (taken.has(row)) row += "-"
    taken.add(row)
    const entry = { id: row, label: label, title: "", aliases: [], searchTerms: (parts[3] ? [parts[3]] : []).concat(label !== raw ? [raw] : []) }
    out.push({
      id: row,
      kind: "action",
      parent: id,
      label: label,
      path: parents + " › " + label,
      parents: lower(parents),
      depth: depth(items, items[id]) + 1,
      own: model.nameSearchText(entry),
      desc: lower(titled[1]),
      above: above,
      action: String(spec.actionFor(value)),
      ticked: value === (parts[2] || "")
    })
  }
  return out
}

// The lists of the submenus `ids`, all at once. One whose line fails says nothing: the last answer stands.
async function lists(menu, bash, flag, ids) {
  const all = await Promise.all(ids.map(async function (id) {
    const entry = menu.items[id]
    if (!entry || !knows(menu, entry.provider)) return null
    const spec = menu.providers[entry.provider]
    const printed = await said(bash, flag, spec.script)
    return printed === null ? null : { id: id, rows: listed(menu, id, spec, printed) }
  }))
  return { lists: all.filter(Boolean) }
}

async function main(args) {
  const [what, omarchy, extension, language, bash, flag, ...ids] = args
  const menu = load(omarchy, extension, language)
  if (what === "rows") return { rows: rows(menu) }
  if (what === "guards") return guards(menu, bash, flag)
  if (what === "lists") return lists(menu, bash, flag, ids)
  throw new Error("ask for rows, guards or lists")
}

main(process.argv.slice(2))
  .catch(function (e) { return { error: String((e && e.message) || e).split("\n")[0] } })
  .then(function (told) { process.stdout.write(JSON.stringify(told) + "\n") })
