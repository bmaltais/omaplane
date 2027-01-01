// Reads Omarchy's menu with Omarchy's own code (shell/plugins/menu/MenuModel.js) and prints it as plain rows,
// one line of JSON. Nothing of the menu is copied here: a new, changed or removed entry is Omarchy's doing.
//   node omarchy-menu.js rows   OMARCHY EXTENSION LANGUAGE
//   node omarchy-menu.js guards OMARCHY EXTENSION LANGUAGE BASH FLAG
// OMARCHY: Omarchy's folder. EXTENSION: the person's menu file. LANGUAGE: the file that names their language.
// `guards` runs the menu's `when`, `checked` and `disabled` conditions in BASH, as Omarchy's shell does.
"use strict"

const fs = require("fs")
const path = require("path")
const { spawnSync } = require("child_process")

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
  return { model, items: merged.items, order: merged.itemOrder }
}

function rows(menu) {
  const { model, items, order } = menu
  const out = []
  const lower = function (s) { return String(s || "").toLowerCase() }

  // the names and titles of `id` and of all above it
  function chain(id) {
    const words = []
    let at = items[id]
    for (let i = 0; at && at.id !== "root" && i < 32; i++) {
      words.push(model.nameSearchText(at), lower(at.title))
      at = items[at.parent]
    }
    return words.join(" ")
  }

  for (const id of order) {
    const entry = items[id]
    if (!entry || id === "root") continue
    let parents = 0
    for (let at = items[entry.parent], i = 0; at && at.id !== "root" && i < 32; i++) {
      parents++
      at = items[at.parent]
    }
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
      depth: parents,
      own: model.nameSearchText(entry),
      title: lower(entry.title),
      desc: lower(entry.description),
      above: chain(entry.parent),
      remove: remove,
      local: entry.localSearch === true,
      action: String(entry.action || ""),
      provider: String(entry.provider || ""),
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

function main(args) {
  const [what, omarchy, extension, language, bash, flag] = args
  const menu = load(omarchy, extension, language)
  if (what === "rows") return { rows: rows(menu) }
  if (what === "guards") return guards(menu, bash, flag)
  throw new Error("ask for rows or guards")
}

let told
try {
  told = main(process.argv.slice(2))
} catch (e) {
  told = { error: String((e && e.message) || e).split("\n")[0] }
}
process.stdout.write(JSON.stringify(told) + "\n")
