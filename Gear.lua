-- Ausrüstung: jeder kann sich die angelegten Gegenstände der anderen ansehen.
-- Die eigene Ausrüstung geht beim Einloggen und nach einem Wechsel an alle ("GE").
-- Wer die Ausrüstung von jemandem öffnet, fragt zusätzlich den aktuellen Stand ab ("GQ").
-- Verschickt wird pro Platz nur der Gegenstands-Code ("item:1234:..."), kein fertiger Link.
local ADDON, ns = ...

-- Reihenfolge wie im Charakterfenster; 4 (Hemd) und 19 (Wappenrock) fehlen absichtlich
local SLOTS = {
	{ 1, "Kopf" }, { 2, "Hals" }, { 3, "Schultern" }, { 15, "Rücken" }, { 5, "Brust" },
	{ 9, "Handgelenke" }, { 10, "Hände" }, { 6, "Taille" }, { 7, "Beine" }, { 8, "Füße" },
	{ 11, "Ring 1" }, { 12, "Ring 2" }, { 13, "Schmuck 1" }, { 14, "Schmuck 2" },
	{ 16, "Waffenhand" }, { 17, "Schildhand" }, { 18, "Distanz" },
}
local VALID = {}
for _, s in ipairs(SLOTS) do
	VALID[s[1]] = true
end

local buffers = {}
local lastSent, lastReply = nil, 0

-- Eigene Ausrüstung als { [Platz] = "item:..." } oder nil, wenn sie gerade nicht lesbar ist
local function Collect()
	local out, readable = {}, true
	local ok = pcall(function()
		for _, s in ipairs(SLOTS) do
			local link = GetInventoryItemLink("player", s[1])
			if ns.IsSecret(link) then
				readable = false
				return
			end
			local code = type(link) == "string" and link:match("|H(item:[%-%d:]+)|h")
			if code then out[s[1]] = (code:gsub(":+$", "")) end
		end
	end)
	if not ok or not readable then return nil end
	return out
end

-- force = true: auch senden, wenn sich nichts geändert hat (Antwort auf eine Abfrage)
function ns:SendGear(force)
	if not ns.db or not ns:CanSend() then return end
	local gear = Collect()
	if not gear then return end
	local m = ns:Member(ns.me)
	m.gear, m.gearTime = gear, time()
	local chunks, chunk, all = {}, "", {}
	for _, s in ipairs(SLOTS) do
		local code = gear[s[1]]
		if code then
			local entry = s[1] .. "=" .. code
			tinsert(all, entry)
			if chunk ~= "" and #chunk + #entry > 200 then
				tinsert(chunks, chunk)
				chunk = ""
			end
			chunk = chunk == "" and entry or (chunk .. "," .. entry)
		end
	end
	tinsert(chunks, chunk)
	local key = table.concat(all, ",")
	if not force and key == lastSent then return end
	lastSent = key
	for i, c in ipairs(chunks) do
		ns:SendLow("GE", i, #chunks, c)
	end
end

ns:Handle("GE", function(name, isMe, i, n, list)
	if isMe then return end
	i, n = tonumber(i), tonumber(n)
	if not i or not n then return end
	if i == 1 then buffers[name] = {} end
	local buf = buffers[name]
	if not buf then return end
	if list and list ~= "" then
		for _, entry in ipairs({ strsplit(",", list) }) do
			local slot, code = strsplit("=", entry, 2)
			slot = tonumber(slot)
			if slot and VALID[slot] and code and #code <= 200 and code:match("^item:[%-%d:]+$") then
				buf[slot] = code
			end
		end
	end
	if i == n then
		local m = ns:Member(name)
		m.gear, m.gearTime = buf, time()
		buffers[name] = nil
		ns:RefreshPanel()
	end
end)

-- "GQ": jemand möchte meine Ausrüstung sehen
ns:Handle("GQ", function(name, isMe, target)
	if isMe or not ns:IsMe(target) then return end
	if GetTime() - lastReply < 20 then return end
	lastReply = GetTime()
	ns:SendGear(true)
end)

---------------------------------------------------------------------------
-- Anzeige
---------------------------------------------------------------------------
local function ItemInfo(code)
	local name, quality, icon, level
	pcall(function()
		local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		if get then
			local n, _, q, l, _, _, _, _, _, tex = get(code)
			name, quality, level, icon = n, q, l, tex
		end
		local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
		if detailed then level = detailed(code) or level end
		if not icon then
			local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
			if instant then icon = select(5, instant(code)) end
		end
	end)
	if ns.IsSecret(name) or type(name) ~= "string" then name = nil end
	return name, quality, icon, tonumber(level)
end

local function GearInfo(name)
	local m = ns.db.members[name]
	if not m then return nil end
	local gear, out = m.gear, {}
	local info = { title = m.name, labelW = 80, rows = out }
	if not gear then
		if name ~= ns.me and ns:IsOnline(name) then
			info.sub = "Ausrüstung wird abgefragt …"
			info.empty = "Kommt nach ein paar Sekunden nichts an, hat " .. m.name .. " noch eine ältere Version des Addons."
		else
			info.sub = "Ausrüstung"
			info.empty = "Noch nichts gespeichert. Die Ausrüstung wird abgefragt, sobald " .. m.name .. " online ist."
		end
		return info
	end
	info.sub = format("Ausrüstung%s · Stand %s", m.ilvl and (" · Stufe " .. m.ilvl) or "", date("%d.%m. %H:%M", m.gearTime or time()))
	for _, s in ipairs(SLOTS) do
		local code = gear[s[1]]
		if code then
			local itemName, quality, icon, level = ItemInfo(code)
			local text = "|cff888888wird geladen …|r"
			if itemName then
				local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or -1]
				text = (c and c.hex) and (c.hex .. itemName .. "|r") or itemName
			end
			tinsert(out, { icon = icon, label = s[2], text = text, right = level and tostring(level) or "",
				tip = function(tooltip) tooltip:SetHyperlink(code) end })
		elseif s[1] ~= 18 then -- Distanz gibt es nicht in jedem Client
			tinsert(out, { label = s[2], text = "|cff555555leer|r" })
		end
	end
	return info
end

function ns:ShowGear(name)
	local m = ns.db.members[name]
	if not m then return end
	if name == ns.me then
		local gear = Collect()
		if gear then m.gear, m.gearTime = gear, time() end
	elseif ns:IsOnline(name) and (not m.gearTime or time() - m.gearTime > 120) then
		ns:Send("GQ", name)
	end
	ns:OpenPanel(function() return GearInfo(name) end)
end

-- Gegenstandsdaten werden vom Server nachgeladen: Liste dann neu zeichnen
local refreshPending = false
ns:On("GET_ITEM_INFO_RECEIVED", function()
	if refreshPending then return end
	refreshPending = true
	C_Timer.After(0.5, function()
		refreshPending = false
		ns:RefreshPanel()
	end)
end)

local sendPending = false
ns:On("PLAYER_EQUIPMENT_CHANGED", function()
	if sendPending then return end
	sendPending = true
	C_Timer.After(15, function()
		sendPending = false
		ns:SendGear()
	end)
end)
