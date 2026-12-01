-- Best Item: bestes Ausrüstungsteil pro Platz für Klasse, Spezialisierung und Level.
-- Diese Datei enthält die Logik (Daten lesen, filtern, bewerten, vergleichen); das Fenster
-- steht in BestItemUI.lua, die Texte in BestItemLocale.lua.
--
-- Die Daten liegen im eigenen Addon Crittler_BestItemData (wird bei Bedarf geladen, nie im
-- Kampf) und werden mit tools/build-bestitem.mjs erzeugt. Das Format der Einträge, der Parser,
-- die Gewichte und die Bewertungsregeln stammen aus Polestar
-- (https://github.com/fitzforge/polestar, GPL-3.0-only; addon/Polestar/Gear/ItemDB.lua,
-- Gear.lua, Weights.lua) und sind hier für Crittler angepasst. Siehe THIRD_PARTY.md.
--
--   B.Get(id)                 -> { id, inv, ilvl, req, quality, class, subclass, allow, unique, stats } | nil
--   B.Sources(id)             -> { { kind = "quest", quest } | { kind = "drop", npc, rate, area, level }
--                                  | { kind = "craft", spell, prof, skill }, ... } | nil
--   B.Quest(id)               -> { level, req, side, zone, reqRace, reqClass, dungeon, name } | nil
--   B.WeightsFor(class, spec, level, custom) -> Gewichte
--   B.Score(rec, w, asOffhand)               -> Punkte
--   B.Rank(player, equipped, opts)           -> Liste der Plätze mit den besten Gegenständen
local ADDON, ns = ...

local B = {}
ns.BestItem = B

local DATA_ADDON = "Crittler_BestItemData"

local floor, max, min = math.floor, math.max, math.min
local tinsert, sort = table.insert, table.sort
local pairs, ipairs, tonumber, type = pairs, ipairs, tonumber, type

local db -- CrittlerBestItemDB
local parsed, parsedSrc, parsedQuest, weaponSets = {}, {}, {}, {}

-- Daten setzen (das Daten-Addon nach dem Laden, in den Tests eine kleine Tabelle)
function B.SetData(data)
	db = data
	parsed, parsedSrc, parsedQuest, weaponSets = {}, {}, {}, {}
end

function B.Data()
	return db
end

---------------------------------------------------------------------------
-- Einträge lesen (erst beim ersten Zugriff, danach gemerkt)
---------------------------------------------------------------------------
local UNTOKEN = { mpr = "mp5", hpr = "hp5" }

-- "<inv> <ilvl> <req> <quality> <classID> <subclassID> [<stat><n> ...] [dmin<n> dmax<n> speed<ms>] [cls<mask>] [uniq1]"
function B.Parse(id, s)
	local inv, ilvl, req, quality, class, sub = s:match("^(%d+) (%d+) (%d+) (%d+) (%d+) (%d+)")
	if not inv then return nil end
	local rec = {
		id = id,
		inv = tonumber(inv), ilvl = tonumber(ilvl), req = tonumber(req), quality = tonumber(quality),
		class = tonumber(class), subclass = tonumber(sub),
		allow = 0, unique = false,
		stats = {},
	}
	local dmin, dmax, speed
	-- Die Kopffelder sind reine Zahlen und passen deshalb nie auf das Muster "Buchstaben + Zahl"
	for key, n in s:gmatch("(%a+)(%-?[%d%.]+)") do
		n = tonumber(n) or 0
		if key == "dmin" then dmin = n
		elseif key == "dmax" then dmax = n
		elseif key == "speed" then speed = n
		elseif key == "cls" then rec.allow = n
		elseif key == "uniq" then rec.unique = n == 1
		else rec.stats[UNTOKEN[key] or key] = n end
	end
	if dmin and dmax and speed and speed > 0 then
		rec.speed = speed
		rec.stats.dps = floor((dmin + dmax) / 2 / (speed / 1000) * 10 + 0.5) / 10
	end
	return rec
end

function B.Get(id)
	id = tonumber(id)
	if not (id and db) then return nil end
	local rec = parsed[id]
	if rec == nil then
		local s = db.items[id]
		rec = type(s) == "string" and B.Parse(id, s) or false
		parsed[id] = rec
	end
	return rec or nil
end

-- "q<quest> d<npc>r<chance pro 10000>m<Instanz-Gebiet>l<NPC-Level> c<spell>p<Beruf>s<Skill>"
function B.ParseSources(s)
	local out = {}
	for tok in s:gmatch("%S+") do
		local a, b, c, d = tok:match("^d(%d+)r(%d+)m(%d+)l(%d+)$")
		if a then
			tinsert(out, { kind = "drop", npc = tonumber(a), rate = tonumber(b), area = tonumber(c), level = tonumber(d) })
		else
			a, b, c = tok:match("^c(%d+)p(%d+)s(%d+)$")
			if a then
				tinsert(out, { kind = "craft", spell = tonumber(a), prof = tonumber(b), skill = tonumber(c) })
			else
				a = tok:match("^q(%d+)$")
				if a then tinsert(out, { kind = "quest", quest = tonumber(a) }) end
			end
		end
	end
	return out
end

function B.Sources(id)
	if not db then return nil end
	local list = parsedSrc[id]
	if list == nil then
		local s = db.src[id]
		list = type(s) == "string" and B.ParseSources(s) or false
		parsedSrc[id] = list
	end
	return list or nil
end

-- "<level> <minLevel> <side> <zone> <raceMask> <classMask> <dungeon>|<name>"
function B.ParseQuest(s)
	local head, name = s:match("^([^|]*)|(.*)$")
	if not head then return nil end
	local level, req, side, zone, race, class, dungeon = head:match("^(%d+) (%d+) (%d+) (%d+) (%d+) (%d+) (%d+)$")
	if not level then return nil end
	return {
		level = tonumber(level), req = tonumber(req), side = tonumber(side), zone = tonumber(zone),
		reqRace = tonumber(race), reqClass = tonumber(class), dungeon = dungeon == "1", name = name,
	}
end

function B.Quest(id)
	if not db then return nil end
	local q = parsedQuest[id]
	if q == nil then
		local s = db.quests[id]
		q = type(s) == "string" and B.ParseQuest(s) or false
		if q then q.id = id end
		parsedQuest[id] = q
	end
	return q or nil
end

---------------------------------------------------------------------------
-- Was darf die Klasse tragen?
---------------------------------------------------------------------------
local RANGED_INV = { [15] = true, [25] = true, [26] = true }
local MELEE_INV = { [13] = true, [17] = true, [21] = true, [22] = true }
local OFFHAND_INV = { [14] = true, [22] = true, [23] = true }
-- Rüstungs-Gegenstände, die jede Klasse trägt, egal welche Unterklasse eingetragen ist
local ANY_ARMOR_INV = { [2] = true, [11] = true, [12] = true, [16] = true, [23] = true }
local OFFHAND_DPS = 0.5 -- Nebenhand-Waffen treffen mit halbem Schaden

-- Plätze im Fenster. inv = Inventartypen, die in den Platz passen; die Waffenplätze werden
-- gemeinsam bewertet (siehe RankWeapons).
B.GROUPS = {
	{ key = "head", slots = { 1 }, inv = { [1] = true } },
	{ key = "neck", slots = { 2 }, inv = { [2] = true } },
	{ key = "shoulder", slots = { 3 }, inv = { [3] = true } },
	{ key = "back", slots = { 15 }, inv = { [16] = true } },
	{ key = "chest", slots = { 5 }, inv = { [5] = true, [20] = true } },
	{ key = "wrist", slots = { 9 }, inv = { [9] = true } },
	{ key = "hands", slots = { 10 }, inv = { [10] = true } },
	{ key = "waist", slots = { 6 }, inv = { [6] = true } },
	{ key = "legs", slots = { 7 }, inv = { [7] = true } },
	{ key = "feet", slots = { 8 }, inv = { [8] = true } },
	{ key = "finger", slots = { 11, 12 }, inv = { [11] = true } },
	{ key = "trinket", slots = { 13, 14 }, inv = { [12] = true } },
	{ key = "mainhand", slots = { 16 }, weapon = "main" },
	{ key = "offhand", slots = { 17 }, weapon = "off" },
	{ key = "ranged", slots = { 18 }, inv = { [15] = true, [25] = true, [26] = true, [28] = true } },
}
B.EQUIP_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local function HasBit(mask, bit)
	return floor(mask / bit) % 2 == 1
end
B.HasBit = HasBit

local function WeaponSet(class)
	local set = weaponSets[class]
	if not set then
		set = {}
		local prof = db.prof[class]
		for _, sub in ipairs(prof and prof.weapons or {}) do
			set[sub] = true
		end
		weaponSets[class] = set
	end
	return set
end

-- player = { class, level, side (1 Allianz, 2 Horde), raceBit, dualWield }
-- -> tragbar, Level, ab dem der Gegenstand getragen werden kann
function B.Usable(rec, player)
	local prof, meta = db.prof[player.class], db.classes[player.class]
	local minLevel = rec.req or 0
	if not (prof and meta) then return true, minLevel end
	if rec.allow > 0 and not HasBit(rec.allow, meta.bit) then return false, minLevel end
	local sub = rec.subclass
	if rec.class == 4 and not ANY_ARMOR_INV[rec.inv] then
		if sub >= 1 and sub <= 4 then
			if sub > prof.armor then
				-- schwerere Rüstung gibt es erst ab Level 40
				if not (prof.armorAt40 and sub <= prof.armorAt40) then return false, minLevel end
				if minLevel < 40 then minLevel = 40 end
			end
		elseif sub == 6 then
			if not prof.shield then return false, minLevel end
		elseif sub == 7 or sub == 8 or sub == 9 then
			if prof.relic ~= sub then return false, minLevel end
		end
	elseif rec.class == 2 then
		-- 20 = Angelruten, 14 = Verschiedenes (Werkzeuge wie Spitzhacke oder Kürschnermesser)
		if sub == 20 or sub == 14 then return false, minLevel end
		if not WeaponSet(player.class)[sub] then return false, minLevel end
		if rec.inv == 22 and not player.dualWield then return false, minLevel end
	end
	return true, minLevel
end

---------------------------------------------------------------------------
-- Gewichte
---------------------------------------------------------------------------
local FOREVER_ONLY = { "haste", "expertise", "armorPen" }
local AP_PER_DPS = 14
local MELEE_DPS = 0.01

-- Gewichte einer Spezialisierung auf einem Level: das erste Levelband, das das Level abdeckt
-- (nach dem letzten Band das letzte), sonst die Grundtabelle. Dazu kommen wie bei Polestar:
--   * Tempo, Waffenkunde und Rüstungsdurchschlag aus der Grundtabelle (die Simulationen hinter
--     den Bändern kennen sie nicht), umgerechnet auf Krit und Treffer des Bands
--   * Leben und Mana aus Ausdauer und Intelligenz
--   * ein kleines Gewicht für Nahkampf-DPS bei Zauberklassen (Druiden in Tiergestalt: 14 AP pro DPS)
-- custom = eigene Werte des Spielers, sie überschreiben alles.
-- -> Gewichte, benutztes Band (oder nil)
function B.WeightsFor(class, spec, level, custom)
	local authored = db.weights[class] and db.weights[class][spec]
	if not authored then return nil end
	level = max(1, min(60, floor(tonumber(level) or 60)))
	local bands = db.bands[class] and db.bands[class][spec]
	local band
	if bands and #bands > 0 then
		band = bands[#bands]
		for i = 1, #bands do
			if level <= bands[i].upTo then
				band = bands[i]
				break
			end
		end
	end
	local w = {}
	for k, v in pairs(band and band.weights or authored) do
		w[k] = v
	end
	for _, k in ipairs(FOREVER_ONLY) do
		if w[k] == nil and authored[k] then w[k] = authored[k] end
	end
	if (w.sta or 0) > 0 then w.health = w.sta / db.healthPerSta end
	local perCrit60 = db.intPerSpellCrit[class]
	if perCrit60 and (w.int or 0) > 0 then
		local perCrit = perCrit60 * (0.2 + 0.8 * (level - 1) / 59)
		w.mana = max(0, w.int - (w.spellCrit or 0) / perCrit) / db.manaPerInt
	end
	local crit, ref = "crit", authored.crit or 0
	if ref <= 0 then crit, ref = "spellCrit", authored.spellCrit or 0 end
	if authored.haste and ref > 0 and (w[crit] or 0) > 0 then w.haste = w[crit] * authored.haste / ref end
	if authored.expertise and (authored.hit or 0) > 0 and (w.hit or 0) > 0 then
		w.expertise = w.hit * authored.expertise / authored.hit
	end
	if (authored.crit or 0) > 0 and (w.crit or 0) > 0 then w.armorPen = w.crit * (db.armorShare[level] or 0) end
	if w.dps == nil then
		w.dps = (class == "DRUID" and spec == "feral" and w.ap) and AP_PER_DPS * w.ap or MELEE_DPS
	end
	if custom then
		for k, v in pairs(custom) do
			if type(v) == "number" then w[k] = v end
		end
	end
	return w, band
end

---------------------------------------------------------------------------
-- Bewertung
---------------------------------------------------------------------------
local SCHOOLS = { spArcane = true, spFire = true, spFrost = true, spHoly = true, spNature = true, spShadow = true }

-- Punkte = Summe (Wert × Gewicht). Waffen-DPS zählt je nach Platz: Distanzwaffen mit rdps,
-- Nahkampfwaffen mit dps, in der Nebenhand mit ohDps oder dem halben dps-Gewicht.
-- Schaden mehrerer Zauberschulen zählt höchstens so viel wie der größte einzelne Bonus
-- als allgemeine Zaubermacht.
function B.Score(rec, w, asOffhand)
	local s, school, top = 0, 0, 0
	for k, v in pairs(rec.stats) do
		if k == "dps" then
			if RANGED_INV[rec.inv] then
				s = s + (w.rdps or 0) * v
			elseif MELEE_INV[rec.inv] then
				s = s + (asOffhand and (w.ohDps or (w.dps or 0) * OFFHAND_DPS) or (w.dps or 0)) * v
			end
		elseif SCHOOLS[k] then
			school = school + (w[k] or 0) * v
			if v > top then top = v end
		else
			s = s + (w[k] or 0) * v
		end
	end
	if school > 0 then
		local wTop = w.sp or 0
		for k in pairs(SCHOOLS) do
			if (w[k] or 0) > wTop then wTop = w[k] end
		end
		if school > wTop * top then school = wTop * top end
	end
	return s + school
end

---------------------------------------------------------------------------
-- Quellen
---------------------------------------------------------------------------
-- Art einer Quelle für die Filter: "quest", "dungeon", "world", "craft"
function B.SourceType(s)
	if s.kind == "drop" then return s.area > 0 and "dungeon" or "world" end
	return s.kind
end

-- Eine Quelle gilt als erreichbar, wenn die Quest oder der Gegner höchstens so viele Level über
-- dem Spieler liegt (plus die eingestellte Vorschau). Sonst stünde Raid-Beute ohne Mindestlevel
-- schon bei Level 20 in der Liste.
B.REACH = 5

-- opts = { quest, dungeon, world, craft } (false blendet die Art aus); cap = höchstes Level
local function SourceOK(s, player, opts, cap)
	if opts[B.SourceType(s)] == false then return false end
	if s.kind == "drop" then
		if (s.level or 0) > cap + B.REACH then return false end
	elseif s.kind == "quest" then
		local q = B.Quest(s.quest)
		if not q then return false end
		if player.side and q.side ~= 3 and q.side ~= player.side then return false end
		local meta = db.classes[player.class]
		if q.reqClass > 0 and meta and not HasBit(q.reqClass, meta.bit) then return false end
		if q.reqRace > 0 and player.raceBit and not HasBit(q.reqRace, player.raceBit) then return false end
		if q.req > cap or q.level > cap + B.REACH then return false end
	end
	return true
end

local TYPE_ORDER = { quest = 1, dungeon = 2, craft = 3, world = 4 }

-- Reihenfolge für die Anzeige: Quest, Dungeon, Herstellung, offene Welt; Drops mit der besten Rate zuerst
local function SortSources(list)
	sort(list, function(a, b)
		local ta, tb = TYPE_ORDER[B.SourceType(a)], TYPE_ORDER[B.SourceType(b)]
		if ta ~= tb then return ta < tb end
		if a.kind == "drop" and a.rate ~= b.rate then return a.rate > b.rate end
		return (a.quest or a.npc or a.spell or 0) < (b.quest or b.npc or b.spell or 0)
	end)
	return list
end

---------------------------------------------------------------------------
-- Rangliste pro Platz
---------------------------------------------------------------------------
local function ByTotal(a, b)
	if a.total ~= b.total then return a.total > b.total end
	if a.rec.ilvl ~= b.rec.ilvl then return a.rec.ilvl > b.rec.ilvl end
	return a.id < b.id
end

local function Trim(rows, top)
	sort(rows, ByTotal)
	for i = #rows, top + 1, -1 do
		rows[i] = nil
	end
	return rows
end

local function Row(c, score, total)
	return { id = c.rec.id, rec = c.rec, score = score, total = total or score, sources = c.sources,
		minLevel = c.minLevel, equipped = false }
end

-- Vergleich mit dem angelegten Stand: old = Punkte, die ersetzt werden
local function Compare(row, old, empty)
	row.old = old
	row.delta = row.total - old
	row.empty = empty or false
	if old > 0 then row.pct = row.delta / old * 100 end
	return row
end

-- Plätze mit einem oder zwei gleichartigen Gegenständen (Rüstung, Ringe, Schmuck, Distanz).
-- Bei zwei Plätzen wird mit dem schwächeren angelegten Gegenstand verglichen; ein leerer Platz
-- ist der schwächste.
local function RankSimple(group, cands, equipped, w, top)
	local worst, worstRec, anyEmpty
	local eqIds = {}
	for _, slot in ipairs(group.slots) do
		local rec = equipped[slot]
		if rec then
			eqIds[rec.id] = true
			local s = B.Score(rec, w)
			if not anyEmpty and (worst == nil or s < worst) then worst, worstRec = s, rec end
		else
			anyEmpty, worst, worstRec = true, 0, nil
		end
	end
	local rows = {}
	for _, c in ipairs(cands) do
		if group.inv[c.rec.inv] and (not c.equipped or eqIds[c.rec.id]) then
			local score = B.Score(c.rec, w)
			if c.equipped then
				local row = Compare(Row(c, score), score, false)
				row.equipped = true
				tinsert(rows, row)
			elseif score > 0 then
				tinsert(rows, Compare(Row(c, score), worst or 0, worstRec == nil))
			end
		end
	end
	return Trim(rows, top)
end

-- Waffenhand und Schildhand. Verglichen wird immer das ganze Paar mit dem ganzen angelegten
-- Paar, damit eine Zweihandwaffe nicht nur gegen die Waffenhand antritt:
--   * Zweihandwaffe:   ihre Punkte gegen (Waffenhand + Schildhand)
--   * Einhandwaffe:    ihre Punkte + angelegte Schildhand gegen das angelegte Paar
--   * Schildhand:      ihre Punkte + angelegte Waffenhand gegen das angelegte Paar
-- Ist eine Zweihandwaffe angelegt, fehlt der Partner. Dann zählt der beste Partner aus der
-- Kandidatenliste mit (row.partner), verglichen wird mit der Zweihandwaffe.
local function RankWeapons(cands, equipped, w, player, top)
	local eqMain, eqOff = equipped[16], equipped[17]
	local eqTwo = eqMain ~= nil and eqMain.inv == 17
	local eMain = eqMain and B.Score(eqMain, w, false) or 0
	local eOff = eqOff and B.Score(eqOff, w, true) or 0
	local current = eMain + eOff
	local empty = eqMain == nil and eqOff == nil

	local mains, offs = {}, {}
	for _, c in ipairs(cands) do
		local inv, id = c.rec.inv, c.rec.id
		if inv == 17 or inv == 13 or inv == 21 then
			local isEq = eqMain ~= nil and eqMain.id == id
			local s = B.Score(c.rec, w, false)
			if isEq or (not c.equipped and s > 0) then
				tinsert(mains, { c = c, score = s, two = inv == 17, isEq = isEq })
			end
		end
		if OFFHAND_INV[inv] or (inv == 13 and player.dualWield) then
			local isEq = eqOff ~= nil and eqOff.id == id
			local s = B.Score(c.rec, w, true)
			if isEq or (not c.equipped and s > 0) then
				tinsert(offs, { c = c, score = s, isEq = isEq })
			end
		end
	end
	local function ByScore(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.c.rec.id < b.c.rec.id
	end
	sort(mains, ByScore)
	sort(offs, ByScore)

	-- bester Partner aus einer Liste; nie derselbe Gegenstand, in der Waffenhand nur Einhandwaffen
	local function Partner(list, exceptId, oneHand)
		for _, e in ipairs(list) do
			if e.c.rec.id ~= exceptId and not (oneHand and e.two) then return e end
		end
	end

	local function Finish(e, total, partner)
		local row = Row(e.c, e.score, total)
		row.twoHand = e.two or false
		row.partner = partner and partner.c.rec.id or nil
		if e.isEq then
			row.equipped = true
			row.total = current
			return Compare(row, current, false)
		end
		return Compare(row, current, empty)
	end

	local mainRows, offRows = {}, {}
	for _, e in ipairs(mains) do
		if e.two then
			tinsert(mainRows, Finish(e, e.score))
		elseif eqTwo then
			local p = Partner(offs, e.c.rec.id)
			tinsert(mainRows, Finish(e, e.score + (p and p.score or 0), p))
		else
			tinsert(mainRows, Finish(e, e.score + eOff))
		end
	end
	for _, e in ipairs(offs) do
		if eqTwo then
			local p = Partner(mains, e.c.rec.id, true)
			tinsert(offRows, Finish(e, e.score + (p and p.score or 0), p))
		else
			tinsert(offRows, Finish(e, e.score + eMain))
		end
	end
	return Trim(mainRows, top), Trim(offRows, top), current
end
B.RankWeapons = RankWeapons

-- player   = { class, level, side, raceBit, dualWield }
-- equipped = { [Platz] = Eintrag wie von B.Get }
-- opts     = { weights, ahead (Level über dem eigenen), top (Zeilen pro Platz, Standard 3),
--              quest, dungeon, world, craft (false = ausblenden) }
-- -> { { key, slots, equipped = { Einträge }, rows = { { id, rec, score, total, old, delta, pct,
--        empty, equipped, sources, minLevel, twoHand, partner }, ... } }, ... }
function B.Rank(player, equipped, opts)
	opts = opts or {}
	local w = opts.weights
	if not (db and w) then return nil end
	local top = opts.top or 3
	local cap = (player.level or 1) + (opts.ahead or 0)

	local eqById = {}
	for _, rec in pairs(equipped) do
		eqById[rec.id] = rec
	end
	local cands = {}
	for id in pairs(db.src) do
		local rec = not eqById[id] and B.Get(id)
		if rec then
			local ok, minLevel = B.Usable(rec, player)
			if ok and minLevel <= cap then
				local list = {}
				for _, s in ipairs(B.Sources(id) or {}) do
					if SourceOK(s, player, opts, cap) then tinsert(list, s) end
				end
				if #list > 0 then tinsert(cands, { rec = rec, sources = SortSources(list), minLevel = minLevel }) end
			end
		end
	end
	-- Angelegtes ist immer dabei, damit man sieht, wo man schon das Beste trägt
	for _, rec in pairs(eqById) do
		local list = {}
		for _, s in ipairs(B.Sources(rec.id) or {}) do
			tinsert(list, s)
		end
		tinsert(cands, { rec = rec, sources = SortSources(list), minLevel = rec.req or 0, equipped = true })
	end

	local mainRows, offRows = RankWeapons(cands, equipped, w, player, top)
	local out = {}
	for _, group in ipairs(B.GROUPS) do
		local g = { key = group.key, slots = group.slots, equipped = {} }
		for _, slot in ipairs(group.slots) do
			if equipped[slot] then tinsert(g.equipped, equipped[slot]) end
		end
		if group.weapon == "main" then
			g.rows = mainRows
		elseif group.weapon == "off" then
			g.rows = offRows
		else
			g.rows = RankSimple(group, cands, equipped, w, top)
		end
		tinsert(out, g)
	end
	return out
end

---------------------------------------------------------------------------
-- Ab hier: Anbindung an das Spiel
---------------------------------------------------------------------------
local loadTried = false

-- Lädt das Daten-Addon beim ersten Aufruf. Nie im Kampf.
-- -> true | false, "combat" | "missing"
function B.Load()
	if db then return true end
	if InCombatLockdown and InCombatLockdown() then return false, "combat" end
	if not loadTried then
		loadTried = true
		local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
		if load then pcall(load, DATA_ADDON) end
		local data = _G.CrittlerBestItemDB
		if type(data) == "table" and type(data.items) == "table" then B.SetData(data) end
	end
	if db then return true end
	return false, "missing"
end

local DEFAULTS = { ahead = 0, quest = true, dungeon = true, world = true, craft = true }
B.AHEAD_CHOICES = { 0, 2, 5, 10 }

-- Einstellungen pro Charakter: { spec, ahead, quest, dungeon, world, craft, weights = { ["KLASSE:spec"] = { stat = wert } } }
function B.Settings()
	local s = ns.cdb.bestItem
	if type(s) ~= "table" then
		s = {}
		ns.cdb.bestItem = s
	end
	for k, v in pairs(DEFAULTS) do
		if s[k] == nil then s[k] = v end
	end
	if type(s.weights) ~= "table" then s.weights = {} end
	return s
end

local function Readable(v)
	if ns.IsSecret(v) then return nil end
	return v
end

local function KnowsSpell(id)
	local known = false
	pcall(function()
		if C_SpellBook and C_SpellBook.IsSpellKnown then
			known = C_SpellBook.IsSpellKnown(id) and true or false
		elseif IsPlayerSpell then
			known = IsPlayerSpell(id) and true or false
		elseif IsSpellKnown then
			known = IsSpellKnown(id) and true or false
		end
	end)
	return Readable(known) == true
end

function B.Player()
	local _, class = UnitClass("player")
	local level = Readable(UnitLevel("player"))
	local p = { class = Readable(class), level = type(level) == "number" and level or 1 }
	pcall(function()
		local faction = Readable(UnitFactionGroup("player"))
		p.side = (faction == "Alliance" and 1) or (faction == "Horde" and 2) or nil
		local _, _, raceID = UnitRace("player")
		raceID = Readable(raceID)
		if type(raceID) == "number" and raceID >= 1 and raceID <= 31 then p.raceBit = 2 ^ (raceID - 1) end
	end)
	local prof = db and db.prof[p.class or ""]
	p.dualWield = (prof ~= nil and prof.dualWield ~= nil and p.level >= prof.dualWield) or KnowsSpell(674)
	return p
end

-- Punkte pro Talentspalte, so wie das Talentfenster von Forever sie über die Spalten schreibt
-- (ein C_Traits-Baum pro Klasse, die Spalten sind Knotengruppen). -> { Punkte, ... } von links nach rechts
local function TraitColumns()
	local T, CT = C_Traits, C_ClassTalents
	if not (T and CT and CT.GetActiveConfigID and T.GetConfigInfo and T.GetGroupDisplayInfoByTreeID and T.GetGroupCurrencyInfo) then
		return nil
	end
	local config = Readable(CT.GetActiveConfigID())
	if not config then return nil end
	local info = T.GetConfigInfo(config)
	local tree = type(info) == "table" and type(info.treeIDs) == "table" and Readable(info.treeIDs[1])
	if type(tree) ~= "number" then return nil end
	local shown = T.GetGroupDisplayInfoByTreeID(tree)
	if type(shown) ~= "table" then return nil end
	local cols, ids = {}, {}
	for i, d in ipairs(shown) do
		local id = type(d) == "table" and Readable(d.groupID)
		if id then
			local order = Readable(d.orderIndex)
			tinsert(cols, { id = id, order = type(order) == "number" and order or i, seq = i })
		end
	end
	sort(cols, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.seq < b.seq
	end)
	for i, c in ipairs(cols) do
		ids[i] = c.id
	end
	if #ids == 0 then return nil end
	local groups = T.GetGroupCurrencyInfo(config, ids)
	local spent = {}
	if type(groups) == "table" then
		for _, g in ipairs(groups) do
			local c = type(g) == "table" and type(g.currencyInfos) == "table" and g.currencyInfos[1]
			local id = type(g) == "table" and Readable(g.traitNodeGroupID)
			if type(c) == "table" and id then spent[id] = Readable(c.spent) end
		end
	end
	local out = {}
	for i, c in ipairs(cols) do
		out[i] = type(spent[c.id]) == "number" and spent[c.id] or 0
	end
	return out
end

-- Talent-Reiter der klassischen Art: Punkte pro Reiter
local function TabPoints(n)
	local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
	if not getInfo then return nil end
	local out = {}
	for i = 1, n do
		local _, _, _, _, _, _, points = getInfo(i)
		points = Readable(points)
		out[i] = type(points) == "number" and points or 0
	end
	return out
end

-- Spezialisierung aus den Talenten: die Spalte mit den meisten Punkten. Ohne lesbare Talente
-- die gewählte Spezialisierung des Clients, sonst die übliche Level-Spezialisierung der Klasse.
-- -> Schlüssel, "talents" | "default"
function B.DetectSpec(class)
	local meta = db and db.classes[class or ""]
	if not meta then return nil, "default" end
	local key
	local function Take(points)
		if key or type(points) ~= "table" then return end
		local best, bestPoints = nil, 0
		for i, p in ipairs(points) do
			if meta.specs[i] and p > bestPoints then best, bestPoints = meta.specs[i], p end
		end
		key = best
	end
	pcall(function() Take(TraitColumns()) end)
	pcall(function() Take(TabPoints(#meta.specs)) end)
	if not key then
		pcall(function()
			local get = GetSpecialization or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
			local index = get and Readable(get())
			if type(index) == "number" and meta.specs[index] then key = meta.specs[index] end
		end)
	end
	if key then return key, "talents" end
	return meta.default, "default"
end

-- Gewählte Spezialisierung: die fest eingestellte oder die erkannte. -> Schlüssel, "setting" | "talents" | "default"
function B.Spec(class)
	local meta = db and db.classes[class or ""]
	if not meta then return nil end
	local set = B.Settings().spec
	if set then
		for _, key in ipairs(meta.specs) do
			if key == set then return key, "setting" end
		end
	end
	return B.DetectSpec(class)
end

-- Werte, die der Client für einen Gegenstand meldet (C_Item.GetItemStats), auf unsere Schlüssel
local CLIENT_STATS = {
	ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
	ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", RESISTANCE0_NAME = "armor",
	ITEM_MOD_HEALTH_SHORT = "health", ITEM_MOD_MANA_SHORT = "mana",
	ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
	ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
	ITEM_MOD_ARCANE_SPELL_DAMAGE_DONE_SHORT = "spArcane", ITEM_MOD_FIRE_SPELL_DAMAGE_DONE_SHORT = "spFire",
	ITEM_MOD_FROST_SPELL_DAMAGE_DONE_SHORT = "spFrost", ITEM_MOD_HOLY_SPELL_DAMAGE_DONE_SHORT = "spHoly",
	ITEM_MOD_NATURE_SPELL_DAMAGE_DONE_SHORT = "spNature", ITEM_MOD_SHADOW_SPELL_DAMAGE_DONE_SHORT = "spShadow",
	ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
	ITEM_MOD_HEALTH_REGEN_SHORT = "hp5", ITEM_MOD_HEALTH_REGENERATION_SHORT = "hp5",
	ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense", ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue",
}
-- Wertungen: Punkte pro 1 % (die Gewichte gelten pro 1 %)
local RATINGS = {
	ITEM_MOD_CRIT_RATING_SHORT = { { "crit", "spellCrit" }, 14 },
	ITEM_MOD_CRIT_MELEE_RATING_SHORT = { { "crit" }, 14 },
	ITEM_MOD_CRIT_RANGED_RATING_SHORT = { { "crit" }, 14 },
	ITEM_MOD_CRIT_SPELL_RATING_SHORT = { { "spellCrit" }, 14 },
	ITEM_MOD_HIT_RATING_SHORT = { { "hit", "spellHit" }, 10 },
	ITEM_MOD_HIT_MELEE_RATING_SHORT = { { "hit" }, 10 },
	ITEM_MOD_HIT_RANGED_RATING_SHORT = { { "hit" }, 10 },
	ITEM_MOD_HIT_SPELL_RATING_SHORT = { { "spellHit" }, 10 },
	ITEM_MOD_HASTE_RATING_SHORT = { { "haste" }, 10 },
	ITEM_MOD_EXPERTISE_RATING_SHORT = { { "expertise" }, 10 },
	ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = { { "armorPen" }, 10 },
	ITEM_MOD_DODGE_RATING_SHORT = { { "dodge" }, 12 },
	ITEM_MOD_PARRY_RATING_SHORT = { { "parry" }, 15 },
	ITEM_MOD_BLOCK_RATING_SHORT = { { "block" }, 5 },
}

local EQUIP_LOC = {
	INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_WAIST = 6, INVTYPE_LEGS = 7,
	INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12,
	INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14, INVTYPE_RANGED = 15, INVTYPE_CLOAK = 16, INVTYPE_2HWEAPON = 17,
	INVTYPE_ROBE = 20, INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23,
	INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26, INVTYPE_RELIC = 28,
}

-- Werte eines Gegenstands vom Client (nil, wenn er nichts Brauchbares meldet)
local function LiveStats(link)
	local raw
	pcall(function()
		local get = (C_Item and C_Item.GetItemStats) or GetItemStats
		raw = get and get(link)
	end)
	if type(raw) ~= "table" then return nil end
	local out, any = {}, false
	for key, v in pairs(raw) do
		if type(v) == "number" and not ns.IsSecret(v) then
			local to = CLIENT_STATS[key]
			if to then
				out[to] = (out[to] or 0) + v
				any = true
			elseif RATINGS[key] then
				for _, k in ipairs(RATINGS[key][1]) do
					out[k] = (out[k] or 0) + v / RATINGS[key][2]
				end
				any = true
			end
		end
	end
	return any and out or nil
end

-- Angelegte Gegenstände: { [Platz] = Eintrag }, dazu { [Platz] = Link }. nil, wenn nicht lesbar.
-- Grundlage ist der Eintrag aus der Datenbank. Gegenstände mit Zufallsverzauberung ("des Affen")
-- oder ohne Eintrag bekommen die Werte, die der Client meldet.
function B.Equipped()
	local out, links = {}, {}
	for _, slot in ipairs(B.EQUIP_SLOTS) do
		local link = GetInventoryItemLink("player", slot)
		if ns.IsSecret(link) then return nil end
		local code = type(link) == "string" and link:match("|H(item:[%-%d:]+)|h")
		local id = code and tonumber(code:match("^item:(%d+)"))
		if id then
			local base = B.Get(id)
			local suffix = tonumber((select(8, strsplit(":", code)))) or 0
			local rec = base
			if not base or suffix ~= 0 then
				local live = LiveStats(link)
				if live or not base then
					rec = { id = id, stats = live or {}, allow = 0, unique = false, req = 0, ilvl = 0, quality = 1,
						live = live ~= nil, unknown = live == nil }
					if base then
						for k, v in pairs(base) do
							if k ~= "stats" then rec[k] = v end
						end
						-- Waffen-DPS und Zusatzwerte ("Anlegen: ..."), die der Client nicht meldet, aus der Datenbank
						for k, v in pairs(base.stats) do
							if rec.stats[k] == nil then rec.stats[k] = v end
						end
					else
						pcall(function()
							local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
							local _, _, _, loc, _, classID, subID = instant(id)
							rec.inv, rec.class, rec.subclass = EQUIP_LOC[loc or ""], classID, subID
						end)
					end
				end
			end
			if rec and rec.inv then
				out[slot] = rec
				links[slot] = link
			end
		end
	end
	return out, links
end

-- Ergebnis für den eigenen Charakter (gemerkt, bis B.Invalidate() aufgerufen wird)
local cache

function B.Invalidate()
	cache = nil
end

-- -> Ergebnis { groups, player, spec, specSource, weights, band } | nil, Grund ("combat" | "missing" | "class" | "gear")
function B.Compute()
	if cache then return cache end
	local ok, why = B.Load()
	if not ok then return nil, why end
	if InCombatLockdown and InCombatLockdown() then return nil, "combat" end
	local player = B.Player()
	local spec, specSource = B.Spec(player.class)
	if not spec then return nil, "class" end
	local s = B.Settings()
	local custom = s.weights[player.class .. ":" .. spec]
	local w, band = B.WeightsFor(player.class, spec, player.level, custom)
	if not w then return nil, "class" end
	local equipped, links = B.Equipped()
	if not equipped then return nil, "gear" end
	local groups = B.Rank(player, equipped, {
		weights = w, ahead = s.ahead, quest = s.quest, dungeon = s.dungeon, world = s.world, craft = s.craft,
	})
	cache = { groups = groups, player = player, spec = spec, specSource = specSource, weights = w, band = band,
		links = links, custom = custom }
	return cache
end

ns:OnReady(function()
	B.Settings()
end)
