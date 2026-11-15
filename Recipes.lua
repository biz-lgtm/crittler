-- Rezepte: wer kann was herstellen?
-- Die eigenen Rezepte lassen sich nur lesen, solange das Berufsfenster offen ist. Dann werden
-- sie gespeichert; die Anzahl geht mit der Berufe-Nachricht ("PR") an alle. Wer eine Liste
-- noch nicht kennt, fragt sie ab ("RQ"), die Antwort ("RC") kommt in Häppchen bei allen an.
-- Moderner Client: Rezept-IDs (kurz, Name wird beim Empfänger nachgeschlagen),
-- Classic-Client: Rezeptnamen.
local ADDON, ns = ...

local MAX = 800
local buffers, asked, lastReply = {}, {}, {}
local nameCache, iconCache = {}, {}

local function Clean(s)
	return strtrim((tostring(s):gsub("[%^,:=|]", " ")))
end

local function Count(rec)
	return rec and #(rec.ids or rec.names or {}) or 0
end

-- Gespeicherte Rezeptlisten eines Mitglieds: { [Beruf] = { t = Zeit, ids = {...} } } oder names
local function RecordsOf(m)
	if m.name == ns.me then return ns.cdb.recipes or {} end
	return m.recipes or {}
end

local function RecipeName(id)
	local n = nameCache[id]
	if n then return n end
	pcall(function()
		if C_Spell and C_Spell.GetSpellName then
			n = C_Spell.GetSpellName(id)
		elseif GetSpellInfo then
			n = GetSpellInfo(id)
		end
	end)
	if type(n) ~= "string" or n == "" or ns.IsSecret(n) then return nil end
	nameCache[id] = n
	return n
end

local function RecipeIcon(id)
	local tex = iconCache[id]
	if tex == nil then
		pcall(function()
			if C_Spell and C_Spell.GetSpellTexture then
				tex = C_Spell.GetSpellTexture(id)
			elseif GetSpellTexture then
				tex = GetSpellTexture(id)
			end
		end)
		if ns.IsSecret(tex) then tex = nil end
		iconCache[id] = tex or false
	end
	return tex or nil
end

-- Anzahl der eigenen erfassten Rezepte für einen Beruf (für die Berufe-Nachricht)
function ns:RecipeCount(prof)
	if not ns.cdb or not ns.cdb.recipes then return 0 end
	prof = Clean(prof)
	for key, rec in pairs(ns.cdb.recipes) do
		if Clean(key) == prof then return Count(rec) end
	end
	return 0
end

---------------------------------------------------------------------------
-- Eigene Rezepte erfassen
---------------------------------------------------------------------------
local function Save(prof, ids, names)
	if type(prof) ~= "string" or prof == "" or ns.IsSecret(prof) then return end
	local list = ids or names
	if not list or #list == 0 then return end
	table.sort(list)
	local old = ns.cdb.recipes[prof]
	local oldList = old and (old.ids or old.names)
	if oldList and table.concat(oldList, ",") == table.concat(list, ",") then return end
	ns.cdb.recipes[prof] = { t = time(), ids = ids, names = names }
	lastReply[Clean(prof)] = nil
	if ns.SendProfessions then ns:SendProfessions() end -- die Anzahl hat sich geändert
	ns:RefreshPanel()
	ns:RefreshUI()
end

local function ScanModern()
	local T = C_TradeSkillUI
	if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo) then return false end
	-- fremde Berufsfenster (Link im Chat, Gilde, NPC) nicht als eigene Rezepte speichern
	if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
		or (T.IsNPCCrafting and T.IsNPCCrafting()) then
		return true
	end
	local prof
	if T.GetBaseProfessionInfo then
		local info = T.GetBaseProfessionInfo()
		prof = info and info.professionName
	end
	if not prof and T.GetTradeSkillLine then prof = select(2, T.GetTradeSkillLine()) end
	local all = T.GetAllRecipeIDs()
	if type(all) ~= "table" then return true end
	local ids = {}
	for _, id in ipairs(all) do
		local info = T.GetRecipeInfo(id)
		if info and info.learned and #ids < MAX then
			tinsert(ids, id)
			if type(info.name) == "string" and not ns.IsSecret(info.name) then nameCache[id] = info.name end
		end
	end
	Save(prof, ids, nil)
	return true
end

local function ScanClassic()
	if not (GetNumTradeSkills and GetTradeSkillInfo and GetTradeSkillLine) then return end
	if IsTradeSkillLinked and IsTradeSkillLinked() then return end
	local prof = GetTradeSkillLine()
	if prof == "UNKNOWN" then return end
	local names = {}
	for i = 1, GetNumTradeSkills() do
		local name, kind = GetTradeSkillInfo(i)
		if type(name) == "string" and kind ~= "header" and kind ~= "subheader" and #names < MAX then
			tinsert(names, Clean(name))
		end
	end
	Save(prof, nil, names)
end

-- Classic: Verzauberkunst hat ein eigenes Fenster
local function ScanCraft()
	if not (GetNumCrafts and GetCraftInfo and GetCraftDisplaySkillLine) then return end
	local prof = GetCraftDisplaySkillLine()
	local names = {}
	for i = 1, GetNumCrafts() do
		local name, _, kind = GetCraftInfo(i)
		if type(name) == "string" and kind ~= "header" and #names < MAX then
			tinsert(names, Clean(name))
		end
	end
	Save(prof, nil, names)
end

local function Debounced(fn)
	local pending = false
	return function()
		if pending or not ns.cdb then return end
		pending = true
		C_Timer.After(1, function()
			pending = false
			if not ns:InGuild() then return end
			pcall(fn)
		end)
	end
end

local scanTrade = Debounced(function()
	if not ScanModern() then ScanClassic() end
end)
local scanCraft = Debounced(ScanCraft)

ns:On("TRADE_SKILL_SHOW", scanTrade)
ns:On("TRADE_SKILL_LIST_UPDATE", scanTrade)
ns:On("TRADE_SKILL_DATA_SOURCE_CHANGED", scanTrade)
ns:On("TRADE_SKILL_UPDATE", scanTrade)
ns:On("NEW_RECIPE_LEARNED", scanTrade)
ns:On("CRAFT_SHOW", scanCraft)
ns:On("CRAFT_UPDATE", scanCraft)

---------------------------------------------------------------------------
-- Austausch
---------------------------------------------------------------------------
local function SendRecipes(prof, rec)
	local src = rec.ids or rec.names
	local chunks, chunk = {}, ""
	for _, v in ipairs(src) do
		local s = tostring(v)
		if chunk ~= "" and #chunk + #s > 180 then
			tinsert(chunks, chunk)
			chunk = ""
		end
		chunk = chunk == "" and s or (chunk .. "," .. s)
	end
	tinsert(chunks, chunk)
	for i, c in ipairs(chunks) do
		ns:SendLow("RC", prof, i, #chunks, rec.ids and "i" or "n", c)
	end
end

-- "RQ": jemand möchte meine Rezepte für einen Beruf
ns:Handle("RQ", function(name, isMe, target, prof)
	if isMe or not ns:IsMe(target) or not prof or not ns.cdb.recipes then return end
	for key, rec in pairs(ns.cdb.recipes) do
		if Clean(key) == prof and Count(rec) > 0 then
			-- die Antwort geht an alle, deshalb reicht eine pro Minute
			if lastReply[prof] and GetTime() - lastReply[prof] < 60 then return end
			lastReply[prof] = GetTime()
			SendRecipes(prof, rec)
			return
		end
	end
end)

ns:Handle("RC", function(name, isMe, prof, i, n, mode, list)
	if isMe or not prof or prof == "" then return end
	i, n = tonumber(i), tonumber(n)
	if not i or not n then return end
	local key = name .. "#" .. prof
	if i == 1 then buffers[key] = {} end
	local buf = buffers[key]
	if not buf then return end
	if list and list ~= "" then
		for _, entry in ipairs({ strsplit(",", list) }) do
			local v = entry
			if mode == "i" then v = tonumber(entry) end
			if v and v ~= "" and #buf < MAX then tinsert(buf, v) end
		end
	end
	if i == n then
		buffers[key] = nil
		local m = ns:Member(name)
		m.recipes = m.recipes or {}
		m.recipes[prof] = { t = time(), ids = mode == "i" and buf or nil, names = mode ~= "i" and buf or nil }
		ns:RefreshPanel()
		ns:RefreshUI()
	end
end)

function ns:RequestRecipes(name, prof)
	local key = name .. "#" .. prof
	if asked[key] and GetTime() - asked[key] < 60 then return end
	asked[key] = GetTime()
	ns:Send("RQ", name, prof)
end

-- Angekündigte Anzahl für einen Beruf (aus der Berufe-Nachricht)
local function Announced(m, prof)
	if m.name == ns.me then return ns:RecipeCount(prof) end
	for _, p in ipairs(m.profs or {}) do
		if p.n == prof then return p.c or 0 end
	end
	return 0
end

function ns:AnnouncedRecipes(m, prof)
	return Announced(m, prof)
end

-- Wird nach jeder Berufe-Nachricht aufgerufen: fehlende oder veraltete Listen nachladen.
-- Die zufällige Wartezeit sorgt dafür, dass nicht alle gleichzeitig dieselbe Liste anfragen.
function ns:SyncRecipes(name)
	local m = ns.db.members[name]
	if not m or name == ns.me then return end
	for _, p in ipairs(m.profs or {}) do
		local prof = p.n
		if (p.c or 0) > 0 and Count(RecordsOf(m)[prof]) ~= p.c then
			C_Timer.After(5 + random() * 25, function()
				local now = ns.db.members[name]
				if not now or not ns:IsOnline(name) then return end
				local want = Announced(now, prof)
				if want > 0 and Count(RecordsOf(now)[prof]) ~= want then
					ns:RequestRecipes(name, prof)
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Anzeige und Suche
---------------------------------------------------------------------------
-- Liste { { n = Name, id = Rezept-ID oder nil } } für einen gespeicherten Beruf
local function Entries(rec)
	local out = {}
	if rec.ids then
		for _, id in ipairs(rec.ids) do
			tinsert(out, { n = RecipeName(id) or ("Rezept " .. id), id = id })
		end
	else
		for _, n in ipairs(rec.names or {}) do
			tinsert(out, { n = n })
		end
	end
	return out
end

local function RecipeInfo(name, prof, filter)
	local m = ns.db.members[name]
	if not m then return nil end
	local rec = RecordsOf(m)[prof]
	local info = { title = prof, search = true, rows = {} }
	if not rec then
		info.search = false
		info.sub = m.name
		if name == ns.me then
			info.empty = "Öffne einmal dein Berufsfenster, dann werden deine Rezepte erfasst und für alle sichtbar."
		elseif Announced(m, prof) > 0 then
			info.empty = ns:IsOnline(name) and "Rezepte werden abgefragt …"
				or ("Die Rezepte werden abgefragt, sobald " .. m.name .. " online ist.")
		else
			info.empty = m.name .. " hat das Berufsfenster seit dem Update noch nicht geöffnet. Erst dann sind die Rezepte bekannt."
		end
		return info
	end
	info.sub = format("%s · %d Rezepte · Stand %s", m.name, Count(rec), date("%d.%m. %H:%M", rec.t or time()))
	filter = (filter and filter ~= "") and strlower(filter) or nil
	local list = Entries(rec)
	table.sort(list, function(a, b) return a.n < b.n end)
	for _, e in ipairs(list) do
		if not filter or strlower(e.n):find(filter, 1, true) then
			local id = e.id
			tinsert(info.rows, { icon = id and RecipeIcon(id) or nil, text = e.n,
				tip = id and function(tooltip) tooltip:SetSpellByID(id) end or nil })
		end
	end
	info.empty = "Kein Rezept gefunden."
	return info
end

function ns:ShowRecipes(name, prof)
	local m = ns.db.members[name]
	if not m then return end
	if name ~= ns.me and ns:IsOnline(name) then
		local want = Announced(m, prof)
		if want > 0 and Count(RecordsOf(m)[prof]) ~= want then ns:RequestRecipes(name, prof) end
	end
	ns:OpenPanel(function(filter) return RecipeInfo(name, prof, filter) end)
end

-- Wer kann etwas herstellen, dessen Name den Text enthält?
-- Liefert { { n = Rezept, prof = Beruf, who = { Namen } }, ... } und ob es mehr Treffer gab.
function ns:FindRecipes(text, limit)
	text = strlower(strtrim(text or ""))
	local out, byName = {}, {}
	if #text < 3 then return out, false end
	for name, m in pairs(ns.db.members) do
		for prof, rec in pairs(RecordsOf(m)) do
			for _, e in ipairs(Entries(rec)) do
				if strlower(e.n):find(text, 1, true) then
					local hit = byName[e.n]
					if not hit then
						hit = { n = e.n, prof = prof, who = {}, seen = {} }
						byName[e.n] = hit
						tinsert(out, hit)
					end
					if not hit.seen[name] then
						hit.seen[name] = true
						tinsert(hit.who, name)
					end
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.n < b.n end)
	local more = false
	if limit and #out > limit then
		more = true
		for i = #out, limit + 1, -1 do
			out[i] = nil
		end
	end
	for _, hit in ipairs(out) do
		table.sort(hit.who)
	end
	return out, more
end

-- /crit rezept <text>
function ns:PrintRecipes(text)
	text = strtrim(text or "")
	if #text < 3 then
		ns:Print("Benutzung: /crit rezept <mindestens 3 Buchstaben>, z. B. /crit rezept trank")
		return
	end
	local hits, more = ns:FindRecipes(text, 15)
	if #hits == 0 then
		ns:Print("Kein Crittler kann etwas Passendes herstellen (bekannt sind nur Rezepte, deren Besitzer das Berufsfenster schon geöffnet hat).")
		return
	end
	ns:Print("Rezepte:")
	for _, hit in ipairs(hits) do
		print(format("  |cffffd100%s|r (%s): %s", hit.n, hit.prof, table.concat(hit.who, ", ")))
	end
	if more then print("  … und weitere. Bitte genauer suchen.") end
end

ns:OnReady(function()
	ns.cdb.recipes = ns.cdb.recipes or {}
end)
