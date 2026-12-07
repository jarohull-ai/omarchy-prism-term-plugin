.pragma library

var BUILTIN_THEMES = ["omarchy-ice", "obsidian-smoke", "amber-hud", "high-contrast"]
var VIEW_MODES = ["Orbit3D", "Flip3D", "Grid", "Focus"]

var MAX_WINDOWS = 12
var MAX_CUSTOM_THEMES = 24
var MAX_CONFIG_BYTES = 65536
var MAX_CLIENTS_BYTES = 524288
var MAX_TITLE_LEN = 56
var MAX_TEXT_LEN = 160

function neutralizeMarkup(value, maxLen) {
  var limit = (typeof maxLen === "number" && maxLen > 0) ? maxLen : MAX_TEXT_LEN
  var s = value === null || value === undefined ? "" : String(value)
  s = s.replace(/[\x00-\x1f\x7f]+/g, " ").trim()
  s = s.replace(/</g, "\u2039").replace(/>/g, "\u203A")
  if (s.length > limit) s = s.slice(0, Math.max(1, limit - 1)) + "\u2026"
  return s
}

function clampNumber(value, min, max, fallback) {
  var fb = fallback !== undefined ? fallback : 0
  if (typeof value !== "number" || !isFinite(value)) return fb
  if (value < min) return min
  if (value > max) return max
  return value
}

function isValidThemeSlug(slug) {
  if (typeof slug !== "string") return false
  if (slug.indexOf("..") !== -1) return false
  return /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(slug)
}

function isValidViewMode(mode) {
  return VIEW_MODES.indexOf(String(mode || "")) !== -1
}

function isValidHyprAddress(addr) {
  return typeof addr === "string" && /^0x[0-9a-fA-F]{1,16}$/.test(addr)
}

function defaultConfig() {
  return {
    loaded: false,
    activeTheme: "omarchy-ice",
    defaultView: "Orbit3D",
    startupPanels: 3,
    fontSize: 15.0,
    glassDensity: 0.78,
    windowOpacity: 0.95,
    reducedMotion: false,
    reducedTransparency: false
  }
}

function stripTomlQuotes(raw) {
  var s = String(raw || "").trim()
  if ((s.charAt(0) === "\"" && s.charAt(s.length - 1) === "\"") ||
      (s.charAt(0) === "'" && s.charAt(s.length - 1) === "'")) {
    return s.slice(1, -1)
  }
  return s
}

function parseConfigToml(raw) {
  var cfg = defaultConfig()
  if (typeof raw !== "string" || raw.length === 0 || raw.length > MAX_CONFIG_BYTES) return cfg
  cfg.loaded = true

  var lines = raw.split(/\r?\n/)
  var inSection = false
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (line === "" || line.charAt(0) === "#") continue
    if (line.charAt(0) === "[") {
      inSection = true
      continue
    }
    if (inSection) continue

    var eq = line.indexOf("=")
    if (eq <= 0) continue
    var key = line.slice(0, eq).trim()
    // Strip trailing inline comment outside quotes
    var valRaw = line.slice(eq + 1).trim()
    if (valRaw.charAt(0) !== "\"" && valRaw.charAt(0) !== "'") {
      var hash = valRaw.indexOf("#")
      if (hash >= 0) valRaw = valRaw.slice(0, hash).trim()
    } else {
      var q = valRaw.charAt(0)
      var endQ = valRaw.indexOf(q, 1)
      if (endQ > 0) valRaw = valRaw.slice(0, endQ + 1)
    }

    if (key === "active_theme") {
      var slug = stripTomlQuotes(valRaw).trim()
      if (isValidThemeSlug(slug)) cfg.activeTheme = slug
    } else if (key === "default_view") {
      var vm = stripTomlQuotes(valRaw).trim()
      if (isValidViewMode(vm)) cfg.defaultView = vm
    } else if (key === "startup_panels") {
      cfg.startupPanels = Math.round(clampNumber(Number(valRaw), 1, 6, cfg.startupPanels))
    } else if (key === "font_size") {
      cfg.fontSize = clampNumber(Number(valRaw), 8, 36, cfg.fontSize)
    } else if (key === "glass_density") {
      cfg.glassDensity = clampNumber(Number(valRaw), 0, 1, cfg.glassDensity)
    } else if (key === "window_opacity") {
      cfg.windowOpacity = clampNumber(Number(valRaw), 0.35, 1, cfg.windowOpacity)
    } else if (key === "reduced_motion") {
      cfg.reducedMotion = valRaw === "true"
    } else if (key === "reduced_transparency") {
      cfg.reducedTransparency = valRaw === "true"
    }
  }
  return cfg
}

function updateConfigKey(rawToml, key, value) {
  var formatted
  if (key === "active_theme") {
    if (!isValidThemeSlug(value)) return null
    formatted = "\"" + value + "\""
  } else if (key === "default_view") {
    if (!isValidViewMode(value)) return null
    formatted = "\"" + value + "\""
  } else if (key === "startup_panels") {
    var n = Math.round(Number(value))
    if (!isFinite(n) || n < 1 || n > 6) return null
    formatted = String(n)
  } else {
    return null
  }

  var src = (typeof rawToml === "string" && rawToml.length <= MAX_CONFIG_BYTES) ? rawToml : ""
  if (src.trim() === "") {
    return "# PRISM Terminal Configuration\n\n" + key + " = " + formatted + "\n"
  }

  var lines = src.split(/\r?\n/)
  var replaced = false
  var inSection = false
  var insertAt = lines.length

  for (var i = 0; i < lines.length; i++) {
    var trimmed = lines[i].trim()
    if (trimmed.charAt(0) === "[") {
      if (!inSection) insertAt = i
      inSection = true
      continue
    }
    if (inSection) continue
    var m = trimmed.match(/^([A-Za-z0-9_]+)\s*=/)
    if (m && m[1] === key) {
      lines[i] = key + " = " + formatted
      replaced = true
      break
    }
  }

  if (!replaced) {
    lines.splice(insertAt, 0, key + " = " + formatted)
  }

  // Ensure single trailing newline
  while (lines.length > 0 && lines[lines.length - 1] === "") lines.pop()
  return lines.join("\n") + "\n"
}

function parseCustomThemeListing(rawOutput) {
  if (typeof rawOutput !== "string" || rawOutput.length === 0) return []
  var lines = rawOutput.split(/\r?\n/)
  var seen = {}
  for (var b = 0; b < BUILTIN_THEMES.length; b++) seen[BUILTIN_THEMES[b]] = true

  var custom = []
  for (var i = 0; i < lines.length && custom.length < MAX_CUSTOM_THEMES; i++) {
    var entry = lines[i].trim()
    if (!/\.toml$/i.test(entry)) continue
    var slug = entry.slice(0, -5)
    if (!isValidThemeSlug(slug)) continue
    if (seen[slug]) continue
    seen[slug] = true
    custom.push(slug)
  }
  custom.sort()
  return custom
}

function buildThemeList(customSlugs, activeTheme) {
  var out = []
  var seen = {}
  for (var i = 0; i < BUILTIN_THEMES.length; i++) {
    var b = BUILTIN_THEMES[i]
    seen[b] = true
    out.push({ slug: b, builtin: true })
  }
  var extras = Array.isArray(customSlugs) ? customSlugs : []
  for (var j = 0; j < extras.length && out.length < BUILTIN_THEMES.length + MAX_CUSTOM_THEMES; j++) {
    var c = extras[j]
    if (!isValidThemeSlug(c) || seen[c]) continue
    seen[c] = true
    out.push({ slug: c, builtin: false })
  }
  if (isValidThemeSlug(activeTheme) && !seen[activeTheme]) {
    out.push({ slug: activeTheme, builtin: false })
  }
  return out
}

function parseHyprlandClients(rawJson) {
  if (typeof rawJson !== "string" || rawJson.length === 0 || rawJson.length > MAX_CLIENTS_BYTES) {
    return []
  }
  var arr
  try {
    arr = JSON.parse(rawJson)
  } catch (e) {
    return []
  }
  if (!Array.isArray(arr)) return []

  var windows = []
  for (var i = 0; i < arr.length && windows.length < MAX_WINDOWS; i++) {
    var item = arr[i]
    if (!item || typeof item !== "object") continue
    var cls = String(item["class"] || "").toLowerCase()
    var initCls = String(item.initialClass || "").toLowerCase()
    if (cls !== "prism-term" && initCls !== "prism-term") continue

    var addr = String(item.address || "")
    if (!isValidHyprAddress(addr)) continue

    var ws = (item.workspace && typeof item.workspace === "object") ? item.workspace : {}
    var wsId = typeof ws.id === "number" && isFinite(ws.id) ? Math.round(ws.id) : 0
    var wsName = neutralizeMarkup(ws.name !== undefined && ws.name !== null ? String(ws.name) : String(wsId), 16)
    var title = neutralizeMarkup(item.title || "PRISM Terminal", MAX_TITLE_LEN)
    var focusId = typeof item.focusHistoryID === "number" && isFinite(item.focusHistoryID) ? Math.round(item.focusHistoryID) : 999

    windows.push({
      address: addr,
      title: title !== "" ? title : "PRISM Terminal",
      workspaceId: wsId,
      workspaceName: wsName !== "" ? wsName : "?",
      focused: focusId === 0,
      focusOrder: focusId
    })
  }

  windows.sort(function(a, b) {
    if (a.workspaceId !== b.workspaceId) return a.workspaceId - b.workspaceId
    return a.focusOrder - b.focusOrder
  })
  return windows
}

function expandHome(pathStr, homeDir) {
  var home = String(homeDir || "").trim()
  var s = String(pathStr || "").replace(/[\x00-\x1f\x7f]+/g, "").trim()
  if (s === "") return ""
  if (s === "~") return home
  if (s.indexOf("~/") === 0 && home !== "") return home + s.slice(1)
  return s
}

function defaultFormatNumber(value, decimals) {
  var d = (typeof decimals === "number" && decimals >= 0) ? decimals : 0
  return Number(value || 0).toFixed(d)
}

function barLabel(windowCount, activeTheme, opts, formatNumber) {
  var fmt = typeof formatNumber === "function" ? formatNumber : defaultFormatNumber
  var options = opts || {}
  var showCount = options.showCount !== false
  var showTheme = options.showThemeChip === true
  var parts = []

  if (showCount && windowCount > 0) {
    parts.push(fmt(windowCount, 0))
  }
  if (showTheme && isValidThemeSlug(activeTheme)) {
    parts.push(activeTheme)
  }
  return neutralizeMarkup(parts.join(" \u00B7 "), 40)
}

function tooltipSummary(windowCount, activeTheme, defaultView, t, formatNumber) {
  var fmt = typeof formatNumber === "function" ? formatNumber : defaultFormatNumber
  var tr = typeof t === "function" ? t : function(k) { return k }
  var theme = isValidThemeSlug(activeTheme) ? activeTheme : "omarchy-ice"
  var view = isValidViewMode(defaultView) ? defaultView : "Orbit3D"
  if (windowCount > 0) {
    return neutralizeMarkup(
      tr("tooltip.running")
        .replace("%1", fmt(windowCount, 0))
        .replace("%2", theme)
        .replace("%3", view),
      160
    )
  }
  return neutralizeMarkup(
    tr("tooltip.idle")
      .replace("%1", theme)
      .replace("%2", view),
    160
  )
}
