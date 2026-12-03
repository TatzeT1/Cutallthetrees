# Playtest 2026-12-03 (exe Stand 688974a) – Findings

Besser als gestern: Shop ist da, erste Kette (Annahme → Sägewerk → Lager) läuft durch.

## F1 Unbekanntes Haus am Spawn
Rot-weiß gestreifter Stand mit Kisten, Fässern, Schild und blauer Bodenplatte auf heller Fläche
(Screenshot 4). Spieler und Figuren laufen hindurch (keine Kollision). Zweck unklar → **entfernen**.
Zu klären: welches Modell/Skript (nicht in `SiteKeepout.BUILDINGS`; vermutlich Händler-/Shop-Kulisse).

## F2 Rückezüge (grüne Forwarder) am Holzankauf
- Fahren durcheinander und durch Menschen (Träger) hindurch, keine Ausweich-/Kollisionslogik.
- Stehen zu dritt gleichzeitig am Ankauf (Screenshot 1, 3), stauen sich, überlappen.
- Tragen sichtbar nur einen Stamm, Abladen dauert sehr lange.
- Gewünscht: eigener Verkaufspunkt für Fahrzeuge (Ideen sammeln, siehe Fragen).

## F3 Stadt
Aktuell „08/15-Häuserstadt“. Gewünscht: die früher generierte **Altstadt (3D)** nutzen,
Gym und benötigte Gebäude dort hinein bzw. im Altstadt-Stil.

## F4 Förderbänder um Ecken
Gerade geht, Ecken verbinden sich nicht zuverlässig. Ziel wie Satisfactory: Klick auf Anfang,
Klick auf Ende, Band verbindet sich selbst – simpel und zuverlässig.

## F5 Erklärung Holzannahme (Log Intake)
Unklar, dass und wie das Holz dort ankommt (Träger/Rückezüge? per E?). Braucht sichtbare
Erklärung (Aufgabenliste, Schild, Info-Fenster, ggf. Pfeil vom Wald zur Annahme).

## F6 Sägewerk ohne Animation
Man sieht nicht, dass etwas passiert. Gewünscht: Säge-Animation, Stamm rein, Bretter raus.

## F7 Lager: Entnehmen und Verkaufen unklar
- 276 Planks im Lager (Storage Small). Prompt „Insert goods“ erscheint, manchmal kurz „Take“.
- „Take“ drücken bewirkt nichts Sichtbares; unklar, wohin die Bretter gehen.
- Unklar, wie man Bretter verkauft (letzte Aufgabe „Realise the first plank at the timber buyer“
  bleibt offen).

## F9 Mitarbeiter stehen herum, Bäume fallen woanders
Produzenten (Helfer, Termiten, Biber, Specht, Bagger) stehen in einer Gruppe untätig zwischen
Stümpfen (Screenshot 5), während Bäume an zufälligen anderen Stellen umkippen. Fällen-Logik und
Figuren sind entkoppelt: Figur muss zum Baum laufen, arbeiten, Baum fällt dort.
(Ähnlich zum Fix `fix-crew-start-idle`, aber offenbar nicht gelöst.)

## F8 Allgemein
Erklärungen noch nicht perfekt; jeder Schritt der ersten Kette muss ohne Vorwissen verständlich sein.

## Entscheidungen des Users (2026-12-03)
- **Reihenfolge:** zuerst die erste Kette perfekt machen: F7 Verkauf, F4 Bänder, F5 Annahme-Erklärung,
  F6 Sägewerk, F9 Mitarbeiter fällen sichtbar. Danach Fahrzeuge (F2), Haus weg (F1), Altstadt (F3).
- **Verkauf:** baubare Verkaufsstation; Lager/Sägewerk per Band anschließen, Geld kommt automatisch.
  „Take“ am Lager nimmt Bretter in die Hand (manuell zum Ankauf tragen).
- **Fahrzeuge:** nicht vollautomatisch. HR-Tafel: Mitarbeiter und Fahrzeuge bekommen per Liste ein
  Ziel (Fällgebiet, Holzannahme X, Verkauf); neue stehen bis zur Zuweisung auf „frei“.
- **Kollision:** realistischer. Fahrzeuge fahren nicht ineinander und nicht durch Menschen: warten
  oder außen herum, die am wenigsten aufwendige Lösung. Abladen darf schnell gehen.
- **Bänder:** Auto-Pfad Klick-Klick (Band findet den Weg mit Kurven selbst, Vorschau grün/rot).
- **Sägewerk:** nur „Maschine läuft“ (Sägeblatt dreht, Rauch/Lampe), keine volle Durchlauf-Animation.
- **Stadt:** Altstadt-Modell einsetzen, Gym/Kantine etc. als Altstadt-Gebäude, Innenräume behalten.
