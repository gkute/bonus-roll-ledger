// Syntax-checks every addon file as Lua 5.1 (what WoW runs), then runs the
// scripted scenario in tests.lua against the fake client in harness.lua.
//
// Run from this folder (needs Node.js):
//   npm install --no-save fengari luaparse
//   node run.js ..
// This folder is left out of the packaged addon (see .pkgmeta).
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");

const addonDir = path.resolve(process.argv[2] || "..").replace(/\\/g, "/");
const here = __dirname.replace(/\\/g, "/");

const toc = fs.readFileSync(path.join(addonDir, "BonusRollLedger.toc"), "utf8");
const files = toc.split(/\r?\n/).filter((l) => l && !l.startsWith("#")).map((l) => l.replace(/\\/g, "/"));
let bad = 0;
for (const file of files) {
  const full = path.join(addonDir, file);
  if (!fs.existsSync(full)) { console.log("MISSING " + file); bad++; continue; }
  try {
    luaparse.parse(fs.readFileSync(full, "utf8"), { luaVersion: "5.1" });
    console.log("syntax ok  " + file);
  } catch (e) {
    console.log("SYNTAX ERROR " + file + ": " + e.message);
    bad++;
  }
}
if (bad) process.exit(1);

// ── Translations ──────────────────────────────────────────────────────────────
// Every text the code asks for (L["..."]) must be in every file in Locales/,
// with the same %s / %d in the same order. Nothing else may be in there.
const codeFiles = files.filter((f) => !f.startsWith("Locales/"));
const localeFiles = files.filter((f) => f.startsWith("Locales/"));
const keyPattern = /L\["((?:[^"\\]|\\.)*)"\]/g;
const used = new Set();
for (const file of codeFiles) {
  for (const m of fs.readFileSync(path.join(addonDir, file), "utf8").matchAll(keyPattern)) used.add(m[1]);
}
const specifiers = (text) => (text.match(/%[-+ #0]*\d*(?:\.\d+)?[a-zA-Z%]/g) || []).filter((x) => x !== "%%").join(" ");
const isDateKey = (key) => /^(%[a-zA-Z][^%a-zA-Z]*)+$/.test(key) && /%[mdYHM]/.test(key) && !/%[sd]\b.*%s/.test(key) && key.includes("%m");
for (const file of localeFiles) {
  const text = fs.readFileSync(path.join(addonDir, file), "utf8");
  const problems = [];
  if (text.charCodeAt(0) === 0xfeff) problems.push("starts with a byte order mark");
  if (!/GetLocale\(\)/.test(text)) problems.push("does not check GetLocale()");
  const seen = new Map();
  for (const m of text.matchAll(/^L\["((?:[^"\\]|\\.)*)"\]\s*=\s*"((?:[^"\\]|\\.)*)"\s*$/gm)) {
    if (seen.has(m[1])) problems.push("twice: " + m[1]);
    seen.set(m[1], m[2]);
  }
  for (const key of used) if (!seen.has(key)) problems.push("missing: " + key);
  for (const [key, value] of seen) {
    if (!used.has(key)) { problems.push("not used by the code: " + key); continue; }
    if (value.trim() === "") problems.push("empty: " + key);
    if (isDateKey(key)) {
      if (!/^(%[dmYHM]|[^%a-zA-Z])+$/.test(value)) problems.push("date format may only use %d %m %Y %H %M: " + key + " -> " + value);
    } else if (specifiers(key) !== specifiers(value)) {
      problems.push("placeholders differ: " + key + " -> " + value);
    }
    const commands = (text) => (text.match(/\/brl( (test|history|config|refresh|undo|debug)\b)?/g) || []).join();
    if (/\/brl\b/.test(key) && commands(key) !== commands(value)) {
      problems.push("slash command changed: " + key + " -> " + value);
    }
  }
  if (problems.length) {
    bad++;
    console.log("TRANSLATION PROBLEMS in " + file + ":\n  " + problems.join("\n  "));
  } else {
    console.log("translation ok  " + file + "  (" + seen.size + " of " + used.size + " texts)");
  }
}
if (bad) process.exit(1);

function runLua(script, extraArgs) {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  if (lauxlib.luaL_loadfile(state, to_luastring(here + "/" + script)) !== lua.LUA_OK) {
    return { error: "load error: " + to_jsstring(lua.lua_tostring(state, -1)) };
  }
  const args = [addonDir, here + "/harness.lua", files.join(";"), ...extraArgs];
  for (const arg of args) lua.lua_pushstring(state, to_luastring(arg));
  lua.lua_getglobal(state, to_luastring("debug"));
  lua.lua_getfield(state, -1, to_luastring("traceback"));
  lua.lua_remove(state, -2);
  lua.lua_insert(state, 1);
  if (lua.lua_pcall(state, args.length, 2, 1) !== lua.LUA_OK) {
    return { error: to_jsstring(lua.lua_tostring(state, -1)) };
  }
  return { first: lua.lua_tonumber(state, -2), second: lua.lua_tonumber(state, -1) };
}

// Each language once through the whole addon in the fake client.
for (const file of localeFiles) {
  const text = fs.readFileSync(path.join(addonDir, file), "utf8");
  for (const locale of new Set([...text.matchAll(/"([a-z]{2}[A-Z]{2})"/g)].map((m) => m[1]))) {
    const result = runLua("smoke.lua", [locale]);
    if (result.error) {
      bad++;
      console.log("RUN FAILED in " + locale + ": " + result.error);
    } else if (result.first < used.size * 0.9) {
      bad++;
      console.log("RUN in " + locale + ": only " + result.first + " translated texts were loaded");
    } else {
      console.log("run ok  " + locale + "  (" + result.first + " translated texts in use)");
    }
  }
}
if (bad) process.exit(1);

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
if (lauxlib.luaL_loadfile(L, to_luastring(here + "/tests.lua")) !== lua.LUA_OK) {
  console.log("load error: " + to_jsstring(lua.lua_tostring(L, -1)));
  process.exit(1);
}
lua.lua_pushstring(L, to_luastring(addonDir));
lua.lua_pushstring(L, to_luastring(here + "/harness.lua"));
lua.lua_pushstring(L, to_luastring(files.join(";")));
lua.lua_getglobal(L, to_luastring("debug"));
lua.lua_getfield(L, -1, to_luastring("traceback"));
lua.lua_remove(L, -2);
lua.lua_insert(L, 1);
if (lua.lua_pcall(L, 3, 0, 1) !== lua.LUA_OK) {
  console.log("RUNTIME ERROR: " + to_jsstring(lua.lua_tostring(L, -1)));
  process.exit(1);
}
