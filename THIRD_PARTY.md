# Fremde Quellen und Lizenzen

Crittler steht unter der GPL-3.0-only (siehe `LICENSE`). Der Grund ist das Modul „Best Item“:
Es übernimmt Daten und angepassten Code aus Polestar, und beides wird zusammen mit dem Addon ausgeliefert.

Alle Daten des Moduls stehen in `Crittler_BestItemData/BestItemDB.lua`. Die Datei wird mit
`tools/build-bestitem.mjs` erzeugt; im Kopf der Datei stehen die genauen Stände der Quellen
(Commit, Datum, Client-Build). Erfundene oder geschätzte Loot-Daten gibt es nicht: Was keine Quelle belegt, fehlt.

## Polestar

- Quelle: https://github.com/fitzforge/polestar
- Lizenz: GPL-3.0-only, Copyright (c) 2026 The Polestar authors
- Übernommene Daten (`addon/Polestar_ItemDB/Items.lua`, `Forever.lua`):
  Werte aller ausrüstbaren Gegenstände (Classic-Era-Tabellen, überlagert mit den Forever-Tabellen),
  Quest-Belohnungen mit Level, Seite, Zone, Volk und Klasse, dazu die wenigen Drop- und Rezept-Quellen.
- Übernommene Daten (`addon/Polestar/Gear/Weights.lua`, `SpecData.lua`):
  Gewichte pro Klasse, Spezialisierung und Levelband, die Liste der tragbaren Rüstungs- und Waffentypen,
  die Tabellen für Rüstungsanteil und Intelligenz pro Zauberkrit.
- Übernommener, angepasster Code (`addon/Polestar/Gear/ItemDB.lua`, `Gear.lua`) in `BestItem.lua`:
  das Format der Einträge und der Parser, die Auswahl des Levelbands mit den abgeleiteten Gewichten,
  die Bewertungsformel (Waffen-DPS je Platz, Deckelung der Zauberschulen), die Regeln zur Tragbarkeit,
  das Auslesen der Talentspalten und die Zuordnung der Werte, die der Client meldet.
- Polestar nennt für diese Daten selbst weitere Quellen (Texte in `Crittler_BestItemData/LICENSE-Polestar-*.txt`):
  - Spieldaten aus den Client-Tabellen von Classic Era und Forever (wago.tools), © Blizzard Entertainment, als Fakten genutzt
  - QuestieDB (https://github.com/Questie), Fakten mit Namensnennung und Zustimmung der Questie-Betreuer
  - pfQuest (https://github.com/shagu/pfQuest), MIT, Copyright (c) 2017-2021 Eric Mauser (Shagu)
  - wowsims (https://github.com/wowsims), MIT, Copyright (c) 2024 wowsims team: simulierte Gewichte in den Levelbändern

## forever-db

- Quelle: https://github.com/foreverfraddons/forever-db
- Lizenz: die zusammengeführten Daten stehen unter der GPL-3.0 (`Crittler_BestItemData/LICENSE-forever-db.txt`)
- Übernommene Daten (`ForeverDB/ForeverDB*.lua`, `ForeverDB_Locales`):
  Drops pro Gegenstand mit Drop-Chance (Tabelle `drop`), NPC-Namen englisch und deutsch (`npc`, `loc.deDE.npc`),
  Zuordnung von NPCs zu Instanzen (`ind`, `spw`, `area`, `dng`), Quest-Belohnungen, die Polestar nicht kennt
  (`rew`, `quest`, `qx`), und die Liste nicht umgesetzter Gegenstände (`nyi`).
- Änderungen an den Daten: gefiltert auf ausrüstbare Gegenstände, pro Gegenstand auf höchstens drei Drop-Quellen
  gekürzt (Schwellen siehe `pickDrops` in `tools/lib/sources.mjs`), in ein kompaktes Textformat umgeschrieben.
- forever-db führt selbst mehrere Quellen zusammen (vollständige Liste in `LICENSE-forever-db.txt`):
  - QuestieDB, GPL-3.0
  - VMaNGOS (https://github.com/vmangos/core), GPL-2.0-or-later, hier unter GPL-3.0 genutzt
  - cMaNGOS classic-db (https://github.com/cmangos/classic-db), GPL-3.0
  - AllTheThings (https://github.com/ATTWoWAddon/AllTheThings), MIT (`LICENSE-AllTheThings.txt`)
  - pfQuest, MIT (`LICENSE-pfQuest.txt`)
  - **Drop Tables** (https://github.com/valcheffnet/DropTables), Daten unter CC BY-SA 4.0 (`LICENSE-DropTables.txt`).
    Namensnennung: „Drop Tables contributors, https://github.com/valcheffnet/DropTables“. Darin enthalten sind Zählungen
    aus Blackthornes Farmer (MIT), „Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0“ und
    „Data from Everloot (https://everloot.app), CC BY-SA 4.0“. forever-db hat die Zählungen in Drop-Chancen pro Kill
    umgerechnet und mit den anderen Quellen zusammengeführt; Crittler hat sie wie oben beschrieben gefiltert und gekürzt.
    CC BY-SA 4.0 darf laut Creative Commons unter der GPL-3.0 weitergegeben werden; die Drop-Tables-Daten selbst
    bleiben unter CC BY-SA 4.0.
  - Aufzeichnungen von Spielern in WoW Forever

## Geprüft und nicht verwendet

- **AtlasLootClassic** und seine Forks: In keinem öffentlich lesbaren Repository lagen Forever-Daten (`forever.lua`).
  Das Original steht unter GPL-2.0 ohne die Angabe „or later“; ob sich das mit GPL-3.0-only verträgt, ist unklar.
  Deshalb wurde nichts übernommen.
- **AtlasLootForeverImenso**: Boss-Listen ohne Lizenz, nicht verwendbar.
- **ForeverTDB**: Ein Projekt dieses Namens war nicht zu finden.

## Werkzeuge (nicht im Addon-Paket)

- fengari (https://github.com/fengari-lua/fengari), MIT: Lua-VM für Node, nur für Build und Tests in `tools/`.

World of Warcraft und alle zugehörigen Namen sind Marken von Blizzard Entertainment.
Crittler ist mit Blizzard Entertainment und den oben genannten Projekten nicht verbunden.
