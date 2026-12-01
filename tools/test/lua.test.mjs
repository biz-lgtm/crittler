// Führt die Lua-Tests (bestitem_test.lua) gegen die echte Addon-Datei BestItem.lua aus
// und prüft alle Lua-Dateien des Addons auf Syntaxfehler.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { LuaState } from '../lib/lua.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const DATA = path.join(ROOT, 'Crittler_BestItemData', 'BestItemDB.lua');

// Namensraum, wie ihn Core.lua bereitstellt (nur das, was BestItem.lua beim Laden braucht)
const NS = `{
	On = function() end, OnReady = function() end, Handle = function() end,
	IsSecret = function() return false end, cdb = {},
}`;

function addon() {
	const vm = new LuaState();
	vm.run(`__ns = ${NS}`);
	vm.loadAddonFile(fs.readFileSync(path.join(ROOT, 'BestItem.lua'), 'utf8'), 'BestItem.lua', 'Crittler', '__ns');
	return vm;
}

const vm = addon();
vm.run(`__tests = assert(load(${JSON.stringify(fs.readFileSync(path.join(HERE, 'bestitem_test.lua'), 'utf8'))}, "=bestitem_test.lua"))(__ns.BestItem)`);
const names = vm.eval('(function() local t = {} for k in pairs(__tests) do t[#t + 1] = k end table.sort(t) return t end)()');

for (const name of names) {
	test(name, () => {
		vm.run(`__tests[${JSON.stringify(name)}]()`);
	});
}

test('Syntax: alle Lua-Dateien des Addons lassen sich übersetzen', () => {
	const files = fs.readdirSync(ROOT).filter((f) => f.endsWith('.lua')).map((f) => path.join(ROOT, f));
	assert.ok(files.length > 10);
	const check = new LuaState();
	for (const f of files) {
		const code = fs.readFileSync(f, 'utf8');
		assert.equal(check.eval(`(select(2, load(${JSON.stringify(code)}, "=${path.basename(f)}")))`), null, path.basename(f));
	}
});

test('TOC: jede eingetragene Datei existiert, jede Lua-Datei ist eingetragen', () => {
	for (const [dir, toc] of [[ROOT, 'Crittler.toc'], [path.join(ROOT, 'Crittler_BestItemData'), 'Crittler_BestItemData.toc']]) {
		const text = fs.readFileSync(path.join(dir, toc), 'utf8');
		const listed = text.split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#'));
		for (const f of listed) assert.ok(fs.existsSync(path.join(dir, f)), `${toc}: ${f} fehlt`);
		for (const f of fs.readdirSync(dir).filter((n) => n.endsWith('.lua'))) assert.ok(listed.includes(f), `${toc}: ${f} nicht eingetragen`);
		assert.match(text, /^## Interface: 16001$/m);
		assert.match(text, /^## X-License: GPL-3\.0-only$/m);
	}
});

test('Datendatei: lädt und liefert für jede Klasse und Spezialisierung eine Rangliste', { skip: !fs.existsSync(DATA) }, () => {
	const real = addon();
	real.run(fs.readFileSync(DATA, 'utf8'), 'BestItemDB.lua');
	real.run('__ns.BestItem.SetData(CrittlerBestItemDB)');
	const report = real.eval(`(function()
		local B, db = __ns.BestItem, CrittlerBestItemDB
		local out = { classes = 0, runs = 0, rows = 0, bad = {} }
		for id in pairs(db.items) do
			if not B.Get(id) then out.bad[#out.bad + 1] = "item " .. id end
		end
		for id in pairs(db.src) do
			local list = B.Sources(id)
			if not list or #list == 0 then out.bad[#out.bad + 1] = "src " .. id end
			if not db.items[id] then out.bad[#out.bad + 1] = "src ohne item " .. id end
			for _, s in ipairs(list or {}) do
				if s.kind == "quest" and not B.Quest(s.quest) then out.bad[#out.bad + 1] = "quest " .. s.quest end
				if s.kind == "drop" and not db.npcs[s.npc] then out.bad[#out.bad + 1] = "npc " .. s.npc end
				if s.kind == "drop" and s.area > 0 and not db.areas[s.area] then out.bad[#out.bad + 1] = "area " .. s.area end
			end
		end
		for class, meta in pairs(db.classes) do
			out.classes = out.classes + 1
			for _, spec in ipairs(meta.specs) do
				for _, level in ipairs({ 1, 10, 25, 40, 60 }) do
					local w = B.WeightsFor(class, spec, level)
					if not w then out.bad[#out.bad + 1] = "gewichte " .. class .. " " .. spec end
					local res = B.Rank({ class = class, level = level, side = 1, raceBit = 1, dualWield = level >= 20 }, {}, { weights = w, ahead = 2 })
					out.runs = out.runs + 1
					if #res ~= #B.GROUPS then out.bad[#out.bad + 1] = "plätze " .. class end
					for _, g in ipairs(res) do
						if #g.rows > 3 then out.bad[#out.bad + 1] = "mehr als 3 " .. class .. " " .. g.key end
						for _, r in ipairs(g.rows) do
							out.rows = out.rows + 1
							if r.minLevel > level + 2 or #r.sources == 0 or not (r.total > 0) then
								out.bad[#out.bad + 1] = class .. " " .. spec .. " " .. level .. " " .. g.key .. " " .. r.id
							end
						end
					end
				end
			end
		end
		return out
	end)()`);
	assert.deepEqual(report.bad, {});
	assert.equal(report.classes, 9);
	assert.equal(report.runs, 9 * 3 * 5);
	assert.ok(report.rows > 1000, 'zu wenige Zeilen: ' + report.rows);
});

test('Texte: Deutsch und Englisch haben dieselben Schlüssel und Platzhalter', () => {
	const loc = new LuaState();
	loc.run('__ns = {}');
	loc.loadAddonFile(fs.readFileSync(path.join(ROOT, 'BestItemLocale.lua'), 'utf8'), 'BestItemLocale.lua', 'Crittler', '__ns');
	const { deDE, enUS } = loc.eval('__ns.BestItemLocales');
	const flat = (t, prefix = '') => Object.entries(t).flatMap(([k, v]) => (typeof v === 'object' ? flat(v, prefix + k + '.') : [[prefix + k, v]]));
	const de = new Map(flat(deDE));
	const en = new Map(flat(enUS));
	assert.deepEqual([...de.keys()].sort(), [...en.keys()].sort());
	const holes = (s) => (s.match(/%[-+.\d]*[sdf]/g) || []).join(' ');
	for (const [k, v] of de) assert.equal(holes(v), holes(en.get(k)), k);
	// jeder Platz, jede Spezialisierung und jeder Wert aus den Daten hat einen Namen
	const db = addon();
	for (const g of db.eval('(function() local t = {} for i, g in ipairs(__ns.BestItem.GROUPS) do t[i] = g.key end return t end)()')) {
		assert.ok(de.has('slot.' + g), 'Platz ' + g);
	}
	if (fs.existsSync(DATA)) {
		db.run(fs.readFileSync(DATA, 'utf8'), 'BestItemDB.lua');
		const names = db.eval(`(function()
			local out = { specs = {}, stats = CrittlerBestItemDB.stats }
			for _, c in pairs(CrittlerBestItemDB.classes) do for _, s in ipairs(c.specs) do out.specs[#out.specs + 1] = s end end
			return out
		end)()`);
		for (const s of names.specs) assert.ok(de.has('spec.' + s), 'Spezialisierung ' + s);
		for (const s of names.stats) assert.ok(de.has('stat.' + s), 'Wert ' + s);
	}
});
