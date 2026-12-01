// Probelauf des Fensters (BestItemUI.lua) gegen eine nachgebildete WoW-Umgebung (wow_mock.lua)
// mit der echten Datendatei. Findet Lua-Fehler im Ablauf; einen Test im Spiel ersetzt das nicht.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { LuaState } from '../lib/lua.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const DATA = path.join(ROOT, 'Crittler_BestItemData', 'BestItemDB.lua');
const skip = !fs.existsSync(DATA);

function game(setup = '') {
	const g = new LuaState();
	g.run(fs.readFileSync(path.join(HERE, 'wow_mock.lua'), 'utf8'), 'wow_mock.lua');
	g.run(fs.readFileSync(DATA, 'utf8'), 'BestItemDB.lua');
	g.run('MOCK.data = CrittlerBestItemDB; CrittlerBestItemDB = nil; ' + setup);
	for (const f of ['BestItemLocale.lua', 'BestItem.lua', 'BestItemUI.lua']) {
		g.loadAddonFile(fs.readFileSync(path.join(ROOT, f), 'utf8'), f, 'Crittler', 'MOCK.ns');
	}
	g.run('MOCK.ready()');
	return g;
}

// sichtbare Zeilen als "Name | Level | Quelle | rechts"
const ROWS = `(function()
	local t = {}
	for i, r in ipairs(CrittlerBestItemFrame.rows) do
		if r:IsShown() then
			t[#t + 1] = r.name:GetText() .. " | " .. r.level:GetText() .. " | " .. r.source:GetText() .. " | " .. r.right:GetText()
		end
	end
	return t
end)()`;

test('Fenster: öffnen, alle Knöpfe, Tooltips, Blättern, Gewichte', { skip }, () => {
	// Krieger Level 23 mit Einhandaxt 1927, Ring mit Zufallsverzauberung und zwei unbekannten Schmuckstücken
	const g = game(`MOCK.gear = { [16] = "item:1927::::::::23:::::", [11] = "item:11965:0:0:0:0:0:1234:0",
		[13] = "item:999999::::::::", [14] = "item:888888::::::::" }`);
	g.run('MOCK.ns:ToggleBestItem(); MOCK.Flush()');
	assert.equal(g.eval('CrittlerBestItemFrame:IsShown()'), true);
	assert.equal(g.eval('MOCK.loadCalls'), 1, 'Daten-Addon wird beim ersten Öffnen geladen');
	const rows = g.eval(ROWS);
	assert.match(rows[0], /Kopf/);
	assert.match(rows[1], /Gegenstand \d+|wird geladen/);
	assert.match(rows[1], /Quest: |ca\. |Rate unbekannt/);
	assert.match(rows[1], /neu/, 'leerer Platz');
	assert.match(g.eval('CrittlerBestItemFrame.subtitle:GetText()'), /Krieger · Waffen \(Standard.*Level 23/);
	assert.match(g.eval('CrittlerBestItemFrame.footer:GetText()'), /Polestar und forever-db, Stand \d{4}-\d\d-\d\d/);
	assert.ok(g.eval('MOCK.loads') > 0, 'fehlende Namen werden nachgeladen');

	// Angelegtes: Ring mit Werten vom Client, Schmuck ohne Datenbank-Eintrag
	const eq = g.eval(`(function()
		local res = MOCK.ns.BestItem.Compute()
		local out = {}
		for _, grp in ipairs(res.groups) do
			for _, rec in ipairs(grp.equipped) do
				out[#out + 1] = { key = grp.key, id = rec.id, live = rec.live or false, unknown = rec.unknown or false,
					sta = rec.stats.sta or 0, crit = rec.stats.crit or 0 }
			end
		end
		return out
	end)()`);
	const by = (id) => eq.find((e) => e.id === id);
	assert.deepEqual(by(11965), { key: 'finger', id: 11965, live: true, unknown: false, sta: 7, crit: 1 });
	assert.equal(by(999999).unknown, true, 'der Client meldet keine Werte');
	assert.equal(by(888888).live, true, 'nicht in der Datenbank, Werte vom Client');
	assert.equal(by(1927).key, 'mainhand');

	// durch die ganze Liste blättern, jede Zeile einmal überfahren und anklicken
	g.run(`local f = CrittlerBestItemFrame
		for _ = 1, 40 do
			for _, r in ipairs(f.rows) do
				if r:IsShown() then r.scripts.OnEnter(r) r.scripts.OnLeave(r) r.scripts.OnMouseUp(r) end
			end
			f.scripts.OnMouseWheel(f, -1)
		end
		MOCK.Flush()`);
	assert.ok(g.eval('#MOCK.chat') > 10, 'Shift-Klick fügt Links ein');
	assert.match(g.eval('CrittlerBestItemFrame.pos:GetText()'), /\d+ – \d+ \/ \d+/);

	// Spezialisierung durchschalten: Waffen, Furor, Schutz, wieder automatisch
	const spec = () => g.eval('{ MOCK.ns.cdb.bestItem.spec or "auto", CrittlerBestItemFrame.specBtn.text:GetText() }');
	const click = (b) => g.run(`local b = CrittlerBestItemFrame.${b} b.scripts.OnEnter(b) b.scripts.OnClick(b) b.scripts.OnLeave(b) MOCK.Flush()`);
	click('specBtn');
	assert.deepEqual(spec(), ['arms', 'Spez: Waffen']);
	click('specBtn');
	click('specBtn');
	assert.deepEqual(spec(), ['protection', 'Spez: Schutz']);
	assert.match(g.eval('CrittlerBestItemFrame.subtitle:GetText()'), /Schutz \(fest gewählt\)/);
	click('specBtn');
	assert.deepEqual(spec(), ['auto', 'Spez: automatisch']);

	// Level-Vorschau und Quellen
	click('aheadBtn');
	assert.equal(g.eval('MOCK.ns.cdb.bestItem.ahead'), 2);
	assert.equal(g.eval('CrittlerBestItemFrame.aheadBtn.text:GetText()'), 'Bis Level +2');
	for (const key of ['quest', 'dungeon', 'world', 'craft']) {
		click(`sourceBtns.${key}`);
		assert.equal(g.eval(`MOCK.ns.cdb.bestItem.${key}`), false);
	}
	assert.ok(g.eval(ROWS).some((r) => /Nichts Passendes/.test(r)), 'ohne Quellen bleibt nur das Angelegte');
	for (const key of ['quest', 'dungeon', 'world', 'craft']) click(`sourceBtns.${key}`);

	// Gewichte: eintragen (deutsches Komma), ungültig, leeren, zurücksetzen
	click('weightsBtn');
	assert.match(g.eval(ROWS)[0], /Stärke \|.*Standard 1/);
	assert.match(g.eval('CrittlerBestItemFrame.hint:GetText()'), /Gewichte für Krieger · Waffen/);
	const type = (text) => g.run(`local e = CrittlerBestItemFrame.rows[1].edit
		e:SetFocus() e:SetText(${JSON.stringify(text)}) e.scripts.OnEnterPressed(e) MOCK.Flush()`);
	const custom = () => g.eval('MOCK.ns.cdb.bestItem.weights["WARRIOR:arms"] and MOCK.ns.cdb.bestItem.weights["WARRIOR:arms"].str or "leer"');
	type('2,5');
	assert.equal(custom(), 2.5);
	assert.equal(g.eval('MOCK.ns.BestItem.Compute().weights.str'), 2.5, 'eigener Wert geht in die Bewertung ein');
	assert.equal(g.eval('CrittlerBestItemFrame.rows[1].edit:GetText()'), '2,5');
	type('quatsch');
	assert.equal(custom(), 2.5, 'ungültige Eingabe ändert nichts');
	type('');
	assert.equal(custom(), 'leer');
	type('3');
	click('resetBtn');
	assert.equal(custom(), 'leer');
	g.run('local f = CrittlerBestItemFrame for _ = 1, 10 do f.scripts.OnMouseWheel(f, -1) end');
	click('weightsBtn');
	assert.match(g.eval(ROWS)[0], /Kopf/);

	// schließen und wieder öffnen
	g.run('MOCK.ns:ToggleBestItem()');
	assert.equal(g.eval('CrittlerBestItemFrame:IsShown()'), false);
	g.run('MOCK.ns:ToggleBestItem(); MOCK.Flush()');
	assert.equal(g.eval('MOCK.loadCalls'), 1, 'Daten werden nur einmal geladen');
});

test('Fenster: im Kampf wird nichts geladen und nichts berechnet', { skip }, () => {
	const g = game('MOCK.combat = true');
	g.run('MOCK.ns:ToggleBestItem(); MOCK.Flush()');
	assert.equal(g.eval('MOCK.loadCalls or 0'), 0);
	assert.match(g.eval('CrittlerBestItemFrame.message:GetText()'), /Im Kampf wird nichts berechnet/);
	assert.deepEqual(g.eval(ROWS), {});
	// Kampf vorbei: die Liste kommt von selbst
	g.run('MOCK.combat = false; MOCK.Fire("PLAYER_REGEN_ENABLED"); MOCK.Flush()');
	assert.equal(g.eval('CrittlerBestItemFrame.message:GetText()'), '');
	assert.match(g.eval(ROWS)[0], /Kopf/);

	// Ausrüstung wechselt im Kampf: die alte Liste bleibt, neu gerechnet wird erst danach
	g.run('MOCK.combat = true; MOCK.gear[1] = "item:2::::::::"; MOCK.Fire("PLAYER_EQUIPMENT_CHANGED"); MOCK.Flush()');
	assert.match(g.eval(ROWS)[0], /Kopf.*leer/);
	g.run('MOCK.combat = false; MOCK.Fire("PLAYER_REGEN_ENABLED"); MOCK.Flush()');
	assert.doesNotMatch(g.eval(ROWS)[0], /leer/);
});

test('Fenster: fehlendes Daten-Addon, fremde Gilde, englischer Client', { skip }, () => {
	const missing = game('MOCK.loadable = false');
	missing.run('MOCK.ns:ToggleBestItem(); MOCK.Flush()');
	assert.match(missing.eval('CrittlerBestItemFrame.message:GetText()'), /Crittler_BestItemData/);
	missing.run(`local b = CrittlerBestItemFrame.specBtn b.scripts.OnClick(b)
		b = CrittlerBestItemFrame.weightsBtn b.scripts.OnClick(b) MOCK.Flush()`);

	const locked = game('MOCK.guild = false');
	locked.run('MOCK.ns:ToggleBestItem()');
	assert.equal(locked.eval('CrittlerBestItemFrame == nil'), true, 'ohne Gilde entsteht kein Fenster');
	assert.deepEqual(locked.eval('MOCK.ns.printed'), ['gesperrt']);

	const en = game('MOCK.locale = "enUS"; MOCK.class = "MAGE"; MOCK.level = 60');
	en.run('MOCK.ns:ToggleBestItem(); MOCK.Flush()');
	assert.match(en.eval(ROWS)[0], /Head/);
	assert.match(en.eval('CrittlerBestItemFrame.subtitle:GetText()'), /Frost \(default.*level 60/);
});
