// Führt Lua-Code in Node aus (fengari, eine Lua-5.3-VM in JavaScript). Gebraucht wird das für
// zwei Dinge: Polestars Gewichtstabellen auslesen (Build) und den Addon-Code testen (Tests).
// Geladen werden nur Basis-, Tabellen-, String- und Mathe-Bibliothek, kein Dateizugriff.
import fengari from 'fengari';

const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

// Kleiner JSON-Schreiber in Lua, damit Ergebnisse als String nach JavaScript kommen
const JSON_LUA = `
local function esc(s)
	return (s:gsub('[%c"\\\\]', function(c)
		if c == '"' then return '\\\\"' elseif c == '\\\\' then return '\\\\\\\\' end
		return string.format('\\\\u%04x', c:byte())
	end))
end
local function enc(v)
	local t = type(v)
	if t == 'nil' then return 'null' end
	if t == 'boolean' then return tostring(v) end
	if t == 'number' then
		if v ~= v or v == math.huge or v == -math.huge then return 'null' end
		if v == math.floor(v) and math.abs(v) < 2^53 then return string.format('%d', v) end
		return string.format('%.14g', v)
	end
	if t == 'string' then return '"' .. esc(v) .. '"' end
	if t ~= 'table' then return 'null' end
	local n, count = #v, 0
	for _ in pairs(v) do count = count + 1 end
	local out = {}
	if count == n and n > 0 then
		for i = 1, n do out[i] = enc(v[i]) end
		return '[' .. table.concat(out, ',') .. ']'
	end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local val = v[k]
		if val == nil then val = v[tonumber(k)] end
		out[#out + 1] = '"' .. esc(k) .. '":' .. enc(val)
	end
	return '{' .. table.concat(out, ',') .. '}'
end
return enc
`;

export class LuaState {
	constructor() {
		const L = (this.L = lauxlib.luaL_newstate());
		for (const [name, open] of [['_G', lualib.luaopen_base], ['table', lualib.luaopen_table],
			['string', lualib.luaopen_string], ['math', lualib.luaopen_math]]) {
			lauxlib.luaL_requiref(L, to_luastring(name), open, 1);
			lua.lua_pop(L, 1);
		}
		this.run('dofile, loadfile, require = nil, nil, nil');
		// Lua 5.1 (WoW) kennt unpack und loadstring als globale Funktionen
		this.run('unpack = unpack or table.unpack; loadstring = loadstring or load');
		this.run('__json = (function() ' + JSON_LUA + ' end)()');
	}

	// Führt einen Lua-Quelltext aus; Fehler werden zu JavaScript-Ausnahmen.
	run(code, name = 'chunk') {
		const L = this.L;
		if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring('=' + name)) !== lua.LUA_OK
			|| lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
			const msg = to_jsstring(lua.lua_tostring(L, -1));
			lua.lua_pop(L, 1);
			throw new Error(msg);
		}
	}

	// Wertet einen Lua-Ausdruck aus und liefert das Ergebnis als JavaScript-Wert.
	eval(expr) {
		const L = this.L;
		const code = 'return __json(' + expr + ')';
		if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring('=eval')) !== lua.LUA_OK
			|| lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
			const msg = to_jsstring(lua.lua_tostring(L, -1));
			lua.lua_pop(L, 1);
			throw new Error(msg);
		}
		const text = to_jsstring(lua.lua_tostring(L, -1));
		lua.lua_pop(L, 1);
		return JSON.parse(text);
	}

	// Lädt eine Addon-Datei so, wie WoW es tut: als Funktion mit (Addonname, Namensraum).
	// `nsExpr` ist ein Lua-Ausdruck für die gemeinsame Namensraum-Tabelle.
	loadAddonFile(code, name, addon, nsExpr) {
		const L = this.L;
		if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring('=' + name)) !== lua.LUA_OK) {
			const msg = to_jsstring(lua.lua_tostring(L, -1));
			lua.lua_pop(L, 1);
			throw new Error(msg);
		}
		lua.lua_setglobal(L, to_luastring('__chunk'));
		this.run(`__chunk(${JSON.stringify(addon)}, ${nsExpr}); __chunk = nil`, name);
	}
}
