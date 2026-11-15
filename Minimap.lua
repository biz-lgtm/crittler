-- Knopf an der Minimap
local ADDON, ns = ...

local b = CreateFrame("Button", "CrittlerMinimapButton", Minimap)
b:SetSize(31, 31)
b:SetFrameStrata("MEDIUM")
b:SetFrameLevel(8)
b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
b:RegisterForDrag("LeftButton")
b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local bg = b:CreateTexture(nil, "BACKGROUND")
bg:SetSize(20, 20)
bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
bg:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -5)

local icon = b:CreateTexture(nil, "ARTWORK")
icon:SetSize(17, 17)
icon:SetTexture("Interface\\Icons\\Ability_CriticalStrike")
icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
icon:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -6)

local border = b:CreateTexture(nil, "OVERLAY")
border:SetSize(53, 53)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)

-- roter Punkt: es gibt eine neuere Version
local badge = b:CreateTexture(nil, "OVERLAY", nil, 2)
badge:SetSize(8, 8)
badge:SetColorTexture(1, 0.2, 0.15, 1)
badge:SetPoint("TOPRIGHT", b, "TOPRIGHT", -3, -3)
badge:Hide()

local function Position()
	local a = math.rad(ns.db.settings.minimap.angle or 215)
	local r = (Minimap:GetWidth() or 140) / 2 + 5
	b:ClearAllPoints()
	b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function Drag()
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	if not mx or not cx or not scale then return end
	ns.db.settings.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
	Position()
end

b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Drag) end)
b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

b:SetScript("OnClick", function(_, button)
	if button == "RightButton" then
		ns:PrintRanking()
	else
		ns:ToggleUI()
	end
end)

b:SetScript("OnEnter", function(self)
	local total, online = 0, 0
	for name in pairs(ns.db.members) do
		total = total + 1
		if ns:IsOnline(name) then online = online + 1 end
	end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddLine("Die Crittler", 1, 0.82, 0)
	if ns:InGuild() then
		GameTooltip:AddLine(format("%d Crittler, %d online", total, online), 1, 1, 1)
	else
		GameTooltip:AddLine(format("Nur für Mitglieder der Gilde „%s“", ns.GUILD), 1, 0.4, 0.4)
	end
	local latest = ns.UpdateAvailable and ns:UpdateAvailable()
	if latest and ns:InGuild() then
		GameTooltip:AddLine(format("Version %s ist verfügbar (du hast %s)", latest, ns.VERSION), 1, 0.4, 0.3)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Linksklick: Fenster öffnen", 0.7, 0.7, 0.7)
	GameTooltip:AddLine("Rechtsklick: Rangliste im Chat", 0.7, 0.7, 0.7)
	GameTooltip:AddLine("Ziehen: Knopf verschieben", 0.7, 0.7, 0.7)
	GameTooltip:Show()
end)
b:SetScript("OnLeave", function() GameTooltip:Hide() end)

function ns:UpdateMinimapButton()
	badge:SetShown(ns.UpdateAvailable ~= nil and ns:UpdateAvailable() ~= nil and ns:InGuild())
	if ns.db.settings.minimap.hide then
		b:Hide()
	else
		Position()
		b:Show()
	end
end

ns:OnReady(function() ns:UpdateMinimapButton() end)
