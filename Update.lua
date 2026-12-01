-- Aktualisierungen: Hinweis auf neue Versionen und "Was ist neu" nach einem Update.
-- Ein Addon kann nicht ins Internet. Deshalb merkt sich jeder die höchste Version, die er je
-- gesehen hat, und sagt sie im Status weiter. So erfährt man von einem Update auch dann,
-- wenn gerade niemand mit der neuen Version online ist.
local ADDON, ns = ...

local ICON = "Interface\\Icons\\Ability_CriticalStrike"

-- Neueste Version zuerst. Vor jedem Tag hier einen Eintrag ergänzen (siehe LIESMICH.md).
ns.CHANGELOG = {
	{ "1.8.0", {
		"Best Item (eigener Reiter oder /crit best): pro Platz die drei besten Gegenstände für Klasse, Spezialisierung und Level, "
			.. "mit Quelle und Vergleich zum Angelegten",
		"Im Best-Item-Fenster: Spezialisierung wählen, Vorschau auf höhere Level, Quellen ein- und ausblenden, eigene Gewichte",
		"Der Sound „Sicko Mode“ ist nicht mehr dabei",
	} },
	{ "1.7.0", {
		"Ausrüstung ansehen: Klick auf eine Zeile im Reiter „Statistiken“",
		"Rezepte ansehen: Klick auf eine Zeile im Reiter „Berufe“. Dafür einmal das eigene Berufsfenster öffnen",
		"Die Suche im Reiter „Berufe“ findet auch Rezepte und zeigt, wer sie herstellen kann (/crit rezept)",
		"Hinweis auf neue Versionen: Banner beim Einloggen, Streifen oben im Fenster und roter Punkt am Minimap-Knopf",
		"Der Hinweis kommt auch dann, wenn gerade niemand mit der neuen Version online ist",
		"Statistiken: Wer eine veraltete Version hat, ist markiert",
		"Nach jedem Update zeigt dieses Fenster, was neu ist (jederzeit mit /crit neu)",
		"/crit version listet die Versionen aller Crittler auf",
	} },
	{ "1.6.1", {
		"Gilden-Sperre korrigiert: die Gilde heißt „Die Crittlers“",
	} },
	{ "1.6.0", {
		"Das Addon funktioniert nur noch für Gildenmitglieder",
		"Rückblick beim Einloggen: was seit dem letzten Besuch passiert ist",
		"Neuer Sound im Soundboard",
	} },
}

local function VersionNum(v)
	local a, b, c = tostring(v or ""):match("^v?(%d+)%.(%d+)%.?(%d*)")
	if not a then return 0 end
	return tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)
end
ns.VersionNum = VersionNum

-- Zahlenwert einer fertigen Version. nil bei "dev", alpha, beta oder Unsinn.
local function Release(v)
	if type(v) ~= "string" or #v > 12 then return nil end
	if not v:match("^v?%d+%.%d+$") and not v:match("^v?%d+%.%d+%.%d+$") then return nil end
	return VersionNum(v)
end

-- Höchste Version, die dieser Account je gesehen hat (für die Status-Nachricht)
function ns:LatestVersion()
	return ns.db and ns.db.latest or ""
end

-- Liefert die neuere Version, falls es eine gibt, sonst nil
function ns:UpdateAvailable()
	if not ns.db then return nil end
	local mine, latest = Release(ns.VERSION), Release(ns.db.latest)
	if not mine or not latest or latest <= mine then return nil end
	if latest <= (Release(ns.db.latestIgnored) or 0) then return nil end
	return ns.db.latest
end

-- Ist diese Version älter als die neueste bekannte?
function ns:IsOutdated(version)
	local n, latest = Release(version), ns.db and Release(ns.db.latest)
	return n ~= nil and latest ~= nil and n < latest
end

local announced = 0
local function Announce()
	if ns.UpdateMinimapButton then ns:UpdateMinimapButton() end
	ns:RefreshUI()
	local latest = ns:UpdateAvailable()
	if not latest or not ns:InGuild() then return end
	local n = VersionNum(latest)
	if n <= announced then return end
	announced = n
	ns:Toast(ICON, "Update verfügbar", format("Crittler %s ist da, du hast %s.", latest, ns.VERSION))
	ns:Print("Aktualisieren über die CurseForge-App, danach das Spiel neu starten.")
end

-- Wird für jede Version aufgerufen, die in einer Status-Nachricht steht
function ns:NoteVersion(v)
	local n = Release(v)
	if not n or n <= (Release(ns.db.latest) or 0) then return end
	ns.db.latest = v
	Announce()
end

---------------------------------------------------------------------------
-- Fenster "Was ist neu"
---------------------------------------------------------------------------
local news
local function NewsFrame()
	if news then return news end
	local white = "Interface\\Buttons\\WHITE8X8"
	news = CreateFrame("Frame", "CrittlerNews", UIParent, "BackdropTemplate")
	news:SetSize(460, 200)
	news:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	news:SetFrameStrata("DIALOG")
	news:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
	news:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
	news:SetBackdropBorderColor(0.34, 0.28, 0.08, 1)
	news:EnableMouse(true)
	news:Hide()
	tinsert(UISpecialFrames, "CrittlerNews") -- schließt mit ESC

	local accent = news:CreateTexture(nil, "ARTWORK")
	accent:SetColorTexture(1, 0.82, 0, 1)
	accent:SetPoint("TOPLEFT", news, "TOPLEFT", 1, -1)
	accent:SetPoint("TOPRIGHT", news, "TOPRIGHT", -1, -1)
	accent:SetHeight(2)

	news.title = news:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	news.title:SetPoint("TOPLEFT", news, "TOPLEFT", 18, -18)

	news.text = news:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	news.text:SetPoint("TOPLEFT", news.title, "BOTTOMLEFT", 0, -12)
	news.text:SetWidth(424)
	news.text:SetJustifyH("LEFT")
	news.text:SetJustifyV("TOP")
	news.text:SetWordWrap(true)
	news.text:SetSpacing(4)
	news.text:SetTextColor(0.85, 0.85, 0.85)

	local ok = CreateFrame("Button", nil, news, "BackdropTemplate")
	ok:SetSize(120, 24)
	ok:SetPoint("BOTTOM", news, "BOTTOM", 0, 14)
	ok:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
	ok:SetBackdropColor(0.14, 0.14, 0.18, 1)
	ok:SetBackdropBorderColor(0, 0, 0, 1)
	ok.text = ok:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ok.text:SetPoint("CENTER", ok, "CENTER", 0, 0)
	ok.text:SetText("Alles klar")
	ok:SetScript("OnEnter", function(self) self:SetBackdropColor(0.24, 0.22, 0.14, 1) end)
	ok:SetScript("OnLeave", function(self) self:SetBackdropColor(0.14, 0.14, 0.18, 1) end)
	ok:SetScript("OnClick", function() news:Hide() end)
	return news
end

-- since: nur Einträge neuer als diese Versionsnummer. Ohne Angabe die letzten drei.
-- Liefert false, wenn es nichts zu zeigen gibt.
function ns:ShowNews(since)
	local mine = Release(ns.VERSION)
	local parts = {}
	for _, entry in ipairs(ns.CHANGELOG) do
		local n = VersionNum(entry[1])
		if #parts < 3 and (not mine or n <= mine) and (not since or n > since) then
			tinsert(parts, "|cffffd100Version " .. entry[1] .. "|r\n– " .. table.concat(entry[2], "\n– "))
		end
	end
	if #parts == 0 then return false end
	local fr = NewsFrame()
	fr.title:SetText("Was ist neu bei den Crittlern")
	fr.text:SetText(table.concat(parts, "\n\n"))
	fr:SetHeight(18 + (fr.title:GetStringHeight() or 16) + 12 + (fr.text:GetStringHeight() or 100) + 18 + 24 + 14)
	fr:Show()
	return true
end

-- Wird von Core.lua aufgerufen, sobald die Begrüßung verschickt ist
function ns:VersionLogin()
	local mine = Release(ns.VERSION)
	if mine and ns.db.seenVersion ~= ns.VERSION then
		local seen = Release(ns.db.seenVersion)
		if seen then
			if seen < mine then ns:ShowNews(seen) end
		elseif ns.db.lastLogout then
			-- Addon war schon installiert, aber aus einer Version ohne dieses Fenster
			ns:ShowNews(mine - 1)
		end
		ns.db.seenVersion = ns.VERSION
	end
	Announce()
end

-- /crit version [ignorieren]
function ns:PrintVersions(arg)
	arg = strlower(strtrim(arg or ""))
	if arg == "ignorieren" then
		ns.db.latestIgnored = ns.db.latest
		Announce()
		ns:Print(format("Der Hinweis auf Version %s bleibt aus. Bei der nächsten neueren Version kommt er wieder.", ns.db.latest or "?"))
		return
	end
	local latest = ns.db.latest or "?"
	ns:Print(format("Deine Version: %s, neueste bekannte: %s", ns.VERSION, latest))
	local list = {}
	for name, m in pairs(ns.db.members) do
		if name ~= ns.me and m.version then tinsert(list, m) end
	end
	table.sort(list, function(a, b)
		local va, vb = VersionNum(a.version), VersionNum(b.version)
		if va ~= vb then return va > vb end
		return a.name < b.name
	end)
	for _, m in ipairs(list) do
		if ns:IsOutdated(m.version) then
			print(format("  %s: |cffff5555%s (veraltet)|r", m.name, m.version))
		else
			print(format("  %s: %s", m.name, m.version))
		end
	end
	if ns:UpdateAvailable() then
		print("  Aktualisieren über die CurseForge-App. Hinweis abschalten: /crit version ignorieren")
	end
end

ns:OnReady(function()
	-- die eigene Version zählt auch als gesehen
	if (Release(ns.VERSION) or 0) > (Release(ns.db.latest) or 0) then
		ns.db.latest = ns.VERSION
	end
end)
