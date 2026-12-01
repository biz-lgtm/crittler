// Tests für die Parser und Regeln des Build-Scripts (lib/sources.mjs)
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
	compactQuest, foreverDbQuest, instanceMaps, luaString, npcInstance, parseForeverDbFile, parseItem, parseLuaValue,
	parsePolestarFile, parsePolestarSources, pickDrops, sideOfRaces, sourceToken, toLua,
} from '../lib/sources.mjs';

test('parseItem: Kopffelder, Werte, Klassenmaske, einzigartig', () => {
	const r = parseItem('17 40 35 4 2 10 int20 hit1.5 dmin88 dmax133 speed3700 cls16 uniq1');
	assert.deepEqual(r, {
		inv: 17, ilvl: 40, req: 35, quality: 4, class: 2, subclass: 10, allow: 16, unique: true,
		stats: { int: 20, hit: 1.5, dmin: 88, dmax: 133, speed: 3700 },
	});
	assert.equal(parseItem('6 1 1 1 4 0').inv, 6);
	assert.equal(parseItem('kaputt'), null);
});

test('parsePolestarFile: Abschnitte, Overlay, Berufe, Maskierung', () => {
	const f = parsePolestarFile([
		'-- Generated from tables (wago.tools build 1.15.9.70576)',
		'DB.Register(nil, {',
		'[40]="8 1 0 1 4 1 armor2",',
		'})',
		'DB.RegisterLeveling({ source = "Codex" }, {',
		'professions = { "Alchemy", "Blacksmithing" },',
		'names = {',
		'[40]="Say \\"hi\\"",',
		'},',
		'src = {',
		'[40]="q6 c16655p2s265",',
		'},',
		'quests = {',
		'[6]="5 2 1 12 77 0 0|60,3070||Bounty",',
		'},',
		'})',
	].join('\n'));
	assert.equal(f.items.get(40), '8 1 0 1 4 1 armor2');
	assert.equal(f.names.get(40), 'Say "hi"');
	assert.equal(f.src.get(40), 'q6 c16655p2s265');
	assert.deepEqual(f.professions, ['Alchemy', 'Blacksmithing']);
	assert.equal(f.header.length, 1);
});

test('parsePolestarSources: Quest, Drop (Prozent mal 10), Rezept mit Fertigkeits-ID', () => {
	assert.deepEqual(parsePolestarSources('q98 d10819x200z139 c16655p2s265 d0x5z1', ['Alchemy', 'Blacksmithing']), [
		{ kind: 'quest', quest: 98 },
		{ kind: 'drop', npc: 10819, rate: 2000, zone: 139 },
		{ kind: 'craft', spell: 16655, prof: 164, skill: 265 },
		{ kind: 'drop', npc: 0, rate: 50, zone: 1 },
	]);
});

test('compactQuest: lässt die Belohnungslisten weg, behält Namen mit Trennzeichen', () => {
	assert.equal(compactQuest('5 2 1 12 4294967373 0 0|60,3070,6076||Bounty on Garrick Padfoot'), '5 2 1 12 4294967373 0 0|Bounty on Garrick Padfoot');
	assert.equal(compactQuest('5 2 1 12 0 0 1|||A|B'), '5 2 1 12 0 0 1|A|B');
	assert.equal(compactQuest('kaputt'), null);
});

test('parseLuaValue: Zahlen, Strings, nil, verschachtelte Tabellen, Schlüssel', () => {
	assert.deepEqual(parseLuaValue('{5623,2}'), [5623, 2]);
	assert.deepEqual(parseLuaValue('{"Edwin VanCleef","Defias Kingpin",21,21,0}'), ['Edwin VanCleef', 'Defias Kingpin', 21, 21, 0]);
	assert.deepEqual(parseLuaValue('{"Flesh Eater",nil,24,25,0}'), ['Flesh Eater', null, 24, 25, 0]);
	assert.deepEqual(parseLuaValue('{{36,-87.5,-820}}'), [[36, -87.5, -820]]);
	assert.deepEqual(parseLuaValue('{"The \\"Mine\\"",40,{1436,425,717}}'), ['The "Mine"', 40, [1436, 425, 717]]);
	assert.deepEqual(parseLuaValue('{at={{1435,639,206}},gap=nil,n=1}'), { at: [[1435, 639, 206]], gap: null, n: 1 });
	assert.deepEqual(parseLuaValue('{[2509]={p=373,u=false},[3]=true}'), { 2509: { p: 373, u: false }, 3: true });
	assert.equal(parseLuaValue('38'), 38);
	assert.throws(() => parseLuaValue('{foo(1)}'));
});

test('parseForeverDbFile: nur gewünschte Tabellen, Zahlen- und Text-Schlüssel, Übersetzungen', () => {
	const db = parseForeverDbFile([
		'D.npc = D.npc or {}',
		';(function() local t = D.npc',
		't[639]={"Edwin VanCleef","Defias Kingpin",21,21,0}',
		'end)()',
		'D.obj = D.obj or {}',
		';(function() local t = D.obj',
		't[1]={"Kiste"}',
		'end)()',
		';(function() local t = D.spw',
		't["c639"]={{36,-87,-820}}',
		'end)()',
		';(function() if not W["deDE"] then return end local t = D.loc["deDE"]["npc"]',
		't[639]="Edwin van Cleef"',
		'end)()',
		';(function() if not W["frFR"] then return end local t = D.loc["frFR"]["npc"]',
		't[639]="Edwin VanCleef (fr)"',
		'end)()',
	].join('\n'), ['npc', 'spw', 'loc.deDE.npc']);
	assert.deepEqual(db.npc.get(639), ['Edwin VanCleef', 'Defias Kingpin', 21, 21, 0]);
	assert.deepEqual(db.spw.get('c639'), [[36, -87, -820]]);
	assert.equal(db['loc.deDE.npc'].get(639), 'Edwin van Cleef');
	assert.equal(db.obj, undefined);
	assert.equal(db['loc.frFR.npc'], undefined);
});

const area = new Map([
	[12, ['Elwynn Forest', 0, 0]],
	[206, ['Westfall', 36, 0]], // Platzhalter-Gebiet auf der Karte der Todesminen
	[1581, ['The Deadmines', 36, 0]],
	[1582, ['Ironclad Cove', 36, 1581]],
	[1417, ['Sunken Temple', 109, 0]],
	[17803, ['Blackrock Depths', 230, 0]],
	[5000, ['Irgendwo', 451, 0]],
]);
const dng = new Map([
	[206, ['Utgarde Keep', 495]],
	[1581, ['The Deadmines', 40]],
	[1417, ["The Temple of Atal'Hakkar", 8]],
	[1584, ['Blackrock Depths', 51]],
	[2159, ["Onyxia's Lair", 15]],
]);

test('instanceMaps: Namenstreffer gewinnt, sonst die Eingangs-ID, Kontinente nie', () => {
	const maps = instanceMaps(area, dng);
	assert.equal(maps.get(36).area, 1581, 'nicht das Platzhalter-Gebiet 206');
	assert.equal(maps.get(109).area, 1417, 'anderer Name, aber eigener Eingang');
	assert.equal(maps.get(230).area, 17803, 'nur der Name passt');
	assert.equal(maps.has(0), false);
	assert.equal(maps.has(451), false, 'Karte ohne Dungeon-Eingang');
});

test('npcInstance: "ind" zuerst, dann die Spawn-Karte, sonst offene Welt', () => {
	const where = {
		instances: instanceMaps(area, dng), dng,
		ind: new Map([['c10184', [2159]], ['c7', [999]]]),
		spw: new Map([['c639', [[36, -87, -820]]], ['c6', [[0, 1, 2]]], ['c7', [[0, 1, 2], [230, 5, 5]]], ['c10184', [[249, -5, -217]]]]),
	};
	assert.equal(npcInstance(639, where), 1581);
	assert.equal(npcInstance(10184, where), 2159, 'Onyxia: Karte ohne Gebiet, aber in "ind"');
	assert.equal(npcInstance(7, where), 17803, 'unbekanntes ind-Gebiet, eine der Spawn-Karten ist eine Instanz');
	assert.equal(npcInstance(6, where), 0);
	assert.equal(npcInstance(4711, where), 0, 'kein Spawn bekannt');
});

test('pickDrops: Schwellen, unbekannte Raten, Reihenfolge, Obergrenze, Händler', () => {
	const inst = new Set([1, 2, 5]);
	const areaOf = (npc) => (inst.has(npc) ? 36 : 0);
	const o = { areaOf };
	const npcs = (list) => list.map((d) => d.npc);
	// Instanz ab 0,5 %, offene Welt ab 1 %
	assert.deepEqual(pickDrops([1, 50, 2, 49, 10, 100, 11, 99], { areaOf, levelOf: (n) => n * 2 }), [
		{ kind: 'drop', npc: 10, rate: 100, map: 0, level: 20 },
		{ kind: 'drop', npc: 1, rate: 50, map: 36, level: 2 },
	]);
	// unbekannte Rate: in der Instanz ja, in der offenen Welt nur bei wenigen Quellen
	assert.deepEqual(npcs(pickDrops([10, 0, 11, 0, 12, 0, 13, 0, 5, 0], o)), [5]);
	assert.equal(pickDrops([10, 0, 11, 0], o).length, 2);
	// bekannte Raten vor unbekannten, höchstens drei
	assert.deepEqual(npcs(pickDrops([10, 200, 1, 0, 11, 900, 12, 400, 13, 300], o)), [11, 12, 13]);
	assert.deepEqual(npcs(pickDrops([10, 200, 1, 0], o)), [10, 1]);
	assert.deepEqual(npcs(pickDrops([10, 200, 11, 900, 12, 400], { areaOf, limit: 1 })), [11]);
	// übersprungene NPCs (ohne Namen, Händler) und kaputte Paare fallen weg
	assert.deepEqual(npcs(pickDrops([10, 500, 11, 500, 12], { areaOf, skip: (n) => n === 10 })), [11]);
	assert.deepEqual(pickDrops([10, 0], { areaOf, skip: () => true }), [], 'Händler als "Drop ohne Rate"');
	// seltene Welt-Drops sind keine Empfehlung
	assert.deepEqual(pickDrops([10, 2, 11, 3, 12, 1, 13, 4], o), []);
});

test('sideOfRaces und foreverDbQuest', () => {
	assert.equal(sideOfRaces(0), 3);
	assert.equal(sideOfRaces(77), 1);
	assert.equal(sideOfRaces(178), 2);
	assert.equal(sideOfRaces(4294967373), 1, 'hohe Bits stören nicht');
	assert.equal(sideOfRaces(255), 3);
	assert.equal(foreverDbQuest(['Westfall Stew', 10, 9], [77, 0, null, null, null, null, null, null, null, null, 40]), '10 9 1 40 77 0 0|Westfall Stew');
	assert.equal(foreverDbQuest(['Ohne Details', 10, 9], undefined), '10 9 3 0 0 0 0|Ohne Details');
	assert.equal(foreverDbQuest(['Sortierung', 5, 1], { 1: 178, 2: 8, 11: -61 }), '5 1 2 0 178 8 0|Sortierung');
	assert.equal(foreverDbQuest(undefined, undefined), null);
});

test('sourceToken, luaString, toLua', () => {
	assert.equal(sourceToken({ kind: 'quest', quest: 6 }), 'q6');
	assert.equal(sourceToken({ kind: 'drop', npc: 639, rate: 2000, map: 1581, level: 21 }), 'd639r2000m1581l21');
	assert.equal(sourceToken({ kind: 'drop', npc: 5, rate: 0 }), 'd5r0m0l0');
	assert.equal(sourceToken({ kind: 'craft', spell: 16655, prof: 164, skill: 265 }), 'c16655p164s265');
	assert.equal(luaString('a "b" \\ c'), '"a \\"b\\" \\\\ c"');
	assert.equal(toLua({ bit: 1, default: 'arms', specs: ['arms', 'fury'] }), '{ bit = 1, default = "arms", specs = { "arms", "fury" } }');
	assert.equal(toLua({ a: { 1: true, x: 0.12345678 } }), '{\n\ta = { [1] = true, x = 0.1235 },\n}');
});
