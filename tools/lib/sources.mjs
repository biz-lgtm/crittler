// Parser für die Quelldateien (Polestar, forever-db) und die Regeln, nach denen daraus
// die Einträge der Datendatei werden. Alles hier ist reine Logik ohne Dateizugriff,
// damit es sich testen lässt.

// Ausrüstbare Inventartypen. Es fehlen absichtlich: 0 (nicht anlegbar), 4 Hemd, 18 Tasche,
// 19 Wappenrock, 24 Munition, 27 Köcher.
export const EQUIP_INV = new Set([1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 25, 26, 28]);

// Berufsname (Polestar) -> Fertigkeits-ID des Clients (SkillLine)
export const SKILL_LINE = {
	Alchemy: 171, Blacksmithing: 164, Enchanting: 333, Engineering: 202, Leatherworking: 165, Tailoring: 197,
	Jewelcrafting: 755, Mining: 186, Herbalism: 182, Skinning: 393, Cooking: 185, 'First Aid': 129, Fishing: 356,
};

// Völker-Bits (Bit = Volks-ID - 1): Mensch, Zwerg, Nachtelf, Gnom / Orc, Untoter, Tauren, Troll
const ALLIANCE_RACES = 1 + 4 + 8 + 64;
const HORDE_RACES = 2 + 16 + 32 + 128;

function unescapeLua(s) {
	return s.replace(/\\(.)/g, (_, c) => (c === 'n' ? '\n' : c));
}

export function luaString(s) {
	return '"' + String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';
}

// ---------------------------------------------------------------------------
// Polestar
// ---------------------------------------------------------------------------

// Eine Item-Zeile: "<inv> <ilvl> <req> <quality> <class> <subclass> [tokens]"
export function parseItem(s) {
	const m = /^(\d+) (\d+) (\d+) (\d+) (\d+) (\d+)(?: (.*))?$/.exec(s);
	if (!m) return null;
	const rec = {
		inv: +m[1], ilvl: +m[2], req: +m[3], quality: +m[4], class: +m[5], subclass: +m[6],
		allow: 0, unique: false, stats: {},
	};
	for (const tok of (m[7] || '').split(' ')) {
		const t = /^([A-Za-z]+)(-?[\d.]+)$/.exec(tok);
		if (!t) continue;
		const n = Number(t[2]);
		if (t[1] === 'cls') rec.allow = n;
		else if (t[1] === 'uniq') rec.unique = n === 1;
		else rec.stats[t[1]] = n;
	}
	return rec;
}

// Liest eine Polestar-Datendatei in Abschnitte: { sektion: Map(id -> string) }.
// Items.lua hat nur "items"; Forever.lua hat "items" (Overlay) und danach names, src, quests,
// npcs, zones sowie die Liste der Berufe.
export function parsePolestarFile(text) {
	const out = { items: new Map(), header: [], professions: [] };
	let section = null;
	for (const line of text.split(/\r?\n/)) {
		if (section === null && line.startsWith('--')) {
			out.header.push(line);
			continue;
		}
		if (/^DB\.Register\(/.test(line)) {
			section = 'items';
			continue;
		}
		const sec = /^(\w+) = \{$/.exec(line);
		if (sec) {
			section = sec[1];
			out[section] = out[section] || new Map();
			continue;
		}
		const prof = /^professions = \{(.*)\},?$/.exec(line);
		if (prof) {
			out.professions = [...prof[1].matchAll(/"([^"]*)"/g)].map((m) => m[1]);
			continue;
		}
		const entry = /^\[(\d+)\]="(.*)",?$/.exec(line);
		if (entry && section) out[section].set(+entry[1], unescapeLua(entry[2]));
	}
	return out;
}

// Polestar-Quellen: q<quest> | d<npc>x<pct*10>z<zone> | c<spell>p<profession>s<skill>
export function parsePolestarSources(s, professions = []) {
	const out = [];
	for (const tok of s.split(' ')) {
		let m;
		if ((m = /^q(\d+)$/.exec(tok))) out.push({ kind: 'quest', quest: +m[1] });
		else if ((m = /^d(\d+)x(\d+)z(\d+)$/.exec(tok))) out.push({ kind: 'drop', npc: +m[1], rate: +m[2] * 10, zone: +m[3] });
		else if ((m = /^c(\d+)p(\d+)s(\d+)$/.exec(tok))) {
			const line = SKILL_LINE[professions[+m[2] - 1]] || 0;
			out.push({ kind: 'craft', spell: +m[1], prof: line, skill: +m[3] });
		}
	}
	return out;
}

// Polestar-Quest "<level> <req> <side> <zone> <reqRace> <reqClass> <dungeon>|<choices>|<items>|<name>"
// -> "<level> <req> <side> <zone> <reqRace> <reqClass> <dungeon>|<name>" (Belohnungslisten braucht das Modul nicht)
export function compactQuest(s) {
	const parts = s.split('|');
	if (parts.length < 4 || !/^\d+ \d+ \d+ \d+ \d+ \d+ \d+$/.test(parts[0])) return null;
	return parts[0] + '|' + parts.slice(3).join('|');
}

// ---------------------------------------------------------------------------
// forever-db
// ---------------------------------------------------------------------------

// Liest einen Lua-Wert, wie forever-db ihn schreibt (Zahlen, Strings, nil, true/false, Tabellen).
// Tabellen werden zu Arrays; kommen Schlüssel vor ([k]=v, name=v), zu Objekten.
export function parseLuaValue(src) {
	let i = 0;
	const ws = () => {
		while (src[i] === ' ' || src[i] === '\t') i++;
	};
	function value() {
		ws();
		const c = src[i];
		if (c === '{') return table();
		if (c === '"' || c === "'") return string();
		const rest = src.slice(i);
		let m;
		if ((m = /^-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?|\.\d+)/.exec(rest))) {
			i += m[0].length;
			return Number(m[0]);
		}
		if ((m = /^(nil|true|false)\b/.exec(rest))) {
			i += m[0].length;
			return m[0] === 'nil' ? null : m[0] === 'true';
		}
		throw new Error('Lua-Wert nicht lesbar bei Position ' + i + ': ' + rest.slice(0, 30));
	}
	function string() {
		const q = src[i++];
		let s = '';
		while (i < src.length && src[i] !== q) {
			if (src[i] === '\\') {
				const n = src[i + 1];
				const dec = /^\d{1,3}/.exec(src.slice(i + 1));
				if (dec) {
					s += String.fromCharCode(+dec[0]);
					i += 1 + dec[0].length;
					continue;
				}
				s += n === 'n' ? '\n' : n === 't' ? '\t' : n;
				i += 2;
			} else s += src[i++];
		}
		i++;
		return s;
	}
	function table() {
		i++;
		const arr = [];
		let obj = null;
		for (;;) {
			ws();
			if (src[i] === '}') {
				i++;
				break;
			}
			let key = null;
			let m;
			if (src[i] === '[') {
				i++;
				key = value();
				ws();
				if (src[i] !== ']') throw new Error('] erwartet');
				i++;
				ws();
				if (src[i] !== '=') throw new Error('= erwartet');
				i++;
			} else if ((m = /^([A-Za-z_]\w*)\s*=(?!=)/.exec(src.slice(i))) && !/^(nil|true|false)$/.test(m[1])) {
				key = m[1];
				i += m[0].length;
			}
			const v = value();
			if (key === null) arr.push(v);
			else (obj = obj || {})[key] = v;
			ws();
			if (src[i] === ',' || src[i] === ';') i++;
		}
		if (!obj) return arr;
		arr.forEach((v, n) => {
			obj[n + 1] = v;
		});
		return obj;
	}
	return value();
}

// Liest aus einer forever-db-Datei nur die gewünschten Tabellen: { name: Map(key -> wert) }.
// Namen: "drop", "npc", ... oder für Übersetzungen "loc.deDE.npc".
export function parseForeverDbFile(text, wanted, out = {}) {
	let current = null;
	for (const line of text.split(/\r?\n/)) {
		if (line.startsWith(';(function()')) {
			let m = /local t = D\.loc\["(\w+)"\]\["(\w+)"\]/.exec(line);
			let name = m ? `loc.${m[1]}.${m[2]}` : null;
			if (!name && (m = /local t = D\.(\w+)\s*$/.exec(line))) name = m[1];
			current = name && wanted.includes(name) ? name : null;
			if (current) out[current] = out[current] || new Map();
			continue;
		}
		if (!current || !line.startsWith('t[')) continue;
		const m = /^t\[("?)([^"\]]+)\1\]=(.*)$/.exec(line);
		if (!m) continue;
		out[current].set(m[1] ? m[2] : Number(m[2]), parseLuaValue(m[3]));
	}
	return out;
}

// Instanz-Karten: Karten-ID -> { area, name }. Eine Karte gilt als Instanz, wenn eines ihrer obersten
// Gebiete (area: name, Karte, Elterngebiet, ...) so heißt wie ein Dungeon-Eingang in "dng" oder
// selbst einen Eingang hat. Ein Namenstreffer gewinnt (unter den Eingangs-IDs stehen auch
// Platzhalter-Gebiete). Die Kontinente (Karte 0 und 1) sind nie Instanzen.
export function instanceMaps(area, dng) {
	const names = new Set();
	for (const d of dng.values()) if (Array.isArray(d) && typeof d[0] === 'string') names.add(d[0]);
	const maps = new Map();
	for (const [id, a] of area) {
		const [name, map, parent] = a;
		if (parent !== 0 || map === 0 || map === 1) continue;
		const rank = (names.has(name) ? 2 : 0) + (dng.has(id) ? 1 : 0);
		if (rank === 0) continue;
		const have = maps.get(map);
		if (!have || rank > have.rank) maps.set(map, { area: id, name, rank });
	}
	return maps;
}

// Instanz-Gebiet, in dem ein NPC steht, oder 0 für die offene Welt. Zuerst zählt "ind"
// ("c<npc>" -> { Gebiet mit Dungeon-Eingang }), sonst die Karte seiner Spawns
// (spw: "c<npc>" -> { { karte, x, y, ... }, ... }).
export function npcInstance(npc, { ind, dng, spw, instances }) {
	const areas = ind && ind.get('c' + npc);
	if (Array.isArray(areas)) {
		for (const a of areas) if (dng.has(a)) return a;
	}
	for (const r of (spw && spw.get('c' + npc)) || []) {
		if (Array.isArray(r) && instances.has(r[0])) return instances.get(r[0]).area;
	}
	return 0;
}

// Wählt aus der flachen Drop-Liste eines Items (npc, chance pro 10000, npc, chance, ...; 0 = Rate
// unbekannt) die Quellen aus, die sich als Empfehlung eignen:
//   - nur NPCs mit Namen; NPCs, die den Gegenstand verkaufen, sind keine Drop-Quelle (skip)
//   - in Instanzen ab 0,5 %, in der offenen Welt ab 1 %
//   - unbekannte Rate nur in Instanzen oder wenn es höchstens drei Quellen gibt
//   - höchstens `limit`, beste Rate zuerst (bekannte Raten vor unbekannten)
// areaOf(npc) -> Instanz-Gebiet oder 0; levelOf(npc) -> Level oder 0
export function pickDrops(flat, { areaOf, levelOf = () => 0, skip = () => false, limit = 3 }) {
	const all = [];
	for (let i = 0; i + 1 < flat.length; i += 2) {
		const npc = flat[i];
		const rate = flat[i + 1];
		if (typeof npc !== 'number' || typeof rate !== 'number' || skip(npc)) continue;
		all.push({ kind: 'drop', npc, rate: Math.round(rate), map: areaOf(npc) || 0, level: levelOf(npc) || 0 });
	}
	const few = all.length <= 3;
	const kept = all.filter((d) => {
		if (d.rate === 0) return d.map > 0 || few;
		return d.rate >= (d.map > 0 ? 50 : 100);
	});
	kept.sort((a, b) => (b.rate || -1) - (a.rate || -1) || (b.map > 0) - (a.map > 0) || a.npc - b.npc);
	return kept.slice(0, limit);
}

// Seite einer Quest aus der Völkermaske: 1 Allianz, 2 Horde, 3 beide
export function sideOfRaces(mask) {
	if (!mask) return 3;
	const low = Number(BigInt(Math.trunc(mask)) & 0xffn);
	const a = (low & ALLIANCE_RACES) !== 0;
	const h = (low & HORDE_RACES) !== 0;
	if (a && !h) return 1;
	if (h && !a) return 2;
	return 3;
}

// Quest aus forever-db (quest: title, level, minLevel; qx: 1 Völker, 2 Klassen, 11 Zone oder Sortierung)
export function foreverDbQuest(quest, qx) {
	if (!Array.isArray(quest) || typeof quest[0] !== 'string') return null;
	const get = (n) => (qx ? (Array.isArray(qx) ? qx[n - 1] : qx[n]) : null) || 0;
	const races = get(1);
	const zone = get(11) > 0 ? get(11) : 0;
	return `${quest[1] || 0} ${quest[2] || 0} ${sideOfRaces(races)} ${zone} ${races} ${get(2)} 0|${quest[0]}`;
}

export function sourceToken(s) {
	if (s.kind === 'quest') return 'q' + s.quest;
	if (s.kind === 'drop') return `d${s.npc}r${s.rate}m${s.map || 0}l${s.level || 0}`;
	if (s.kind === 'craft') return `c${s.spell}p${s.prof}s${s.skill || 0}`;
	return '';
}

// ---------------------------------------------------------------------------
// Ausgabe
// ---------------------------------------------------------------------------

// JS-Wert -> Lua-Quelltext (Objekte mit Bezeichner- oder Zahlen-Schlüsseln, Arrays, Zahlen, Strings, Booleans)
export function toLua(v, indent = '') {
	if (v === null || v === undefined) return 'nil';
	if (typeof v === 'number') return String(Math.round(v * 10000) / 10000);
	if (typeof v === 'boolean') return String(v);
	if (typeof v === 'string') return luaString(v);
	if (Array.isArray(v)) return '{ ' + v.map((x) => toLua(x, indent)).join(', ') + (v.length ? ' ' : '') + '}';
	const keys = Object.keys(v).sort((a, b) => (/^\d+$/.test(a) && /^\d+$/.test(b) ? a - b : a < b ? -1 : a > b ? 1 : 0));
	const flat = keys.every((k) => typeof v[k] !== 'object' || v[k] === null || Array.isArray(v[k]));
	const key = (k) => (/^\d+$/.test(k) ? `[${k}]` : /^[A-Za-z_]\w*$/.test(k) ? k : `[${luaString(k)}]`);
	if (flat) return '{ ' + keys.map((k) => `${key(k)} = ${toLua(v[k], indent)}`).join(', ') + (keys.length ? ' ' : '') + '}';
	const inner = indent + '\t';
	return '{\n' + keys.map((k) => `${inner}${key(k)} = ${toLua(v[k], inner)},\n`).join('') + indent + '}';
}
