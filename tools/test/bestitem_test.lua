-- Tests für BestItem.lua (Parser, Filter, Gewichte, Bewertung, Vergleich).
-- Läuft in Node über fengari, siehe lua.test.mjs. `B` ist ns.BestItem aus der echten Addon-Datei.
local B = ...

local function near(a, b, msg)
	if type(a) ~= "number" or type(b) ~= "number" or math.abs(a - b) > 1e-6 then
		error((msg or "Wert") .. ": erwartet " .. tostring(b) .. ", bekommen " .. tostring(a), 2)
	end
end

local function eq(a, b, msg)
	if a ~= b then error((msg or "Wert") .. ": erwartet " .. tostring(b) .. ", bekommen " .. tostring(a), 2) end
end

local function share()
	local t = {}
	for i = 1, 60 do t[i] = 0.25 end
	return t
end

local function fixture()
	return {
		items = {
			-- Rüstung
			[1] = "5 20 15 2 4 3 str5 sta5 armor100", -- Kette, Brust
			[2] = "5 20 15 2 4 4 str9 armor200", -- Platte, Brust
			[3] = "5 20 15 2 4 1 int5 cls128", -- Stoff, nur Magier
			[4] = "5 20 15 2 4 3 str7 sta5 armor110", -- Kette, Brust, besser als 1
			[5] = "5 20 15 2 4 3 str6 armor100", -- Kette, Brust
			[6] = "5 20 15 2 4 3 str1 armor90", -- Kette, Brust
			[7] = "20 20 15 2 4 1 int9 spFrost10 spFire10 cls128", -- Robe, nur Magier
			-- Waffen
			[10] = "17 20 15 2 2 1 str10 dmin40 dmax60 speed3000", -- Zweihandaxt, 16,7 DPS
			[11] = "13 20 15 2 2 7 str4 dmin20 dmax30 speed2000", -- Einhandschwert, 12,5 DPS
			[12] = "14 20 15 2 4 6 sta4 armor300", -- Schild
			[13] = "13 20 15 2 2 7 str6 dmin24 dmax36 speed2000", -- Einhandschwert, 15 DPS
			[14] = "14 20 15 2 4 6 sta8 armor400", -- besserer Schild
			[15] = "15 20 15 2 2 2 agi2 dmin10 dmax20 speed2000", -- Bogen, 7,5 DPS
			[16] = "13 20 15 2 2 15 agi3 dmin10 dmax14 speed1500", -- Dolch (Krieger darf im Test keinen)
			-- Ringe
			[20] = "11 20 15 2 4 0 str3 uniq1",
			[21] = "11 20 15 2 4 0 str5",
			[22] = "11 20 15 2 4 0 str1",
			[23] = "11 20 15 2 4 0 str8 uniq1",
			[24] = "11 30 25 2 4 0 str20",
			-- ohne Mindestlevel, aber aus einem Raid bzw. einer hohen Quest
			[30] = "2 80 0 4 4 0 str30",
			[31] = "2 40 0 2 4 0 str12",
		},
		src = {
			[1] = "q100", [2] = "q100", [3] = "q100", [4] = "d500r1500m36l22", [5] = "q101", [6] = "q102",
			[7] = "q100",
			[10] = "d500r2000m36l22", [11] = "q100", [12] = "q100", [13] = "c900p164s120", [14] = "d501r300m0l0",
			[15] = "q100", [16] = "q100",
			[20] = "q100", [21] = "q100", [22] = "q100", [23] = "q100", [24] = "q103",
			[30] = "d502r2000m36l63", [31] = "q104",
		},
		quests = {
			[100] = "15 12 3 12 0 0 0|Für alle",
			[101] = "15 12 2 14 0 0 0|Nur Horde",
			[102] = "15 12 3 1 0 128 0|Nur Magier",
			[103] = "30 24 1 12 4294967373 0 1|Allianz, ab 24",
			[104] = "32 20 3 10 0 0 0|Ab 20, aber Stufe 32",
		},
		npcs = { [500] = "Boss", [501] = "Wolf" },
		npcsDE = {},
		areas = { [36] = "Testmine" },
		zones = {},
		classes = {
			WARRIOR = { bit = 1, default = "arms", specs = { "arms", "fury", "protection" } },
			MAGE = { bit = 128, default = "frost", specs = { "arcane", "fire", "frost" } },
		},
		weights = {
			WARRIOR = { arms = { str = 1, agi = 0.6, sta = 0.5, armor = 0.02, crit = 10, hit = 9, dps = 7, rdps = 0.5,
				haste = 6, expertise = 8.1, armorPen = 3 } },
			MAGE = { frost = { int = 1, sp = 1.1, spFrost = 1.1, spFire = 0.2, spellCrit = 6, sta = 0.6, haste = 4.8 } },
		},
		bands = {
			WARRIOR = { arms = {
				{ upTo = 39, weights = { str = 1, agi = 0.5, sta = 0.4, armor = 0.02, crit = 5, hit = 4.5, dps = 6, rdps = 0.5 } },
				{ upTo = 60, weights = { str = 1, agi = 0.7, sta = 0.2, armor = 0.01, crit = 12, hit = 18, dps = 8, rdps = 0.5 } },
			} },
		},
		prof = {
			WARRIOR = { armor = 3, armorAt40 = 4, shield = true, dualWield = 20, weapons = { 0, 1, 2, 7, 8 } },
			MAGE = { armor = 1, weapons = { 7, 10, 15, 19 } },
		},
		armorShare = share(), intPerSpellCrit = { MAGE = 59.5 }, healthPerSta = 10, manaPerInt = 15,
	}
end

local function setup()
	B.SetData(fixture())
end

local function warrior(level, extra)
	local p = { class = "WARRIOR", level = level or 20, side = 1, raceBit = 1, dualWield = false }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end

-- einfache Gewichte, damit sich die erwarteten Punkte im Kopf nachrechnen lassen
local W = { str = 1, sta = 0.5, agi = 1, int = 1, armor = 0, dps = 2, rdps = 1 }

local function group(result, key)
	for _, g in ipairs(result) do
		if g.key == key then return g end
	end
	error("Platz fehlt: " .. key)
end

local function ids(rows)
	local t = {}
	for i, r in ipairs(rows) do t[i] = r.id end
	return table.concat(t, ",")
end

local function find(rows, id)
	for _, r in ipairs(rows) do
		if r.id == id then return r end
	end
end

local T = {}

---------------------------------------------------------------------------
-- Parser
---------------------------------------------------------------------------
T["Parser: Kopffelder, Werte und Waffen-DPS"] = function()
	local r = B.Parse(7, "17 40 35 4 2 10 int20 spi10 sp60 hit1.5 mpr4 hpr2 dmin88 dmax133 speed3700 cls16 uniq1")
	eq(r.id, 7); eq(r.inv, 17); eq(r.ilvl, 40); eq(r.req, 35); eq(r.quality, 4); eq(r.class, 2); eq(r.subclass, 10)
	eq(r.stats.int, 20); eq(r.stats.sp, 60)
	near(r.stats.hit, 1.5, "Dezimalwert")
	eq(r.stats.mp5, 4, "mpr wird mp5"); eq(r.stats.hp5, 2, "hpr wird hp5")
	eq(r.allow, 16, "Klassenmaske"); eq(r.unique, true)
	eq(r.speed, 3700)
	near(r.stats.dps, 29.9, "DPS = Mittel aus dmin/dmax durch Tempo, auf eine Stelle gerundet")
	eq(r.stats.dmin, nil, "dmin ist kein Wert")
end

T["Parser: Eintrag ohne Werte und kaputte Zeile"] = function()
	local r = B.Parse(1, "6 1 1 1 4 0")
	eq(r.inv, 6); eq(r.allow, 0); eq(r.unique, false); eq(next(r.stats), nil)
	eq(B.Parse(1, "kaputt"), nil)
end

T["Parser: Quellen"] = function()
	local s = B.ParseSources("q757 d10478r1500m36l21 d10819r0m0l0 c16655p164s265 unsinn d5r5m5")
	eq(#s, 4)
	eq(s[1].kind, "quest"); eq(s[1].quest, 757)
	eq(s[2].kind, "drop"); eq(s[2].npc, 10478); eq(s[2].rate, 1500); eq(s[2].area, 36); eq(s[2].level, 21)
	eq(B.SourceType(s[2]), "dungeon"); eq(B.SourceType(s[3]), "world")
	eq(s[4].kind, "craft"); eq(s[4].spell, 16655); eq(s[4].prof, 164); eq(s[4].skill, 265)
end

T["Parser: Quest"] = function()
	local q = B.ParseQuest("17 9 1 40 4294967373 0 1|The People's Militia | Teil 2")
	eq(q.level, 17); eq(q.req, 9); eq(q.side, 1); eq(q.zone, 40); eq(q.reqRace, 4294967373)
	eq(q.reqClass, 0); eq(q.dungeon, true); eq(q.name, "The People's Militia | Teil 2")
	eq(B.ParseQuest("1 2 3|x"), nil)
end

T["Daten: Zugriff wird gemerkt, unbekannte IDs liefern nil"] = function()
	setup()
	eq(B.Get(1), B.Get(1), "derselbe Eintrag")
	eq(B.Get(99999), nil); eq(B.Sources(99999), nil); eq(B.Quest(99999), nil)
	eq(B.Quest(100).id, 100)
end

---------------------------------------------------------------------------
-- Klassenmaske und Tragbarkeit
---------------------------------------------------------------------------
T["Klassenmaske: Bits"] = function()
	eq(B.HasBit(128, 128), true); eq(B.HasBit(128, 1), false)
	eq(B.HasBit(1 + 128, 1), true); eq(B.HasBit(1535, 64), true); eq(B.HasBit(1535 - 64, 64), false)
	eq(B.HasBit(4294967373, 1), true, "große Maske"); eq(B.HasBit(4294967373, 2), false)
end

T["Klassenmaske: Magier-Gegenstand ist für Krieger nicht tragbar"] = function()
	setup()
	eq((B.Usable(B.Get(3), warrior())), false)
	eq((B.Usable(B.Get(3), { class = "MAGE", level = 20 })), true)
end

T["Klassenmaske: taucht in der Rangliste der falschen Klasse nicht auf"] = function()
	setup()
	local res = B.Rank(warrior(), {}, { weights = W, top = 10 })
	eq(find(group(res, "chest").rows, 3), nil)
	local mage = B.Rank({ class = "MAGE", level = 20, side = 1 }, {}, { weights = W, top = 10 })
	eq(find(group(mage, "chest").rows, 3) ~= nil, true)
	eq(find(group(mage, "chest").rows, 1), nil, "Kette ist nichts für Magier")
	eq(find(group(mage, "chest").rows, 7) ~= nil, true, "Roben gehören zur Brust")
end

T["Rüstung: schwerere Rüstung erst ab 40"] = function()
	setup()
	local ok, minLevel = B.Usable(B.Get(2), warrior(20))
	eq(ok, true); eq(minLevel, 40)
	eq(find(group(B.Rank(warrior(20), {}, { weights = W, top = 10 }), "chest").rows, 2), nil, "mit 20 noch nicht")
	eq(find(group(B.Rank(warrior(40), {}, { weights = W, top = 10 }), "chest").rows, 2) ~= nil, true, "mit 40 schon")
	eq(find(group(B.Rank(warrior(35), {}, { weights = W, top = 10, ahead = 5 }), "chest").rows, 2) ~= nil, true,
		"mit 35 und 5 Level Vorschau")
end

T["Waffen: Typen der Klasse, Schild, Nebenhand"] = function()
	setup()
	eq((B.Usable(B.Get(16), warrior())), false, "Dolch steht nicht in der Liste")
	eq((B.Usable(B.Get(12), { class = "MAGE", level = 20 })), false, "Magier tragen kein Schild")
	eq((B.Usable(B.Parse(1, "22 5 1 1 2 7 dmin1 dmax2 speed2000"), warrior())), false, "Nebenhand ohne Beidhändigkeit")
	eq((B.Usable(B.Parse(1, "22 5 1 1 2 7 dmin1 dmax2 speed2000"), warrior(20, { dualWield = true }))), true)
	eq((B.Usable(B.Parse(1, "17 5 1 1 2 20 dmin1 dmax2 speed2000"), warrior())), false, "Angelrute")
	eq((B.Usable(B.Parse(1, "11 5 1 1 4 0 str1"), { class = "MAGE", level = 1 })), true, "Ringe trägt jeder")
end

---------------------------------------------------------------------------
-- Gewichte
---------------------------------------------------------------------------
T["Gewichte: Levelband des Spielers"] = function()
	setup()
	local low, band = B.WeightsFor("WARRIOR", "arms", 20)
	eq(band.upTo, 39); eq(low.crit, 5); eq(low.dps, 6)
	local high, band2 = B.WeightsFor("WARRIOR", "arms", 40)
	eq(band2.upTo, 60); eq(high.crit, 12)
	eq(select(2, B.WeightsFor("WARRIOR", "arms", 39)).upTo, 39, "Grenze gehört zum unteren Band")
	eq(select(2, B.WeightsFor("WARRIOR", "arms", 99)).upTo, 60, "über 60 gilt das letzte Band")
end

T["Gewichte: abgeleitete Werte"] = function()
	setup()
	local w = B.WeightsFor("WARRIOR", "arms", 20)
	near(w.health, 0.04, "Leben = Ausdauer / 10")
	near(w.haste, 5 * 6 / 10, "Tempo folgt Krit im Verhältnis der Grundtabelle")
	near(w.expertise, 4.5 * 8.1 / 9, "Waffenkunde folgt Treffer")
	near(w.armorPen, 5 * 0.25, "Rüstungsdurchschlag = Krit × Rüstungsanteil")
	eq(w.mana, nil, "Krieger haben kein Mana")
end

T["Gewichte: ohne Band gilt die Grundtabelle, Zauberklassen bekommen etwas Nahkampf-DPS"] = function()
	setup()
	local w, band = B.WeightsFor("MAGE", "frost", 30)
	eq(band, nil); eq(w.int, 1); near(w.dps, 0.01)
	near(w.health, 0.06)
	local perCrit = 59.5 * (0.2 + 0.8 * 29 / 59)
	near(w.mana, (1 - 6 / perCrit) / 15, "Mana aus Intelligenz ohne den Krit-Anteil")
	near(w.haste, 4.8, "Tempo folgt Zauberkrit")
	eq(B.WeightsFor("MAGE", "gibtsnicht", 30), nil)
end

T["Gewichte: eigene Werte überschreiben"] = function()
	setup()
	local w = B.WeightsFor("WARRIOR", "arms", 20, { str = 2.5, health = 0, int = 0.3 })
	eq(w.str, 2.5); eq(w.health, 0); eq(w.int, 0.3); eq(w.crit, 5)
end

---------------------------------------------------------------------------
-- Bewertung
---------------------------------------------------------------------------
T["Bewertung: Summe aus Wert mal Gewicht"] = function()
	near(B.Score(B.Parse(1, "5 20 15 2 4 3 str5 sta5 armor100 crit2"), { str = 1, sta = 0.5, armor = 0.02 }), 5 + 2.5 + 2)
end

T["Bewertung: Waffen-DPS je nach Platz"] = function()
	local sword = B.Parse(1, "13 20 15 2 2 7 str4 dmin20 dmax30 speed2000")
	near(B.Score(sword, { str = 1, dps = 2 }), 4 + 25, "Waffenhand: volles DPS-Gewicht")
	near(B.Score(sword, { str = 1, dps = 2 }, true), 4 + 12.5, "Nebenhand: halbes DPS-Gewicht")
	near(B.Score(sword, { str = 1, dps = 2, ohDps = 0.5 }, true), 4 + 6.25, "Nebenhand: eigenes Gewicht, wenn vorhanden")
	local bow = B.Parse(2, "15 20 15 2 2 2 dmin10 dmax20 speed2000")
	near(B.Score(bow, { dps = 2, rdps = 3 }), 22.5, "Distanzwaffe: rdps")
	local shield = B.Parse(3, "14 20 15 2 4 6 sta4")
	near(B.Score(shield, { sta = 1, dps = 2 }, true), 4)
end

T["Bewertung: mehrere Zauberschulen zählen höchstens wie Zaubermacht"] = function()
	local robe = B.Parse(1, "20 20 15 2 4 1 spFrost10 spFire10")
	near(B.Score(robe, { sp = 1.1, spFrost = 1.1, spFire = 0.2 }), 11, "10 Frost + 10 Feuer, gedeckelt auf 10 × 1,1")
	near(B.Score(B.Parse(1, "20 20 15 2 4 1 spFire10"), { sp = 1.1, spFrost = 1.1, spFire = 0.2 }), 2)
end

---------------------------------------------------------------------------
-- Rangliste
---------------------------------------------------------------------------
T["Rangliste: Top 3, beste zuerst, mit Abstand zum Angelegten"] = function()
	setup()
	local eqp = { [5] = B.Get(6) } -- str1 -> 1 Punkt
	local horde = warrior(20, { side = 2 }) -- Gegenstand 5 kommt aus einer Horde-Quest
	local g = group(B.Rank(horde, eqp, { weights = W }), "chest")
	eq(ids(g.rows), "4,1,5", "nach Punkten sortiert, auf drei gekürzt")
	near(g.rows[1].score, 9.5); near(g.rows[1].old, 1); near(g.rows[1].delta, 8.5); near(g.rows[1].pct, 850)
	eq(g.rows[1].equipped, false); eq(g.rows[1].empty, false)
	eq(g.equipped[1].id, 6)
	eq(#group(B.Rank(horde, eqp, { weights = W, top = 10 }), "chest").rows, 4, "alle vier: 4, 1, 5 und das angelegte 6")
end

T["Rangliste: Angelegtes wird markiert und hat Abstand 0"] = function()
	setup()
	local g = group(B.Rank(warrior(), { [5] = B.Get(4) }, { weights = W }), "chest")
	eq(g.rows[1].id, 4); eq(g.rows[1].equipped, true); near(g.rows[1].delta, 0)
	near(g.rows[2].delta, 7.5 - 9.5, "schlechtere Gegenstände haben einen negativen Abstand")
end

T["Rangliste: leerer Platz"] = function()
	setup()
	local g = group(B.Rank(warrior(), {}, { weights = W }), "chest")
	eq(g.rows[1].empty, true); eq(g.rows[1].pct, nil); near(g.rows[1].delta, 9.5)
	eq(#g.equipped, 0)
end

T["Fraktion: Quests der anderen Seite zählen nicht"] = function()
	setup()
	local opts = { weights = W, top = 10 }
	eq(find(group(B.Rank(warrior(20, { side = 1 }), {}, opts), "chest").rows, 5), nil, "Allianz bekommt die Horde-Quest nicht")
	eq(find(group(B.Rank(warrior(20, { side = 2 }), {}, opts), "chest").rows, 5) ~= nil, true)
	eq(find(group(B.Rank(warrior(20, { side = 2 }), {}, opts), "chest").rows, 1) ~= nil, true, "Quests für beide Seiten bleiben")
end

T["Quests: Klassen-, Volks- und Level-Vorgabe"] = function()
	setup()
	eq(find(group(B.Rank(warrior(), {}, { weights = W, top = 10 }), "chest").rows, 6), nil, "Quest nur für Magier")
	local ring = function(p, ahead)
		return find(group(B.Rank(p, {}, { weights = W, top = 10, ahead = ahead }), "finger").rows, 24)
	end
	eq(ring(warrior(25)) ~= nil, true, "Level 25, Quest ab 24")
	eq(ring(warrior(23, { raceBit = 1 }), 2) ~= nil, true, "mit Vorschau")
	eq(ring(warrior(23), 0), nil, "Gegenstand braucht 25")
	eq(ring(warrior(25, { side = 2, raceBit = 2 })), nil, "falsche Seite")
	eq(ring(warrior(25, { side = nil, raceBit = 2 })), nil, "Volk steht nicht in der Maske")
end

T["Quellen: zu hohe Gegner und Quests zählen noch nicht"] = function()
	setup()
	local neck = function(level, ahead)
		return ids(group(B.Rank(warrior(level), {}, { weights = W, top = 10, ahead = ahead }), "neck").rows)
	end
	eq(neck(20), "", "Raid-Boss Stufe 63 und Quest Stufe 32 sind mit 20 außer Reichweite")
	eq(neck(27), "31", "Quest Stufe 32 ab Level 27 (5 Level Reichweite)")
	eq(neck(22, 5), "31", "die Vorschau zählt dazu")
	eq(neck(58), "30,31", "Boss Stufe 63 ab Level 58")
	eq(B.REACH, 5)
end

T["Quellen: Arten lassen sich ausblenden"] = function()
	setup()
	local rows = function(opts)
		opts.weights, opts.top = W, 10
		return group(B.Rank(warrior(), {}, opts), "chest").rows
	end
	eq(find(rows({}), 4) ~= nil, true)
	eq(find(rows({ dungeon = false }), 4), nil, "Dungeon aus")
	eq(find(rows({ dungeon = false }), 1) ~= nil, true, "Quest bleibt")
	eq(find(rows({ quest = false }), 1), nil, "Quest aus")
	local off = function(opts)
		opts.weights, opts.top = W, 10
		return group(B.Rank(warrior(), {}, opts), "offhand").rows
	end
	eq(find(off({}), 14) ~= nil, true)
	eq(find(off({ world = false }), 14), nil, "offene Welt aus")
	local main = function(opts)
		opts.weights, opts.top = W, 10
		return group(B.Rank(warrior(), {}, opts), "mainhand").rows
	end
	eq(find(main({}), 13) ~= nil, true)
	eq(find(main({ craft = false }), 13), nil, "Herstellung aus")
	eq(find(rows({}), 4).sources[1].npc, 500)
end

T["Ringe: Vergleich mit dem schwächeren, einzigartige nicht doppelt"] = function()
	setup()
	local eqp = { [11] = B.Get(20), [12] = B.Get(22) } -- 3 und 1 Punkt
	local g = group(B.Rank(warrior(), eqp, { weights = W, top = 10 }), "finger")
	eq(ids(g.rows), "23,21,20,22")
	near(g.rows[1].old, 1, "ersetzt wird der schwächere Ring")
	near(g.rows[1].delta, 7)
	eq(g.rows[3].equipped, true); eq(g.rows[4].equipped, true)
	local count = 0
	for _, r in ipairs(g.rows) do
		if r.id == 20 then count = count + 1 end
	end
	eq(count, 1, "der angelegte einzigartige Ring steht nur einmal da")
	eq(#g.equipped, 2)

	local one = group(B.Rank(warrior(), { [11] = B.Get(23) }, { weights = W, top = 10 }), "finger")
	eq(find(one.rows, 21).empty, true, "zweiter Ringplatz ist leer")
	near(find(one.rows, 21).old, 0)
end

---------------------------------------------------------------------------
-- Zweihand gegen Einhand plus Nebenhand
---------------------------------------------------------------------------
-- Punkte mit W: Zweihandaxt 10 + 16,7 × 2 = 43,4; Schwert 11: 4 + 25 = 29; Schwert 13: 6 + 30 = 36;
-- Schild 12: 2; Schild 14: 4

T["Zweihand: tritt gegen Waffenhand plus Schildhand an"] = function()
	setup()
	local eqp = { [16] = B.Get(11), [17] = B.Get(12) } -- 29 + 2 = 31
	local res = B.Rank(warrior(), eqp, { weights = W, top = 10 })
	local two = find(group(res, "mainhand").rows, 10)
	eq(two.twoHand, true)
	near(two.total, 43.4); near(two.old, 31, "verglichen wird mit dem ganzen Paar")
	near(two.delta, 12.4, "nicht 14,4 wie gegen die Waffenhand allein")
	near(two.pct, 12.4 / 31 * 100)
end

T["Zweihand: Einhandwaffe zählt zusammen mit der angelegten Schildhand"] = function()
	setup()
	local eqp = { [16] = B.Get(11), [17] = B.Get(12) }
	local res = B.Rank(warrior(), eqp, { weights = W, top = 10 })
	local main = group(res, "mainhand").rows
	local sword = find(main, 13)
	near(sword.score, 36); near(sword.total, 38, "36 + angelegter Schild 2"); near(sword.delta, 7)
	eq(sword.partner, nil)
	eq(ids(main), "10,13,11", "die Zweihandaxt (43,4) schlägt Schwert plus Schild (38)")
	local cur = find(main, 11)
	eq(cur.equipped, true); near(cur.delta, 0); near(cur.total, 31)

	local off = group(res, "offhand").rows
	near(find(off, 14).total, 4 + 29, "Schild + angelegte Waffenhand"); near(find(off, 14).delta, 2)
	eq(find(off, 12).equipped, true)
	eq(find(off, 11), nil, "ohne Beidhändigkeit keine Einhandwaffe in der Schildhand")
end

T["Zweihand angelegt: Einhandwaffe und Schild zählen als Paar"] = function()
	setup()
	local eqp = { [16] = B.Get(10) } -- 43,4
	local res = B.Rank(warrior(), eqp, { weights = W, top = 10 })
	local main = group(res, "mainhand").rows
	local sword = find(main, 13)
	eq(sword.partner, 14, "bester Schild aus der Liste als Partner")
	near(sword.total, 36 + 4); near(sword.old, 43.4); near(sword.delta, -3.4)
	eq(find(main, 10).equipped, true); near(find(main, 10).delta, 0)
	eq(ids(main), "10,13,11")

	local shield = find(group(res, "offhand").rows, 14)
	eq(shield.partner, 13, "beste Einhandwaffe als Partner, nie die Zweihandwaffe")
	near(shield.total, 40); near(shield.delta, -3.4)
end

T["Zweihand: ein starkes Paar schlägt die Zweihandwaffe"] = function()
	setup()
	local data = B.Data()
	data.items[13] = "13 20 15 2 2 7 str20 dmin24 dmax36 speed2000" -- 50 Punkte
	B.SetData(data)
	local res = B.Rank(warrior(), { [16] = B.Get(10) }, { weights = W, top = 10 })
	local main = group(res, "mainhand").rows
	eq(main[1].id, 13); near(main[1].total, 54); near(main[1].delta, 10.6)
end

T["Beidhändigkeit: Einhandwaffe in der Nebenhand mit halbem DPS-Gewicht"] = function()
	setup()
	local res = B.Rank(warrior(20, { dualWield = true }), { [16] = B.Get(11) }, { weights = W, top = 10 })
	local off = find(group(res, "offhand").rows, 13)
	near(off.score, 6 + 15, "15 DPS × 2 × 0,5"); near(off.total, 21 + 29)
	eq(find(group(res, "offhand").rows, 11), nil, "die angelegte Waffenhand wird nicht für die Nebenhand vorgeschlagen")
end

T["Distanz: eigener Platz mit rdps"] = function()
	setup()
	local g = group(B.Rank(warrior(), {}, { weights = W }), "ranged")
	eq(g.rows[1].id, 15); near(g.rows[1].score, 2 + 7.5)
end

return T
