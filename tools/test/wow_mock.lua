-- Nachgebildete WoW-Umgebung für den Probelauf des Fensters (lua.test.mjs).
-- Kein Ersatz für einen Test im Spiel: Die Nachbildung prüft nur, dass der Code ohne Lua-Fehler
-- durchläuft und die erwarteten Texte setzt. Jede unbekannte Methode eines Fensters tut nichts.
MOCK = { timers = {}, combat = false, loadable = true, chat = {}, loads = 0, itemInfo = true }

local methods = {}
local MT = {}
MT.__index = function(_, k)
	local f = methods[k]
	if f then return f end
	if type(k) == "string" and k:match("^%u") then return function() end end
	return nil
end

local function Widget(kind)
	return setmetatable({ __kind = kind, scripts = {}, shown = true, text = "", focus = false }, MT)
end
MOCK.Widget = Widget

function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:GetScript(name) return self.scripts[name] end
function methods:HookScript(name, fn)
	local old = self.scripts[name]
	self.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function methods:Show()
	local was = self.shown
	self.shown = true
	if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide() self.shown = false end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:SetText(t)
	assert(type(t) == "string" or type(t) == "number", "SetText braucht einen Text, bekam " .. type(t))
	self.text = tostring(t)
end
function methods:GetText() return self.text end
function methods:CreateTexture() return Widget("Texture") end
function methods:CreateFontString() return Widget("FontString") end
function methods:HasFocus() return self.focus end
function methods:SetFocus() self.focus = true end
function methods:ClearFocus()
	local had = self.focus
	self.focus = false
	if had and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function methods:GetHeight() return 560 end
function methods:GetWidth() return 640 end
function methods:AddLine(text)
	assert(type(text) == "string", "AddLine braucht einen Text")
	self.lines = self.lines or {}
	self.lines[#self.lines + 1] = text
end
function methods:ClearLines() self.lines = {} end
function methods:SetOwner() self.lines = {} end
function methods:SetHyperlink(link)
	assert(type(link) == "string" and link:find("item:", 1, true), "SetHyperlink braucht einen Item-Link")
end

function CreateFrame(kind, name)
	local w = Widget(kind)
	w.shown = true
	if name then _G[name] = w end
	return w
end
UIParent = Widget("Frame")
GameTooltip = Widget("GameTooltip")
UISpecialFrames = {}

format, floor = string.format, math.floor
tinsert, tremove = table.insert, table.remove
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
	return table.unpack(out)
end
function GetLocale() return MOCK.locale or "deDE" end
function InCombatLockdown() return MOCK.combat end
C_Timer = { After = function(_, fn) MOCK.timers[#MOCK.timers + 1] = fn end }
function MOCK.Flush()
	for _ = 1, 20 do
		local list = MOCK.timers
		if #list == 0 then return end
		MOCK.timers = {}
		for _, fn in ipairs(list) do fn() end
	end
end

function UnitClass() return "Krieger", MOCK.class or "WARRIOR" end
function UnitLevel() return MOCK.level or 23 end
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Mensch", "Human", 1 end
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Krieger", MAGE = "Magier" }
ITEM_QUALITY_COLORS = {}
for q = 0, 6 do ITEM_QUALITY_COLORS[q] = { hex = "|cff1eff00" } end

-- Angelegt: Platz -> Item-Code. Platz 11 trägt eine Zufallsverzauberung, 13 ist der Datenbank unbekannt.
MOCK.gear = {}
function GetInventoryItemLink(_, slot)
	local code = MOCK.gear[slot]
	if not code then return nil end
	return "|cff1eff00|H" .. code .. "|h[Gegenstand]|h|r"
end

C_Item = {
	GetItemInfo = function(x)
		if not MOCK.itemInfo then return nil end
		local id = tonumber(x) or tonumber(tostring(x):match("item:(%d+)"))
		if id and id % 7 == 0 then return nil end -- manche Namen sind noch nicht geladen
		return "Gegenstand " .. tostring(id), "|cff1eff00|Hitem:" .. tostring(id) .. "::::::::|h[Gegenstand]|h|r", 2, 20, 15, "", "", 1, "", 135274
	end,
	GetItemIconByID = function() return 135274 end,
	GetItemInfoInstant = function(id) return id, "Schmuck", "Schmuck", "INVTYPE_TRINKET", 135274, 4, 0 end,
	GetItemStats = function(link)
		if link:find("item:999999:", 1, true) then return nil end
		return { ITEM_MOD_STAMINA_SHORT = 7, ITEM_MOD_STRENGTH_SHORT = 6, ITEM_MOD_CRIT_RATING_SHORT = 14, UNBEKANNT = 3 }
	end,
}
Item = {
	CreateFromItemID = function(_, id)
		return {
			IsItemEmpty = function() return false end,
			ContinueOnItemLoad = function(_, cb) MOCK.loads = MOCK.loads + 1 cb() end,
		}
	end,
}
C_AddOns = {
	LoadAddOn = function(name)
		MOCK.loadCalls = (MOCK.loadCalls or 0) + 1
		assert(not MOCK.combat, "im Kampf darf nichts geladen werden")
		if MOCK.loadable then CrittlerBestItemDB = MOCK.data end
	end,
}
function IsModifiedClick() return true end
function ChatEdit_InsertLink(link) MOCK.chat[#MOCK.chat + 1] = link end

-- Namensraum wie aus Core.lua
MOCK.events = {}
MOCK.ns = {
	cdb = {}, printed = {},
	On = function(_, event, fn)
		MOCK.events[event] = MOCK.events[event] or {}
		table.insert(MOCK.events[event], fn)
	end,
	OnReady = function(_, fn) MOCK.ready = fn end,
	IsSecret = function() return false end,
	InGuild = function() return MOCK.guild ~= false end,
	LockText = function() return "gesperrt" end,
	Print = function(self, msg) table.insert(self.printed, msg) end,
}
function MOCK.Fire(event, ...)
	for _, fn in ipairs(MOCK.events[event] or {}) do fn(...) end
end
