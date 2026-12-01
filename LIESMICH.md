# Die Crittler – Gilden-Addon für WoW Forever

## Installation
1. Den Ordner `Crittler` nach `World of Warcraft/<Forever-Ordner>/Interface/AddOns/` kopieren.
   Für „Best Item“ muss zusätzlich der Ordner `Crittler_BestItemData` direkt in `Interface/AddOns/` liegen,
   also neben `Crittler`, nicht darin. Im Repository liegt er im Crittler-Ordner; das CurseForge-Paket
   legt ihn automatisch an die richtige Stelle. Wer von Hand kopiert, verschiebt ihn eine Ebene nach oben.
2. Spiel starten, in der Charakterauswahl unter „AddOns“ aktivieren.
3. Im Spiel `/crit` eingeben.

Jeder in der Gilde braucht das Addon. Daten werden nur zwischen Leuten ausgetauscht,
die gleichzeitig online sind.

Das Addon funktioniert nur für Mitglieder der Gilde „Die Crittlers“. Charaktere ohne Gilde
oder in einer anderen Gilde sehen statt der Reiter einen Hinweis, bekommen keine Banner,
Karten-Punkte oder Chat-Hinweise und senden und empfangen nichts.

Falls das Addon als „veraltet“ markiert ist: in `Crittler.toc` die Zahl hinter
`## Interface:` auf die aktuelle Client-Version setzen (`/dump (select(4, GetBuildInfo()))`).

## Funktionen
- **Level-Up-Feier** – Banner und Fanfare bei allen, wenn jemand aufsteigt.
- **Statistiken** – Rangliste mit Level, XP-Balken und Zone (Reiter „Statistiken“).
- **Todeszähler** – Wall of Shame und die letzten 50 Tode (Reiter „Tode“).
- **Freunde auf der Karte** – gelbe Punkte auf der Weltkarte, auch ohne Gruppe. Nicht in Dungeons.
- **Gemeinsame Quests** – Hinweis im Chat beim Annehmen, Übersicht im Reiter „Quests“.
- **Klasse, Spezialisierung, Rolle** – im Reiter „Statistiken“ mit Klassen-Icon und Tank/Heiler/DD,
  oben die Übersicht, welche Rollen gerade online sind.
- **Gruppensuche und Termine** – „Jetzt Gruppe suchen“ oder einen Termin mit Tag und Uhrzeit anlegen.
  Alle bekommen ein Banner, sagen per Klick zu oder ab, und man sieht, ob Tank, Heiler und DDs
  dabei sind. Termine erinnern 15 Minuten vorher und zum Start (Reiter „Termine“).
- **Ausrüstungs-Rangliste** – im Reiter „Statistiken“ zwischen Level und Ausrüstung (Gegenstandsstufe) umschalten.
- **Wochenstatistik** – im Reiter „Statistiken“ unter „Diese Woche“: Level, Quests, seltene Beute und Tode
  seit Montag, mit Punkten und dem „Crittler der Woche“.
- **Rückblick beim Einloggen** – kurz nach dem Login steht im Chat, was sich seit dem letzten Besuch
  getan hat: neue Level, Tode, Erfolge und neue Mitglieder. Erfasst werden alle, die gerade online sind.
  Abschaltbar in den Optionen.
- **Erklärungen** – oben in jedem Reiter steht, wofür er da ist. Das „?“ oben rechts blendet sie aus.
- **Berufe** – wer welchen Beruf auf welcher Stufe hat, nach Beruf gruppiert, mit Suchfeld (Reiter „Berufe“).
- **Wunschliste** – bis zu 10 Gegenstände eintragen (Shift-Klick oder Name). Findet ein anderer
  Crittler so etwas oder hat es in der Tasche, bekommen beide einen Hinweis (Reiter „Wünsche“).
- **Soundboard** – Sounds bei allen abspielen (Reiter „Sounds“).
- **Erfolge** – 19 eigene Gilden-Erfolge (Reiter „Erfolge“).
- **Loot-Angeber** – seltene und bessere Drops werden als Banner geteilt.
- **Ausrüstung ansehen** – ein Klick auf eine Zeile im Reiter „Statistiken“ zeigt rechts neben dem Fenster
  die angelegten Gegenstände dieser Person, mit Tooltip. Ist sie offline, sieht man den zuletzt
  gespeicherten Stand.
- **Rezepte** – ein Klick auf eine Zeile im Reiter „Berufe“ zeigt die Rezepte dieser Person. Erfasst werden
  sie, sobald jemand sein Berufsfenster öffnet. Die Suche im Reiter „Berufe“ findet ab drei Buchstaben
  auch Rezepte und zeigt, wer sie herstellen kann.
- **Best Item** – der Reiter „Best Item“ (oder `/crit best`) öffnet ein eigenes Fenster. Es zeigt pro Ausrüstungsplatz die drei besten Gegenstände für deine Klasse,
  Spezialisierung und dein Level: Icon, Name mit Tooltip, Mindestlevel, Quelle (Quest, Dungeon-Boss, Herstellung
  oder Gegner in der offenen Welt) und der Gewinn gegenüber dem Angelegten in Prozent. Zweihandwaffen werden
  mit Waffenhand plus Schildhand verglichen. Oben im Fenster: Spezialisierung (automatisch oder fest),
  Vorschau auf Gegenstände bis 2, 5 oder 10 Level über dir, Quellen ein- und ausblenden und eigene Gewichte.
  Gezeigt wird nur, was erreichbar ist: Quests und Gegner bis 5 Level über dir (plus Vorschau).
  Die Texte sind deutsch oder englisch, je nach Sprache des Spiels. Im Kampf wird nichts berechnet.
- **Update-Hinweis** – gibt es eine neuere Version, erscheint beim Einloggen ein Banner, oben im Fenster
  ein roter Streifen und am Minimap-Knopf ein roter Punkt. Jeder merkt sich die höchste Version, die er
  gesehen hat, und sagt sie weiter; der Hinweis kommt also auch, wenn gerade niemand mit der neuen
  Version online ist. Im Reiter „Statistiken“ sind Leute mit alter Version markiert.
- **Was ist neu** – nach einem Update zeigt ein Fenster einmal die Änderungen.

## Minimap-Button
Linksklick öffnet das Fenster, Rechtsklick schreibt die Rangliste in den Chat,
mit gedrückter Maustaste lässt er sich um die Minimap ziehen.

## Befehle
- `/crit` – Fenster öffnen/schließen
- `/crit test` – Test-Banner
- `/crit play murloc` – Sound abspielen
- `/crit suche Todesminen` – Gruppensuche starten
- `/crit beruf schmied` – wer hat diesen Beruf, mit Stufe
- `/crit rezept trank` – wer kann etwas mit diesem Namen herstellen
- `/crit wunsch <Gegenstand>` – auf die Wunschliste setzen (ohne Angabe: Liste anzeigen)
- `/crit best` – Best Item: die besten Gegenstände pro Platz
- `/crit rolle tank|heal|dd|auto` – eigene Rolle von Hand festlegen
- `/crit version` – eigene Version, neueste bekannte Version und die Versionen aller Crittler
  (`/crit version ignorieren` schaltet den Update-Hinweis für die aktuelle Version ab)
- `/crit neu` – Fenster „Was ist neu“ anzeigen
- `/crit minimap` – Minimap-Button ein-/ausblenden
- `/crit reset` – gespeicherte Mitglieder und Tode löschen

Im Reiter „Optionen“ lassen sich Sounds, Banner, Karten-Pins, das Teilen der eigenen Position,
Termin-Erinnerungen und der Minimap-Knopf abschalten sowie Loot-Schwelle, eigene Rolle und
Ton-Kanal einstellen.

## Neue Version veröffentlichen (CurseForge)
Die Versionsnummer steht nirgends im Code, sie kommt aus dem Git-Tag.

Vor dem Tag oben in `Update.lua` in `ns.CHANGELOG` einen Eintrag für die neue Version ergänzen
(neueste zuerst). Das ist der Text im Fenster „Was ist neu“. Die Versionsnummer dort muss
genau dem Tag entsprechen.

```bash
git add -A
git commit -m "Kurze Beschreibung der Änderung"
git tag 1.2.1
git push origin main --tags
```

Ist im GitHub-Repo das Secret `DISCORD_WEBHOOK_URL` hinterlegt (Settings > Secrets and variables >
Actions), meldet `.github/workflows/discord.yml` jede neue Version mit den Commit-Nachrichten
im Discord. Ohne das Secret passiert nichts.

CurseForge baut aus dem Tag automatisch das Zip. Ein Tag mit `beta` oder `alpha` im Namen
(z. B. `1.3.0-beta1`) wird als Beta bzw. Alpha markiert, alles andere als Release.
Die Commit-Nachrichten seit dem letzten Tag werden zum Changelog.

## Best Item: Daten neu bauen
Addons können nicht ins Internet. Alle Daten für „Best Item“ stehen deshalb in der erzeugten Datei
`Crittler_BestItemData/BestItemDB.lua` (nicht von Hand ändern). Nach einem Patch wird sie neu gebaut.
Dafür braucht es Node.js und Git:

```bash
cd tools
npm install            # nur beim ersten Mal
npm run build -- --fetch
npm test
```

`--fetch` holt die Quellen (Polestar und forever-db) frisch von GitHub nach `C:\Projekte\_quellen`,
also neben den Crittler-Ordner. Ohne `--fetch` wird aus dem vorhandenen Stand gebaut, mit
`--sources <Ordner>` aus einem anderen Ordner. Am Ende steht, wie viele Gegenstände und Quellen in der Datei sind.
Im Kopf der Datei stehen Datum, Client-Build und die Stände der Quellen. Danach die geänderte Datei
wie gewohnt committen und taggen.

`tools/ej-test.txt` enthält vier Zeilen für den Chat, mit denen sich im Spiel prüfen lässt, ob der
Abenteuerführer von Forever Beute pro Boss liefert.

## Lizenz
Crittler steht unter der GPL-3.0-only (`LICENSE`), weil „Best Item“ Daten und Code aus Polestar übernimmt.
Alle Quellen und ihre Lizenzen stehen in `THIRD_PARTY.md`.

## Anpassen
- **Eigene Sounds:** `.ogg` oder `.mp3` in `Crittler/Sounds/` legen und in `Soundboard.lua`
  eine Zeile ergänzen, z. B. `{ key = "airhorn", label = "Airhorn", file = "airhorn.ogg" },`.
  Alle brauchen dieselbe Datei. Danach das Spiel neu starten.
- **Eigene Erfolge:** Liste oben in `Achievements.lua`. Vergeben wird mit `ns:Award("key")`.
- **Sprüche:** Level-Sprüche in `LevelUp.lua`, Todes-Sprüche in `Deaths.lua`.
- **Loot-Schwelle:** im Reiter „Optionen“ unter „Loot teilen ab“.
