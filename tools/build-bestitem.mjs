#!/usr/bin/env node
// Baut die Datendatei für das Modul "Best Item":
//   Crittler_BestItemData/BestItemDB.lua
//
// Aufruf (im Ordner tools):
//   npm run build               baut aus den vorhandenen Quellen
//   npm run build -- --fetch    holt die Quellen vorher neu (git) und baut dann
//   npm run build -- --sources D:\pfad   anderer Quellen-Ordner (sonst ../../_quellen oder $CRITTLER_SOURCES)
//
// Quellen (liegen außerhalb des Addons):
//   <quellen>/polestar     https://github.com/fitzforge/polestar           (GPL-3.0-only)
//   <quellen>/forever-db   https://github.com/foreverfraddons/forever-db   (GPL-3.0, Teile CC BY-SA 4.0)
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { LuaState } from './lib/lua.mjs';
import {
	EQUIP_INV, compactQuest, foreverDbQuest, instanceMaps, luaString, npcInstance, parseForeverDbFile, parseItem,
	parsePolestarFile, parsePolestarSources, pickDrops, sourceToken, toLua,
} from './lib/sources.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = path.join(ROOT, 'Crittler_BestItemData');
const OUT_FILE = path.join(OUT_DIR, 'BestItemDB.lua');

const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const option = (name) => (args.includes(name) ? args[args.indexOf(name) + 1] : null);
const SOURCES = path.resolve(option('--sources') || process.env.CRITTLER_SOURCES || path.join(ROOT, '..', '_quellen'));
const POLESTAR = path.join(SOURCES, 'polestar');
const FOREVERDB = path.join(SOURCES, 'forever-db');

const POLESTAR_PATHS = ['addon/Polestar_ItemDB', 'addon/Polestar/Gear', 'docs/gear-weights.md'];

function git(cwd, ...a) {
	return execFileSync('git', a, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] }).trim();
}

function fetchSources() {
	fs.mkdirSync(SOURCES, { recursive: true });
	if (!fs.existsSync(path.join(POLESTAR, '.git'))) {
		console.log('Hole Polestar …');
		git(SOURCES, 'clone', '--depth', '1', '--filter=blob:none', '--sparse', 'https://github.com/fitzforge/polestar', 'polestar');
		git(POLESTAR, 'sparse-checkout', 'set', '--no-cone', '/LICENSE', '/THIRD_PARTY.md', ...POLESTAR_PATHS.map((p) => '/' + p));
	} else {
		console.log('Aktualisiere Polestar …');
		git(POLESTAR, 'pull', '--ff-only', '--depth', '1');
	}
	if (!fs.existsSync(path.join(FOREVERDB, '.git'))) {
		console.log('Hole forever-db …');
		git(SOURCES, 'clone', '--depth', '1', 'https://github.com/foreverfraddons/forever-db', 'forever-db');
	} else {
		console.log('Aktualisiere forever-db …');
		git(FOREVERDB, 'pull', '--ff-only', '--depth', '1');
	}
}

function read(file) {
	if (!fs.existsSync(file)) {
		console.error(`Quelle fehlt: ${file}\nMit "npm run build -- --fetch" werden die Quellen geholt.`);
		process.exit(1);
	}
	return fs.readFileSync(file, 'utf8');
}

function commit(dir) {
	try {
		return git(dir, 'log', '-1', '--format=%h %cs');
	} catch {
		return 'unbekannt';
	}
}

// ---------------------------------------------------------------------------
// 1. Polestar: Items, Forever-Werte, Quest-Quellen
// ---------------------------------------------------------------------------
function loadPolestar() {
	const era = parsePolestarFile(read(path.join(POLESTAR, 'addon/Polestar_ItemDB/Items.lua')));
	const forever = parsePolestarFile(read(path.join(POLESTAR, 'addon/Polestar_ItemDB/Forever.lua')));
	const items = new Map(era.items);
	for (const [id, s] of forever.items) items.set(id, s); // Forever-Werte gehen vor
	const build = (re, lines) => (lines.join('\n').match(re) || [])[1] || 'unbekannt';
	return {
		items, forever,
		eraBuild: build(/build ([\d.]+)\)/, era.header),
		foreverBuild: build(/item tables \(([\d.]+)\)/, forever.header),
	};
}

// ---------------------------------------------------------------------------
// 2. Polestar: Gewichte (Lua-Tabellen, werden in einer Lua-VM ausgelesen)
// ---------------------------------------------------------------------------
function loadWeights() {
	const vm = new LuaState();
	vm.run('__ns = { Gear = {} }');
	for (const f of ['Weights.lua', 'SpecData.lua']) {
		vm.loadAddonFile(read(path.join(POLESTAR, 'addon/Polestar/Gear', f)), f, 'Polestar', '__ns');
	}
	const g = vm.eval(`(function()
		local G = __ns.Gear
		local bands, prof, share, perCrit = {}, {}, {}, {}
		for class, specs in pairs(G.WEIGHT_BANDS or {}) do
			bands[class] = {}
			for spec, list in pairs(specs) do
				bands[class][spec] = {}
				for i, b in ipairs(list) do bands[class][spec][i] = { upTo = b.upTo, source = b.source, weights = b.weights } end
			end
		end
		for class, p in pairs(G.PROFICIENCY) do
			local weapons = {}
			for sub in pairs(p.weapons) do weapons[#weapons + 1] = sub end
			table.sort(weapons)
			prof[class] = { armor = p.armor, armorAt40 = p.armorAt40, shield = p.shield, relic = p.relic,
				dualWield = p.dualWield, weapons = weapons }
		end
		for level = 1, 60 do share[level] = math.floor(G.ArmorShare(level) * 10000 + 0.5) / 10000 end
		for class in pairs(G.CLASSES) do perCrit[class] = G.IntPerSpellCrit(class, 60) end
		return { stats = G.STAT_KEYS, classes = G.CLASSES, weights = G.WEIGHTS, bands = bands, prof = prof,
			armorShare = share, intPerSpellCrit = perCrit, healthPerSta = G.HEALTH_PER_STA, manaPerInt = G.MANA_PER_INT }
	end)()`);
	const classes = {};
	for (const [name, c] of Object.entries(g.classes)) {
		classes[name] = { bit: c.bit, default: c.default, specs: c.specs.map((s) => s.key) };
	}
	return { ...g, classes };
}

// ---------------------------------------------------------------------------
// 3. forever-db: Drops, NPCs, Instanzen, weitere Quest-Belohnungen
// ---------------------------------------------------------------------------
function loadForeverDb() {
	const wanted = ['npc', 'quest', 'drop', 'vend', 'rew', 'spw', 'qx', 'dng', 'ind', 'area', 'nyi'];
	const db = {};
	const dir = path.join(FOREVERDB, 'ForeverDB');
	for (const f of fs.readdirSync(dir).filter((n) => /^ForeverDB(_\d+)?\.lua$/.test(n)).sort()) {
		parseForeverDbFile(read(path.join(dir, f)), wanted, db);
	}
	const locDir = path.join(FOREVERDB, 'ForeverDB_Locales');
	if (fs.existsSync(locDir)) {
		for (const f of fs.readdirSync(locDir).filter((n) => n.endsWith('.lua')).sort()) {
			const text = fs.readFileSync(path.join(locDir, f), 'utf8');
			if (text.includes('["deDE"]["npc"]')) parseForeverDbFile(text, ['loc.deDE.npc'], db);
		}
	}
	for (const name of ['npc', 'drop', 'spw', 'dng', 'area']) {
		if (!db[name] || db[name].size === 0) {
			console.error(`forever-db: Tabelle "${name}" nicht gefunden. Hat sich das Format geändert?`);
			process.exit(1);
		}
	}
	const meta = /D\.meta = \{build="([^"]+)"/.exec(read(path.join(dir, 'ForeverDB.lua')));
	db.build = meta ? meta[1] : 'unbekannt';
	return db;
}

// ---------------------------------------------------------------------------
// Zusammenführen
// ---------------------------------------------------------------------------
function build() {
	if (flag('--fetch')) fetchSources();
	const pole = loadPolestar();
	const weights = loadWeights();
	const fdb = loadForeverDb();
	const stats = { items: 0, withSource: 0, quest: 0, questFdb: 0, dungeon: 0, world: 0, craft: 0, skippedInv: 0, vendorSkipped: 0 };

	// Items: nur ausrüstbare
	const items = new Map();
	for (const [id, s] of pole.items) {
		const rec = parseItem(s);
		if (!rec) continue;
		if (!EQUIP_INV.has(rec.inv)) {
			stats.skippedInv++;
			continue;
		}
		items.set(id, s);
	}
	stats.items = items.size;

	const instances = instanceMaps(fdb.area, fdb.dng);
	const nyi = fdb.nyi || new Map();
	const src = new Map(); // id -> [quelle]
	const quests = new Map();
	const npcs = new Set();
	const zones = new Map();
	const usedMaps = new Set();
	const add = (id, s) => {
		if (!src.has(id)) src.set(id, []);
		src.get(id).push(s);
	};

	// a) Polestar: Quests, dazu die wenigen Drops und Rezepte
	const pSrc = pole.forever.src || new Map();
	const pQuests = pole.forever.quests || new Map();
	const polestarDrops = new Map();
	for (const [id, s] of pSrc) {
		if (!items.has(id)) continue;
		for (const one of parsePolestarSources(s, pole.forever.professions)) {
			if (one.kind === 'quest') {
				const q = pQuests.get(one.quest) && compactQuest(pQuests.get(one.quest));
				if (!q) continue;
				quests.set(one.quest, q);
				add(id, one);
			} else if (one.kind === 'craft') {
				if (one.prof) add(id, one);
			} else if (one.kind === 'drop' && one.npc > 0) {
				if (!polestarDrops.has(id)) polestarDrops.set(id, []);
				polestarDrops.get(id).push(one);
			}
		}
	}

	// b) forever-db: Quest-Belohnungen, die Polestar nicht kennt
	for (const [id, list] of fdb.rew || new Map()) {
		if (!items.has(id) || !Array.isArray(list) || nyi.has('i' + id)) continue;
		const known = new Set((src.get(id) || []).filter((s) => s.kind === 'quest').map((s) => s.quest));
		for (const qid of list) {
			if (typeof qid !== 'number' || known.has(qid) || nyi.has('q' + qid)) continue;
			const q = quests.get(qid) || (pQuests.get(qid) && compactQuest(pQuests.get(qid)))
				|| foreverDbQuest(fdb.quest && fdb.quest.get(qid), fdb.qx && fdb.qx.get(qid));
			if (!q) continue;
			if (!quests.has(qid)) stats.questFdb++;
			quests.set(qid, q);
			add(id, { kind: 'quest', quest: qid });
		}
	}

	// c) forever-db: Drops
	const hasName = (npc) => fdb.npc.has(npc) && typeof fdb.npc.get(npc)[0] === 'string';
	const areaNames = new Map(); // Instanz-Gebiet -> englischer Name
	const where = { ind: fdb.ind, dng: fdb.dng, spw: fdb.spw, instances };
	const mapOf = (npc) => {
		const a = npcInstance(npc, where);
		if (a && !areaNames.has(a)) areaNames.set(a, (fdb.dng.get(a) || fdb.area.get(a))[0]);
		return a;
	};
	const levelOf = (npc) => (fdb.npc.has(npc) && typeof fdb.npc.get(npc)[2] === 'number' ? fdb.npc.get(npc)[2] : 0);
	for (const [id, flat] of fdb.drop) {
		if (!items.has(id) || !Array.isArray(flat) || nyi.has('i' + id)) continue;
		// Händler stehen in forever-db teils auch als "Drop ohne Rate": das sind keine Drops
		const vendors = new Set((fdb.vend && Array.isArray(fdb.vend.get(id)) && fdb.vend.get(id)) || []);
		const skip = (npc) => !hasName(npc) || vendors.has(npc);
		stats.vendorSkipped += flat.filter((v, i) => i % 2 === 0 && vendors.has(v)).length;
		for (const d of pickDrops(flat, { areaOf: mapOf, levelOf, skip })) add(id, d);
	}
	// Polestars eigene Drop-Angaben nur dort, wo forever-db zu dem Item gar keinen Drop hat
	for (const [id, list] of polestarDrops) {
		if ((src.get(id) || []).some((s) => s.kind === 'drop')) continue;
		for (const d of list) {
			if (!hasName(d.npc)) continue;
			add(id, { kind: 'drop', npc: d.npc, rate: d.rate, map: mapOf(d.npc), level: levelOf(d.npc) });
		}
	}

	for (const [, list] of src) {
		for (const s of list) {
			if (s.kind === 'quest') stats.quest++;
			else if (s.kind === 'craft') stats.craft++;
			else if (s.kind === 'drop') {
				npcs.add(s.npc);
				if (s.map > 0) {
					usedMaps.add(s.map);
					stats.dungeon++;
				} else stats.world++;
			}
		}
	}
	stats.withSource = src.size;

	// Zonennamen (englisch, nur als Ausweichtext; im Spiel kommt der Name vom Client)
	const pZones = pole.forever.zones || new Map();
	for (const q of quests.values()) {
		const zone = +q.split(' ')[3];
		if (!zone || zones.has(zone)) continue;
		const name = pZones.get(zone) || (fdb.area.get(zone) && fdb.area.get(zone)[0]);
		if (name) zones.set(zone, name);
	}

	// -----------------------------------------------------------------------
	// Schreiben
	// -----------------------------------------------------------------------
	const today = new Date().toISOString().slice(0, 10);
	const byId = (m) => [...m.keys()].sort((a, b) => a - b);
	const out = [];
	out.push(
		'-- Generated by tools/build-bestitem.mjs. Do not edit: rebuild with "npm run build" in tools/ (see LIESMICH.md).',
		`-- Generated ${today} for WoW Forever, client build ${pole.foreverBuild} (TOC interface 16001).`,
		'-- Sources:',
		`--   Polestar (https://github.com/fitzforge/polestar, GPL-3.0-only), commit ${commit(POLESTAR)}:`,
		`--     item stats (Classic Era client tables ${pole.eraBuild}, overlaid with the Forever client tables ${pole.foreverBuild}),`,
		'--     quest rewards, the few drop and crafting sources it has, and the stat weights per class, spec and level band',
		'--     (Polestar\'s own, blended with wowsims simulations, MIT).',
		`--   forever-db (https://github.com/foreverfraddons/forever-db, GPL-3.0), commit ${commit(FOREVERDB)}, data build ${fdb.build}:`,
		'--     drops per item with drop chances, NPC names, instance maps and further quest rewards. Its Forever drop counts come',
		'--     from Drop Tables (CC BY-SA 4.0, credit: Drop Tables contributors, https://github.com/valcheffnet/DropTables).',
		'-- Game data (c) Blizzard Entertainment, used as facts. Licence of this file: GPL-3.0-only. See THIRD_PARTY.md.',
		'--',
		'--   items   "<inventoryType> <itemLevel> <requiredLevel> <quality> <classID> <subclassID> [<stat><n> ...]',
		'--            [dmin<n> dmax<n> speed<ms>] [cls<classMask>] [uniq1]"; mpr = mp5, hpr = hp5',
		'--   src     q<quest> | d<npc>r<chance per 10000, 0 = unknown>m<instance area ID, 0 = open world>l<NPC level, 0 = unknown>',
		'--           | c<spell>p<skill line>s<skill>',
		'--   quests  "<level> <minLevel> <side 1 A, 2 H, 3 both> <zone> <raceMask> <classMask> <dungeon>|<name>"',
		'--   areas   English name per instance area ID (fallback; in game the client gives the localized name)',
		'',
		'CrittlerBestItemDB = {',
		`meta = ${toLua({
			schema: 1, generated: today, client: pole.foreverBuild, polestar: commit(POLESTAR),
			foreverdb: `${commit(FOREVERDB)} (${fdb.build})`, items: stats.items, withSource: stats.withSource,
			quest: stats.quest, dungeon: stats.dungeon, world: stats.world, craft: stats.craft,
		})},`,
	);
	const section = (name, ids, value) => {
		out.push(`${name} = {`);
		for (const id of ids) out.push(`[${id}]=${luaString(value(id))},`);
		out.push('},');
	};
	section('items', byId(items), (id) => items.get(id));
	section('src', byId(src), (id) => src.get(id).map(sourceToken).join(' '));
	section('quests', byId(quests), (id) => quests.get(id));
	const npcIds = [...npcs].sort((a, b) => a - b);
	section('npcs', npcIds, (id) => fdb.npc.get(id)[0]);
	const de = fdb['loc.deDE.npc'] || new Map();
	const name = (v) => (Array.isArray(v) ? v[0] : v);
	const deIds = npcIds.filter((id) => typeof name(de.get(id)) === 'string' && name(de.get(id)) !== fdb.npc.get(id)[0]);
	section('npcsDE', deIds, (id) => name(de.get(id)));
	section('areas', [...usedMaps].sort((a, b) => a - b), (a) => areaNames.get(a));
	section('zones', byId(zones), (id) => zones.get(id));
	for (const key of ['stats', 'classes', 'weights', 'bands', 'prof', 'armorShare', 'intPerSpellCrit', 'healthPerSta', 'manaPerInt']) {
		out.push(`${key} = ${toLua(weights[key])},`);
	}
	out.push('}', '');

	fs.mkdirSync(OUT_DIR, { recursive: true });
	fs.writeFileSync(OUT_FILE, out.join('\n'), 'utf8');

	// Lizenztexte der Quellen neben die Daten legen
	const copies = [
		[path.join(POLESTAR, 'addon/Polestar_ItemDB/LICENSE-DATA.txt'), 'LICENSE-Polestar-ItemDB.txt'],
		[path.join(POLESTAR, 'addon/Polestar/Gear/LICENSE-DATA.txt'), 'LICENSE-Polestar-Gear.txt'],
		[path.join(FOREVERDB, 'LICENSE-DATA.txt'), 'LICENSE-forever-db.txt'],
		[path.join(FOREVERDB, 'ForeverDB/LICENSE-GPL.txt'), 'LICENSE-GPL.txt'],
		[path.join(FOREVERDB, 'ForeverDB/LICENSE-DropTables.txt'), 'LICENSE-DropTables.txt'],
		[path.join(FOREVERDB, 'ForeverDB/LICENSE-pfQuest.txt'), 'LICENSE-pfQuest.txt'],
		[path.join(FOREVERDB, 'ForeverDB/LICENSE-AllTheThings.txt'), 'LICENSE-AllTheThings.txt'],
	];
	for (const [from, to] of copies) {
		if (fs.existsSync(from)) fs.copyFileSync(from, path.join(OUT_DIR, to));
		else console.warn('Lizenztext nicht gefunden: ' + from);
	}

	const kb = Math.round(fs.statSync(OUT_FILE).size / 1024);
	console.log(`Geschrieben: ${path.relative(ROOT, OUT_FILE)} (${kb} KB)`);
	console.log(`  Items (ausrüstbar):        ${stats.items}`);
	console.log(`  davon mit Quelle:          ${stats.withSource}`);
	console.log(`  Quest-Quellen:             ${stats.quest} (${stats.questFdb} Quests nur aus forever-db)`);
	console.log(`  Dungeon-/Raid-Drops:       ${stats.dungeon} in ${usedMaps.size} Instanzen`);
	console.log(`  Drops in der offenen Welt: ${stats.world}`);
	console.log(`  Rezepte:                   ${stats.craft}`);
	console.log(`  Händler aussortiert:       ${stats.vendorSkipped} (stehen in forever-db als Drop ohne Rate)`);
	console.log(`  NPC-Namen:                 ${npcIds.length} (${deIds.length} mit deutschem Namen)`);
}

build();
