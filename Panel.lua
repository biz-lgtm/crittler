-- Seitenleiste rechts neben dem Hauptfenster: zeigt eine Liste (Ausrüstung, Rezepte).
-- Wer etwas anzeigen will, übergibt eine Funktion, die den Inhalt liefert:
--   ns:OpenPanel(function(filter) return { title, sub, rows, labelW, search, empty } end)
-- rows: { { icon, label, text, right, tip = function(tooltip) end }, ... }
local ADDON, ns = ...

local WIDTH, ROW_H = 330, 22
local WHITE = "Interface\\Buttons\\WHITE8X8"
local panel, provider
local rows, offset, filter = {}, 0, ""

local function Fill()
	local visible = panel.visible
	offset = math.max(0, math.min(offset, #rows - visible))
	local textX = 30 + (panel.labelW > 0 and (panel.labelW + 6) or 0)
	for i, r in ipairs(panel.rows) do
		local d = i <= visible and rows[offset + i] or nil
		if d then
			r.data = d
			r.icon:SetTexture(d.icon)
			r.icon:SetShown(d.icon ~= nil)
			r.label:SetWidth(math.max(1, panel.labelW))
			r.label:SetText(panel.labelW > 0 and d.label or "")
			r.text:ClearAllPoints()
			r.text:SetPoint("LEFT", r, "LEFT", textX, 0)
			r.text:SetWidth(WIDTH - 16 - textX - 44)
			r.text:SetText(d.text or "")
			r.right:SetText(d.right or "")
			r.bg:SetShown((offset + i) % 2 == 1)
			r:Show()
		else
			r.data = nil
			r:Hide()
		end
	end
	if #rows > visible then
		panel.more:SetText(format("%d bis %d von %d · Mausrad blättert", offset + 1, math.min(offset + visible, #rows), #rows))
	else
		panel.more:SetText("")
	end
end

local function Build()
	local main = _G.CrittlerFrame
	panel = CreateFrame("Frame", nil, main, "BackdropTemplate")
	panel:SetSize(WIDTH, main:GetHeight())
	panel:SetPoint("TOPLEFT", main, "TOPRIGHT", 4, 0)
	panel:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	panel:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
	panel:SetBackdropBorderColor(0.34, 0.28, 0.08, 1)
	panel:EnableMouse(true)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - (delta or 0) * 3
		Fill()
	end)
	panel:SetScript("OnShow", function() ns:RefreshPanel() end)
	panel:Hide()
	main:HookScript("OnHide", function() panel:Hide() end)

	local accent = panel:CreateTexture(nil, "ARTWORK")
	accent:SetColorTexture(1, 0.82, 0, 1)
	accent:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
	accent:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -1)
	accent:SetHeight(2)

	panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -14)
	panel.title:SetWidth(WIDTH - 60)
	panel.title:SetJustifyH("LEFT")
	panel.title:SetWordWrap(false)

	panel.sub = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.sub:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -4)
	panel.sub:SetWidth(WIDTH - 28)
	panel.sub:SetJustifyH("LEFT")
	panel.sub:SetWordWrap(false)

	local close = CreateFrame("Button", nil, panel, "BackdropTemplate")
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -10)
	close:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	close:SetBackdropColor(0.14, 0.14, 0.18, 1)
	close:SetBackdropBorderColor(0, 0, 0, 1)
	close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	close.text:SetPoint("CENTER", close, "CENTER", 0, 0)
	close.text:SetText("X")
	close:SetScript("OnClick", function() panel:Hide() end)

	local search = CreateFrame("EditBox", nil, panel, "BackdropTemplate")
	search:SetSize(WIDTH - 28, 22)
	search:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -56)
	search:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	search:SetBackdropColor(0.1, 0.1, 0.13, 1)
	search:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
	search:SetAutoFocus(false)
	search:SetFontObject("ChatFontNormal")
	search:SetTextInsets(8, 8, 0, 0)
	search:SetMaxLetters(40)
	search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	search.hint:SetPoint("LEFT", search, "LEFT", 8, 0)
	search.hint:SetText("Suchen …")
	search:SetScript("OnEscapePressed", search.ClearFocus)
	search:SetScript("OnEnterPressed", search.ClearFocus)
	search:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or "")
		self.hint:SetShown(text == "")
		if text ~= filter then
			filter = text
			offset = 0
			ns:RefreshPanel()
		end
	end)
	panel.search = search

	panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -96)
	panel.empty:SetWidth(WIDTH - 28)
	panel.empty:SetJustifyH("LEFT")
	panel.empty:SetJustifyV("TOP")
	panel.empty:SetWordWrap(true)
	panel.empty:SetSpacing(3)
	panel.empty:SetTextColor(0.6, 0.6, 0.6)

	panel.more = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.more:SetPoint("BOTTOM", panel, "BOTTOM", 0, 8)

	panel.rows = {}
	for i = 1, floor((panel:GetHeight() - 56 - 26) / ROW_H) do
		local r = CreateFrame("Frame", nil, panel)
		r:SetSize(WIDTH - 16, ROW_H)
		r.bg = r:CreateTexture(nil, "BACKGROUND")
		r.bg:SetAllPoints()
		r.bg:SetColorTexture(1, 1, 1, 0.035)
		r.hl = r:CreateTexture(nil, "BORDER")
		r.hl:SetAllPoints()
		r.hl:SetColorTexture(1, 0.82, 0, 0.09)
		r.hl:Hide()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.label = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		r.label:SetPoint("LEFT", r, "LEFT", 30, 0)
		r.label:SetJustifyH("LEFT")
		r.label:SetWordWrap(false)
		r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.text:SetJustifyH("LEFT")
		r.text:SetWordWrap(false)
		r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.right:SetPoint("RIGHT", r, "RIGHT", -6, 0)
		r.right:SetWidth(40)
		r.right:SetJustifyH("RIGHT")
		r:EnableMouse(true)
		r:SetScript("OnEnter", function(self)
			self.hl:Show()
			local tip = self.data and self.data.tip
			if tip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if pcall(tip, GameTooltip) then GameTooltip:Show() else GameTooltip:Hide() end
			end
		end)
		r:SetScript("OnLeave", function(self)
			self.hl:Hide()
			GameTooltip:Hide()
		end)
		r:Hide()
		panel.rows[i] = r
	end
end

-- Inhalt neu abfragen und zeichnen (z. B. wenn neue Daten angekommen sind)
function ns:RefreshPanel()
	if not panel or not panel:IsShown() or not provider then return end
	local info = provider(filter)
	if not info then
		panel:Hide()
		return
	end
	panel.title:SetText(info.title or "")
	panel.sub:SetText(info.sub or "")
	rows = info.rows or {}
	panel.labelW = info.labelW or 0
	panel.search:SetShown(info.search and true or false)
	local top = info.search and 86 or 56
	panel.visible = math.min(#panel.rows, floor((panel:GetHeight() - top - 26) / ROW_H))
	for i, r in ipairs(panel.rows) do
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(top + (i - 1) * ROW_H))
	end
	panel.empty:ClearAllPoints()
	panel.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -(top + 6))
	panel.empty:SetText(#rows == 0 and (info.empty or "") or "")
	Fill()
end

function ns:OpenPanel(fn)
	local main = _G.CrittlerFrame
	if not main then return end
	if not panel then Build() end
	provider, offset, filter = fn, 0, ""
	panel.search:SetText("")
	panel.search:ClearFocus()
	if not main:IsShown() then main:Show() end
	panel:Show()
	ns:RefreshPanel()
end

function ns:ClosePanel()
	if panel then panel:Hide() end
end
