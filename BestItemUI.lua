-- Best Item: Fenster. Pro Platz die besten Gegenstände mit Quelle und Abstand zum Angelegten,
-- dazu die Einstellungen (Spezialisierung, Level-Vorschau, Quellen, eigene Gewichte).
-- Die Berechnung steht in BestItem.lua. Im Kampf wird nichts berechnet und nichts geladen.
local ADDON, ns = ...

local B, L = ns.BestItem, ns.BestItemLocale

local WIDTH, HEIGHT = 640, 560
local PAD, ROW_H = 14, 22
local W = WIDTH - PAD * 2
local LIST_TOP, FOOTER_H = 122, 28
local VISIBLE = floor((HEIGHT - LIST_TOP - FOOTER_H) / ROW_H)
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GERMAN = GetLocale and GetLocale() == "deDE"

local frame
local list, offset = {}, 0
local view = "list" -- "list" oder "weights"
local message -- Hinweis statt Liste (Kampf, fehlende Daten)
local result -- letztes Ergebnis von B.Compute()
local weightKey -- "KLASSE:spec" für die eigenen Gewichte
local pendingItems, redrawPending, refreshPending, afterCombat = {}, false, false, false
local Fill, Refresh

---------------------------------------------------------------------------
-- Bausteine (gleiche Optik wie das Hauptfenster)
---------------------------------------------------------------------------
local function Skin(f, r, g, b, a)
	f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	f:SetBackdropColor(r, g, b, a)
	f:SetBackdropBorderColor(0, 0, 0, 1)
end

local function FS(parent, font, width, justify)
	local s = parent:CreateFontString(nil, "OVERLAY", font)
	if width then s:SetWidth(width) end
	s:SetJustifyH(justify or "LEFT")
	s:SetWordWrap(false)
	return s
end

local function FlatButton(parent, w, h, label, tip)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	Skin(b, 0.14, 0.14, 0.18, 1)
	b.text = FS(b, "GameFontHighlightSmall", w - 8, "CENTER")
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.text:SetText(label or "")
	b:SetScript("OnEnter", function(self)
		self:SetBackdropColor(0.24, 0.22, 0.14, 1)
		local text = type(self.tip) == "function" and self.tip() or self.tip
		if text then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
			GameTooltip:AddLine(text, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self)
		self:SetBackdropColor(0.14, 0.14, 0.18, 1)
		GameTooltip:Hide()
	end)
	b.tip = tip
	return b
end

local function SetOn(button, on)
	if on then
		button.text:SetTextColor(1, 0.82, 0)
	else
		button.text:SetTextColor(0.5, 0.5, 0.5)
	end
end

---------------------------------------------------------------------------
-- Namen und Texte
---------------------------------------------------------------------------
local function QueueRedraw()
	if redrawPending then return end
	redrawPending = true
	C_Timer.After(0.3, function()
		redrawPending = false
		if frame and frame:IsShown() then Fill() end
	end)
end

-- Name, Link, Qualität und Icon kommen vom Client und werden bei Bedarf nachgeladen.
-- In der Datenbank stehen sie absichtlich nicht.
local function ItemInfo(id, link)
	local name, itemLink, quality, icon
	pcall(function()
		local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
		local n, l, q, _, _, _, _, _, _, tex = get(link or id)
		name, itemLink, quality, icon = n, l, q, tex
		if not icon and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
	end)
	if ns.IsSecret(name) or type(name) ~= "string" then name = nil end
	if ns.IsSecret(itemLink) or type(itemLink) ~= "string" then itemLink = nil end
	if ns.IsSecret(icon) then icon = nil end
	if not name and not pendingItems[id] then
		pendingItems[id] = true
		pcall(function()
			local item = Item:CreateFromItemID(id)
			if not item:IsItemEmpty() then item:ContinueOnItemLoad(QueueRedraw) end
		end)
	end
	return name, itemLink, quality, icon
end

local function Colored(name, quality)
	local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or -1]
	if c and c.hex then return c.hex .. name .. "|r" end
	return name
end

local function ItemText(rec, link)
	local name = ItemInfo(rec.id, link)
	if not name then return "|cff888888" .. L.loading .. "|r" end
	return Colored(name, rec.quality)
end

local function NpcName(id)
	local db = B.Data()
	return (GERMAN and db.npcsDE[id]) or db.npcs[id] or format(L.unknownNpc, id)
end

local function AreaName(id, fallback)
	local name
	pcall(function()
		name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
	end)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then name = nil end
	return name or fallback
end

local function QuestName(q)
	local name
	pcall(function()
		name = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q.id)
	end)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then name = nil end
	return name or q.name
end

local function ProfName(line)
	local name
	pcall(function()
		name = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and C_TradeSkillUI.GetTradeSkillDisplayName(line)
	end)
	if ns.IsSecret(name) or type(name) ~= "string" or name == "" then name = nil end
	return name or L.prof[line] or L.profession
end

local function Number(n)
	local s = format("%.1f", n):gsub("%.0$", "")
	if GERMAN then s = s:gsub("%.", ",") end
	return s
end

-- long = mit Zone und Zusätzen (für den Tooltip)
local function SourceText(s, long)
	local db = B.Data()
	if s.kind == "quest" then
		local q = B.Quest(s.quest)
		if not q then return L.srcQuest end
		local zone = long and q.zone > 0 and AreaName(q.zone, db.zones[q.zone])
		local text = zone and format(L.questLineZone, QuestName(q), zone) or format(L.questLine, QuestName(q))
		if long and q.dungeon then text = text .. " · " .. L.questDungeon end
		if long and q.req > 1 then text = text .. " · " .. format(L.questLevel, q.req) end
		return text
	elseif s.kind == "drop" then
		local rate = s.rate > 0 and format(L.rate, Number(s.rate / 100)) or L.rateUnknown
		if s.area > 0 then
			local area = AreaName(s.area, db.areas[s.area]) or format(L.unknownArea, s.area)
			return format(L.dropLineRate, NpcName(s.npc), area, rate)
		end
		return format(L.worldLine, NpcName(s.npc), rate)
	elseif s.kind == "craft" then
		if s.skill > 0 then return format(L.craftLineSkill, ProfName(s.prof), s.skill) end
		return format(L.craftLine, ProfName(s.prof))
	end
	return ""
end

local function SpecLabel(res)
	local name = L.spec[res.spec] or res.spec
	if res.specSource == "setting" then return format(L.specSet, name) end
	if res.specSource == "talents" then return format(L.specAuto, name) end
	return format(L.specDefault, name)
end

local function ClassName(class)
	return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class or ""]) or class or ""
end

---------------------------------------------------------------------------
-- Liste aufbauen
---------------------------------------------------------------------------
-- Link des angelegten Gegenstands (mit Zufallsverzauberung), damit Name und Tooltip stimmen
local function EquippedLink(res, group, id)
	for _, slot in ipairs(group.slots) do
		local link = res.links[slot]
		if link and link:find("item:" .. id .. ":", 1, true) then return link end
	end
end

local function BuildItems(res)
	list = {}
	for _, g in ipairs(res.groups) do
		tinsert(list, { kind = "head", group = g })
		if #g.rows == 0 then tinsert(list, { kind = "text", text = L.none }) end
		for _, r in ipairs(g.rows) do
			tinsert(list, { kind = "item", row = r, group = g, link = r.equipped and EquippedLink(res, g, r.id) or nil })
		end
	end
end

local function BuildWeights(res)
	list = {}
	weightKey = res.player.class .. ":" .. res.spec
	local defaults = B.WeightsFor(res.player.class, res.spec, res.player.level) or {}
	for _, stat in ipairs(B.Data().stats) do
		tinsert(list, { kind = "weight", stat = stat, default = defaults[stat] or 0 })
	end
end

local function CustomWeight(stat)
	local custom = weightKey and B.Settings().weights[weightKey]
	return custom and custom[stat]
end

---------------------------------------------------------------------------
-- Zeilen zeichnen
---------------------------------------------------------------------------
local function PercentText(r)
	if r.equipped then return "|cffffd100" .. L.equipped .. "|r" end
	if r.empty then return "|cff40e050" .. L.new .. "|r" end
	if not r.pct then return format("|cff40e050+%s|r", Number(r.delta)) end
	local pct = floor(r.pct + (r.pct >= 0 and 0.5 or -0.5))
	if pct > 999 then return "|cff40e050+999 %|r" end
	if pct > 0 then return format("|cff40e050+%d %%|r", pct) end
	if pct == 0 then return "|cff888888±0 %|r" end
	return format("|cffc06a55%d %%|r", pct)
end

local function EquippedText(g)
	if #g.equipped == 0 then return "|cff666666" .. L.emptySlot .. "|r" end
	local names = {}
	for _, rec in ipairs(g.equipped) do
		tinsert(names, ItemText(rec, EquippedLink(result, g, rec.id)))
	end
	return "|cff888888" .. format(L.equippedIs, table.concat(names, "|cff888888, |r"))
end

Fill = function()
	if not frame then return end
	offset = math.max(0, math.min(offset, #list - VISIBLE))
	frame.message:SetText(message or "")
	local level = result and result.player.level or 0
	for i, r in ipairs(frame.rows) do
		local d = not message and list[offset + i] or nil
		r.data = d
		if not d then
			r:Hide()
		else
			local kind = d.kind
			r.icon:Hide()
			r.edit:SetShown(kind == "weight")
			r.level:SetText("")
			r.right:SetText("")
			r.source:SetText("")
			r.bg:SetShown(kind ~= "head" and (offset + i) % 2 == 1)
			r.headBg:SetShown(kind == "head")
			r.name:ClearAllPoints()
			if kind == "head" then
				r.name:SetPoint("LEFT", r, "LEFT", 8, 0)
				r.name:SetWidth(110)
				r.name:SetText("|cffffd100" .. (L.slot[d.group.key] or d.group.key) .. "|r")
				r.source:SetText(EquippedText(d.group))
			elseif kind == "item" then
				local row = d.row
				local name, link, _, icon = ItemInfo(row.id, d.link)
				d.itemLink = d.link or link
				r.icon:SetTexture(icon)
				r.icon:SetShown(icon ~= nil)
				r.name:SetPoint("LEFT", r, "LEFT", 30, 0)
				r.name:SetWidth(218)
				local text = name and Colored(name, row.rec.quality) or ("|cff888888" .. L.loading .. "|r")
				if row.twoHand then text = text .. " |cff888888(" .. L.twoHand .. ")|r" end
				r.name:SetText(text)
				if row.minLevel > 0 then
					r.level:SetText(row.minLevel > level and ("|cffffa040" .. row.minLevel .. "|r") or tostring(row.minLevel))
				end
				local first = row.sources[1]
				if first then
					local more = #row.sources > 1 and format(" |cff888888+%d|r", #row.sources - 1) or ""
					r.source:SetText(SourceText(first) .. more)
				end
				r.right:SetText(PercentText(row))
			elseif kind == "weight" then
				r.name:SetPoint("LEFT", r, "LEFT", 8, 0)
				r.name:SetWidth(240)
				r.name:SetText(L.stat[d.stat] or d.stat)
				r.source:SetText("|cff888888" .. format(L.weightsDefault, Number(d.default)) .. "|r")
				r.edit.stat = d.stat
				if not r.edit:HasFocus() then
					local custom = CustomWeight(d.stat)
					r.edit:SetText(custom and Number(custom) or "")
				end
			else
				r.name:SetPoint("LEFT", r, "LEFT", 30, 0)
				r.name:SetWidth(W - 40)
				r.name:SetText("|cff888888" .. (d.text or "") .. "|r")
			end
			r:Show()
		end
	end
	if not message and #list > VISIBLE then
		frame.pos:SetText(format("%d – %d / %d", offset + 1, math.min(offset + VISIBLE, #list), #list))
		local h = VISIBLE * ROW_H
		local th = math.max(24, h * VISIBLE / #list)
		frame.thumb:SetHeight(th)
		frame.thumb:ClearAllPoints()
		frame.thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -(LIST_TOP + (h - th) * offset / (#list - VISIBLE)))
		frame.thumb:Show()
	else
		frame.pos:SetText("")
		frame.thumb:Hide()
	end
end

---------------------------------------------------------------------------
-- Kopf und Knöpfe
---------------------------------------------------------------------------
local function UpdateControls()
	local s = B.Settings()
	local onList = view == "list"
	if result then
		frame.subtitle:SetText(format(L.subtitle, ClassName(result.player.class), SpecLabel(result), result.player.level))
	else
		frame.subtitle:SetText("")
	end
	frame.specBtn.text:SetText(s.spec and format(L.btnSpec, L.spec[s.spec] or s.spec) or L.btnSpecAuto)
	frame.aheadBtn.text:SetText(s.ahead > 0 and format(L.btnAhead, s.ahead) or L.btnAhead0)
	frame.weightsBtn.text:SetText(onList and L.btnWeights or L.btnBack)
	SetOn(frame.weightsBtn, not onList or (result ~= nil and result.custom ~= nil))
	frame.aheadBtn:SetShown(onList)
	frame.resetBtn:SetShown(not onList)
	for key, b in pairs(frame.sourceBtns) do
		b:SetShown(onList)
		SetOn(b, s[key])
	end
	frame.colLevel:SetShown(onList and not message)
	if onList then
		frame.hint:SetText("")
	elseif result then
		frame.hint:SetText(format("|cffffd100" .. L.weightsTitle .. "|r\n", ClassName(result.player.class),
			L.spec[result.spec] or result.spec) .. L.weightsInfo)
	end
	local meta = B.Data() and B.Data().meta
	frame.footer:SetText(meta and format(L.footer, meta.generated or "?") or "")
end

Refresh = function()
	if not frame or not frame:IsShown() then return end
	if InCombatLockdown and InCombatLockdown() then
		-- Im Kampf bleibt stehen, was schon da ist; gerechnet wird danach
		afterCombat = true
		if #list == 0 then message = L.msgCombat end
		UpdateControls()
		Fill()
		return
	end
	local res, why = B.Compute()
	result, message = res, nil
	if not res then
		list = {}
		message = (why == "combat" and L.msgCombat) or (why == "missing" and L.msgMissing)
			or (why == "gear" and L.msgGear) or L.msgClass
		if why == "combat" then afterCombat = true end
	elseif view == "weights" then
		BuildWeights(res)
	else
		BuildItems(res)
	end
	UpdateControls()
	Fill()
end

local function QueueRefresh()
	if refreshPending then return end
	refreshPending = true
	C_Timer.After(0.5, function()
		refreshPending = false
		Refresh()
	end)
end

local function Changed()
	B.Invalidate()
	if frame and frame:IsShown() then QueueRefresh() end
end

-- Eingabe aus einem Gewichts-Feld übernehmen. Leer = Standard.
local function Commit(edit)
	local stat = edit.stat
	if not (stat and weightKey and view == "weights") then return end
	local text = strtrim(edit:GetText() or ""):gsub(",", ".")
	local s = B.Settings()
	local custom = s.weights[weightKey]
	local old = custom and custom[stat]
	local n = tonumber(text)
	if text == "" then
		n = nil
	elseif not n or n < 0 or n > 1000 then
		edit:SetText(old and Number(old) or "")
		return
	end
	if n == old then return end
	if n then
		custom = custom or {}
		s.weights[weightKey] = custom
		custom[stat] = n
	elseif custom then
		custom[stat] = nil
		if next(custom) == nil then s.weights[weightKey] = nil end
	end
	B.Invalidate()
	QueueRefresh()
end

---------------------------------------------------------------------------
-- Tooltip einer Zeile
---------------------------------------------------------------------------
local function RowEnter(self)
	local d = self.data
	if not d or d.kind == "head" then return end
	self.hl:Show()
	if d.kind ~= "item" then return end
	local row = d.row
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not pcall(GameTooltip.SetHyperlink, GameTooltip, d.itemLink or ("item:" .. row.id)) then
		GameTooltip:ClearLines()
		GameTooltip:AddLine(ItemInfo(row.id) or ("item:" .. row.id))
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.tipHead, 1, 0.82, 0)
	if row.equipped then
		GameTooltip:AddLine(format(L.tipScore, row.score), 1, 1, 1)
	else
		GameTooltip:AddLine(format(L.tipScoreOld, row.total, row.old), 1, 1, 1)
	end
	if row.twoHand and not row.equipped then
		GameTooltip:AddLine(L.tipTwoHand, 0.7, 0.7, 0.7, true)
	elseif row.partner then
		local name = ItemInfo(row.partner)
		GameTooltip:AddLine(name and format(L.tipPair, name) or L.tipPairAlone, 0.7, 0.7, 0.7, true)
	elseif row.total ~= row.score and not row.equipped then
		GameTooltip:AddLine(L.tipWithOther, 0.7, 0.7, 0.7, true)
	end
	if row.rec.live then GameTooltip:AddLine(L.tipLive, 0.7, 0.7, 0.7, true) end
	if row.rec.unknown then GameTooltip:AddLine(L.tipUnknown, 1, 0.5, 0.4, true) end
	local anyDrop = false
	for _, s in ipairs(row.sources) do
		GameTooltip:AddLine(SourceText(s, true), 0.85, 0.85, 0.85, true)
		if s.kind == "drop" then anyDrop = true end
	end
	if anyDrop then GameTooltip:AddLine(L.tipRates, 0.55, 0.55, 0.55, true) end
	GameTooltip:AddLine(L.tipShift, 0.55, 0.55, 0.55)
	GameTooltip:Show()
end

local function RowLeave(self)
	self.hl:Hide()
	GameTooltip:Hide()
end

local function RowClick(self)
	local d = self.data
	if not (d and d.kind == "item" and d.itemLink) then return end
	if IsModifiedClick and IsModifiedClick("CHATLINK") then
		pcall(function()
			if ChatFrameUtil and ChatFrameUtil.InsertLink then
				ChatFrameUtil.InsertLink(d.itemLink)
			elseif ChatEdit_InsertLink then
				ChatEdit_InsertLink(d.itemLink)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Fenster bauen (erst beim ersten Öffnen)
---------------------------------------------------------------------------
local function Scroll(delta)
	for _, r in ipairs(frame.rows) do
		r.edit:ClearFocus()
	end
	offset = offset - (delta or 0) * 3
	Fill()
end

local function Build()
	local f = CreateFrame("Frame", "CrittlerBestItemFrame", UIParent, "BackdropTemplate")
	frame = f
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER")
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	Skin(f, 0.05, 0.05, 0.07, 0.97)
	f:SetBackdropBorderColor(0.34, 0.28, 0.08, 1)
	f:Hide()
	tinsert(UISpecialFrames, "CrittlerBestItemFrame") -- schließt mit ESC

	local headBg = f:CreateTexture(nil, "BORDER")
	headBg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
	headBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
	headBg:SetHeight(LIST_TOP - 22)
	headBg:SetColorTexture(1, 1, 1, 1)
	if not (CreateColor and pcall(headBg.SetGradient, headBg, "VERTICAL",
			CreateColor(0.08, 0.08, 0.1, 1), CreateColor(0.17, 0.15, 0.1, 1))) then
		headBg:SetColorTexture(0.1, 0.1, 0.13, 1)
	end
	local accent = f:CreateTexture(nil, "ARTWORK")
	accent:SetColorTexture(1, 0.82, 0, 1)
	accent:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
	accent:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
	accent:SetHeight(2)

	local logo = f:CreateTexture(nil, "ARTWORK")
	logo:SetSize(28, 28)
	logo:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -11)
	logo:SetTexture("Interface\\Icons\\INV_Chest_Chain_05")
	logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local title = FS(f, "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 1)
	title:SetText(L.title)
	f.subtitle = FS(f, "GameFontDisableSmall", W - 80)
	f.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)

	local close = FlatButton(f, 22, 22, "X")
	close.text:SetFontObject("GameFontHighlight")
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -13)
	close:SetScript("OnClick", function() f:Hide() end)

	-- Zeile 1: Spezialisierung, Level-Vorschau, Gewichte
	f.specBtn = FlatButton(f, 190, 22, "", L.tipSpec)
	f.specBtn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -50)
	f.specBtn:SetScript("OnClick", function()
		local db = B.Data()
		local meta = db and result and db.classes[result.player.class]
		if not meta then return end
		local s = B.Settings()
		local nextSpec = meta.specs[1]
		for i, key in ipairs(meta.specs) do
			if key == s.spec then nextSpec = meta.specs[i + 1] end -- nach der letzten wieder "automatisch"
		end
		s.spec = nextSpec
		B.Invalidate()
		Refresh()
	end)
	f.aheadBtn = FlatButton(f, 130, 22, "", L.tipAhead)
	f.aheadBtn:SetPoint("LEFT", f.specBtn, "RIGHT", 6, 0)
	f.aheadBtn:SetScript("OnClick", function()
		local s = B.Settings()
		local pick = B.AHEAD_CHOICES[1]
		for i, v in ipairs(B.AHEAD_CHOICES) do
			if v == s.ahead then pick = B.AHEAD_CHOICES[i + 1] or B.AHEAD_CHOICES[1] end
		end
		s.ahead = pick
		B.Invalidate()
		Refresh()
	end)
	f.resetBtn = FlatButton(f, 130, 22, L.btnReset)
	f.resetBtn:SetPoint("LEFT", f.specBtn, "RIGHT", 6, 0)
	f.resetBtn:SetScript("OnClick", function()
		if weightKey then B.Settings().weights[weightKey] = nil end
		for _, r in ipairs(f.rows) do
			r.edit:ClearFocus()
		end
		B.Invalidate()
		Refresh()
	end)
	f.weightsBtn = FlatButton(f, 130, 22, "", L.tipWeights)
	f.weightsBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -50)
	f.weightsBtn:SetScript("OnClick", function()
		for _, r in ipairs(f.rows) do
			r.edit:ClearFocus()
		end
		view = view == "list" and "weights" or "list"
		offset = 0
		Refresh()
	end)

	-- Zeile 2: Quellen
	f.sourceBtns = {}
	local x = PAD
	for _, o in ipairs({ { "quest", L.srcQuest }, { "dungeon", L.srcDungeon }, { "world", L.srcWorld }, { "craft", L.srcCraft } }) do
		local key = o[1]
		local tip = (key == "world" and L.tipSourceWorld or format(L.tipSource, o[2])) .. "\n" .. L.tipSourceReach
		local b = FlatButton(f, 110, 22, o[2], tip)
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -78)
		b:SetScript("OnClick", function()
			local s = B.Settings()
			s[key] = not s[key]
			B.Invalidate()
			Refresh()
		end)
		f.sourceBtns[key] = b
		x = x + 116
	end
	f.colLevel = FS(f, "GameFontDisableSmall", 44, "CENTER")
	f.colLevel:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 250, -(LIST_TOP - 14))
	f.colLevel:SetText(L.colLevel)

	-- Erklärung in der Gewichte-Ansicht (steht dort, wo sonst die Quellen-Knöpfe sind)
	f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -78)
	f.hint:SetWidth(W)
	f.hint:SetJustifyH("LEFT")
	f.hint:SetJustifyV("TOP")
	f.hint:SetWordWrap(true)
	f.hint:SetSpacing(2)
	f.hint:SetTextColor(0.85, 0.85, 0.85)

	f.message = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.message:SetPoint("TOP", f, "TOP", 0, -(LIST_TOP + 60))
	f.message:SetWidth(W - 80)
	f.message:SetJustifyH("CENTER")
	f.message:SetWordWrap(true)
	f.message:SetSpacing(4)
	f.message:SetTextColor(0.85, 0.85, 0.85)

	f.footer = FS(f, "GameFontDisableSmall", W - 110)
	f.footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 9)
	f.pos = FS(f, "GameFontDisableSmall", 100, "RIGHT")
	f.pos:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 9)
	f.thumb = f:CreateTexture(nil, "OVERLAY")
	f.thumb:SetColorTexture(1, 0.82, 0, 0.5)
	f.thumb:SetWidth(3)
	f.thumb:Hide()

	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)

	f.rows = {}
	for i = 1, VISIBLE do
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(W, ROW_H)
		r:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(LIST_TOP + (i - 1) * ROW_H))
		r.bg = r:CreateTexture(nil, "BACKGROUND")
		r.bg:SetAllPoints()
		r.bg:SetColorTexture(1, 1, 1, 0.035)
		r.headBg = r:CreateTexture(nil, "BACKGROUND")
		r.headBg:SetAllPoints()
		r.headBg:SetColorTexture(1, 0.82, 0, 0.07)
		r.hl = r:CreateTexture(nil, "BORDER")
		r.hl:SetAllPoints()
		r.hl:SetColorTexture(1, 0.82, 0, 0.09)
		r.hl:Hide()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = FS(r, "GameFontHighlightSmall", 218)
		r.level = FS(r, "GameFontDisableSmall", 44, "CENTER")
		r.level:SetPoint("LEFT", r, "LEFT", 250, 0)
		r.source = FS(r, "GameFontHighlightSmall", W - 300 - 70)
		r.source:SetPoint("LEFT", r, "LEFT", 300, 0)
		r.source:SetTextColor(0.8, 0.8, 0.8)
		r.right = FS(r, "GameFontHighlightSmall", 62, "RIGHT")
		r.right:SetPoint("RIGHT", r, "RIGHT", -6, 0)

		local e = CreateFrame("EditBox", nil, r, "BackdropTemplate")
		e:SetSize(70, 18)
		e:SetPoint("RIGHT", r, "RIGHT", -6, 0)
		e:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		e:SetBackdropColor(0.1, 0.1, 0.13, 1)
		e:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
		e:SetAutoFocus(false)
		e:SetFontObject("ChatFontNormal")
		e:SetTextInsets(6, 6, 0, 0)
		e:SetMaxLetters(8)
		e:SetJustifyH("RIGHT")
		e:SetScript("OnEnterPressed", function(self)
			Commit(self)
			self:ClearFocus()
		end)
		e:SetScript("OnEditFocusLost", Commit)
		e:SetScript("OnEscapePressed", function(self)
			local custom = self.stat and CustomWeight(self.stat)
			self:SetText(custom and Number(custom) or "")
			self:ClearFocus()
		end)
		e:Hide()
		r.edit = e

		r:EnableMouse(true)
		r:SetScript("OnEnter", RowEnter)
		r:SetScript("OnLeave", RowLeave)
		r:SetScript("OnMouseUp", RowClick)
		r:Hide()
		f.rows[i] = r
	end

	f:SetScript("OnShow", function()
		view, offset = "list", 0
		Refresh()
	end)
end

---------------------------------------------------------------------------
-- Öffentliche Funktionen und Ereignisse
---------------------------------------------------------------------------
-- /crit best
function ns:ToggleBestItem()
	if not ns:InGuild() then
		ns:Print(ns:LockText())
		return
	end
	if not frame then Build() end
	if frame:IsShown() then frame:Hide() else frame:Show() end
end

ns:On("PLAYER_EQUIPMENT_CHANGED", Changed)
ns:On("PLAYER_LEVEL_UP", Changed)
ns:On("PLAYER_SPECIALIZATION_CHANGED", Changed)
ns:On("TRAIT_CONFIG_UPDATED", Changed)
ns:On("PLAYER_REGEN_ENABLED", function()
	if not afterCombat then return end
	afterCombat = false
	QueueRefresh()
end)
