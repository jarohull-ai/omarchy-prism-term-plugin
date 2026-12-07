#!/usr/bin/env node
import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { fileURLToPath } from "node:url"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const rootDir = path.resolve(__dirname, "..")

function loadModel() {
  const src = fs.readFileSync(path.join(rootDir, "Model.js"), "utf8")
    .replace(/^\s*\.pragma\s+library\s*/m, "")
  const sandbox = {}
  vm.createContext(sandbox)
  vm.runInContext(src, sandbox, { filename: "Model.js" })
  return sandbox
}

const Model = loadModel()
let passed = 0

function test(name, fn) {
  fn()
  passed++
  console.log(`PASS: ${name}`)
}

// 1. Markup neutralization across dynamic sinks
test("neutralizeMarkup strips HTML/tracker tags and control chars", () => {
  const tracker = '<img src="https://example.invalid/tracker">\n<b>evil</b>\t\x00ok'
  const out = Model.neutralizeMarkup(tracker, 160)
  assert.equal(out.includes("<"), false)
  assert.equal(out.includes(">"), false)
  assert.equal(/[\x00-\x1f\x7f]/.test(out), false)
  assert.ok(out.includes("ok"))
})

test("parseHyprlandClients filters prism-term, validates addresses, neutralizes titles, caps length", () => {
  const tracker = '<img src="https://example.invalid/tracker">'
  const clients = [
    { address: "0x1234abcd", class: "prism-term", title: tracker, workspace: { id: 2, name: tracker }, focusHistoryID: 1 },
    { address: "0xdeadbeef", class: "PRISM-TERM", title: "Shell — main", workspace: { id: 1, name: "1" }, focusHistoryID: 0 },
    { address: "not-a-hex;rm -rf /", class: "prism-term", title: "bad addr", workspace: { id: 3, name: "3" }, focusHistoryID: 2 },
    { address: "0x9999", class: "firefox", title: "Ignore me", workspace: { id: 1, name: "1" }, focusHistoryID: 0 }
  ]
  const parsed = Model.parseHyprlandClients(JSON.stringify(clients))
  assert.equal(parsed.length, 2)
  assert.equal(parsed[0].address, "0xdeadbeef")
  assert.equal(parsed[0].focused, true)
  assert.equal(parsed[1].address, "0x1234abcd")
  assert.equal(parsed[1].title.includes("<"), false)
  assert.equal(parsed[1].title.includes(">"), false)
  assert.equal(parsed[1].workspaceName.includes("<"), false)

  // Oversized or malformed payloads rejected safely
  assert.equal(Model.parseHyprlandClients("x".repeat(Model.MAX_CLIENTS_BYTES + 1)).length, 0)
  assert.equal(Model.parseHyprlandClients("{broken").length, 0)
})

// 2. TOML parsing & non-destructive updates
test("parseConfigToml reads PRISM config and clamps out-of-range values", () => {
  const sample = `# PRISM Terminal Configuration
active_theme = "custom"
default_view = "Flip3D"
startup_panels = 4
font_size = 16.0
glass_density = 0.76
window_opacity = 0.65
reduced_motion = true
`
  const cfg = Model.parseConfigToml(sample)
  assert.equal(cfg.loaded, true)
  assert.equal(cfg.activeTheme, "custom")
  assert.equal(cfg.defaultView, "Flip3D")
  assert.equal(cfg.startupPanels, 4)
  assert.equal(cfg.fontSize, 16)
  assert.equal(cfg.reducedMotion, true)

  const bad = `active_theme = "../etc/passwd"
default_view = "InvalidMode"
startup_panels = 99
font_size = 500
`
  const clamped = Model.parseConfigToml(bad)
  assert.equal(clamped.activeTheme, "omarchy-ice")
  assert.equal(clamped.defaultView, "Orbit3D")
  assert.equal(clamped.startupPanels, 6)
  assert.equal(clamped.fontSize, 36)
})

test("updateConfigKey updates target key in place while preserving comments and other keys", () => {
  const orig = `# PRISM Terminal Configuration\n\nactive_theme = "custom"\nfont_size = 15.0\ndefault_view = "Orbit3D"\nstartup_panels = 3\n`
  const nextTheme = Model.updateConfigKey(orig, "active_theme", "dracula")
  assert.ok(nextTheme.includes("# PRISM Terminal Configuration"))
  assert.ok(nextTheme.includes('active_theme = "dracula"'))
  assert.ok(nextTheme.includes("font_size = 15.0"))

  const nextView = Model.updateConfigKey(nextTheme, "default_view", "Grid")
  assert.ok(nextView.includes('default_view = "Grid"'))

  const nextPanels = Model.updateConfigKey(nextView, "startup_panels", 5)
  assert.ok(nextPanels.includes("startup_panels = 5"))

  // Rejects invalid slugs, path traversal, or disallowed keys
  assert.equal(Model.updateConfigKey(orig, "active_theme", "../evil"), null)
  assert.equal(Model.updateConfigKey(orig, "active_theme", 'bad"quote'), null)
  assert.equal(Model.updateConfigKey(orig, "default_view", "BadMode"), null)
  assert.equal(Model.updateConfigKey(orig, "startup_panels", 99), null)
  assert.equal(Model.updateConfigKey(orig, "unknown_key", "x"), null)
})

// 3. Theme discovery & tooltip safety
test("parseCustomThemeListing validates .toml slugs and deduplicates built-ins", () => {
  const raw = "catppuccin-mocha.toml\ndracula.toml\nomarchy-ice.toml\n../evil.toml\nreadme.md\n<script>.toml\nnord.toml\n"
  const custom = Array.from(Model.parseCustomThemeListing(raw))
  assert.deepEqual(custom, ["catppuccin-mocha", "dracula", "nord"])
  const merged = Model.buildThemeList(custom, "custom")
  assert.equal(merged[0].slug, "omarchy-ice")
  assert.equal(merged[0].builtin, true)
  assert.ok(merged.some((t) => t.slug === "dracula" && t.builtin === false))
  assert.ok(merged.some((t) => t.slug === "custom" && t.builtin === false))
})

test("barLabel and tooltipSummary handle all modes and neutralize markup", () => {
  assert.equal(Model.barLabel(2, "dracula", { showCount: true, showThemeChip: false }), "2")
  assert.equal(Model.barLabel(2, "dracula", { showCount: true, showThemeChip: true }), "2 · dracula")
  assert.equal(Model.barLabel(0, "dracula", { showCount: true, showThemeChip: false }), "")
  assert.equal(Model.barLabel(0, "dracula", { showCount: true, showThemeChip: true }), "dracula")

  const tip = Model.tooltipSummary(1, "dracula", "Orbit3D", () => '<img src="x"> %1 %2 %3')
  assert.equal(tip.includes("<"), false)
  assert.equal(tip.includes(">"), false)
})

// 4. i18n parity & Polish CLDR plurals
test("i18n/en.json and i18n/pl.json have matching keys, placeholders, and CLDR plurals", () => {
  const en = JSON.parse(fs.readFileSync(path.join(rootDir, "i18n/en.json"), "utf8"))
  const pl = JSON.parse(fs.readFileSync(path.join(rootDir, "i18n/pl.json"), "utf8"))
  const enKeys = Object.keys(en).sort()
  const plKeys = Object.keys(pl).sort()
  assert.deepEqual(plKeys, enKeys)

  const placeholders = (str) => (String(str).match(/%\d+/g) || []).sort()
  for (const key of enKeys) {
    const ev = en[key]
    const pv = pl[key]
    assert.equal(typeof ev, typeof pv, `type mismatch for ${key}`)
    if (typeof ev === "object") {
      assert.ok(typeof ev.one === "string" && typeof ev.other === "string", `EN plural missing one/other: ${key}`)
      for (const cat of ["one", "few", "many", "other"]) {
        assert.ok(typeof pv[cat] === "string", `PL plural missing ${cat}: ${key}`)
        assert.deepEqual(placeholders(pv[cat]), placeholders(ev.other), `placeholder mismatch in ${key}.${cat}`)
      }
    } else {
      assert.deepEqual(placeholders(pv), placeholders(ev), `placeholder mismatch in ${key}`)
    }
  }
})

// 5. Static QML safety, motion & security baseline checks
test("QML files enforce PlainText, Style.duration(), and zero shell/service calls", () => {
  const panelSrc = fs.readFileSync(path.join(rootDir, "Panel.qml"), "utf8")
  const serviceSrc = fs.readFileSync(path.join(rootDir, "Service.qml"), "utf8")

  assert.equal(/(^|[^A-Za-z])Text\s*\{/m.test(panelSrc), false, "Panel.qml must use PlainText instead of bare Text")
  const durations = panelSrc.match(/duration\s*:\s*[^\n;]+/g) || []
  for (const d of durations) {
    assert.ok(d.includes("Style.duration("), `Animation duration must use Style.duration(): ${d}`)
  }
  assert.equal(/["'](sh|bash|systemctl|sudo|pkexec|curl|wget)["']/.test(serviceSrc), false, "Service.qml must stay strictly clean of shell/service/network commands")
})

console.log(`\nAll ${passed} tests passed.`)
