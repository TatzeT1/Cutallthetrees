# Cut All the Trees – Konzept „Holzwirtschaft“, Fassung 3 (Werk, Strom, Bauen – Satisfactory-Logik; Meilensteine M5.9 und M5.11, Personal und Störungen in M6)

Fassung 3 (mit Nachtrag Vision 2026-11-30 abends, Spieldauer 2026-12-01 auf 10–40 h neu gefasst, Karten, Prestige, Personal, Gegenwind, Tag-Nacht) · Stand: 2026-11-30, ins Repo übernommen am 2026-12-01 · ersetzt Fassung 2 **vollständig** (archiviert unter [`docs/archiv/HOLZWIRTSCHAFT_F2.md`](archiv/HOLZWIRTSCHAFT_F2.md); dort stehen weiterhin die umgesetzten Teile 1–3 nach Fassung 2) (Abschnitt 15 „Planieren, Fundamente, Siedlungen“ und die Waldbörse-Wette aus 8.2 werden inhaltlich übernommen, siehe 6.6 und 13).
Grundlage: verbindliche User-Entscheidungen vom 2026-11-30 (Kasten unten), `docs/archiv/HOLZWIRTSCHAFT_F2.md` (Fassung 2), `docs/PLAN.md` (2.x, 3.2, 3.3, 5, Änderungslog M5.7 Teil 1–3), `docs/MULTIPLAYER.md` (R1–R11, 4.1–4.8), `docs/BALANCING.md`, `data/balance.json` (Abschnitte `items`, `recipes`, `machines`, `power_plants`, `factory`, `refinements`), `src/core/factory*.gd`, `defs_factory.gd`, `src/world/factory_view.gd`, `factory_meshes.gd`, Manifeste `assets/models/{factory,goods,yard,power,build,props/corporate,vehicles}/manifest.json`, Fortschritts-Konzept „Paket B“ (`docs/FORTSCHRITT.md`, im Folgenden **FK**).

Beim Entwurf wurde nichts im Repo geändert; seit 2026-12-01 ist diese Fassung die gültige `docs/HOLZWIRTSCHAFT.md`. **Alle Zahlen sind Startwerte** (Überschlag gegen die Simulator-Kurven aus FK 1.1/6.2 und die Veredelungspreise in `balance.json`). Formeln und Regeln sind verbindlich, ihre Konstanten sind Stellschrauben (Abschnitt 11.4).

**Einordnung in den Plan (Stand 2026-12-01, `docs/PLAN.md` Abschnitt 5):** Die Teile 4–8 von M5.7 nach Fassung 2 entfallen und werden durch die Teile dieser Fassung ersetzt:

| Teile dieser Fassung (Abschnitt 15) | Meilenstein |
|---|---|
| 1 Item-Kern, 2 Werk in der Welt, 3 Ego-Bau und Pfad „Fabrik“ | **M5.9** Fabrik F3 – Kern und Bau-Modus |
| 4 Logistik, 5 Strom, 6 Fundamente, 7 späte Ketten | **M5.11** Fabrik-Ausbau |
| 8 Werkspersonal und Störungen (17.3, 17.4) | **M6** Gegenwind und Personal |
| 8 Tag-Nacht und Regen im Werk (17.5), 9 Häuser und Siedlung | **M5.13** Welt |
| 17.1 Mehrere Karten, 17.2 Prestige | **M7** Prestige und zweite Karte (M5.9 legt nur das Datenmodell an) |
| 17.6 Koop im Werk | **M6.5** Koop |

> ## Verbindliche User-Entscheidungen (2026-11-30, gehen allen anderslautenden Stellen in PLAN, HOLZWIRTSCHAFT F2 und FK vor)
>
> 1. **Kein Musterwerk-Knopf.** Alles wird selbst gebaut; es gibt nur eigene Blaupausen (kopieren/einsetzen). Die Übergangs-Automatik `interim_autobuild` entfällt, sobald der Bau-Modus da ist.
> 2. **Freischaltung über den Skilltree-Pfad „Fabrik“ mit Geld**, nicht über Umsatz-Konzernstufen. Konzernstufen sind höchstens ein satirischer Titel, **nirgends ein Gate** (FK wird korrigiert, Abschnitt 12).
> 3. **Echte Einzelteile auf Bändern**, sichtbar fahrend; Splitter, Merger; Maschinen mit Rezepten A → C, A + B → D; Ketten müssen ausbalanciert werden; am Ende läuft alles automatisch.
> 4. **Bauen überall auf gerodeter Fläche**, kein festes Werksgelände; Bänder frei durch die Welt; Raster + Fundamente; Bänder mit Kurven, Rampen, Liften.
> 5. **Rohstoff-Eingang:** Annahme-Station (Abholer-Crews, Lkw oder Spieler liefern Stämme an); der Spieler legt Stämme per E von Hand aufs Band oder in eine Maschine. Keine automatische Fäll-Station.
> 6. **Verkauf:** Waren ins Lager; Lkw/Zug bringen sie sichtbar zum Händler bzw. Hafen; der Spieler kann selbst aus dem Lager holen und beim Händler verkaufen.
> 7. **Strom vereinfacht:** Kraftwerke versorgen alles im Umkreis, keine Leitungen. Brennstoff aus Holzresten; Köhlerei, Presskohle, Pyrolyse bleiben als Kette.
> 8. **Produkte:** früh echte Holzwaren (Bretter, Möbel, Papier, Kohle …), spät Satire-Waren als greifbare Objekte (Aktenordner mit CO₂-Zertifikaten, Kisten „Artenpunkte“, Future-Koffer …). Satire nur auf die Konzernlogik, keine Marken.
> 9. **Größe:** einige hundert Maschinen, Ketten mit 5–10 Stufen; flüssig auf normalen PCs (≤ 3 Mio. Dreiecke, ≤ 400 Draw-Calls).
> 10. **Offline steht die Fabrik still.** Keine Offline-Produktion.
> 11. **Werk ab Midgame Pflicht** (ohne Werk ≥ 3 × normal, > 60 h; neu gefasst 2026-12-01).
> 12. **Koop:** alles über Befehle via `GameSession.apply`, deterministisch, Digest.
>
> **Nachtrag Vision (2026-11-30 abends, jetzt `docs/PLAN.md` Abschnitt „Vision (Stand 2026-12-01)“, ebenso verbindlich; Umsetzung im Werk: Abschnitt 17)**
> 13. **Durchlauf 10–40 h** (Satisfactory-artig; neu gefasst 2026-12-01: gute Spieler ≈ 10 h, normal ≈ 20 h, schlecht geskillt bis 40 h) statt ≈ 2–3 h. Ketten, Preise, Freischaltungen und alle Simulator-Profile werden darauf ausgelegt; alle Zeitangaben dieser Fassung sind Stunden eines Durchlaufs von ≈ 20 h (Profil „normal“); alle Zahlen sind Startwerte.
> 14. **Spielende = Finale + Prestige-Neustart** auf einer neuen Karte/einem neuen Kontinent; **Blaupausen bleiben erhalten** (dazu dauerhafte Boni, Kosmetik).
> 15. **Mehrere Karten**, Reisen per Flugzeug/Hafen; **Fabriken je Karte**; der **Hafen** ist Verkaufs- und Exportpunkt.
> 16. **Personal** wird eingestellt und Gebieten/Aufgaben zugewiesen (z. B. „diese Annahme beliefern“).
> 17. **Gegenwind durch Tiere und Natur** (z. B. umgestürzte Bäume blockieren Bänder), verhinderbar mit Personal.
> 18. **Tag-Nacht-Zyklus und Regen**; Maschinen und Fahrzeuge haben Lichter.
> 19. **Mittelklasse-Gaming-PC**; Forward+ ist möglich (Wechsel wird geprüft, CLAUDE.md erst nach Bestätigung).
> 20. **Koop für 2–4 Spieler ist wichtig.**

---

## 0. Kurzfassung

| Wunsch des Users | Lösung in Fassung 3 |
|---|---|
| Satisfactory-Fabrik mit echten Teilen | **Item-Simulation im Core** mit festem 10-Hz-Takt: jedes Teil ist ein Eintrag auf einem Bandsegment (Abstände statt Einzelphysik), Maschinen mit Eingangs- und Ausgangspuffern, ganzzahlige Rezepte mit Zykluszeit, Weichen, Überlauf- und Sortierweichen, Zusammenführungen, Lager (Abschnitte 3, 4, 9). |
| Alles selbst bauen, überall | **Bau-Modus in der Ego-Sicht** auf einem **weltweiten 2-m-Raster**, überall auf Kahlfläche; Fundamente (4 m) für Hang und Etagen; Band-Ziehen mit Kurven, Rampen, Liften, Brücken; Abriss mit voller Erstattung; Blaupausen; Undo (Abschnitt 7). |
| Ketten mit 5–10 Stufen, ausbalancieren | **29 Rezepte, 17 Maschinentypen, 6 Kraftwerke.** Längste Kette Stamm → … → Future-Koffer mit 8 Maschinenstufen; drei Zweige (Bretter/Möbel, Wertpapier-Rückgrat, Brennstoff) mit Nebenprodukten, die sich gegenseitig speisen (Abschnitt 2). |
| Freischalten mit Geld | **Pfad „Fabrik“** mit 34 Knoten: die zehn bisherigen Veredelungen werden **Produktlinien** (gleiche IDs und Preise), dazu Logistik-, Strom- und Ausbau-Knoten; Gate = Vorgänger im Pfad + Preis (Abschnitt 8). |
| Echte Waren, sichtbarer Verkauf | Waren in **Lager**; **Verladestation** belädt **Lkw** (ab Hafen auch **Zug**); Händler im Basislager und **Hafen** am See zahlen bei Ankunft; Tragen aus dem Lager geht immer (Abschnitt 5). |
| Strom ohne Leitungen | **Versorgungsradius** je Kraftwerk (40 m bis 400 m), überlappende Kreise bilden ein Netz, anteilige Drosselung je Netz (Abschnitt 6). |
| Skala bis 390 Mrd. Bäume | **Konzernstatistik auf dem Etikett:** jedes Teil trägt ein 8-bit-Etikett „Bäume je Los“; ein Stamm-Los = 12 Weltstämme; Wert beim Verkauf = Warenwert × Bäume des Etiketts × Preis-Multiplikator. Die Zahl der Teile bleibt baubar (25 bis ≈ 900 Lose/min), der Geldwert wächst mit (Abschnitt 1.3). |
| Offline steht alles | Werk, Lkw und Züge stehen; gelieferte Stämme füllen die Annahme, der Rest geht als Rohholz an den Händler (Fremdvergabe-Preis, 50 % Offline-Effizienz) (Abschnitt 5.6). |
| Werk ab Midgame Pflicht | Rohholz beim Händler bringt nur den **Fremdvergabe-Preis** (0 / 0,7 / 0,7 / 0,55 / 0 …, aus Teil 1 geeicht). Ab der CO₂-Linie bringt das Werk je Stamm ≥ 5 ×, ab Biomasse ≥ 17 × so viel; werkmuffel > 60 h (≥ 3 × normal) (Abschnitt 1.4). |
| Flüssig, ≤ 3 Mio. Dreiecke, ≤ 400 Draw-Calls | Teile als **MultiMesh je Gut**, Instanz-LOD (voll < 25 m, Quader < 70 m, darüber keine Teile, nur laufendes Band); Maschinen als MultiMesh je Modell mit Nah/Fern-Partition; Item-Takt ≤ 2,5 ms bei 600 Maschinen und 40.000 Teilen (Abschnitt 9.7, 10). |
| Koop (2–4 Spieler) | Werk läuft **im Gleichschritt**: Befehle tragen den Host-Takt, jeder Teilnehmer rechnet dieselbe ganzzahlige Item-Simulation; Werks-Digest alle 5 s, bei Abweichung kommt der Werksblock neu (Abschnitt 9.6). |
| Durchlauf 10–40 h | Linien im Abstand von 1–2 h (Bauholz ≈ 1,7 h, Futures ≈ 16 h, Finale ≈ 18–20 h); Simulator eicht „normal“ auf ≈ 20 h, „aktiv“ auf ≈ 10 h (Abschnitte 11.3, 12.1). |
| Mehrere Karten, Prestige | Werk **je Karte** (eigener Block im Spielstand), Hafen = Export zwischen Karten; Blaupausen sind Konzernbesitz über Karten und Prestige hinweg (17.1, 17.2). |
| Personal, Gegenwind | **Werkspersonal** mit Zuweisung (Annahme beliefern, Störungsdienst, Werkschutz, Wildtier-Management); **Störungen** (umgestürzter Baum auf dem Band, Affen im Lager, Protest an der Verladestation) aus einem RNG im Spielstand, verhindert bzw. behoben durch Personal (17.3, 17.4). |
| Tag-Nacht, Regen | Maschinen- und Fahrzeuglichter (emissiv + wenige echte Lichter), Regen nur optisch; kein Einfluss auf Raten (17.5). |

### 0.1 Fünf Leitideen

1. **Jedes Teil ist echt, jede Zahl ist ganz.** Teile, Puffer, Fortschritt, Strom und Positionen sind Ganzzahlen im festen 10-Hz-Takt. Das macht die Simulation koop-fest, speicherbar und schnell, und was man sieht, ist was gerechnet wird.
2. **Bänder sind Abstandslisten, nicht Körper.** Ein Bandsegment speichert nur seine Teile mit Lücken dazwischen; je Takt schrumpft höchstens eine Lücke. Ein volles, stehendes Band kostet nichts (Abschnitt 9.2).
3. **Die Konzernstatistik steht auf dem Etikett.** Die Zahl der Teile bleibt im baubaren Bereich, der Wert jedes Teils wächst mit dem Spiel. Satire und Skalierung sind dasselbe: „1 Los = 12 Stämme = 75.858 Bäume (Konzernstatistik)“.
4. **Jede neue Stufe verbraucht die alte.** Ab Papier hängt jede Ware an der vorigen (Pacht → CO₂-Ordner → Biomasse-Derivat → Schürfrecht → Artenpunkte → Future), und der Bretter-Zweig liefert am Ende die Tropenholz-Koffer. Alte Linien werden Zulieferer, nie Schrott.
5. **Ein Rechner plant, einer läuft.** Der vorhandene Gleichgewichts-Rechner (`factory_flow.gd`) wird zum **Planungsrechner** (Soll-Raten, Engpass, Simulator, Testorakel); die Item-Simulation ist die Wahrheit im Spiel. Beide müssen auf allen Bot-Modulen auf ±3 % übereinstimmen (Assert W6).

### 0.2 Was sich gegenüber Fassung 2 ändert

| Thema | Fassung 2 (umgesetzt in Teil 1–3) | Fassung 3 (verbindlich) |
|---|---|---|
| Simulation | Gleichgewichts-Rechner, zustandslose Lose (Darstellung) | **Item-Simulation** (Teile, Puffer, Lager); Rechner nur noch Planung |
| Einkommen | `Preis = Σ ΔP_k (o_k + (1 − o_k) u_k)`, Schichtmeldung | **Verkauf echter Waren** bei Ankunft am Markt; Rohholz zum Fremdvergabe-Preis |
| Ort | festes Werksgelände 40/64/72 Felder östlich des Basislagers | **überall auf Kahlfläche**, weltweites 2-m-Raster |
| Bauen | Musterwerk-Knopf, Interim-Ausbau | **nur selbst bauen + eigene Blaupausen**; Interim nur bis zum Bau-Modus (Teil 3) |
| Freischaltung | Veredelung (`req_producer`), Fabrik-Knoten mit `pN × n` bzw. FK: Konzernstufe | **Pfad „Fabrik“: Vorgänger + Geld**; Veredelungen werden Produktlinien |
| Bänder | Werksnorm global 60/120/240/480 Lose/s, ein Gut je Band | **Band Mk1–Mk4 je Band** 60/120/240/480 Teile/min, gemischte Bänder erlaubt, Sortierweiche |
| Raten | Stämme/s (40–180 je Linie) | Teile/min (Satisfactory-Größenordnung) |
| Strom | ein Netz je Werksgelände | **Versorgungsradius**, Netze aus überlappenden Kreisen |
| Verkauf | Verladerampe als Senke | **Lager → Verladestation → Lkw/Zug → Händler/Hafen**, Tragen per E |
| Offline | geschlossene Form mit Schichtmeldungen | **Werk steht**; Annahme füllt sich, Rest als Rohholz |
| Baureihe II/III | Rate und MW ×2/×4 | **entfällt** (mehr Maschinen statt größerer); Schichtmodell bleibt |

---

## 1. Satisfactory-Abgleich und Ökonomie

### 1.1 Was übernommen wird, was bewusst anders ist

| Satisfactory | Hier | Begründung |
|---|---|---|
| Teile fahren einzeln auf Bändern | **übernommen** | User-Entscheidung 3 |
| Förderband Mk1–Mk6 (60–1.200/min) | **Mk1–Mk4** (60/120/240/480/min), je Band baubar, Austausch durch Überbauen | vier Stufen reichen für ≈ 900 Lose/min Eingang; Mk5/Mk6 sprengten die Darstellung |
| Splitter, Merger, Smart/Programmable Splitter | **Weiche, Zusammenführung, Überlaufweiche, Sortierweiche** (Filter je Ausgang) | Kern des Verteil-Puzzles |
| Gemischte Bänder | **erlaubt**; Maschinen nehmen an jedem Eingang jede Zutat ihres Rezepts; ein falsches Teil am Bandkopf blockiert | wie Satisfactory; die Sortierweiche löst es |
| Konstrukteur/Assembler mit Rezepten, Nebenprodukte blockieren | **übernommen**, aber ein **unverbundener** Nebenausgang kippt auf den Reststoff-Haufen (verbunden und voll: blockiert) | Einstieg verzeiht, ausgebaute Linien müssen balanciert werden |
| Alternativrezepte | **teilweise** (Säge aus Rundholz, Hacker, Köhlern aus Rinde/Stamm, Pyrolyse aus Spänen) | Entscheidungen um Späne und Rinde |
| Übertakten mit Power Shards | **Schichtmodell** 50–250 % je Maschine, Leistung ∝ Takt^1,6, ohne Shards | Name „Übertakten“ gehört dem Nanobot-Finale |
| Stromkabel, Masten, Sicherung | **Versorgungsradius**, keine Kabel, **Drosselung statt Sicherung** | User-Entscheidung 7 und F2-Entscheidung 6 |
| Brennstoff-Veredelung erhöht den Brennwert | **übernommen** (Späne 40 → Holzkohle 300 → Presskohle 450 → Holzöl 900 MW·s) | Grund, die Brennstoffkette zu bauen |
| Ressourcenknoten mit Minern | **verworfen**; einziger Rohstoff ist Holz über die **Annahme** | User-Entscheidung 5 |
| Rohre und Flüssigkeiten | **verworfen**; Holzöl in Fässern, Gas in Flaschenbündeln, Leim im Eimer | ein Logistiksystem reicht |
| Fundamente, Wände, Rampen, Treppen, Zoop | **übernommen** (4-m-Fundament-Set) | User-Entscheidung 4 |
| Bau-Pistole, Ghost, Hotbar, Abriss mit Erstattung | **übernommen** | – |
| Blaupausen-Designer | **vereinfacht:** Rechteck kopieren und einsetzen, 32 Plätze | kein eigener Editor-Raum |
| Lager-Container | **übernommen** (Lager 24 Stapel, Lagerhalle 96 Stapel) | User-Entscheidung 6 |
| Lkw, Züge, Drohnen | **Lkw und Zug** mit festen Routen Station → Markt; **keine Drohnen** | User-Entscheidung 6; kompakte Welt |
| AWESOME Sink | **Händler und Hafen** zahlen Geld | das Spiel ist der Sink |
| HUB-Meilensteine, MAM | **Pfad „Fabrik“** im Skilltree | User-Entscheidung 2 |
| Fertigung mit Baumaterial | **verworfen**, Bauen kostet Geld | Idle-Ökonomie braucht den Geld-Sink |
| Erkundung, Kampf | **verworfen** | – |

### 1.2 Einkommen: Waren statt Auslastung

```
Erlös einer Ware  = V(Gut) × B(Etikett) × price_mult(jetzt) × Markt-Faktor
V(Gut)            = Holzanteil(Gut) × Stufenpreis P_s × Wertgewicht   (Tabelle 2.2, aus balance.json)
B(Etikett t)      = 2^(t / 8)  Statistik-Bäume, t = 0 … 255 (8 bit, Schritte ≈ 9 %)
Rohholz (Händler) = B × price_mult × (P_0 + Σ_(k ≤ gekaufte Linie) ΔP_k · o_k)    # Fremdvergabe
o_k               = [0, 0,7, 0,7, 0,55, 0, 0, 0, 0, 0, 0]                    # unverändert aus Teil 1
```

- **Stufenpreise** P_0 … P_9 sind die `price_per_tree` der bisherigen Veredelungen (1 / 3,25 / 10,6 / 34,3 / 112 / 363 / 1.180 / 3.830 / 12.400 / 40.500). Sie bleiben die Anker der gesamten Wirtschaft; die Simulator-Asserts aus M1–M5.7 (×20–30 Einkommen je Stufe) gelten weiter.
- **Holzanteil** = Stamm-Äquivalente in einer Einheit des Guts entlang seiner Hauptkette (Stamm 1, Späne 0,25, Bretter 0,3 …). Damit ist der Wert erhaltend: Wer ein Stamm-Los vollständig in Waren der Stufe k verwandelt, bekommt ≈ P_k je Baum, genau wie vorher bei u_k = 1.
- **Markt-Faktor:** Händler 1,0 für Holzwaren (Stufe ≤ 3), 0,5 für Finanzwaren (Stufe ≥ 4, „Der Holzhändler nimmt Papiere nur gegen Abschlag“); Hafen 1,0 für alles. Keine Sättigung (Frage 2 in 15).
- **Gezahlt wird bei Ankunft** am Markt (Lkw, Zug, Spieler), nie beim Herstellen. Der Simulator rechnet mit Lieferraten (11.1).
- `u_k`, Schichtmeldung (`latch_s`) und `Factory.price()` entfallen; `Simulation.time_to_next_event()` verliert die Schichtmeldung als Grenze. Das Werk zahlt in diskreten Takten über die `GameSession`.

### 1.3 Lose, Etiketten, Konzernstatistik

- **Ein Stamm-Los** (das Teil, das aus der Annahme kommt) = `factory.lot_stems` = **12 Weltstämme**. Mit FK 6.2 (gelieferte Weltstämme D = 5 … 180 St/s) liefert die Annahme **25 … 900 Lose/min** (`5 · D`): früh reicht eine Säge, spät braucht man zwei Mk4-Bänder.
- **Etikett:** Die Annahme kennt den Wert der gelieferten Stämme (FK 6.1 Regel 5: Statistik-Bäume je Stamm `V/B`). Beim Bilden eines Loses setzt sie `t = round(8 · log2(12 · V/B))` und trägt den Rundungsfehler als **Wertübertrag** ins nächste Los (deterministisch, nichts geht verloren).
- **Von Hand eingelegte Stämme** (E am Band, an der Maschine) sind **Einzelstämme** mit eigenem Etikett (`12 ×` kleiner); am Band sichtbar als einzelner Stamm (`good_log`), Lose als Bündel (`lot_rank1–5` nach Etikett).
- **Weitergabe:** Eine Maschine gibt jedem Ausgangsteil das Etikett der **ersten verbrauchten Einheit am Haupteingang** (Zutaten am zweiten Eingang zählen wertmäßig nur über V). Das Lager stapelt je Gut und führt je Stapel die **Summe der Bäume**; ausgelagerte Teile bekommen das mittlere Etikett mit Wertübertrag.
- **Warum Etiketten?** Ohne sie lohnte Horten: N wächst über das Spiel um ×3 Mio., eine im Lager gehaltene Ware würde mit der Zeit wertvoller. Mit Etikett ist der Wert beim Fällen festgeschrieben, Lagern bringt nichts (nur Preis-Multiplikatoren wirken beim Verkauf).
- Das **Losgrößen-Schild** steht an jeder Annahme: „1 Los = 12 Stämme = 75.858 Bäume (Konzernstatistik)“.

### 1.4 Werk ist Pflicht (User-Entscheidung 11)

Wert je Weltstamm in Vielfachen von P_0 = 1 (ohne `price_mult`), jeweils mit der neuesten gekauften Produktlinie:

| Produktlinie | Bauholz | Tropenholz | Palmöl | CO₂ | Biomasse | Schürfrecht | Artenpunkte | Futures |
|---|---|---|---|---|---|---|---|---|
| Rohholz beim Händler | 2,58 | 7,72 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 | 20,8 |
| Werk, neueste Ware (Tabelle 2.2) | 3,25 | 10,6 | 34,3 | 112 | 363 | 1.180 | 3.830 | 12.400 |
| Anteil ohne Werk | 79 % | 73 % | 61 % | 19 % | 5,7 % | 1,8 % | 0,5 % | 0,2 % |

- Das ist zahlengleich mit Fassung 2 bei `u = 0` bzw. `u = 1`; die Eichung „werkmuffel > 60 h“ aus Teil 1 bleibt gültig (Assert W2).
- Bis Palmöl ist das Werk ein Zugewinn (+26 % bis +65 %), ab CO₂ eine Notwendigkeit, ab Biomasse unverzichtbar.
- **Überlauf:** Liefern Abholer an eine volle Annahme, geht der Rest **sofort als Rohholz** an den Händler (Ticker „Rohholzüberschuss an den Fachhandel abgegeben. Zu Fachhandelskonditionen.“). Nichts hängt fest.

### 1.5 Ausnutzbarkeit

| Versuch | Ergebnis |
|---|---|
| Waren horten, bis N gestiegen ist | Etikett schreibt die Bäume beim Fällen fest; nur `price_mult` wirkt beim Verkauf (Kauf-Reihenfolge, gewollt) |
| Bauen/Abreißen im Kreis | Abriss erstattet exakt den zuletzt gezahlten Stückpreis → 0 $ |
| Teile beim Abriss verschwinden lassen | Inhalt geht ins nächste Lager (≤ 50 m) oder wird abgeschrieben; nie Geld |
| Händler-Abschlag umgehen | erst mit Hafen; der Hafen ist ein Knoten (20 M$) und braucht Transport |
| Stämme in den Köhlerofen statt zur Säge | erlaubt; kostet Bretter-Wert, liefert Asche und Kohle – eine Entscheidung |
| Rohholz-Überlauf absichtlich | bringt den Fremdvergabe-Preis, also ab CO₂ ≤ 19 % |
| Offline Annahme füllen, dann live verarbeiten | gewollt („Rückstau aus der Nacht“); Annahme fasst 200 Lose ≈ 1–8 min Eingang |
| Koop: zwei Spieler setzen dieselbe Zelle | Host-Reihenfolge, der zweite Befehl wird mit Grund abgelehnt |

---

## 2. Güter, Rezepte, Kettengraph

### 2.1 Rezepte (Schichtmodell 100 %)

Zyklus in Sekunden; Raten in Teilen/min. Jede Maschine hat genau ein eingestelltes Rezept (E-Karte); Kraftwerke verbrennen automatisch jeden zugelassenen Brennstoff.

| ID | Maschine | Zyklus | Eingang | Ausgang | Raten/min (Eingang → Ausgang) |
|---|---|---|---|---|---|
| `saw` | Sägewerk | 2 s | 1 Stamm | 2 Bretter + 2 Späne (Seite) | 30 → 60 + 60 |
| `saw_round` | Sägewerk | 2 s | 1 Rundholz | 3 Bretter + 1 Späne (Seite) | 30 → 90 + 30 |
| `chip` | Hacker | 2 s | 1 Stamm | 4 Späne | 30 → 120 |
| `debark` | Entrinder | 1 s | 1 Stamm | 1 Rundholz + 1 Rinde (Seite) | 60 → 60 + 60 |
| `glue` | Leimküche | 2 s | 1 Rinde | 1 Leim | 30 → 30 |
| `chair` | Tischlerei | 4 s | 2 Bretter + 1 Leim | 1 Stuhl | 30 + 15 → 15 |
| `table` | Tischlerei | 6 s | 4 Bretter + 1 Leim | 1 Tisch | 40 + 10 → 10 |
| `cabinet` | Tischlerei | 12 s | 6 Bretter + 3 Leim | 1 Schrank | 30 + 15 → 5 |
| `case` | Tischlerei | 6 s | 3 Bretter + 2 Leim | 1 Koffer (roh) | 30 + 20 → 10 |
| `flatpack` | Tischlerei | 4 s | 3 Spanplatten | 1 Regal-Bausatz | 45 → 15 |
| `board` | Plattenpresse | 4 s | 4 Späne + 1 Leim | 2 Spanplatten | 60 + 15 → 30 |
| `lacquer` | Lackiererei | 3 s | 1 Stuhl/Tisch/Schrank/Koffer | 1 Edel-… gleichen Typs | 20 → 20 |
| `paper` | Papiermühle | 2 s | 2 Späne | 1 Papier | 60 → 30 |
| `lease` | Druckerei | 4 s | 2 Papier | 1 Pachtvertrag | 30 → 15 |
| `kiln` | Köhlerofen | 6 s | 6 Späne | 2 Holzkohle + 1 Asche (Seite) | 60 → 20 + 10 |
| `kiln_bark` | Köhlerofen | 6 s | 6 Rinde | 2 Holzkohle + 1 Asche (Seite) | 60 → 20 + 10 |
| `kiln_log` | Köhlerofen | 6 s | 2 Stamm | 3 Holzkohle + 1 Asche (Seite) | 20 → 30 + 10 |
| `co2` | Druckerei | 4 s | 1 Pachtvertrag + 1 Asche | 1 CO₂-Ordner | 15 + 15 → 15 |
| `briquette` | Brikettpresse | 3 s | 2 Holzkohle + 1 Späne | 2 Presskohle | 40 + 20 → 40 |
| `pellet` | Pelletpresse | 2 s | 1 Rinde + 1 Späne | 2 Pellets | 30 + 30 → 60 |
| `biomass` | Druckerei | 6 s | 1 CO₂-Ordner + 2 Pellets | 1 Biomasse-Derivat | 10 + 20 → 10 |
| `pyro` | Pyrolyse-Anlage | 4 s | 2 Holzkohle | 1 Holzöl + 1 Rohgas (Seite; unverbunden: Fackel) | 30 → 15 + 15 |
| `pyro_chips` | Pyrolyse-Anlage | 4 s | 8 Späne | 1 Holzöl + 1 Rohgas (Seite) | 120 → 15 + 15 |
| `gas_clean` | Gasometer | 2 s | 1 Rohgas | 1 Pyrolysegas | 30 → 30 |
| `mining` | Druckerei | 6 s | 1 Biomasse-Derivat + 1 Holzkohle | 1 Schürfrecht-Urkunde | 10 + 10 → 10 |
| `seedling` | Ausgleichsbaumschule | 3 s | 2 Späne | 1 Setzlingsschale | 40 → 20 |
| `species` | Druckerei | 6 s | 1 Schürfrecht + 2 Setzlingsschalen | 1 Kiste Artenpunkte | 10 + 20 → 10 |
| `future` | Waldbörse | 8 s | 2 Kisten Artenpunkte + 1 Edel-Koffer | 1 Future-Koffer | 15 + 7,5 → 7,5 |
| `burn_*` | Kraftwerke | – | Brennstoff | Strom (+ Asche bei Holz/Kohle) | Tabelle 6.2 |

Diesel ist kein Teil: Er kommt per Liefervertrag über den Tankwagen ins Tanklager (6.2).

### 2.2 Güter und Werte (Startwerte)

V = Holzanteil × P_Stufe × Wertgewicht; „Händler“ = Markt-Faktor beim Holzhändler. Modelle: vorhanden (`goods/…`) oder neu (N, Blender-Liste 14).

| ID | Ware | Stufe | Holzanteil | V (je Baum im Etikett) | Händler | Verwendung | Brennwert MW·s | Modell |
|---|---|---|---|---|---|---|---|---|
| `log` | Stamm (Los) | 0 | 1,0 | Rohholz-Formel 1.2 | 1,0 | Säge, Hacker, Entrinder, Köhler, Heizwerk | 150 | `good_log`, `lot_rank1–5` |
| `debarked` | Rundholz | 0 | 0,9 | 1,0 | 1,0 | Säge (`saw_round`) | – | `good_debarked` |
| `bark` | Rinde | 0 | 0,1 | 0,2 | 1,0 | Leim, Pellets, Köhler, Heizwerk | 40 | `good_bark` |
| `chips` | Späne | 0 | 0,25 | 0,25 | 1,0 | Papier, Köhler, Brikett, Pellets, Platten, Pyrolyse, Baumschule, Heizwerk | 40 | `good_chips` |
| `planks` | Bretter | 1 | 0,3 | 1,4 | 1,0 | Tischlerei; **Verkauf** | – | `good_planks` |
| `glue` | Leim (Eimer) | 1 | 0,1 | 0,5 | 1,0 | Tischlerei, Plattenpresse | – | `good_glue` |
| `chair` / `table` / `cabinet` | Sitzlösung S-1 / Ablagefläche T-2 / Stauraum-Modul K-3 (roh) | 1 | 0,7 / 1,3 / 2,1 | 3 / 6 / 10 | 1,0 | Lackiererei; Verkauf | – | `good_furniture_*` |
| `case` | Koffer (roh) | 1 | 1,1 | 5 | 1,0 | Lackiererei | – | N `good_case` |
| `fine_chair` / `fine_table` / `fine_cabinet` | Edelholz-… | 2 | wie roh | 7,4 / 13,8 / 26 | 1,0 | **Verkauf** | – | `good_fine_furniture` |
| `fine_case` | Tropenholz-Koffer | 2 | 1,1 | 12 | 1,0 | Waldbörse (Future) | – | N `good_fine_case` |
| `board` | Spanplatte | 2 | 0,55 | 2,5 | 1,0 | Regal-Bausatz | – | N `good_particleboard` |
| `flatpack` | Regal-Bausatz R-0 („Selbstmontage ist Teilhabe“) | 2 | 1,65 | 14 | 1,0 | **Verkauf** | – | N `good_flatpack` |
| `paper` | Papier (Rolle) | 3 | 0,5 | 7 | 1,0 | Druckerei | – | `good_paper` |
| `lease` | Pachtvertrag (Mappe, Siegel ocker) | 3 | 1,0 | 34 | 1,0 | CO₂-Ordner; Verkauf | – | `good_securities` |
| `charcoal` | Holzkohle (Sack „Grillkohle“) | 3 | 0,5 | 2 | 1,0 | Kohlekraftwerk, Brikett, Pyrolyse, Schürfrecht, Großblock | 300 | `good_charcoal` |
| `ash` | Asche (Big Bag) | 3 | 0,5 | 0,1 | 1,0 | CO₂-Ordner | – | `good_ash` |
| `briquettes` | Presskohle | 4 | 0,55 | 3 | 1,0 | Kohlekraftwerk, Großblock | 450 | `good_briquettes` |
| `co2cert` | **Aktenordner mit CO₂-Zertifikaten** | 4 | 1,5 | 168 | 0,5 | Biomasse-Derivat; Verkauf | – | N `good_binder_co2` |
| `pellets` | Pellets (Sack) | 5 | 0,175 | 3 | 1,0 | Biomasse-Derivat, Heizwerk | 120 | `good_pellets` |
| `biomass` | Biomasse-Derivat (Ordner mit Pellet-Probe, „physisch hinterlegt“) | 5 | 1,85 | 670 | 0,5 | Schürfrecht; Verkauf | – | N `good_biomass_deriv` |
| `wood_oil` | Holzöl (Fass) | 5 | 0,75 | 6 | 1,0 | Ölkraftwerk | 900 | `good_wood_oil` |
| `raw_gas` | Pyrolyse-Rohgas (Flaschenbündel, Kappen grau) | 5 | 0,25 | 0 | – | Gasometer; sonst Fackel | – | `good_gas_bottles` |
| `pyrogas` | Pyrolysegas (Flaschenbündel, Kappen orange) | 6 | 0,25 | 4 | 1,0 | Gasturbine | 600 | `good_gas_bottles` |
| `mining_right` | Schürfrecht-Urkunde (Rolle mit Wachssiegel) | 6 | 2,35 | 2.770 | 0,5 | Artenpunkte; Verkauf | – | N `good_mining_deed` |
| `seedling` | Setzlingsschale (12 gleiche Setzlinge) | 7 | 0,5 | 20 | 1,0 | Artenpunkte | – | `good_seedling` |
| `species_pt` | **Kiste „Artenpunkte“** | 7 | 3,35 | 12.800 | 0,5 | Future; Verkauf | – | N `good_species_crate` |
| `future` | **Future-Koffer** („Wald, der noch steht“) | 8 | 7,8 | 97.000 (mit Knoten Sauerstofflizenz × 3,27) | 0,5 | **Verkauf** | – | `good_future` (prüfen) bzw. N `good_future_case` |

- **Holzanteile** sind Herkunftsrechnung, keine Physik: Stamm 1 = 4 Späne (Hacker) = 2 Bretter + 2 Späne (Säge, 0,6 + 0,5 ≈ 1,1). Die Validator-Regel (9.8) prüft, dass V je Gut höchstens ±30 % vom Produkt „Holzanteil × P_Stufe“ abweicht.
- **Unlackierte Möbel und Rohstoffe** sind verkäuflich, aber schwach (Ausstiegspunkt für Anfänger).
- **Sauerstofflizenz** (Knoten `oxygen`, Finale-Phase) baut nichts, sondern legt jedem Future-Koffer eine Lizenz bei: V(future) × 40.500 / 12.400.

### 2.3 Rezept-Graph

```
                            ┌──────────── Bretter-Zweig (Stufe 1–2) ───────────────────────────────┐
Annahme ─ Stamm ─┬─ Sägewerk ── Bretter ──┬─ Tischlerei (Stuhl/Tisch/Schrank) ─ Lackiererei ─ Edelmöbel → Verkauf
                 │      └─ Späne (Seite)  └─ Tischlerei (Koffer) ─ Lackiererei ─ Tropenholz-Koffer ─────────┐
                 ├─ Entrinder ─ Rundholz ─ Sägewerk (3 Bretter + 1 Span)                                   │
                 │      └─ Rinde ─┬─ Leimküche ─ Leim ─→ Tischlerei, Plattenpresse                          │
                 │                ├─ Pelletpresse (+ Späne) ─ Pellets ──────────────────┐                   │
                 │                └─ Köhlerofen / Heizwerk                              │                   │
                 └─ Hacker ─ Späne ─┬─ Papiermühle ─ Papier ─ Druckerei ─ Pachtvertrag  │                   │
                                    │                                    │ + Asche      │                   │
                                    │                         Druckerei ─ CO₂-Ordner ─ + 2 Pellets          │
                                    │                                    Druckerei ─ Biomasse-Derivat       │
                                    │                                    + Holzkohle ─ Druckerei ─ Schürfrecht
                                    │                                    + 2 Setzlinge ─ Druckerei ─ Kiste Artenpunkte
                                    │                                    2 Kisten + Tropenholz-Koffer ─ Waldbörse ─ Future-Koffer → Hafen
                                    ├─ Baumschule ─ Setzlingsschalen ─────────────────────↑
                                    ├─ Plattenpresse (+ Leim) ─ Spanplatten ─ Tischlerei ─ Regal-Bausatz → Verkauf
                                    └─ Köhlerofen ─ Holzkohle ─┬─ Kohlekraftwerk, Großblock (Strom, Asche)
                                            └─ Asche ─→ CO₂    ├─ Brikettpresse (+ Späne) ─ Presskohle ─ Kohle/Großblock
                                                               ├─ Pyrolyse ─ Holzöl ─ Ölkraftwerk
                                                               │      └─ Rohgas ─ Gasometer ─ Pyrolysegas ─ Gasturbine
                                                               └─ Druckerei (Schürfrecht)
```

- **Längste Kette** (Wertpapier-Rückgrat): Stamm → Hacker → Späne → Papiermühle → Papier → Druckerei (Pacht) → Druckerei (CO₂) → Druckerei (Biomasse) → Druckerei (Schürfrecht) → Druckerei (Artenpunkte) → Waldbörse = **9 Maschinenstufen**; Bretter-Zweig bis zur Waldbörse 5 Stufen; Brennstoffkette Span → Kohle → Presskohle/Öl/Gas 3–4 Stufen.
- **Bedarf je Future-Koffer** (Startwerte): 30 Späne + 2 Rinde für zwei Kisten Artenpunkte (Pacht 8, Köhlerofen 12 → 2 Holzkohle + 2 Asche … davon 2 Kohle übrig als Brennstoff, Pellets 2, Setzlinge 8) plus ein Tropenholz-Koffer (3 Bretter + 2 Leim). Mit Hackern ≈ 8, mit Sägen ≈ 15 Stamm-Lose; die Säge liefert dabei 30 Bretter Überschuss für Möbel.
- **Knappheiten nach Phase:** früh Späne im Überfluss (Heizwerk), ab Palmöl Späne knapp (Papier vs. Köhlerofen vs. Strom) → **Hacker**; ab Tropenholz Rinde knapp (Leim vs. Pellets vs. Brennstoff) → Entrinder-Verhältnis; ab Biomasse Holzkohle knapp (Strom, Schürfrecht, Pyrolyse) → Brennstoff-Entscheidung.
- **Asche** kommt aus Köhlerofen, Heizwerk, Kohlekraftwerk und Großblock. Wer ganz auf Öl und Gas umstellt, hat keine Asche mehr für CO₂-Ordner. Pointe bleibt: „Für die Zertifikate brauchen wir die Kohle.“
- **Tote Enden:** Rohgas ohne Gasometer → Fackel; Seitenausgänge ohne Band → Reststoff-Haufen (sichtbar, wächst, Teile verloren, Ticker „Reststoffe werden der Natur zurückgegeben.“).

---

## 3. Maschinen und Kraftwerke

Raster 2 m (ein „Feld“), Größe in Feldern; Ports aus den Manifest-Empties (Front +Y, `in` hinten, `out_main` vorn, `out_side` rechts, `in_2` links hinten; Höhe 0,8 m). „Knoten“ = Freischalt-Knoten im Pfad Fabrik (Abschnitt 8). Preis = Grundpreis × 1,04^n (n = Zahl dieses Typs im Besitz; Kraftwerke 1,08^n), Abriss erstattet den zuletzt gezahlten Stückpreis.

| ID | Name | Felder | Ports | Rezepte | Strom MW | Knoten | Grundpreis | Modell |
|---|---|---|---|---|---|---|---|---|
| `intake` | Holzannahme | 2 × 2 | out_main, out_left, out_side | Quelle (200 Lose Puffer) | 0 | `lumber` | 1. gratis, weitere 1.000 $ × 1,5^n | `factory/intake` |
| `sawmill` | Sägewerk | 2 × 2 | in, out_main, out_side | saw, saw_round | 5 | `lumber` | 56 $ | `factory/sawmill` |
| `chipper` | Hacker | 2 × 2 | in, out_main | chip | 8 | `chipper` | 31.000 $ | N `factory/chipper` |
| `debarker` | Entrinder | 1 × 2 | in, out_main, out_side | debark | 4 | `tropical` | 1.870 $ | `factory/debarker` |
| `glue_kitchen` | Leimküche | 2 × 2 | in, out_main | glue | 6 | `tropical` | 1.870 $ | `factory/glue_kitchen` |
| `carpentry` | Tischlerei | 2 × 2 | in, in_2, out_main | chair, table, cabinet, case, flatpack | 6 | `tropical` | 1.870 $ | `factory/carpentry` |
| `paint` | Lackiererei | 2 × 2 | in, out_main | lacquer | 8 | `tropical` | 1.870 $ | `factory/paint` |
| `board_press` | Plattenpresse | 2 × 2 | in, in_2, out_main | board | 10 | `board` | 4.500 $ | N `factory/board_press` |
| `pulp` | Papiermühle | 2 × 2 | in, out_main | paper | 20 | `palmoil` | 31.200 $ | `factory/pulp` |
| `print` | Druckerei & Zertifizierung | 2 × 2 | in, in_2, out_main | lease, co2, biomass, mining, species (je Linie) | 10 | `palmoil` | 31.200 $ | `factory/print` |
| `charcoal_kiln` | Köhlerofen | 2 × 2 | in, out_main, out_side (Asche) | kiln, kiln_bark, kiln_log | 2 | `charcoal` | 31.200 $ | `power/charcoal_kiln` |
| `briquette_press` | Brikettpresse | 2 × 2 | in, in_2, out_main | briquette | 6 | `briquettes` | 390.000 $ | `power/briquette_press` |
| `pellet` | Pelletpresse | 2 × 2 | in, in_2, out_main | pellet | 15 | `biomass` | 53 M$ | `factory/pellet` |
| `pyrolysis_plant` | Pyrolyse-Anlage („Holzverflüssigung“) | 3 × 3 | in, out_main, out_side (Rohgas) | pyro, pyro_chips | 20 | `pyrolysis` | 53 M$ | `power/pyrolysis_plant` |
| `gas_holder` | Gasometer | 2 × 2 | in, out_main | gas_clean | 2 | `pyrogas` | 850 M$ | `power/gas_holder` |
| `nursery` | Ausgleichsbaumschule | 2 × 2 | in, out_main | seedling | 6 | `offsets` | 63 Mrd. $ | `factory/nursery` |
| `bourse` | Waldbörse (Rechenzentrum) | 3 × 3 | in, **in_2 (neu)**, out_main | future | 150 | `futures` | 13,9 Bio. $ | `factory/bourse` (Update) |

**Kraftwerke** (Details und Radius in Abschnitt 6.2): `power_wood` 2 × 2, `power_diesel` 1 × 2, `power_coal` 4 × 3, `power_oil` 4 × 3, `power_gas` 3 × 3, `power_megablock` 6 × 5; `fuel_bunker` (Tanklager) 2 × 2, kein Band.

**Maschinen-Regeln:**
- **Puffer:** je Zutat bis 2 Zyklen (mindestens 2 Teile), je Ausgang bis 2 Zyklen. Die Maschine startet einen Zyklus, wenn alle Zutaten da sind und alle **verbundenen** Ausgänge Platz haben; der Fortschritt läuft mit `φ × Schichtmodell`.
- **Eingänge sind gleichwertig:** jede Zutat darf an `in` oder `in_2` ankommen (gemischte Bänder). Ein Teil, das die Maschine nicht braucht oder für das der Puffer voll ist, bleibt am Bandkopf stehen und blockiert (Status „falsches Teil am Eingang: Rinde“).
- **Ausgänge:** Hauptausgang zuerst, dann Seite, höchstens ein Teil je Port und Takt. Unverbundener **Seiten**ausgang → Reststoff-Haufen bzw. Fackel; unverbundener **Haupt**ausgang → Puffer läuft voll, Status „Ausgang voll“.
- **Schichtmodell** (E-Karte, ab Knoten): 50 / 100 / 150 / 200 / 250 %; Leistung ∝ s^1,6; Untertakten spart Strom.
- **Handbetrieb ohne Netz (Fabrik-Umbau Paket B):** Maschinen mit dem Feld `unpowered_pct` (0 bis 100, Standard 0; nur `kind = machine`) laufen ohne Netz mit diesem Anteil statt zu stehen: Sägewerk **50 %** („Handbetrieb durch Praktikanten“), mit Strom bis 100 %. Alle übrigen Maschinen bleiben bei 0 % und stehen ohne Netz („kein Strom“). Im Takt: `φ_eff = max(φ des Netzes, unpowered_pct)` (Festkomma 1/1024), Status `läuft`/`gedrosselt` statt `kein Strom`; Planungsrechner und HUD rechnen identisch (Orakel W6 ± 3 % mit der Zelle „Säge ohne Netz“); die Karte nennt „Handbetrieb 50 % – mit Strom 100 %“. Damit läuft die erste Kette Annahme → Sägewerk → Lager ohne Heizwerk; das Heizwerk bleibt der Ausbau (doppelte Sägeleistung, Pflicht für alle übrigen Maschinen).
- **Status** (Leuchte auf jeder Maschine, Form + Farbe): läuft / fehlt Zutat / Ausgang voll / falsches Teil / gedrosselt / kein Strom.

---

## 4. Logistik-Bauteile

### 4.1 Bänder

| ID | Name | Teile/min | Tempo | Teilabstand | Knoten | Preis je Feld |
|---|---|---|---|---|---|---|
| `belt` Mk1 | Förderband | 60 | 0,5 m/s | 0,5 m | `lumber` | 1 $ |
| `belt` Mk2 | Förderband II | 120 | 1 m/s | 0,5 m | `belt_mk2` | 1 $ |
| `belt` Mk3 | Förderband III | 240 | 2 m/s | 0,5 m | `belt_mk3` | 1 $ |
| `belt` Mk4 | Förderband IV | 480 | 4 m/s | 0,5 m | `belt_mk4` | 1 $ |

- Varianten je Feld: gerade, Kurve links/rechts, **Rampe** (1 × 2 Felder, +1 m), **Lift** (1 × 1, +5 m bzw. −5 m), **Brücke** (Kreuzung zweier Bänder auf 0,8 m und 1,8 m). Bandstufe ist eine Eigenschaft je Feld; Überbauen mit höherer Stufe tauscht ohne Abriss, Teile bleiben liegen.
- Optisch: gleiche Modelle, **Farbstreifen** je Stufe (grau, ocker, türkis, koralle) und Scroll-Tempo im Shader. Bänder über 1 m Höhe bekommen automatisch Stützen (`belt_support`, neu).
- **Länge** ist frei; ein Band ist im Core eine Kette von Feldern, die zu Segmenten zusammengefasst wird (9.2).

### 4.2 Verteiler

| ID | Name | Felder | Ports | Regel | Knoten | Preis |
|---|---|---|---|---|---|---|
| `splitter` | Weiche | 1 × 1 | in, out_left, out_main, out_side | Reihum über die Ausgänge, die jetzt annehmen (feste Reihenfolge links → geradeaus → rechts); der Zeiger rückt nur bei Erfolg vor | `lumber` | 5 $ |
| `merger` | Zusammenführung | 1 × 1 | in_left, in, in_side, out_main | Reihum über die Eingänge mit bereitem Teil; Zeiger bleibt im Spielstand | `lumber` | 5 $ |
| `splitter_overflow` | Überlaufweiche | 1 × 1 | wie Weiche | geradeaus zuerst; nur wenn geradeaus blockiert, reihum links/rechts | `splitter_overflow` | 500 $ |
| `sorter` | Sortierweiche | 1 × 1 | wie Weiche | je Ausgang ein Filter (bis 4 Güter, „Rest“ oder „Überlauf“); passendes Teil geht reihum an passende Ausgänge; kein passender Ausgang frei → wartet bzw. „Überlauf“ | `sorter` | 5.000 $ |

Je Verteiler höchstens **ein Teil je Takt** (10/s ≥ Mk4 8/s).

### 4.3 Lager, Annahme, Stationen

| ID | Name | Felder | Ports | Inhalt | Knoten | Preis | Modell |
|---|---|---|---|---|---|---|---|
| `intake` | Holzannahme | 2 × 2 | 3 Ausgänge | 200 Lose, Ziel der Abholer und des Spielers (E: Stämme abladen) | `lumber` | 3.1 | `factory/intake` |
| `storage_s` | Lager | 2 × 2 | in, out_main | 24 Stapel à 50 Teile, je Stapel ein Gut + Baumsumme | `lumber` | 40 $ | N `factory/storage_box` |
| `storage_l` | Lagerhalle | 4 × 4 | in, in_2, out_main, out_side | 96 Stapel à 100 | `storage_l` | 20.000 $ | N `factory/storage_hall` |
| `truck_station` | Verladestation (Lkw) | 3 × 2 | in, out_main (Durchlauf) | 2 Lkw-Ladungen Puffer (96 Teile); belädt/entlädt | `trucks` | 1.500 $ | N `factory/truck_station` (ersetzt `dock`) |
| `sell_point` | Direktvertrieb (Verkaufsstelle, Paket K1) | 3 × 2 | in | Kein Bestand: jedes Teil, das ankommt, wird sofort zum **vollen Marktpreis** des Händlers verkauft (Ereignis `sale`, Markt `trader`, ohne Lkw und Route); Modell bis zum eigenen Blender-Modell die minzgrün umgefärbte `factory/truck_station` | `lumber` | 10 $ | `factory/truck_station` (umgefärbt) |
| `rail_station` | Bahnhof | 12 × 3 | in, in_2, out_main | 4 Wagenladungen (384) | `rail` | 30 M$ | N `rail/rail_station` |
| `rail` | Gleis | 8-m-Stücke (4 × 4 Felder): gerade, Kurve R 16 m, Prellbock | – | – | `rail` | 1.000 $ je Stück | N `rail/*` |
| `power_node` | Verteilerkasten | 1 × 1 | – | erweitert ein Stromnetz um 30 m (6.1) | `power_node` | 2.000 $ | `power/transformer_box` |

- **Annahme:** Abholer (FK 6.1) liefern an **alle** Annahmen anteilig zum freien Platz (feste Reihenfolge nach ID bei Gleichstand). Die Annahme bildet Lose (1.3) und gibt sie reihum an verbundene Ausgänge. Der Spieler lädt mit E seine Trage an der Annahme ab (Stämme werden Teil der Losbildung) oder legt mit E **einen Stamm direkt** auf ein Band oder in eine Maschine (Halten: 2 je s).
- **Lager:** nimmt jedes Gut; gibt über `out_main` reihum je Stapel aus (wie Satisfactory). **E nimmt Waren auf die Trage** (Tragekapazität aus FK: 3 / 6 / 15 / Pick-up 20; Waren zählen je 1; Halten von E nimmt weiter, auch mit Waren in der Hand), **F legt die Waren der Trage ein** (User-Entscheidung 2026-12-04; der Hinweis zeigt beide Tasten). Ist die Trage voll, steht „Trage voll“, F bleibt.
- **Verkaufsstelle (`sell_point`, Paket K1):** ein Lager mit `market = trader` in der Def: Das Teil lagert nichts, sondern verkauft jedes ankommende Teil als Ereignis `sale` (Band, `factory_insert`/F an der Verkaufsstelle). Erlös wie Lkw-Verkauf am Händler (Finanzwaren mit `finance_factor`, Rest voller Preis); Planungsrechner: Senke „sold“ des Markts. Das Verhalten ist aus der Def abgeleitet, nicht im Spielstand.
- **Verladestation:** belädt einen wartenden Lkw ihrer Route, sobald ≥ 1 Teil im Puffer und der Lkw da ist (Ladezeit 0,1 s je Teil); Abfahrt bei voller Ladung oder nach 30 s Wartezeit mit mindestens einem Teil. Am **Ziel** (Händler-Bucht, Hafenkai oder eine zweite Verladestation als Entladestelle) wird entladen und bezahlt bzw. auf ein Band gegeben.

### 4.4 Lkw- und Zug-Routen

| Fahrzeug | Ladung | Tempo | Kauf | Modell |
|---|---|---|---|---|
| Lieferwagen | 48 Teile | 14 m/s Straße, 6 m/s Gelände | Knoten `trucks` (Rang-Knoten „Lieferwagen anschaffen“): 1.500 $ × 1,25^n, höchstens 24 | N `vehicles/box_truck` |
| Werkszug: Lok + 1–4 Wagen | 96 je Wagen | 20 m/s | Knoten `rail`: Lok 50 M$, Wagen 10 M$ (je höchstens 4 Züge) | N `vehicles/locomotive`, `freight_wagon` |

- **Lkw-Route** = (Start-Station, Ziel, Zahl der Lkw), eingestellt an der E-Karte der Station. Der Weg ist **im Core** eine feste Polylinie: vom Stationsplatz auf kürzestem Weg zur nächsten Straße (vorhandenes Straßennetz der Werkssiedlung und Hauptstraßen aus `CrewPlan.truck_route`), dann über das Straßennetz zum Ziel (Dijkstra über die Straßengraph-Knoten, Kosten = Länge, Gleichstand nach Knoten-ID). Fahrzeit = Länge / Tempo, ganzzahlig in Takten. Ein Lkw ist im Core nur `(Phase, Rest-Takte, Ladung)`; die Darstellung interpoliert auf der Polylinie.
- **Zug:** fährt zwischen zwei Bahnhöfen über gebaute Gleise (Graph der Gleisstücke, Weg wie oben); ein Gleisabschnitt trägt höchstens einen Zug (Blockabschnitte = Gleisstücke zwischen Bahnhöfen und Weichen, Reservierung in fester Reihenfolge). Am **Hafen** steht ein vorgebauter Hafenbahnhof.
- **Keine Kollision, kein Stau** zwischen Fahrzeugen (Darstellung staffelt Abstände). Lkw stehen offline still.

---

## 5. Verkauf, Märkte, Spieler-Logistik

### 5.1 Märkte

| Markt | Ort | ab | nimmt | Faktor | Anlieferung |
|---|---|---|---|---|---|
| **Holzhändler** | Basislager (FK 5: Händlerfigur `merchant` an `merchant_shop`), neue Warenannahme-Bucht daneben | Start | alles | Holzwaren 1,0; Finanzwaren (Stufe ≥ 4) 0,5; Rohholz zum Fremdvergabe-Preis | Spieler (E), Lkw, Abholer-Überlauf |
| **Hafen** („Überseekai“) | Seeufer, vorgebaut, erscheint mit dem Knoten | Knoten `harbor` (nach `co2`) | alles außer Rohholz | 1,0 | Lkw, Zug, Spieler |

- Beim Händler zahlt **E** die ganze Trage (FK `shop_sell`, erweitert um Waren). Waren bringen keinen Direktvermarktungs-Aufschlag; Stämme behalten ×1,25/×1,35 aus FK.
- **Nachfrage:** keine Sättigung, keine Preisschwankung (Empfehlung, Frage 2). Die Wahl zwischen Händler und Hafen ist eine Transport-, keine Preisfrage.
- Erlös-Ereignis `SALE {markt, gut, menge, erlös}` für HUD, Ticker und Quartalsbericht („Absatz Finanzprodukte: +412 % – getragen von physischer Hinterlegung“).

### 5.2 Ohne Lkw: Tragen

Bis zum Knoten `trucks` (≈ 30 min Spielzeit nach dem ersten Sägewerk) holt der Spieler Bretter selbst aus dem Lager (E) und trägt sie zum Händler, wo E sie verkauft (Hinweis „Waren verkaufen“, auch ohne Stämme; die Waren sind im HUD und auf der Trage sichtbar); mit Pick-up 20 Teile. Seit Paket K1 geht es auch ohne Tragen und ohne Lkw: Die **Verkaufsstelle** am Lager verkauft vom Band zum vollen Preis. Das ist der bewusst handgemachte Einstieg (FK-Leitidee „anfangs viel selbst“) und bleibt später der Weg für Einzelstücke.

### 5.3 Lager-Logik im Überblick

`Annahme → Bänder/Maschinen → Lager → Verladestation → Lkw/Zug → Markt`. Lager sind Puffer gegen Schwankungen (Lkw-Takt, Abholer-Schübe). Ein **volles Lager** blockiert seinen Eingang, die Kette staut sich zurück bis zur Annahme, die dann als Rohholz überläuft: Fehler sind sichtbar und kosten Geld, verlieren aber nichts Gekauftes.

### 5.4 Werksanteil am Einkommen (Zielwerte, Profil „normal“, Durchlauf ≈ 20 h)

| Phase (Linie) | erwartet | Werksanteil am Einkommen |
|---|---|---|
| Bauholz | 1,7–3,7 h | 10–40 % (Hand und Rohholz dominieren) |
| Tropenholz | 3,7–5,7 h | 30–50 % |
| Palmöl | 5,7–7,7 h | ≥ 50 % |
| CO₂ | 7,7–10 h | ≥ 70 % |
| Biomasse und später | ab 10 h | ≥ 80 % (Rest: Hand, Plantage) |

### 5.5 Erlös-Zahlen (Beispiel)

Stunde 8, CO₂-Linie, N ≈ 30, Stamm-Los = 12 × N / 3,2 ≈ 112 Bäume (t = 54): ein Aktenordner mit CO₂-Zertifikaten bringt am Hafen 168 × 112 × `price_mult` ≈ 18.800 $ (bei `price_mult` = 1), beim Händler die Hälfte. Bei 15 Ordnern/min aus einer Druckerei sind das 4.700 $/s – die Größenordnung, die FK 1.1 für den Beginn der CO₂-Phase vorsieht (0,3–0,5 M$/s gesamt bei 40–60 Druck- und Papiermaschinen; die Zeitachse wird im Simulator auf ≈ 20 h gestreckt).

### 5.6 Offline

- **Werk, Lkw, Züge stehen** (User-Entscheidung 10). Kein Teil bewegt sich, keine Maschine arbeitet, kein Kraftwerk verbrennt.
- **Abholer** liefern weiter (FK 9.4) an die Annahmen bis 200 Lose je Annahme; der Rest geht als **Rohholz** an den Händler (Offline-Effizienz 50 % wie bisher). Die geschlossene Form aus FK 6.3 bleibt unverändert, nur ihr Ziel ist „Annahme bis voll, dann Händler“.
- Dialog „Während du weg warst“: „Werk: Stillstand (Betriebsruhe). Annahme: 200 Lose im Rückstau. Rohholz fremdvergeben: 3,2 M$.“
- Die Item-Simulation braucht damit **keine** geschlossene Form; `Simulation` integriert nur noch Crews, Abholer und Wald.

---

## 6. Strom im Umkreis

### 6.1 Netze ohne Leitungen

- Jedes Kraftwerk versorgt alles, dessen **Mittelpunkt** im Radius liegt (2D, Höhe egal). **Verteilerkästen** (`power_node`) im Radius eines Netzes erweitern es um 30 m (Kette erlaubt, „Fernversorgung per Konzernbeschluss“).
- **Netz** = Zusammenhangskomponente der Kreise von Kraftwerken und Verteilerkästen, die sich überlappen. Neu berechnet nur bei Bauänderungen (Union-Find über die sortierte ID-Liste, deterministisch).
- Je Netz und Takt: Bedarf `D = Σ Nennleistung der Maschinen, die arbeiten wollen` (Schichtmodell^1,6), Angebot `A = Σ Leistung der Kraftwerke mit Brennstoff im Puffer`, **φ = min(1, A / D)** (Festkomma 1/1024). Alle Maschinen des Netzes laufen mit φ (Statusleuchte blau, Chip „Netz Säge-Ost: 112 % – drosselt auf 89 %“). Last `L = min(1, D / A)`; Kraftwerke verbrennen anteilig zu L.
- Maschinen außerhalb jedes Netzes: Status „kein Strom“, außer sie haben Handbetrieb (`unpowered_pct`, Abschnitt 3: Sägewerk 50 %). Der Bau-Modus zeigt die Kreise (Netzfarbe je Netz).
- **Anheizen von Hand (Paket B):** Das Heizwerk brennt nur, was am Eingang ankommt. E am Heizwerk, an der Annahme, an einer Maschine oder an einem Band legt Stämme von der Trage ein (`factory_insert`, Halten von E legt nacheinander ein); am Lager und an der Station wandern die Waren der Trage hinein. Von Hand eingelegte Stämme zählen ab 12 als fertiges Los der Annahme (`lot_stems`). Hinweis: Hängt das Heizwerk allein am Späne-Ausgang der Säge, staut sich die Säge, sobald sein Brennstoffvorrat voll ist (Späne-Überschuss, kein Verbrauch ohne laufende Säge) – ein zweiter Abnehmer am Späne-Ausgang löst das.
- Rechenkosten: D und A sind Summen über Listen je Netz, φ wirkt mit dem Wert des **vorigen** Takts (keine Schleife im Takt).

### 6.2 Kraftwerke

Brennwert in MW·s je Teil; Verbrauch bei Volllast = MW / Brennwert. Asche nur aus Holz und Kohle.

| ID | Name | Felder | MW | Radius | Brennstoff (Volllast) | Asche | Knoten | Grundpreis |
|---|---|---|---|---|---|---|---|---|
| `power_wood` | Heizwerk „100 % Holz aus der Region“ | 2 × 2 | 20 | 40 m | Späne/Rinde 30/min, Pellets 10/min, Stamm 8/min | 1 je 10 Teile | `lumber` | 40 $ |
| `power_diesel` | Diesel-Aggregat | 1 × 2 | 30 | 60 m | Diesel aus dem Tanklager (Vertrag) | – | `diesel_1` | 3.000 $ |
| `power_coal` | Kohlekraftwerk „Brückentechnologie seit 1890“ | 4 × 3 | 150 | 120 m | Holzkohle 30/min oder Presskohle 20/min | 1 je 5 Teile | `charcoal` | 52.000 $ |
| `power_oil` | Ölkraftwerk | 4 × 3 | 250 | 150 m | Holzöl 16,7/min | – | `pyrolysis` | 53 M$ |
| `power_gas` | Gasturbine „Übergangsweise sauber“ | 3 × 3 | 300 | 150 m | Pyrolysegas 30/min | – | `pyrogas` | 570 M$ |
| `power_megablock` | Großblock „Energiepartner des Waldes“ | 6 × 5 | 1.500 | 400 m | Presskohle 133/min oder Holzkohle 200/min (Wirkungsgrad × 1,5) | 1 je 4 Teile | `megablock` | 53 Mrd. $ |

- **Diesel:** Liefervertrag I / II / III (Knoten) = 6 / 15 / 30 Aggregate gleichzeitig mit Volllast; der Tankwagen (`tanker_truck`) pendelt sichtbar Tankstelle → Tanklager. Kein Band, kein Brennstoff aus Holz – kompakt, aber gedeckelt.
- **Fake-Solar** (`solar_panel_fake`, Knoten `fake_solar` 1 $): +0,0003 MW tagsüber, Radius 2 m, Erfolg „Energiewende“. Keine weitere Wirkung.
- **Brennstoff-Logik:** Heizwerk ist gratis, verheizt aber Späne, die ab Palmöl fehlen; Kohle liefert Asche; Presskohle ist dichter; Öl und Gas holen aus jedem Span das Meiste heraus (Span 40 → über Kohle und Pyrolyse 2,5 × mehr), bringen aber keine Asche; der Großblock ist kompakt mit riesigem Radius, frisst aber Presskohle.

### 6.3 Strombedarf je Phase (Richtwert Profil „normal“)

| Linie | typischer Ausbau (zusätzlich) | Summe MW | gedeckt durch | Brennstoffbilanz |
|---|---|---|---|---|
| Bauholz | 1–3 Sägen | 5–15 | 1 Heizwerk | 30 Späne/min von 60–180 |
| Tropenholz | Entrinder 2, Sägen 6, Leim 2, Tischlerei 4, Lack 2 | 60–100 | 3–5 Heizwerke oder 2–3 Diesel | Späne frei, Rinde knapp |
| Palmöl | Hacker 3, Papier 8, Druck 4, Köhler 3 | 250–350 | 2 Kohlekraftwerke | 60 Holzkohle/min aus 180 Spänen |
| CO₂ | Druck 4, Brikettpresse 2 | 350–450 | 3 Kohle oder 2 Kohle + Diesel | Asche aus Köhler und Kohle |
| Biomasse | Pellet 4, Druck 6, Pyrolyse 2 | 550–750 | 2 Kohle + 1–2 Öl | Rinde knapp |
| Schürfrecht | Druck 4, Gasometer 1 | 800–1.100 | + 1 Gasturbine | Holzkohle knapp |
| Artenpunkte | Baumschule 6, Druck 6 | 1.500–2.000 | Großblock | Späne knapp (Hacker!) |
| Futures | Waldbörse 4–8 (je 150) | 2.500–3.500 | 2 Großblöcke oder Öl + Gas | ≈ 25 % der Stämme als Brennstoff |

Assert W5: φ < 1 nie länger als 60 s am Stück (aktiv, Bot).

---

## 7. Bau-Mechanik in der Ego-Sicht

### 7.1 Raster, Bauland, Höhe

- **Weltraster 2 m**, Ursprung Welt (0, 0); Feld (cx, cz) = ⌊x/2⌋, ⌊z/2⌋. Gilt überall, auch über Chunk-Grenzen.
- **Bauland:** Feld ist Kahlfläche (alle Urwald-Zellen im Umkreis 1,5 m gefallen, Stümpfe mindestens „morsch“ nach FK 7.2 oder vom Bulldozer geräumt), kein Wasser, kein Plantagen-Los (FK 7.3), keine Straße, kein Gebäude der Siedlung. Das **Betriebsgelände** ist von Anfang an Bauland. Pflanzen auf Werksfeldern ist verboten (Gegenregel in FK 7.3).
- **Höhe:** Bauteile stehen auf Ebene 0 (Gelände), wenn der Höhenunterschied unter der Grundfläche ≤ 0,5 m ist (sonst Ghost koralle: „Gelände zu uneben – Fundament oder Bulldozer“). Bandhöhe = Geländehöhe am Feldmittelpunkt + 0,8 m; Steigungen bis 15° gleichen Bänder sichtbar aus, darüber Rampe.
- **Fundamente** (4 m = 2 × 2 Felder, an geraden Feldkoordinaten): Oberkante +1 m (Ebene 1), gestapelt mit Stützen/Wänden je 5 m (**Etagen**, höchstens 4), Schürze am Hang bis 2 m. Auf einem Fundament steht alles eben. Preis 10 $ je Platte.

### 7.2 Bedienung

| Taste | Wirkung |
|---|---|
| **B** | Bau-Modus an/aus (Klemmbrett in der Hand); Overlay: Raster um den Spieler (24 m), Stromkreise, Flussrichtung, Status |
| **Q** | **Bau-Menü** (Fabrik-Umbau Paket A): Reiter Produktion, Logistik, Fundamente, Strom, Blaupausen; Karten mit Vorschaubild, Name, Preis, gesperrt mit Freischalt-Hinweis; rechts Beschreibung, „braucht → liefert“ je Minute, Strom, Größe. Klick wählt, Zahl 1–0 über einer Karte legt sie auf einen Platz der Schnellleiste. Außerhalb des Bau-Modus bleibt Q der Schnellkauf |
| **1–9, 0**, Mausrad | **Schnellleiste** mit zehn Plätzen (Standard: Band, Annahme, Sägewerk, Lager, Weiche, Zusammenführung, Heizwerk, Fundament, Rampe, Treppe; nur je Sitzung); das Mausrad blättert von Platz zu Platz |
| **Mittelklick** | Pipette: Typ, Drehung, Rezept, Bandstufe übernehmen |
| **R** / Shift+R | drehen um 90° (bzw. zurück) |
| **Linksklick** | setzen; **Band: Klick → Klick** (Anfang, dann Ende; Halten und Ziehen geht weiter); **Halten + Ziehen**: Fundamente als Fläche („Zoop“, ≤ 16 × 16), Maschinen in Reihe (≤ 16, Abstand = Größe + 0/1/2 Felder per Mausrad) |
| **Rechtsklick / X** | Abriss-Modus (volle Erstattung); Klick reißt ab, Halten zieht ein Rechteck; beim Band bricht Rechtsklick den Anfang ab |
| **E** an Bauteil | Karte: Rezept, Schichtmodell, Filter, Puffer, Ist-Rate (letzte 60 s), Soll-Rate (Planungsrechner), Strom, Abriss; an Station: Route und Lkw-Zahl |
| **Strg+C / Strg+V** | Blaupause aus Rechteck / einsetzen |
| **Strg+Z** | rückgängig (20 Schritte, clientseitig) |
| **Tab** | Skilltree (unverändert) |

Texte nur über Keys (auch die Tastenkappen der Legende: `BUILD_CAP_*`); alles hat Form + Icon, nicht nur Farbe.

**Umsetzung M5.9 Paket UI (Änderungslog 2026-12-02):** B ist die Input-Aktion `toggle_build`. Im Bau-Modus gehören alle Eingaben dem Bau (sie kommen vor Welt und Hauptszene an): Q öffnet das Bau-Menü (nicht der Schnellkauf; in der ersten Fassung war Q die Pipette, seit dem Fabrik-Umbau Paket A ist es der Mittelklick), E öffnet die Karte, wenn ein Bauteil im Fadenkreuz liegt, Esc bricht erst Ziehen und Abriss-/Blaupausen-Modus ab und öffnet dann das Menü. Zusätzlich: **Umschalt+Mausrad** wechselt die Ebene, **Strg+Mausrad** das Rezept (Maschinen) bzw. die Bandstufe (Bänder), beim Ziehen stellt das Rad den Reihenabstand (0/1/2) bzw. die Ebene des Bandziels ein; die Tutorial-Tafel (Entf) ist entfallen, die Aufgabenliste kommt mit Paket B. Reihen und Flächen entstehen beim Ziehen ohne weitere Taste. Strg+Z/C/V lesen das Zeichen der Taste, nicht die Lage (QWERTZ).

**Umsetzung M5.11 Teil 3 (Änderungslog 2026-12-02):** Gruppe 8 „Fundamente“ enthält Fundament, Rampe (1 m auf 4 m), Treppe (1 m auf 2 m), Etagentreppe (5 m, Knoten „Etagenbau“), Geländer (eine Blockkante, R wählt die Kante), **Planieren** und **Fläche räumen** (beide als Rechteck ≤ 16 × 16 ziehen). Stützen unter Platten ab Ebene 2 sind **rein optisch** (keine Statik, keine Körper), ebenso künftige Wände und Dächer. Fundamente und Rampen sind für den Spieler begehbar (hochspringen 1,1 m oder über die Rampe), Geländer sind niedrige Wände. Planieren schüttet nur auf (Zielhöhe = höchstes Gelände im Rechteck, höchstens 2 m über dem tiefsten Punkt) und verändert das Gelände selbst nicht; geräumte Flächen und alles unter Bauteilen sind stumpf- und grasfrei.

**Umsetzung Fabrik-Umbau Paket A (Änderungslog 2026-12-02):** Das Verzeichnis hat fünf Kategorien (`BuildPalette.CATEGORIES`: Produktion, Logistik, Fundamente, Strom, Blaupausen) statt neun Gruppen; die Schnellleiste (`BuildTool.slots`, zehn Plätze) und das Menü (`BuildMenu`, Daten aus `BuildMenuModel`, Vorschaubilder aus `BuildThumbs`) lösen die Hotbar-Gruppen 1–9 ab. Die Legende (rechts oben) nennt Q, 1–0, Mittelklick, R, Strg (Ecke), Umschalt+Rad (Ebene), Strg+Rad (Rezept bzw. Bandstufe), X, Strg+Z/C/V, E, B und steht nur aus Übersetzungs-Keys.

### 7.3 Ghost und Einrasten

- Der Ghost folgt dem Fadenkreuz (Strahl gegen Gelände/Fundamente, ≤ 30 m), rastet aufs Raster und **dreht sich automatisch**, wenn ein Port innerhalb eines Felds auf einen freien Port passt (Eingang auf Ausgang, entgegengesetzte Normale). Gültig: türkis mit Port-Pfeilen; ungültig: koralle mit Grund-Icon (belegt, kein Bauland, uneben, Grenze, gesperrt, zu teuer).
- Der Preis steht am Ghost („56 $ – Säge Nr. 7“).
- **Fundamente (Paket A):** Trifft der Zielstrahl ein Fundament vor dem Gelände, folgt die Ebene seiner Oberkante (`BuildTool.auto_level`; Umschalt+Rad bleibt als manuelle Übersteuerung), Maschinen rasten oben ein. Eigene Gründe: „Fundament darunter – Teil rastet oben ein“ (Teil auf Ebene 0 über einer Platte) und „Ragt über die Platte hinaus“ (statt „nicht erschlossen“ auf Ebene ≥ 1).
- **Schild am Fadenkreuz (Paket A):** Liegt im Setzen-Modus ein Teil im Fadenkreuz und ist kein Band gewählt, nennt es das anvisierte Teil („Sägewerk Nr. 2“, Status, „braucht … → liefert …“, „E: Werks-Karte“); der Platzier-Ghost steht dann nicht hinter dem Teil. Mit Band: vor dem ersten Klick „Klick: Band ab hier“.
- **Port-Pfeile (Paket A):** Mit Band gewählt zeigt der Ghost Ein- (blau) und Ausgangspfeile (orange) am anvisierten Teil und an allen Teilen im Umkreis von 12 m, freie Ports kräftig, belegte blass; offene Bandenden und -anfänge ebenso.

### 7.4 Bänder ziehen

- **Klick → Klick (Paket A):** der erste Klick setzt den Anfang (rastet am nächsten freien Ausgang des anvisierten Teils oder an einem offenen Bandende ein), danach folgt die Vorschau dem Fadenkreuz, der zweite Klick setzt das Ende; Rechtsklick oder Esc bricht ab, ein zweiter Klick auf dasselbe Feld setzt ein Stück in Spielerdrehung. **Am offenen Bandende** wird das Endstück ersetzt (Abriss mit voller Erstattung, Neuplanung mit der alten Laufrichtung: Kurve statt Haken), **seitlich auf ein gerades Band** setzt eine **Zusammenführung**, ein **seitlicher Start** aus einem geraden Band einen **Verteiler** (`BuildBeltLink`); alle Befehle einer Aktion bilden eine Undo-Gruppe, die Vorschau rechnet Preis minus Erstattung. Ist der Knoten gesperrt, zeigt der Ghost „Noch nicht freigeschaltet“ mit dem Hinweis auf den Knoten.
- **Auto-Weg (Kette 2):** Standard ist `corner = 2`: `BeltRouter` (A* auf dem Zellraster, Kosten 10 je Feld + 4 je Kurve, U-Bögen erlaubt, Start-/Endrichtung des Ports erzwungen) sucht den Weg um Maschinen, Bänder und Nicht-Bauland; Strg schaltet Auto → L erst x → L erst z → Auto. Findet er keinen, probiert die Vorschau die L-Pfade (Brücken über gekreuzte Bänder nur dort) und zeigt sonst den Weg, den er ohne Hindernisse nähme, grün bis zur ersten gesperrten Zelle und rot ab dort (`Result.bad_index`, Pfosten). **Einrasten:** das Zielfeld vor einem freien Port rastet an diesem ein, sonst der beste freie Port im Umkreis von 1 Feld; ein offenes Bandende vor dem Port zählt als Anschluss (`BuildBeltLink`). Der eingerastete Port pulsiert.
- Start an einem Port oder freien Feld, Ziel per Fadenkreuz. Weg = **Auto-Weg** bzw. **L-Pfad** auf gleicher Höhe; ändert sich die Höhe zum Ziel (Port auf Fundament, Mausrad hebt/senkt um 1 m), setzt der Pfad **Rampen** automatisch ein (je 1 m eine Rampe), bei ≥ 5 m einen **Lift**. Kreuzt der Pfad ein Band, wird eine **Brücke** eingesetzt.
- Höchstens 64 Felder je Zug; Bandstufe = die höchste freigeschaltete oder die per Pipette gewählte.
- Ein Band, das an einem Port endet, verbindet sich; zwei Bänder Stirn an Stirn verbinden sich zu einem.

### 7.5 Abriss

- Volle Erstattung (zuletzt gezahlter Stückpreis), symmetrisch zum Kauf (Test: Setzen + Abriss lässt das Kapital unverändert; Legende und Schild nennen es). Fundamente nur, wenn nichts darauf steht.
- **Inhalt** (Puffer, Teile auf Bändern) geht ins **nächste Lager im Umkreis von 50 m** mit Platz (Abstand, dann ID); sonst abgeschrieben (Ticker „Bestandsbereinigung: 41 Teile abgeschrieben. Steuerlich wirksam.“).

### 7.6 Blaupausen

- Rechteck bis 32 × 32 Felder und 256 Teile (inkl. Fundamente, Rezepte, Filter, Bandstufe; ohne Inhalt); Name; **32 Plätze**, gehören dem Konzern (im Koop geteilt).
- Einsetzen: Ghost der ganzen Blaupause, drehbar; Kosten = Summe der Stückpreise in Einfügereihenfolge (Wachstum 1,04^n läuft mit). Ganz oder gar nicht; Ablehnung mit dem ersten Grund und der Zelle.
- Kein Musterwerk, keine vorgefertigten Blaupausen im Spiel (User-Entscheidung 1). Der Simulator-Bot nutzt eigene Module (11.2), die nicht im Spiel erscheinen.

### 7.7 Undo

Der Client merkt sich zu seinen letzten 20 Bau-Befehlen die **Gegenbefehle** (setzen ↔ abreißen mit gleicher Drehung/Rezept; Blaupause ↔ Rechteck-Abriss der gesetzten IDs). Der Host lehnt einen Gegenbefehl ab, wenn sich ein Teil inzwischen geändert hat (Revision je Teil).

### 7.8 Aufgabenliste nach dem Kauf „Bauholz“ (Fabrik-Umbau Paket B)

Ersetzt das Drei-Schritte-Tutorial mit Markern. Der Hinweis „B: Bau-Modus öffnen“ (Kontext-Hinweis, nur zu Fuß) steht, bis der Bau-Modus einmal offen war oder eine Annahme steht. Die **Aufgabenliste** (`FactoryTasks`, `FactoryTaskList`, rechter Rand, innerhalb und außerhalb des Bau-Modus, Entf blendet sie für die Sitzung aus) hat neun Schritte (Paket K1), jeder am echten Zustand des Werks: (1) Bau-Modus öffnen, (2) Annahme steht, (3) Sägewerk steht **und ist mit der Annahme verbunden**, (4) Lager steht und ist mit dem Sägewerk verbunden, (5) Stämme in der Annahme (von Hand mit E oder durch die Abholer), (6) Sägewerk läuft, (7) erstes Brett im Lager, (8) Verkaufsstelle steht und ist mit Lager oder Sägewerk verbunden (Zustand wie 1 bis 4), (9) erstes Brett verkauft (über die Verkaufsstelle oder von Hand beim Holzankauf; Zähler `hsold` im Werks-Block, Spielstand v9). Unter dem aktuellen Schritt steht eine „Wie“-Zeile (`TASK_HOW_1..9`). Schritt 5 bis 7 und 9 sind Fortschritt: ein späterer Schritt zieht die früheren nach (die Handarbeit überspringt Schritt 8 nicht). Ein Weltpfeil (`TaskArrow`) schwebt über dem Ziel des aktuellen Schritts (Bauplatz auf geprüftem Bauland nahe dem Westrand des Betriebsgeländes, das Teil, an dem etwas fehlt, der Holzankauf). Bei einem Stau nennt die Liste das Teil („Sägewerk Nr. 1: Ausgang voll – Lager oder Band anschließen“). Die Werks-Karte der Annahme erklärt den Zulauf (Abholer: Rate und „zuletzt vor …“, von Hand eingelegt, Hinweis „keine Abholer – selbst tragen“); eine Lieferung der Abholer erscheint als Meldung „+n Stämme von den Abholern“ über der Annahme. Sind alle Schritte erledigt, bleibt nur der Ausbau-Hinweis „Heizwerk mit den Spänen speisen“, bis ein Heizwerk steht.

Die Werks-Karte (E im Bau-Modus) nennt je Teil: „Braucht … · Liefert …“ mit Rate je Minute, Eingang und Ausgang mit Ist gegen Soll, den Stillstandsgrund mit Anweisung („Wartet auf Stämme – Annahme leer. Stämme mit E einlegen“, „Ausgang voll – Lager anschließen“, „Kein Strom – Heizwerk im Umkreis von 40 m bauen“, „Handbetrieb 50 % – mit Strom 100 %“), Rezept, Schichtmodell und den Puffer.

---

## 8. Skilltree-Pfad „Fabrik“

### 8.1 Regeln

- **Gate = Vorgänger im Pfad + Geld.** Keine Konzernstufe, kein Produzent, kein anderer Pfad (User-Entscheidung 2, FK G12 sinngemäß).
- Die zehn **Veredelungen werden Produktlinien** dieses Pfads (IDs `lumber` … `oxygen` und Preise unverändert, Spielstand-kompatibel); der bisherige Pfad „Veredelung“ entfällt als eigener Pfad. Eine Produktlinie hebt zugleich den **Rohholzpreis** beim Händler (Fremdvergabe, 1.2) – so bleibt auch „werkmuffel“ spielbar und die Teil-1-Eichung gültig.
- Preise: Produktlinien als Anker wie bisher (relative Abstände bleiben); übrige Knoten ≈ 10–30 min Einkommen zur erwarteten Zeit. Mit dem 10–40-h-Durchlauf (Entscheidung 13) wächst das Einkommen langsamer (je Linie weiter ×20–30, aber über 1–2 h statt 15 min); alle Beträge werden im Simulator neu geeicht, die Spalte „erwartet“ ist das Ziel der Eichung.

### 8.2 Knoten

| # | Knoten | ID | Vorgänger | Preis | Wirkung | erwartet (Normalspieler, Durchlauf ≈ 20 h) |
|---|---|---|---|---|---|---|
| 1 | **Bauholz-Linie** | `lumber` | – | 1.870 $ | Bau-Modus; Annahme, Sägewerk, Band Mk1, Weiche, Zusammenführung, Lager, Heizwerk | 1,6–2,1 h |
| 2 | Lieferwagen | `trucks` | lumber | 3.000 $ | Verladestation, Rang-Knoten „Lieferwagen anschaffen“ | 2–2,7 h |
| 3 | Betonwerk | `foundations` | lumber | 8.000 $ | Fundamente, Rampen, Treppen, Geländer, Bandrampe | 2,4–3,3 h |
| 4 | Förderband II | `belt_mk2` | lumber | 25.000 $ | Mk2, Bandbrücke | 2,9–4 h |
| 5 | **Tropenholz-Linie** | `tropical` | lumber | 62.300 $ | Entrinder, Leimküche, Tischlerei, Lackiererei, `saw_round` | 3,7–4,3 h |
| 6 | Überlaufweiche | `splitter_overflow` | belt_mk2 | 5.000 $ | – | 3,7–4,7 h |
| 7 | Diesel-Liefervertrag I / II / III | `diesel_1..3` | tropical / diesel_1 / diesel_2 | 15.000 $ / 300.000 $ / 5 M$ | Tanklager, Diesel-Aggregat; 6 / 15 / 30 Aggregate | 4 / 6 / 8 h |
| 8 | Blaupausen | `blueprints` | tropical | 100.000 $ | Kopieren/Einsetzen, 32 Plätze | 4,3–5,1 h |
| 9 | Spanplatte | `board` | tropical | 150.000 $ | Plattenpresse, Regal-Bausatz | 4,5–5,3 h |
| 10 | Schichtmodell 150 % | `shift_150` | tropical | 60.000 $ | 50–150 % | 4,5–5,3 h |
| 11 | Lagerhalle | `storage_l` | trucks | 200.000 $ | Lagerhalle | 4,7–6 h |
| 12 | **Palmöl-Linie** (Papier und Pacht) | `palmoil` | tropical | 1,04 M$ | Papiermühle, Druckerei (Pacht) | 5,6–6,1 h |
| 13 | Köhlerei | `charcoal` | palmoil | 400.000 $ | Köhlerofen, Kohlekraftwerk, Erdmeiler-Deko | 5,9–6,7 h |
| 14 | Hacker | `chipper` | palmoil | 600.000 $ | Hacker | 6–6,9 h |
| 15 | Verteilerkasten | `power_node` | charcoal | 2 M$ | Netz-Erweiterung | 6,4–7,3 h |
| 16 | Sortierweiche | `sorter` | splitter_overflow | 3 M$ | Sortierweiche | 6,7–7,7 h |
| 17 | Förderband III | `belt_mk3` | belt_mk2 | 15 M$ | Mk3 | 7,5–8,3 h |
| 18 | **CO₂-Linie** | `co2` | palmoil | 13 M$ | Druck-Rezept CO₂-Ordner | 7,7–8,3 h |
| 19 | Presskohle | `briquettes` | charcoal | 8 M$ | Brikettpresse | 8–8,8 h |
| 20 | Hafenanschluss | `harbor` | co2 | 20 M$ | Hafen erscheint, Lkw-Ziel Hafen | 8–9,1 h |
| 21 | Etagenbau | `floors` | foundations | 5 M$ | Bandlift, Stützen, bis 4 Etagen | 8,3–9,3 h |
| 22 | Schichtmodell 200 % | `shift_200` | shift_150 | 30 M$ | bis 200 % | 8,7–10 h |
| 23 | **Biomasse-Linie** | `biomass` | co2 | 532 M$ | Pelletpresse, Druck-Rezept Biomasse-Derivat | 10–10,7 h |
| 24 | Holzverflüssigung | `pyrolysis` | briquettes | 120 M$ | Pyrolyse-Anlage, Ölkraftwerk | 10,1–11,2 h |
| 25 | Nachhaltigkeitsoffensive | `fake_solar` | biomass | 1 $ | Fake-Solar | 10,1 h |
| 26 | Werksbahn | `rail` | harbor | 300 M$ | Gleise, Bahnhof, Lok, Wagen, Hafenbahnhof | 10,7–12 h |
| 27 | **Schürfrecht-Linie** | `minerals` | biomass | 5,69 Mrd. $ | Druck-Rezept Schürfrecht | 12–12,5 h |
| 28 | Pyrolysegas-Verstromung | `pyrogas` | pyrolysis | 2 Mrd. $ | Gasometer, Gasturbine | 12–13,1 h |
| 29 | Förderband IV | `belt_mk4` | belt_mk3 | 5 Mrd. $ | Mk4 | 12,3–13,3 h |
| 30 | Schichtmodell 24/7 | `shift_250` | shift_200 | 6 Mrd. $ | bis 250 % | 12,7–13,6 h |
| 31 | **Artenpunkte-Linie** | `offsets` | minerals | 211 Mrd. $ | Baumschule, Druck-Rezept Artenpunkte | 14–14,7 h |
| 32 | Großblock | `megablock` | pyrogas | 200 Mrd. $ | Großblock | 14–15,3 h |
| 33 | **Futures-Linie** | `futures` | offsets | 13,9 Bio. $ | Waldbörse (Glücksspiel 13.3) | 16–16,7 h |
| 34 | **Sauerstofflizenz** | `oxygen` | futures | 990 Bio. $ | Future-Wert × 3,27; nichts zu bauen | 18,4 h |

Gestrichen gegenüber F2: Werksnorm I–IV als globale Stufe (jetzt Bandstufen je Band), Werksgelände II/III, Baureihe II/III, Fernwartung (Einstellungen nur vor Ort; die E-Karte ist ohnehin am Bauteil), Musterwerk.

---

## 9. Architektur

### 9.1 Dateien in `src/core/` (alle `RefCounted`, node-frei, deterministisch)

| Datei | Inhalt | Herkunft | Teil |
|---|---|---|---|
| `defs_factory.gd` | Schema 3: Güter (V, Holzanteil, Stufe, Brennwert, Modell), Rezepte (Zyklus in Takten, ganzzahlige Mengen), Bauteile (Größe, Ports, Strom, Radius, Puffer), Bänder Mk1–4, Märkte, Validator inkl. Manifeste | erweitert | 1 |
| `factory_layout.gd` | Teile mit **ID**, Weltfeld, Ebene, Drehung, Rezept, Bandstufe, Filter, Schicht; Fundamente; Chunk-Index (32 × 32 Felder); `can_place` mit Grund; `to_dict`/`from_dict`/`sanitize` | erweitert (Weltraster statt Gelände) | 1 |
| `factory_net.gd` | baut aus dem Layout den **Graphen**: Knoten (Maschinen, Verteiler, Lager, Stationen, Kraftwerke), Bandsegmente; inkrementell je Änderung (nur betroffene Segmente neu) | neu | 1 |
| `factory_sim.gd` | **Item-Simulation**: `tick()` mit Segmenten, Knoten, Maschinen, Lagern, Stationen; Ereignisse | neu | 1 |
| `factory_power.gd` | Netze aus Radien (Union-Find), D/A/φ je Netz, Brennstoffpuffer, Asche | neu (Teile von `factory_flow.gd`) | 1 |
| `factory_logistics.gd` | Lkw/Zug-Fahrpläne, Straßen- und Gleisgraph, Märkte, Erlös, Rohholz-Überlauf, Etiketten | neu | 1 (Zug: 7) |
| `factory_plan.gd` | **Planungsrechner** = `factory_flow.gd` umgebaut: Teile/min statt St/s, begrenzte Quellen (Annahme-Zulauf), Lager als Senke, Sortierweiche, Schichtmodell; Soll-Raten, Engpass, Simulator-Ersatzmodell, Testorakel | umgebaut | 1 |
| `factory.gd` | Kosten/Erstattung, Blaupausen (`transform`, Einsetzen), Abriss-Inhalt ins Lager; **ohne** Preisformel, Latch, Musterwerke, Bestandsschutz | gekürzt | 1 |
| `factory_build.gd` | Ghost-Gültigkeit, Auto-Rotation, Pfad mit Rampen/Liften/Brücken, Reihen-Zoop, Gegenbefehle | neu | 3 |
| `factory_commands.gd` | alle Werks-Befehle (9.5) | erweitert | 1/3 |
| `factory_visual.gd` | Lagen im Weltraster, Teil-Positionen aus Segmenten (interpoliert), Instanz-LOD, Statusleuchten, Rauch, Haufen | umgebaut | 2 |
| `terrain_edits.gd`, `bourse.gd` | wie F2 (Planieren, Glücksspiel) | übernommen | 6 / 7 |

Änderungen an Bestehendem: `economy.gd` (Rohholzpreis mit Fremdvergabe; `price_per_tree()` ohne Werk), `simulation.gd` (keine Schichtmeldung; Abholer-Ziel Annahme), `game_session.gd` (besitzt `FactorySim`, tickt sie im 10-Hz-Takt, bucht Erlöse), `game_state.gd` (v7), `skill_tree.gd`/`skill_tree_layout.gd` (Pfad Fabrik mit Produktlinien), `telemetry_log.gd`, `debug_tools.gd` („Werk leeren“, „Bot-Modul setzen“).

### 9.2 Bänder als Segmente mit Abständen

**Einheiten:** 1 Feld = 2 m = **240 Einheiten** (1 E ≈ 8,3 mm). Mindestabstand S = 60 E (0,5 m). Tempo je Takt (10 Hz): Mk1 6, Mk2 12, Mk3 24, Mk4 48 E. Damit ist v < S: **höchstens ein Teil verlässt ein Segment je Takt**.

**Segment** = maximale Kette von Bandfeldern gleicher Stufe ohne Verzweigung zwischen zwei Knoten (Maschine, Verteiler, Lager, Station oder offenes Ende). Gespeichert als Struktur von Feldern (SoA) im `FactorySim`:

```
seg_len   : PackedInt32Array   # Länge in E (Summe der Felder; Rampe 2 Felder, Lift 5 m = 600 E)
seg_speed : PackedInt32Array   # E je Takt
seg_to    : PackedInt32Array   # Zielknoten und Port (oder −1)
seg_items : Array[PackedInt32Array]  # Teile vom Kopf (Ausgang) zum Ende: Code = Gut (12 bit) | Etikett << 12 (8 bit)
seg_gaps  : Array[PackedInt32Array]  # freie Lücke VOR jedem Teil über S hinaus (Kopf: Abstand zum Segmentende)
seg_tail  : PackedInt32Array   # freie Länge am Segment-Anfang (zum Einfügen)
seg_act   : PackedInt32Array   # Index des ersten Teils mit Lücke > 0 (alles davor ist gestaut)
seg_sleep : PackedByteArray    # 1 = nichts zu tun, bis ein Nachbar weckt
```

**Takt eines Segments** (Factorio-Prinzip, O(1) im Normalfall):
1. Ist `seg_act` gültig, wird **nur dessen Lücke** um v verkleinert; reicht sie nicht, wird sie 0 und der Rest wirkt auf die nächste Lücke dahinter (höchstens so viele Schritte, wie Lücken in v passen, also 1 bei Mk1–Mk3, ≤ 2 bei Mk4). Alle Teile hinter der Lücke wandern damit implizit mit; `seg_tail` wächst um die bewegte Strecke.
2. Steht das Kopfteil am Ende (Lücke 0) und nimmt der Zielknoten es an, wird es entfernt; seine Restbewegung geht an die neue Kopflücke.
3. Ein Knoten fügt am Segmentanfang ein, wenn `seg_tail ≥ S`.
4. Volles, gestautes Segment oder leeres Segment ohne Zufluss → `seg_sleep = 1`; geweckt durch „Ziel nimmt an“ bzw. „Einfügen“.

Kein Teil hat eine eigene Position im Speicher; die Darstellung rechnet Positionen aus Kopfabstand + Lücken (9.7).

### 9.3 Knoten, Maschinen, Lager

- **Maschine:** `rec` (Rezept-Index), `prog` (Festkomma: Takte × 1024), `inb` (PackedInt32Array je Zutat), `outb` (je Ausgang), `tag_main` (Etikett der laufenden Charge), `shift`, `net`. Takt: Zutaten aus den Kopfteilen der Eingangssegmente ziehen (je Port höchstens ein Teil), dann `prog += 1024 · φ_net · shift/100`, bei `prog ≥ Zyklus·1024` Ausgaben in `outb`, dann `outb` auf die Ausgangssegmente schieben.
- **Weiche / Überlaufweiche / Sortierweiche / Zusammenführung:** 1-Teil-Puffer + Zeiger (`ptr`), Regeln 4.2.
- **Lager:** Stapel als Paare (Gut, Anzahl, Baumsumme als 64-bit-Ganzzahl in Hundertstel-Bäumen), Ausgabe reihum über Stapel; Etikett = round(8 · log2(Summe/Anzahl)) mit Wertübertrag je Stapel.
- **Annahme:** Zulauf-Zähler in Weltstämmen (Festkomma 1/1000) + Wertsumme; bildet Lose, Puffer 200, Ausgabe reihum.
- **Stationen, Lkw, Züge:** Puffer wie Lager; Fahrzeuge `(Route, Phase, Rest-Takte, Ladung[])`.

### 9.4 Reihenfolge im Takt und Determinismus

```
FactorySim.tick():                      # 10 Hz, aus GameSession, nie offline
  1. Netze: φ aus D/A des vorigen Takts; Kraftwerke ziehen Brennstoff, verbrennen nach Last
  2. Maschinen in ID-Reihenfolge: Eingänge ziehen, Fortschritt, Ausgänge schieben
  3. Knoten (Verteiler, Lager, Annahme, Stationen) in ID-Reihenfolge: ziehen, schieben
  4. Segmente in ID-Reihenfolge (nur wache): bewegen
  5. Fahrzeuge in ID-Reihenfolge: fahren, be-/entladen, Erlös als Ereignis
  6. Ereignisse sammeln (SALE, JAM, NO_POWER, SPILL, FLARE)
```

- **Nur Ganzzahlen** (Positionen, Mengen, Fortschritt, φ in 1/1024, Energie in kJ, Baumsummen in 1/100). Gleitkomma nur beim Erlös in Dollar (wie die übrige Wirtschaft, einmal je Verkauf, Host-Wert).
- IDs: fortlaufender Zähler im Spielstand (`next_id`), nie wiederverwendet; alle Schleifen über sortierte Arrays, keine Dictionary-Iteration.
- Kein Zufall im Werk.
- **Befehle** wirken zu Beginn des nächsten Takts (vor Schritt 1), in Eingangsreihenfolge des Hosts.

### 9.5 Befehle (`GameCommand`, alle über `GameSession.apply`, flache Argumente ≤ 16)

| Befehl | Argumente | Prüfung im Host | Teil |
|---|---|---|---|
| `factory_place` | `type, cx, cz, lvl, rot, recipe, mk` | Knoten, Bauland, Höhe, frei, Grenzen, Geld | 1 |
| `factory_belt` | `cx0, cz0, l0, cx1, cz1, l1, corner, mk` | Pfad ≤ 64, wie oben | 1 |
| `factory_row` | `type, cx, cz, lvl, rot, n, gap, recipe` | Reihe ≤ 16 | 3 |
| `factory_remove` | `id` bzw. `cx0, cz0, cx1, cz1, lvl` | über Teile, nicht Fläche | 1 |
| `factory_config` | `id, recipe?, shift?, filter_port?, filter?` | Knoten des Rezepts | 1 |
| `factory_insert` | `player, id` | Abstand ≤ 2,5 m, Stamm/Ware auf der Trage, Annahme/Band/Maschine nimmt an | 1 |
| `factory_take` | `player, id, good, qty` | Abstand, Tragekapazität | 1 |
| `station_route` | `id, target, trucks` | Ziel erreichbar | 1 |
| `blueprint_save` | `cx0, cz0, cx1, cz1, lvl, slot, name` | Grenzen | 3 |
| `blueprint_paste` | `slot, cx, cz, lvl, rot` | alle Teile gültig, Summe bezahlbar | 3 |
| `foundation` | `cx0, cz0, cx1, cz1, lvl, remove` | wie F2 | 6 |
| `terrain_level` | `cx0, cz0, cx1, cz1, h_cm` | nur Betriebsgelände/Kahlfläche | 6 |
| `rail_place` / `train_config` | `piece, cx, cz, rot` / `id, from, to, wagons` | Gleisgraph | 7 |
| `bourse_bet` | `stake, side` | wie F2 8.2 | 7 |

Käufe weiter über `buy_node`; Lieferwagen und Züge über Rang-Knoten bzw. `buy_node`.

### 9.6 Koop: Gleichschritt, Digest

- Das Wirtschafts-Abbild (2 Hz) bleibt klein: Kapital, Zähler, **kein** Werksinhalt. Das Werk läuft auf jedem Teilnehmer **im Gleichschritt**: Der Host verteilt jeden angenommenen Werks-Befehl mit seinem Takt (zuverlässig, geordnet); Clients wenden ihn im selben Takt an. Erlöse bucht nur der Host (Kapital kommt mit dem Abbild).
- Clients laufen ≤ 3 Takte hinter dem Host (Puffer gegen Jitter); erreicht ein Client einen Takt ohne bestätigte Befehle, wartet seine Werks-Simulation (der Rest des Spiels läuft weiter).
- **Digest** (MULTIPLAYER 4.8) bekommt einen Teil-Hash **Werk**: SHA-256 über Layout (exakt), Maschinenzustände, Knoten-Zeiger, Segment-Arrays, Fahrzeuge, Lager. Alle 5 s `(Takt, Werks-Digest)`; bei Abweichung schickt der Host den **Werksblock** (Spielstand-Format, komprimiert ≈ 30–120 kB) mit Takt, der Client übernimmt ihn bitgleich.
- **Beitritt:** Werksblock ist Teil des Schnappschusses.
- Bandbreite: Werks-Befehle sind selten (< 0,2 kB/s); nichts skaliert mit der Produktionsrate (MULTIPLAYER 4.7 bleibt gültig).

### 9.7 Spielstand v7 (gemeinsam mit FK)

**Versionsregel:** FK und F3 heben gemeinsam auf **v7**. Wer zuerst umgesetzt wird, legt v7 an und legt den Block des anderen leer an; der zweite füllt ihn ohne neue Version (tolerantes Laden: fehlender oder leerer Block = Standard).

```json
"factory": {
  "rev": 1834, "next_id": 9120,
  "parts": [[17, "sawmill", 412, -88, 0, 1, "saw", 1, 100], [18, "belt", 413, -88, 0, 1, "", 2, 0]],
  "foundations": [[0, 410, -92, 417, -85]],
  "machines": [[17, 18432, [1], [0, 2], 61]],
  "nodes": [[23, 2, 0, 0]],
  "belts": [[18, "base64(int32 Paare: Abstand ab Feldende in E, Code)"]],
  "stores": [[30, [["planks", 412, 4630012], ["chairs", 9, 118003]]]],
  "intakes": [[9, 12340, 3180.25, 141, 27]],
  "stations": [[40, "harbor", 3, 52]],
  "vehicles": [[41, 40, 2, 133, ["planks|54", 48]]],
  "plants": [[50, 7, 0, 12]],
  "spill": [[17, 210]],
  "blueprints": [{"name": "Sägestraße", "parts": [[0, 0, 0, "sawmill", 1, "saw", 1, 100]]}],
  "spent": 51230.0, "free": {}
},
"bourse": {"…": "wie v6"}, "terrain_edits": ["…wie v6"]
```

- `parts`: `[id, typ, cx, cz, lvl, rot, rezept, mk, schicht]`; Teile-Inhalte je Bauteil (nicht je Segment), damit Segmentgrenzen keine Rolle spielen. Laden baut Netz und Segmente neu.
- Laden tolerant: unbekannte Typen, Überlappung, kein Bauland, über Grenzen → verworfen und erstattet (≤ `spent`); unbekannte Güter → verworfen.
- **Migration v6 → v7 (Werk):** Das alte Werk (Gelände-Raster, Musterwerke, Gleichgewichts-Rezepte) passt nicht zur neuen Logik. Alle Teile werden **erstattet** (bis `spent`, geschenkte Stücke aus `free` nicht), dazu bekommt der Spielstand **eine gratis Annahme und ein gratis Lager** an der alten Annahme-Stelle (Feld = 44 + x, 20 − y) und ein Paket Bau-Gutschrift in Höhe von 10 % der Erstattung. Gekaufte Veredelungen werden zu gekauften Produktlinien; F2-Fabrik-Knoten mit Entsprechung (Mk2…Mk4 ↔ Werksnorm II–IV, Köhlerei, Presskohle, Holzverflüssigung, Pyrolysegas, Großblock, Diesel I–III, Schichtmodelle, Betonwerk, Etagenbau, Überlaufweiche, Blaupausen) gelten als gekauft; Werksgelände, Baureihe und Fernwartung werden zum Kaufpreis erstattet. Ticker: „Restrukturierung: Werk zurückgebaut. Die Halle steht noch. Irgendwo.“ Test je Punkt (Checkpoints p3/p5/p10 aus dem Simulator neu).

### 9.8 `balance.json` – Schema-Skizze (Version 3 der Werks-Abschnitte)

```json
"items": [
  {"id": "chips", "name_key": "ITEM_CHIPS_NAME", "stage": 0, "wood": 0.25, "value": 0.25, "fuel_mws": 40, "model": "goods/good_chips"},
  {"id": "co2cert", "stage": 4, "wood": 1.5, "value": 168.0, "finance": true, "model": "goods/good_binder_co2"}
],
"recipes": [
  {"id": "saw", "machine": "sawmill", "cycle_s": 2.0, "in": {"log": 1}, "out": {"planks": 2}, "side": {"chips": 2}, "unlock": "lumber"},
  {"id": "co2", "machine": "print", "cycle_s": 4.0, "in": {"lease": 1, "ash": 1}, "out": {"co2cert": 1}, "unlock": "co2"},
  {"id": "pyro", "machine": "pyrolysis_plant", "cycle_s": 4.0, "in": {"charcoal": 2}, "out": {"wood_oil": 1}, "side": {"raw_gas": 1}, "side_sink": "flare", "unlock": "pyrolysis"}
],
"machines": [
  {"id": "sawmill", "size": [2, 2], "ports": {"in": [0, -2], "out_main": [0, 2], "out_side": [2, 1]}, "power_mw": 5.0,
   "base_cost": 56.0, "cost_growth": 1.04, "unlock": "lumber", "model": "factory/sawmill"},
  {"id": "storage_s", "kind": "storage", "size": [2, 2], "stacks": 24, "stack": 50, "base_cost": 40.0, "unlock": "lumber"}
],
"belts": [{"mk": 1, "speed_u": 6, "unlock": "lumber"}, {"mk": 2, "speed_u": 12, "unlock": "belt_mk2"}, {"mk": 3, "speed_u": 24, "unlock": "belt_mk3"}, {"mk": 4, "speed_u": 48, "unlock": "belt_mk4"}],
"power_plants": [{"id": "power_coal", "mw": 150.0, "radius_m": 120.0, "fuels": ["charcoal", "briquettes"], "ash_every": 5, "base_cost": 52000.0, "cost_growth": 1.08, "unlock": "charcoal"}],
"markets": [{"id": "trader", "finance_factor": 0.5}, {"id": "harbor", "finance_factor": 1.0, "unlock": "harbor"}],
"factory": {"outsourcing": [0.0, 0.7, 0.7, 0.55, 0, 0, 0, 0, 0, 0], "lot_stems": 12, "tag_steps_per_octave": 8,
            "cell_units": 240, "min_gap_u": 60, "tick_hz": 10, "intake_buffer": 200, "shift_steps": [50, 100, 150, 200, 250],
            "shift_power_exp": 1.6, "diesel_contracts": [6, 15, 30],
            "limits": {"parts": 12000, "machines": 600, "items": 40000, "nodes": 1500, "stations": 16, "trucks": 24, "trains": 4,
                       "foundations": 3000, "blueprints": 32, "blueprint_parts": 256},
            "spill_radius_m": 50, "interim_autobuild": true}
```

**Validator** (Teil 1): jedes Gut eines Rezepts existiert; jedes Stufengut hat ein Rezept; Mengen ganzzahlig ≥ 1; Zyklus × 10 ganzzahlig; V innerhalb ±30 % von `wood × P_stage` (Finanzwaren und Brennstoffe ausgenommen, weil Zwischenware); Maschinen mit zwei Zutaten haben `in_2`; Ports passen zu den Manifest-Empties (wie F2 9.5); Knoten aller `unlock` existieren im Pfad Fabrik; jede Kraftwerks-Brennstoffliste hat Brennwert; `outsourcing` 10 Werte; Bot-Module (11.2) erreichen ihre Soll-Rate im Planungsrechner.

### 9.9 Kosten pro Takt und Grenzen

| Posten | Zahl (Grenze) | Arbeit je Takt | Schätzung GDScript |
|---|---|---|---|
| Maschinen + Kraftwerke | ≤ 600 | ≈ 40 Ops | 0,6 ms |
| Verteiler, Lager, Annahmen, Stationen | ≤ 1.500 | ≈ 15 Ops, nur wenn Kopfteil bereit | 0,3 ms |
| Bandsegmente | ≤ 3.000 (≈ 12.000 Bandfelder) | wache ≈ 60 %, je ≈ 12 Ops | 0,7 ms |
| Teile | ≤ 40.000 | keine Arbeit je Teil | – |
| Fahrzeuge | ≤ 24 Lkw, 4 Züge | ≈ 10 Ops | < 0,05 ms |
| Netze | ≤ 32 | Summen | < 0,05 ms |
| **Summe** | | | **≈ 1,7 ms je Takt, Ziel ≤ 2,5 ms Mittel, ≤ 6 ms Spitze** (= ≤ 2,5 % CPU bei 10 Hz) |

- Netz-Neubau bei einer Bauänderung: nur betroffene Segmente und Netze, ≤ 5 ms; Blaupause mit 256 Teilen ≤ 20 ms.
- Benchmark `factory_sim_max` (headless, Teil 1): 600 Maschinen, 12.000 Bandfelder, 40.000 Teile, 10.000 Takte; Messung Mittel und 99. Perzentil. Liegt das Mittel über 2,5 ms: zuerst längere Segmente (Bandfelder gleicher Stufe zusammenfassen), dann Schlaf-Heuristik schärfen, dann Grenzen senken (Maschinen 450).
- **Spieler-Grenzen** sichtbar am Ghost („Konzernvorgabe: höchstens 600 Maschinen“).

---

## 10. Darstellung

### 10.1 Teile auf Bändern

- **MultiMesh je Gut** (und je Los-Rang bei Stämmen), Modelle aus `assets/models/goods/` auf **0,45** skaliert (ein 0,95-m-Gut wird ≈ 0,43 m, passt in 0,5 m Abstand).
- Positionen jedes Frame aus den Segmenten: Kopfabstand + Lücken entlang der Bandpfade (gerade, Viertelkreis, Rampe, Lift), **interpoliert** zwischen zwei Takten (`α` = Taktanteil; bewegliche Teile + v·α, gestaute nicht).
- **Instanz-LOD:** Spieler-Abstand < 25 m volles Modell; 25–70 m Ersatz-Quader (12 Dreiecke, Farbe des Guts, ein MultiMesh für alle Güter); > 70 m keine Teile, nur das laufende Band. Aktualisierung: < 25 m jedes Frame, 25–70 m mit 10 Hz. Höchstens 2.500 volle und 6.000 Quader-Teile; Auswahl nach Segment-Abstand (Segmente kennen ihre Bounding-Box).
- Puffer in Maschinen sind nicht sichtbar; Lager zeigen Füllstand (Empty `fill`), Annahme zeigt Stammstapel.

### 10.2 Bauteile

- Weiter **MultiMesh je Modell mit einer Fläche je Material** (`factory_meshes.gd` unverändert), aber mit **Nah/Fern-Partition je Instanz** statt „ganzes Werk fern ab 300 m“: Teile > 150 m vom Spieler wandern ins `_far`-MultiMesh; neu einsortiert alle 0,5 s, wenn sich der Spieler > 16 m bewegt hat.
- Betriebsanimation (Paket K3, umgesetzt in `factory_anim_view.gd`, Auswahl `factory_anim_pick.gd`): höchstens 6 nächste **laufende** Maschinen (Status laufend oder gedrosselt, also auch Handbetrieb; ≤ 50 m) als animierte Szene mit `work` in Schleife (Tempo 1,0 bzw. Auslastung, Handbetrieb 0,5); das Teil ist im MultiMesh ausgeblendet (`FactoryPartsView.set_hidden`). Steht die Maschine, ist alles still. Sägewerk: Sägemehl an `out_main`, Leuchte im Handbetrieb grün blinkend (blau nur bei Strommangel).
- Rauch/Fackel: höchstens 12 Partikelsysteme (nächste zuerst; Großblock und Kohle bis 300 m).
- Stromkreise im Bau-Modus: ein Decal-Ring je Netz-Kraftwerk (Shader), Farbe je Netz.
- Lkw/Züge: MultiMesh je Modell, Pose aus der Polylinie (Core liefert Weg + Fortschritt).

### 10.3 Budget (Ziel: ≤ 3 Mio. Dreiecke inkl. Schatten, ≤ 400 Draw-Calls)

| Posten | Dreiecke (sichtbar, schlimmster Fall) | Draw-Calls |
|---|---|---|
| Maschinen nah (≤ 150 m, ≈ 200 sichtbar × 2.300) | 0,46 Mio. | ≈ 60 (≈ 30 Modelle × 2 Flächen) |
| Maschinen fern (`_far`, ≈ 400 × 100) | 0,04 Mio. | ≈ 30 |
| Bänder (≈ 3.000 Felder sichtbar × 280, fern 24) | 0,6 Mio. | ≈ 16 |
| Teile voll (2.500 × ≈ 300) | 0,75 Mio. | ≈ 35 (Güter) |
| Teile Quader (6.000 × 12) | 0,07 Mio. | 1 |
| Fundamente (3.000 × 200, Schürze nur am Rand) | 0,3 Mio. | 8 |
| Lkw, Züge, Hafen, Stationen | 0,1 Mio. | ≈ 20 |
| Schatten (nur Maschinen und Fundamente nah) | ≈ 0,5 Mio. | ≈ 70 |
| **Summe Werk** | **≈ 2,8 Mio.** | **≈ 240** (Rest des Spiels ≈ 120) |

Bänder, Teile und Lager-Inhalte werfen keine Schatten. Benchmarks: `factory_walk` (Spieler läuft durch ein Werk mit 300 Maschinen), `factory_max` (600 Maschinen, 40.000 Teile), `build_mode` (Ghost + Overlay + Kreise).

---

## 11. Simulator und Bot

### 11.1 Ersatzmodell statt Item-Takt

- Der Balancing-Simulator macht große Zeitschritte; 10-Hz-Item-Takte über 3 h × viele Profile wären zu teuer. Er rechnet das Werk mit dem **Planungsrechner** (`factory_plan.gd`): Lieferraten je Gut und Markt, Brennstoff, φ – neu berechnet bei jeder Werksänderung, jedem Knotenkauf und wenn sich der Annahme-Zulauf um > 10 % ändert (Ereignisgrenze wie die frühere Schichtmeldung). Zwischen den Grenzen ist das Werkseinkommen konstant.
- **Testorakel (Assert W6):** Für jedes Bot-Modul und für das Gesamtwerk des Bots bei Futures läuft in einem GUT-Test die echte Item-Simulation 6.000 Takte (Einschwingen 1.200, Messung 4.800); gemessene Lieferraten = Planungsrechner ± 3 %. So bleibt der Simulator ehrlich.
- Der Durchlauf-Bot des Smoke-Tests (`tools/playthrough_bot.gd`) baut mit echten Befehlen und läuft mit der echten Item-Simulation.

### 11.2 Bot-Module

- `tools/make_sim_modules.gd` erzeugt aus `balance.json` **Module** (nicht Teil des Spiels, nicht in `balance.json`, Ausgabe `tools/data/sim_modules.json`): je Rezept eine **Zelle** im Sollverhältnis (z. B. „Sägestraße“: Annahme-Abzweig → 2 Sägen → Bretter-Band + Späne-Band; „Papierblock“: 4 Papiermühlen → 2 Druckereien; „Köhlerblock“: 3 Köhler → Kohle 1 + Asche-Band) mit Breitensuche-Router für Bänder (Code aus `tools/make_blueprints.gd`), geprüft mit Item-Sim und Planungsrechner.
- **Planer des Bots** (deterministisch): Er kennt die freigeschalteten Rezepte und den Annahme-Zulauf R (Prognose 15 min). Ein kleiner **ganzzahliger Bedarfsrechner** (rückwärts von der neuesten Ware über den Rezeptgraphen, Nebenprodukte zuerst in Zutaten, Rest in Brennstoff) liefert Maschinenzahlen; daraus Module, Kraftwerke (Strom + 15 % Reserve), Lager, Stationen und Lkw (Ladung/Rundfahrt). Module werden auf freiem Bauland nahe der Annahme in Reihen gesetzt, an einen Hauptstrang angeschlossen (Bänder im Modell nur als Längenzähler, Kosten 1 $ je Feld).
- **Bauzeit** zählt als Spielerzeit ohne Hand-Einkommen (FK-Hand-Anteil): 12 s je Maschine, 2 s je Bandfeld/10, Blaupause 25 % davon; „aktiv“ nutzt ab dem Knoten Blaupausen für Wiederholungen.

### 11.3 Profile und Ziel-Spielzeiten

| Profil | Bauverhalten | Ziel |
|---|---|---|
| **normal** (neu, Leitprofil) | baut die neue Linie binnen 20 min Spielzeit nach dem Knotenkauf, Verhältnisse zu 85 %, spielt 2-h-Sitzungen mit Pausen (offline: Werk steht), Bauzeit voll angerechnet | Spielende **≈ 20 h** (Fenster 15–28 h) |
| **aktiv** | baut binnen 5 min, Bedarfsrechner voll; Lkw ≥ 1,2 × Bedarf; spielt am Stück | **≈ 10 h** (Fenster 8–14 h), nie unter 7 h |
| **idle** | baut beim Besuch (alle 1–2 h), nur ganze Module | ≤ 2 × normal, nie festhängen |
| **ungeschickt** | 2 h Verzug, Verhältnisse zu 70 % (Planer rundet ab), 30 % Ausbauten ausgelassen, Lkw knapp, kein Personal | **≤ 40 h**, nie festhängen |
| **werkmuffel** | baut nie, kauft Produktlinien (Rohholzpreis) | ≥ 3 × „normal“, also **> 60 h** (W2) |
| **nur Charakter** (FK) | baut wie normal, kauft nie Fäll-Crews | endet, 1,5–3 × normal (FK G3 umgeeicht) |
| **nur Automatik** (FK) | wie normal, ohne Charakter-Pfad | endet, 1–2,5 × normal (FK G4 umgeeicht) |

### 11.4 Asserts W1–W12 (ersetzen F1–F10)

| # | Assert | gilt für | Grenze |
|---|---|---|---|
| W1 | Werksanteil am Einkommen (30-min-Mittel) | normal | ≥ 50 % ab Palmöl + 40 min, ≥ 80 % ab Biomasse + 40 min |
| W2 | werkmuffel: kein Spielende vor 3 × normal (≥ 60 h), mindestens Biomasse gekauft, keine Lücke ohne Kauf > 8 h (Abbruch bei 90 h, Simulator mit 10-min-Schritten) | eigener Lauf | > 60 h |
| W3 | Werksausgaben (Bauteile + Fabrik-Knoten ohne Produktlinien) / alle Ausgaben bis P10 | aktiv | 3–12 % |
| W4 | Bauzeit-Anteil an der Spielzeit | normal | 25–50 % (Satisfactory-Gefühl, aber Fällen bleibt) |
| W5 | φ < 1 länger als 60 s am Stück | aktiv | nie |
| W6 | Item-Sim gegen Planungsrechner (alle Module, Gesamtwerk Futures) | Test | ± 3 % |
| W7 | Item-Takt `factory_sim_max` | Benchmark | Mittel ≤ 2,5 ms, 99. Perzentil ≤ 6 ms |
| W8 | Determinismus: zweimal rechnen, Speichern/Laden mitten im Takt, Drehung + Verschiebung eines Werks, Koop-Spiegel mit verzögerten Befehlen → gleicher Werks-Digest | Test | bitgleich |
| W9 | Rohholz-Überlauf an Lieferungen ab CO₂ | aktiv | ≤ 20 % |
| W10 | Kein Lager länger als 5 min voll | aktiv | – |
| W11 | Abstand zwischen zwei Bauaufgaben (neue Linie, Strom, Ausbau wegen Zulauf) | normal | ≤ 60 min, keine im Finale |
| W12 | Offline: Werk unverändert (Digest), Annahme ≤ 200, Rest als Rohholz zu 50 % | Test | exakt |
| bestehend (umgeeicht) | Gesamtzeit normal ≈ 20 h (Fenster 15–28 h), aktiv ≈ 10 h, neue Produzentenstufe alle 1–2 h, Einkommen ×20–30 je Stufe, Finale ≤ 30 min, alle FK-Asserts G1–G15 (G14 entfällt, ersetzt durch W1–W12) | wie bisher | – |

### 11.5 Stellschrauben (Reihenfolge)

1. Werte V der neuesten Ware je Linie (±30 %-Band); 2. `lot_stems` (10–16) für Maschinenzahl und Teile; 3. Zykluszeiten der Engpass-Maschinen; 4. `outsourcing[1..3]` für das frühe Spiel, `[5..7]` für W2; 5. Stückpreise und `cost_growth` (1,03–1,08) für W3; 6. Bauzeit-Faktoren im Bot für W4; 7. Brennwerte für W5. Jede Änderung ins Änderungslog und nach `docs/BALANCING.md` (neuer Abschnitt 2e).

---

## 12. Einbettung in den Spielverlauf mit Paket B (und Korrekturen an FK)

### 12.1 Zeitplan (Profil „normal“, Durchlauf ≈ 20 h, Zielwerte, alle Zahlen Startwerte; Annahme-Zulauf nach FK 6.2 mit 12 Weltstämmen je Los)

| Stunde | Ereignis | Annahme (Lose/min) | Werk (Maschinen gesamt) | Strom | Spielgefühl |
|---|---|---|---|---|---|
| 0–1,7 | Handphase (FK): fällen, tragen, Händler, Gym, Polter, erste Abholer und erstes Personal | – | – | – | 100 % Hand, Charakter leveln |
| 1,7–2,7 | **Bauholz-Linie**: Tutorial, Annahme, 1–3 Sägen, Heizwerk, Lager, Bretter tragen; Lieferwagen | 25–60 | 4–12 | 5–20 MW | erstes Band, erstes Geld aus Brettern |
| 2,7–3,7 | Betonwerk, Mk2, erste Fundamente | 40–120 | 12–20 | 20–40 | Lkw fahren sichtbar zum Händler |
| 3,7–5,7 | **Tropenholz**: Entrinder, Leim, Tischlerei, Lack, Diesel; Blaupausen; Spanplatte | 100–300 | 20–45 | 60–120 | erste Balancier-Rätsel (Leim/Bretter), erste Störungen (umgestürzte Bäume) |
| 5,7–7,7 | **Palmöl**: Papier, Pacht; Köhlerei + Kohlekraftwerk, Hacker; Störungsdienst | 200–350 | 45–80 | 250–400 | Späne werden knapp, erste Nachtschicht mit Lichtern |
| 7,7–10 | **CO₂**: Asche-Zutat; Presskohle, Hafen, Mk3, Etagen | 250–350 | 80–120 | 350–500 | **Werk ab hier Pflicht** (Rohholz 19 %) |
| 10–12 | **Biomasse**: Pellets, Derivat; Pyrolyse + Öl; Werksbahn | 250–400 | 120–170 | 550–800 | Rinde knapp, erste Züge |
| 12–14 | **Schürfrecht**: Holzkohle-Zutat; Gasometer + Gasturbine, Mk4 | 300–500 | 170–240 | 800–1.200 | Werkschutz gegen Proteste |
| 14–16 | **Artenpunkte**: Baumschule; Großblock | 500–700 | 240–330 | 1.500–2.200 | „Kisten voller Arten“ |
| 16–18 | **Futures**: Waldbörse, Tropenholz-Koffer, Glücksspiel | 700–900 | 330–450 | 2.500–3.500 | Endausbau läuft allein |
| 18–20 | P10-Finale, Sauerstofflizenz (Knoten, nichts zu bauen), danach **Prestige-Neustart** auf neuer Karte (17.2) | – | – | – | Werk läuft, Nanobots fressen |

- **Zeit zwischen den Linien** (1–2 h) füllen: Ausbau mit steigendem Annahme-Zulauf, Strom-Umbau (nächster Kraftwerkstyp), Logistik (Lkw → Zug → Hafen), Störungen und Personal, Fundamente/Etagen, Charakter und Forst aus FK. Assert W11 hält die Lücken ≤ 60 min.
- **Grenze je Karte** 600 Maschinen (9.9). Der 10–40-h-Durchlauf bleibt damit auf einer Karte darstellbar; mehr Werk entsteht auf weiteren Karten (17.1).
- **„Am Ende läuft alles automatisch“:** Ab Futures ist kein Handgriff mehr nötig; Abholer → Annahme → Werk → Lkw/Zug → Hafen; Personal räumt Störungen. Der Spieler ist frei fürs Finale.
- **Ohne Werk** (werkmuffel): bis Palmöl spielbar (61 %), danach wird jede Stufe 5–2.000 × langsamer → > 60 h (≥ 3 × normal).

### 12.2 Korrekturen am Fortschritts-Konzept (Paket B)

| FK-Stelle | bisher | korrigiert (verbindlich durch User-Entscheidung 2) |
|---|---|---|
| 0, 1.2, 2 | Konzernstufen K0–K10 schalten alles frei (`req_rank`) | **Konzernstufe ist nur Titel**: Firmenschild, HUD-Plakette, Outfit, Ticker, Quartalsbericht. **Kein Gate.** |
| 2 (Gates) | `req_rank` für Werkzeuge, Fahrzeuge, Produzenten, Veredelung, Fabrik, Ereignisse | Gates = **Preis + Vorgänger im selben Pfad bzw. in derselben Shop-Reihe**: Werkzeug k setzt Werkzeug k−1 voraus, Fahrzeug k Fahrzeug k−1, Produzent P_k setzt P_(k−1) voraus (alte Regel, Pfad Belegschaft), Charakter-Ränge ihren Vorgänger; Ereignisse hängen am Besitz des auslösenden Produzenten (wie vor FK). Pacing kommt aus den Preisen; FK-Zeitpunkte (z. B. erster Tagelöhner ≈ 12 min) werden über Preise geeicht (Stellschraube: P1-Grundpreis 10 $ → ≈ 300–500 $). |
| 4.1 Pfade | 7 Pfade, Veredelung eigener Pfad | **6 Pfade**: Belegschaft, Effizienz, Logistik, Forst, **Fabrik (mit den Produktlinien)**, Charakter |
| 6.1 Regel 4/5 | Abholer liefern an Händler bzw. Holzannahme; Werk mit `u_k = cap/D` | Abholer liefern an die **Annahmen** (anteilig zum freien Platz), sonst an den Händler (Rohholz). `u_k` entfällt; das Werk zahlt über Warenverkauf (1.2) |
| 8.1 | „Preisformel unverändert, D statt wS“; Musterwerke, Interim | ersetzt durch diese Fassung; Interim nur bis F3-Teil 3 |
| 9.4 Offline | Werk wird geschlossen mitgerechnet | **Werk steht** (5.6) |
| 12.2 „nur Charakter“ | „Fabrik (Musterwerke) erlaubt“ | baut mit Bot-Modulen wie aktiv |
| 12.3 G14 | „F1–F10 unverändert grün“ | ersetzt durch W1–W12 |
| 1.1 Spieldauer | aktiv ≈ 2:40 | **10–40 h** (Vision, neu gefasst 2026-12-01; normal ≈ 20 h); alle FK-Zeitpunkte und Asserts G1–G15 werden auf Stunden umgeeicht |
| 10 Spielstand | v7 | gemeinsames v7 (9.7) |

---

## 13. Weiterverwendung aus M5.7 Teil 1–3

| Datei / Asset | Stand | Fassung 3 |
|---|---|---|
| `src/core/factory_flow.gd` | Gleichgewichts-Rechner + Strom | **umgebaut zu `factory_plan.gd`** (Planungsrechner): `waterfill`, Weichen-Semantik, Topo-Reihenfolge, Strom-Fixpunkt bleiben; neu: Teile/min, begrenzte Quellen, Lager, Sortierweiche, Netze je Radius; `stage_cap`/`u` entfallen |
| `src/core/factory_layout.gd` | Gelände-Raster, Entity ohne ID | **erweitert**: IDs, Weltraster, Chunk-Index, Bandstufe, Filter; Port-Geometrie (`rotate`, `ports_of`, `l_path`) bleibt |
| `src/core/factory.gd` | Preisformel, Latch, Musterwerke, Interim, Bestandsschutz | **gekürzt**: Stückpreise, Erstattung, `transform`, Blaupausen-Einsetzen bleiben; Preisformel/Latch/Musterwerk/`grant` raus; Interim nutzt bis Teil 3 die Bot-Module |
| `src/core/factory_commands.gd` | 5 Befehle | erweitert (9.5) |
| `src/core/defs_factory.gd` | Schema 2, Manifest-Prüfung | Schema 3; `check_manifests`, `normal_of`, Port-Prüfung bleiben |
| `src/core/factory_visual.gd` | zustandslose Lose, Gelände-Lage, Zaun, Schild | **umgebaut**: `pose`/`yaw_of`/`to_world` aufs Weltraster; `anim_speed`, `beacon_color`, `smokes`, `pile_size`, `pile_at` bleiben; `lots`/`lot_offset` → Teile aus Segmenten; Zaun, Tor, Gelände-Rechteck, `SITE_ORIGIN` entfallen |
| `src/world/factory_view.gd` | MultiMesh je Modell, Fernstufe ganzes Werk, Lose | **umgebaut**: Bau- und Animations-Teile bleiben; Nah/Fern je Instanz; Teile-MultiMeshes aus der Sim; Zaun, Losgrößen-Schild am Tor → Schild an jeder Annahme |
| `src/world/factory_meshes.gd` | Meshes, Bandgummi-Shader | **unverändert**, plus Farbstreifen-Parameter je Bandstufe |
| `src/core/hand_logs.gd` | liegende Stämme | in FK bereits durch Polter ersetzt; `factory_insert` liest die Trage aus `PlayerState` |
| `tools/make_blueprints.gd`, `splice_blueprints.py` | Musterwerke | → `tools/make_sim_modules.gd` (Router wiederverwendet), `splice` entfällt |
| `tools/factory_site.gd` | Gelände-Vermessung | entfällt (Bauland-Prüfung im Core) |
| `balance.json` `factory.blueprints`, `phases`, `stage_items`, `latch_s`, `areas` | – | entfallen |
| Modelle `factory/*`, `power/*`, `goods/*`, `yard/*`, `build/*` | vorhanden | **alle weiter genutzt**; `dock` → Verladestation (bis das neue Modell kommt), `factory_hall_far`, `site_fence_*`, `coal_mine`, `oil_pump`, `node_marker`, `good_coal`, `good_oil_barrel` bleiben ungenutzt im Repo |
| Benchmarks `factory_walk`, `factory_max`, Screenshot-Zustände `werk_*` | vorhanden | neu aufgesetzt mit Bot-Werken |

---

## 14. Fehlende Modelle (Blender-Prompts)

Für alle gilt (wie die vorhandenen Werk-Kits): **Echtmaßstab, Front +Y, Ursprung unten mittig, Grundfläche im 2-m-Raster, Ports als Empties auf 0,8 m Höhe (Name = Port), 256×256-Bau-Palette aus `tools/blender/werk_common.py`, Actions `work`/`idle` wo es sich bewegt, `_far`-Variante ≤ 150 Dreiecke, Eintrag in `manifest.json`, CC0, Eintrag in `docs/CREDITS.md`.** Dreiecks-Budget in Klammern.

| # | Datei | Prompt (Kurzfassung zum Kopieren) |
|---|---|---|
| 1 | `factory/chipper.glb` (≤ 2.500) | Stationärer Holzhacker, 4 × 4 m: Einzugstrichter hinten mit Walzen, grüne Haube mit Warnstreifen, Auswurfrohr nach vorn über ein kurzes Band. Empties `in` (0, −2, 0,8), `out_main` (0, 2, 0,8), `chips_fx` am Rohr. Action `work`: Walzen drehen, Haube vibriert. |
| 2 | `factory/board_press.glb` (≤ 2.500) | Plattenpresse 4 × 4 m: hydraulischer Pressrahmen mit vier Säulen, Leimeimer-Trichter links hinten (`in_2` bei (−2, −1, 0,8)), Plattenstapel-Ausgabe vorn. Action `work`: Pressplatte senkt und hebt sich. |
| 3 | `factory/sorter.glb` (≤ 500) | Sortierweiche 2 × 2 m wie `splitter`, zusätzlich drei kleine Klappen-Tore und ein Display-Rahmen über jedem Ausgang (Empties `filter_left`, `filter_main`, `filter_side` für Icon-Sprites). Ports `in`, `out_left`, `out_main`, `out_side`. |
| 4 | `factory/storage_box.glb` (≤ 1.500) | Lager-Container 4 × 4 m, Stahl mit Holzverschalung, Deckel mit Füllstandsanzeige (Empty `fill`, 0 … 1,8 m), Ports `in` hinten, `out_main` vorn. Action `open` (Deckel). |
| 5 | `factory/storage_hall.glb` (≤ 3.500) | Lagerhalle 8 × 8 m, Pultdach, Rolltor vorn, Regale innen sichtbar durchs Tor, vier Ports (`in`, `in_2`, `out_main`, `out_side`). Action `open` (Rolltor). |
| 6 | `factory/truck_station.glb` (≤ 3.000) | Verladestation 6 × 4 m: überdachte Laderampe mit Rollenbahn, Ampel, Stellplatz-Markierung; Empties `in`, `out_main`, `truck` (Stellpose des Lkw, Heck zur Rampe), `load_point`. Actions `work` (Rollen), `idle`. |
| 7 | `vehicles/box_truck.glb` (≤ 2.500) | 7,5-t-Koffer-Lkw, Kastenaufbau mit Konzern-Farbstreifen ohne Logo, Hecktüren; Empties `cargo`, `wheel_*`; Actions `drive`, `idle`, `open`. |
| 8 | `logistics/market_bay.glb` (≤ 2.000) | Warenannahme-Bucht neben `merchant_shop`, 6 × 4 m: Rampe mit Waage, Rollenbahn ins Lager des Händlers, Schild-Rahmen ohne Text; Empties `truck`, `counter`. Action `weigh`. |
| 9 | `logistics/harbor_quay.glb` (≤ 6.000) | Hafenkai 24 × 12 m am Seeufer: Holzbohlen-Kai auf Pfählen, kleine Lagerhalle, Portalkran (Action `lift`), Gleisende; Empties `truck`, `rail_end`, `ship`, `crane_hook`. |
| 10 | `logistics/cargo_ship.glb` (≤ 3.000) | Kleiner Fluss-Frachter 30 m mit Containerstapeln aus Holzkisten, Brücke achtern; Actions `bob`, `idle`; liegt am Empty `ship`. |
| 11 | `rail/rail_straight_8m.glb`, `rail_curve_r16.glb`, `rail_buffer.glb` (≤ 400 je) | Normalspur auf Holzschwellen und Schotterbett, 8-m-Stück bzw. Viertelkreis R 16 m bzw. Prellbock; Empties `a`, `b` an den Enden (Gleismitte, Höhe 0,2 m). |
| 12 | `rail/rail_station.glb` (≤ 4.000) | Güterbahnhof 24 × 6 m: Ladebühne mit Band-Trichtern, Vordach, Lampen; Empties `in`, `in_2`, `out_main`, `train_stop`. |
| 13 | `vehicles/locomotive.glb`, `vehicles/freight_wagon.glb` (≤ 3.000 / ≤ 1.500) | Rangier-Diesellok mit Mittelführerhaus in Konzernfarben ohne Logo; gedeckter Güterwagen mit Schiebetür; Kupplungs-Empties `front`, `back`; Actions `drive`, `idle`, `open` (Wagen). |
| 14 | `factory/belt_support.glb` (≤ 150) | Bandstütze aus zwei Stahlprofilen mit Fußplatte, 1 m hoch, vertikal skalierbar (Ursprung unten). |
| 15 | `factory/bourse.glb` (Update) | zusätzliches Empty `in_2` bei (−3, −2, 0,8) mit Koffer-Annahme-Klappe. |
| 16 | `goods/good_case.glb`, `good_fine_case.glb` (≤ 400) | Aktenkoffer aus hellem Holz bzw. dunkel lackiertem Tropenholz mit Messingbeschlägen, 0,5 × 0,35 × 0,12 m (Güter-Konvention ≈ 0,95 m Kante wie die übrigen `good_*`). |
| 17 | `goods/good_particleboard.glb`, `good_flatpack.glb` (≤ 400) | Stapel Spanplatten mit Kantenmuster; flacher Karton mit Schraubenbeutel und Piktogramm-Fläche ohne Text. |
| 18 | `goods/good_binder_co2.glb` (≤ 400) | **Aktenordner** (drei nebeneinander, Rückenschild-Fläche in Grün mit rundem Siegel und Wolken-Piktogramm, kein Text). |
| 19 | `goods/good_biomass_deriv.glb` (≤ 400) | Ordner mit angeklebtem Pellet-Probebeutel („physisch hinterlegt“), Siegel ocker-grün. |
| 20 | `goods/good_mining_deed.glb` (≤ 400) | Urkundenrolle mit rotem Wachssiegel und Kordel, in einem Köcher aus Holz. |
| 21 | `goods/good_species_crate.glb` (≤ 400) | Holzkiste mit Deckel halb offen; innen Holzchips mit eingebrannten Tier-Silhouetten (generisch: Vogel, Frosch, Käfer), Siegel türkis. |
| 22 | `goods/good_future_case.glb` (≤ 400) | Tropenholz-Koffer mit Pfeil-nach-oben-Prägung und Banderole; nur falls `good_future` nicht schon ein Koffer ist (vorher prüfen). |
| 23 | Icons Blatt E (16) | `item_case`, `item_fine_case`, `item_board`, `item_flatpack`, `item_binder_co2`, `item_biomass`, `item_deed`, `item_species_crate` / `mach_chipper`, `mach_board_press`, `mach_sorter`, `mach_storage`, `mach_truck_station`, `mach_rail_station`, `icon_harbor`, `icon_power_radius` – im Stil von Blatt D (F2 12.2: dicke Navy-Konturen #1f2a44, Palette #4caf50/#2ec4b6/#ff6b5a/#f4a259/#fff3d6, transparenter Hintergrund, kein Text). |

---

## 15. Aufteilung in acht Teile (je eine Session, nacheinander; Teil 9 danach)

Zuordnung zu den Meilensteinen: siehe Tabelle „Einordnung in den Plan“ im Kopf dieser Datei.

Vor jedem Commit `scripts/verify.sh` (Standardlauf) grün, bei visueller Arbeit mit `SHOTS=`; Abnahme-Lauf je Teil `VERIFY_FULL=1`. Je Teil ein PR mit Checkliste und Playtest-Fragen; Abweichungen ins Änderungslog. Nichts aus späteren Teilen vorziehen außer Datenmodell-Vorsorge.

| Teil | Inhalt | Abnahme |
|---|---|---|
| **1 – Item-Kern, Strom-Kern, Ökonomie, Simulator** (keine Grafik) | (Doku als Fassung 3 und PLAN-Neuordnung: erledigt am 2026-12-01.) `defs_factory.gd` Schema 3 + Validator; `factory_layout.gd` (Weltraster, IDs); `factory_net.gd`; `factory_sim.gd` (Segmente, Maschinen, Verteiler inkl. Sortierweiche, Lager, Annahme mit Losbildung und Etikett, Reststoff, Fackel); `factory_power.gd` (Radius-Netze, φ, Brennstoff, Asche, Diesel-Vertrag); `factory_logistics.gd` (Stationen, Lkw-Fahrplan auf dem Straßengraph, Märkte, Erlös, Rohholz-Überlauf); `factory_plan.gd`; Befehle aus 9.5 (Teil-1-Spalte); Spielstand v7-Block **je Karte** (`maps.<karte>.factory`, 17.1) mit leerem Personal- und Störungsblock (17.3/17.4) + Migration (Erstattung); Offline „Werk steht“; Bot-Module + Bot-Planer; Simulator auf Planungsrechner; Asserts W1–W12; Interim baut Bot-Module bis Teil 3 | Tests: Segment-Bewegung (Mk1–Mk4, Stau, Schlaf/Wecken), Weichen-Reihum, Überlauf, Sortierfilter, Zusammenführung, Maschine mit zwei Zutaten, falsches Teil blockiert, Nebenausgang unverbunden → Haufen, Etikett und Wertübertrag (kein Wertverlust über 10.000 Lose), Lager-Baumsumme, Radius-Netze und φ, Offline W12, Determinismus W8, Migration v6 → v7, Validator gegen Manifeste; W6 grün; `factory_sim_max` W7; Simulator: normal ≈ 20 h (15–28 h), aktiv ≈ 10 h, werkmuffel > 60 h, alle bestehenden Asserts; Abdeckung Core ≥ 90 % |
| **2 – Werk in der Welt** | `factory_visual.gd`/`factory_view.gd` umgebaut: Weltraster, Teile-MultiMesh je Gut mit Interpolation und Instanz-LOD, Nah/Fern je Bauteil, Statusleuchten, Rauch/Fackel, Reststoff-Haufen, Lkw auf Straßen, Losgrößen-Schild an der Annahme, Lager-Füllstand, Bandstufen-Streifen | Benchmarks `factory_walk`, `factory_max`, W7 in der Welt; Screenshots (`SHOTS="werk_*"`): Sägestraße mit fahrenden Brettern, Stau vor voller Maschine, gemischtes Band, Lkw an der Station, Werk aus 150 m und 400 m |
| **3 – Ego-Bau und Pfad „Fabrik“** | `factory_build.gd`, Bau-Modus (Ghost, Auto-Rotation, Hotbar, Band-Ziehen mit Rampen/Liften/Brücken, Reihen-Zoop, Abriss mit Inhalt ins Lager, Pipette, E-Karte mit Ist/Soll, Undo, Blaupausen), Pfad „Fabrik“ mit allen Knoten (8.2) im Skilltree, Produktlinien statt Veredelungspfad, Tutorial, HUD (Werks-Einkommen, Netz-Chips); **`interim_autobuild` aus**; FK-Korrektur „Konzernstufe nur Titel“ in `skill_tree.gd`, falls FK schon umgesetzt | Smoke-Test baut per Befehlen Annahme → Säge → Lager + Heizwerk, holt Bretter (E), verkauft beim Händler, Kapital steigt; Tests Ghost-Gründe, Pfad, Auto-Rampe, Undo-Gegenbefehle, Erstattung symmetrisch, Blaupause rotiert; Screenshots DE/EN 1280 × 720 und 1920 × 1080: Ghost gültig/ungültig, Band-Ziehen, E-Karte, Pfad Fabrik. **Playtest:** 30 min ab Checkpoint „Bauholz gekauft“ |
| **4 – Logistik und Verkauf in der Welt** | Verladestation mit Lkw-Routen-Karte, Lieferwagen sichtbar, Händler-Bucht, Hafen mit Kai und Schiff, Tragen aus dem Lager, Annahme-Handablage, Abholer-Lkw zur Annahme, Erlös-Ereignisse im HUD/Ticker/Quartalsbericht, Offline-Dialog | Tests Route/Fahrzeit, Bezahlung bei Ankunft, Händler-Abschlag; Bot: Lager → Lkw → Hafen; Screenshots Lkw beim Entladen, Hafen, Spieler mit Waren auf der Trage. **Playtest:** 20 min ab Checkpoint P4 |
| **5 – Strom und Holz-Brennstoffe** | alle Kraftwerke mit Radius-Kreisen, Netz-Chips, Drosselung sichtbar, Diesel-Tankwagen, Köhlerei mit Glut und Erdmeiler, Brikettpresse, Pyrolyse mit Fackel, Gasometer mit Glocke, Großblock, Verteilerkasten, Fake-Solar | Tests Netze bei Bau/Abriss, Fackel, Asche-Bilanz; Bot baut die Brennstoffkette; Screenshots Heizwerk mit Spänen, Kohle mit Rauch, Fackel, Gasometer, Großblock aus der Luft, Kreise im Bau-Modus, gedrosseltes Netz |
| **6 – Fundamente, Etagen, Planieren** | wie F2 Teil 6: Fundamente (Zoop), Schürze, Rampen, Treppen, Geländer, Wände, Etagen bis 4 mit Liften und Stützen, Planieren mit dem Bulldozer (Kahlfläche/Betriebsgelände), Befehle `foundation`, `terrain_level` | Tests Gelände-Deltas, Plantage unberührt, Etagen-Fluss; Screenshots Werk am Hang auf Fundamenten, zweite Etage mit Lift, vorher/nachher Planieren. **Playtest:** 20 min ab Checkpoint P5 |
| **7 – Späte Ketten, Satire-Waren, Bahn, Abnahme** | Biomasse-Derivat, Schürfrecht, Artenpunkte, Waldbörse mit Koffer-Zutat und Glücksspiel (`bourse.gd`, F2 8.2 unverändert), Werksbahn (Gleise, Bahnhof, Zug, Hafenbahnhof), Texte (Ticker, Quartalsbericht, Erfolge), Telemetrie, CREDITS, Feinschliff Balancing, kompletter Bot-Durchlauf mit Bauen | `VERIFY_FULL=1` grün; alle Asserts; Wett-Tests; Zug-Determinismus; Ton-Regeln; Screenshots je neue Ware auf dem Band, Waldbörse, Zug am Hafen. **Playtest:** 30 min ab Neustart + Checkpoints P5, P8 |
| **8 – Werkspersonal, Störungen, Tag-Nacht im Werk** | Abschnitt 17.3–17.5: Personal einstellen und zuweisen (Annahme beliefern, Störungsdienst, Werkschutz, Wildtier-Management, Lkw-Disposition), Störungen aus dem Werks-RNG (umgestürzter Baum auf Band, Affen im Lager, Protest an der Verladestation, Gewitter-Stromausfall), Maschinen- und Fahrzeuglichter, Regen auf Bändern; HUD-Meldungen und Ticker | Tests: Störungsrate deterministisch (Seed, Laden mitten im Ereignis), Personal senkt Rate wie spezifiziert, Räumen per E und per Störungsdienst, Koop-Digest; Bot: Werk mit und ohne Personal (Verlust ≤ 3 % bzw. 8–15 %); Screenshots Baum auf Band, Werk bei Nacht mit Lichtern, Regen; Benchmark nachts (Lichter-Budget). **Playtest:** eine Nacht-und-Regen-Runde 30 min ab Checkpoint P6 |
| **9 (danach) – Häuser und Siedlung** | F2 15.3/15.4/15.6 auf denselben Fundament-Befehlen | eigene Abnahme |

Abhängigkeiten: 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8 (Teil 8 kann nach Teil 4 vorgezogen werden). **Mehrere Karten und Prestige** sind ein eigener Meilenstein (M7); M5.9 legt nur das Datenmodell an (17.1, 17.2). FK B1/B2 (Konzernstufen-Korrektur, Polter, Abholer) kommt **vor Teil 1** (Meilenstein M5.8); ohne FK nimmt Teil 1 als Zulauf die Crew-Weltstämme (bisheriges wS). Kürzungsreihenfolge: Werksbahn (Teil 7) → Etagen über 2 (Teil 6) → Spanplatte/Regal → Sortierweiche nach hinten.

### 15.1 Risiken

| Risiko | Gegenmaßnahme |
|---|---|
| Item-Takt in GDScript zu langsam | Segment-Schlaf, lange Segmente, Benchmark W7 in Teil 1; Grenze Maschinen 450 als Rückfall |
| 10–40 h ziehen sich ohne neue Aufgaben | Linien alle 1–2 h, dazwischen Ausbau (steigender Zulauf), Strom, Logistik, Störungen; W11 als Assert |
| Planungsrechner und Item-Sim laufen auseinander | W6 auf allen Modulen; im Spiel ist die Item-Sim maßgeblich |
| Koop-Desync im Werk | Ganzzahl-Sim, feste Reihenfolge, Werks-Digest + Block-Neusendung |
| Werk fühlt sich als Strafe an | Anzeige als Zugewinn („Werk: +2.400 % je Stamm“), Rohholz-Überlauf statt Stillstand, Tutorial |
| Spieler verliert den Überblick bei 300 Maschinen | E-Karte mit Soll/Ist, Engpass-Toast aus dem Planungsrechner, Status-Overlay, Statistik-Fenster „Werk“ |
| Teil 1 sehr groß | Zug und späte Rezepte sind Daten; Zug-Logik erst in Teil 7 |

---

## 16. Offene Fragen an den User – Annahmen

Der User hat am 2026-12-01 alle sieben Annahmen bestätigt („Passt alles so“). Sie gelten jeweils als **bestätigt vom User 2026-12-01**.

1. **Werk auf weiteren Karten:** Startet das Werk nach Prestige bzw. auf einer zweiten Karte bei null, oder dürfen Bauteile „umziehen“ (Erstattung 50 %)?
   **Bestätigt vom User 2026-12-01:** Das Werk startet bei null; **Blaupausen bleiben** (dazu dauerhafte Boni und eine gratis Grundausstattung: Annahme, Lager, 2 Sägen, Heizwerk). Das ist der Reiz des Neustarts, und Blaupausen machen den Wiederaufbau schnell.
2. **Nachfrage:** Sollen Märkte sättigen (zu viel von einer Ware drückt den Preis)?
   **Bestätigt vom User 2026-12-01:** **keine Marktsättigung**; nur der Händler-Abschlag für Finanzwaren und der Hafen als Ausweg. Die Balance kommt aus den Rezepten.
3. **Gemischte Bänder:** Satisfactory-artig erlaubt, oder „ein Band, ein Gut“?
   **Bestätigt vom User 2026-12-01:** **gemischte Bänder erlaubt**, jede Zutat an jedem Eingang, ein falsches Teil blockiert, **Sortierweiche** ab Palmöl.
4. **Alte Spielstände:** Altes Werk beim Laden erstatten oder umbauen?
   **Bestätigt vom User 2026-12-01:** **erstatten** (plus gratis Annahme und Lager); Rezepte und Raten passen nicht mehr.
5. **Zug:** Frei gebaute Gleise im 8-m-Raster oder eine vorgegebene Werksbahn-Trasse?
   **Bestätigt vom User 2026-12-01:** **Gleise frei gebaut** (Teil 7), als Erstes zu kürzen, falls der Meilenstein zu groß wird.
6. **Konzernstufen-Korrektur global:** Gilt „nur Titel, kein Gate“ für alle Pfade und den Shop (Gates = Preis + Vorgänger), und geht der Veredelungspfad im Pfad „Fabrik“ auf?
   **Bestätigt vom User 2026-12-01:** ja zu beidem. **Konzernstufen sind nirgends ein Gate**; jede Freischaltung bleibt eine Geld-Entscheidung, Veredelungen werden Produktlinien im Pfad „Fabrik“ (umgesetzt in `docs/FORTSCHRITT.md` Abschnitt 2).
7. **Werkmuffel:** Wie lange darf ein Spieler ohne Werk brauchen?
   **Bestätigt vom User 2026-12-01:** **werkmuffel ≥ 3 × normal (> 60 h)** bei normal ≈ 20 h, zugleich über der früheren User-Vorgabe „> 40 h“ (Assert W2).

---

## 17. Vision-Ergänzungen im Werk (Entscheidungen 13–20)

### 17.1 Mehrere Karten

- **Werk je Karte:** Jede Karte (Amazonas, später Kongo, Borneo …) hat ihren eigenen Werksblock (`maps.<karte>.factory`), eigene Annahmen, Netze, Märkte. Simuliert wird **nur die Karte, auf der der Host gerade ist**; die anderen stehen still wie offline (Entscheidung 10 gilt sinngemäß: „Betriebsruhe in Abwesenheit“). Im Koop sind alle Spieler auf derselben Karte (Reisen ist ein Host-Befehl mit Abstimmung, „Dienstreise“).
- **Hafen als Export:** Am Hafen kann man zusätzlich zum Verkauf **exportieren**: Waren gehen per Schiff in das **Hafenlager einer anderen eigenen Karte** (Fahrzeit 10 min Spielzeit, läuft nur, solange irgendeine Karte live ist). So kann ein spätes Werk Zwischenwaren (z. B. Tropenholz-Koffer) von einer Karte beziehen, deren Wald andere Stärken hat. Ab der zweiten Karte ist der Hafen gratis vorgebaut.
- **Karteneigenschaften** (Daten, eigener Meilenstein): Baumklassen-Mischung (mehr Rinde, mehr Späne), Hafenlage, Straßen, Startpunkt; das Werk liest nur `world`-Daten der Karte, keine Sonderregeln im Werk.
- **Grenzen gelten je Karte** (600 Maschinen, 40.000 Teile), damit die Leistung bei mehreren Karten gleich bleibt.

### 17.2 Prestige-Neustart

- Am Spielende (Finale) wählt der Konzern eine neue Karte. **Mitgenommen:** alle **Blaupausen** (Konzernbesitz, Format kartenunabhängig, weil relative Zellen), dauerhafte Boni (eigener Plan), Kosmetik. **Nicht mitgenommen:** Werk, Geld, Fabrik-Knoten (der Pfad beginnt neu, Preise je Karte mit Prestige-Faktor).
- Werks-Bonus des Prestiges (Vorschlag): „Konzernerfahrung“ – je Prestige −10 % auf Stückpreise und eine gratis Grundausstattung (Frage 1 in 16).
- Spielstand: `prestige: {"level": 1, "blueprints": [...], "maps_done": ["amazon"]}`; Blaupausen wandern beim Neustart aus `maps.<alt>.factory.blueprints` dorthin (ab M5.9 liegen sie schon konzernweit in `factory_global.blueprints`, nicht in der Karte).

### 17.3 Werkspersonal (Zuweisung zu Gebieten und Aufgaben)

Personal ist Konzernbesitz, wird im Pfad „Logistik“ (FK) bzw. „Fabrik“ als Rang-Knoten **eingestellt** und dann per E-Karte oder Karte (M) **zugewiesen**. Eine Zuweisung ist `(Personal-ID, Aufgabe, Ziel)`; Ziel ist ein Bauteil (ID) oder ein Gebiet (Rechteck im 2-m-Raster, ≤ 64 × 64 Felder).

| Rolle | Aufgabe | Wirkung | Knoten | erwartet |
|---|---|---|---|---|
| Fahrer (Abholer, FK) | „diese Annahme beliefern“ | Abholer-Kapazität geht zuerst an diese Annahme statt anteilig | `Logistik` (FK) | ab 1,7 h |
| Disponent | „diese Station“ | Lkw fahren voll statt nach 30 s; +15 % Lkw-Durchsatz der Station | `dispatcher` (Fabrik, 50 k$) | ab 2,7 h |
| Störungsdienst („Instandhaltung“) | Gebiet | räumt Störungen im Gebiet nach 20 s automatisch; Rate −50 % für umgestürzte Bäume (Rückschnitt) | `maintenance` (Fabrik, 300 k$) | ab 4 h |
| Werkschutz | Gebiet oder Station | verhindert Proteste an Stationen/Annahmen im Gebiet (−80 %) | `security` (Fabrik, 20 M$) | ab 8 h |
| Wildtier-Management | Gebiet | verhindert Tier-Störungen im Gebiet (−80 %), „Vergrämung nach Vorschrift“ | `wildlife` (Fabrik, 5 M$) | ab 6 h |
| PR-Abteilung | Konzern | Proteste seltener (−30 % konzernweit), Pressemeldungen im Ticker | Effizienz-Pfad | ab 8 h |

- Personal ist im Werk **Darstellung + Regel**: Figuren (Crew-Outfits) gehen im Gebiet Streife bzw. stehen an der Station; die Wirkung rechnet der Core über Zuweisungen, nicht über Figuren-Positionen (deterministisch, kein Pfadfinden im Core).
- Befehle: `staff_assign {staff_id, task, target_id | cx0, cz0, cx1, cz1}`, `staff_unassign {staff_id}`. Spielstand: `maps.<karte>.staff: [[id, rolle, aufgabe, ziel…]]`.

### 17.4 Gegenwind: Störungen durch Natur und Tiere

Störungen entstehen nur, **während das Werk läuft** (live), aus einem eigenen RNG im Spielstand (`maps.<karte>.factory.incident_rng`, hex64 wie `simulation.rng_state`), gezogen einmal je 60 s Spielzeit in fester Reihenfolge. Rate wächst mit der Werksgröße, sinkt mit Personal.

| Störung | Auslöser | Wirkung | Beheben | Vorbeugen |
|---|---|---|---|---|
| **Umgestürzter Baum auf dem Band** | Bandfeld ≤ 12 m neben stehendem Wald (Urwald oder Plantage) | Bandfeld blockiert (Segment steht), Stamm liegt sichtbar quer | Spieler mit Werkzeug: 3 Treffer (Stamm geht in die Trage!) bzw. Störungsdienst nach 20 s | Abstand zum Waldrand, Störungsdienst (−50 %), Rodung des Randstreifens |
| **Affen im Lager** | Lager ≤ 30 m neben Wald | 5–20 Teile eines Stapels weg („Schwund“), Affe sichtbar mit Kiste | – (Verlust) | Wildtier-Management (−80 %), Lagerhalle (geschlossen, −50 %) |
| **Tiere auf der Zufahrt** | Lkw-Route quert Waldrand | Lkw wartet 30–90 s | hupen (automatisch) | Wildtier-Management |
| **Protest an Station/Annahme** | ab CO₂-Linie, Häufigkeit mit Werksgröße | Station/Annahme 3 min gesperrt, Transparente | Werkschutz räumt nach 30 s oder Zahlung (Widerstands-Regel wie bisher) | Werkschutz (−80 %), PR (−30 %) |
| **Gewitter-Stromausfall** | Gewitter (17.5) | ein zufälliges Netz φ = 0 für 20 s | – | Verteilerkasten-Redundanz (zweites Kraftwerk im Netz halbiert die Dauer) |

- **Zielwerte** (Simulator, Profil „normal“): ohne vorbeugendes Personal kosten Störungen ab der Palmöl-Phase 8–15 % des Werks-Durchsatzes, mit passendem Personal ≤ 3 % (Teil-8-Assert). Ton: „Natürliche Betriebsstörung. Die Natur wurde informiert.“ – Tiere sind nie Opfer einer Pointe, die Pointe ist die Konzernsprache.
- Im Planungsrechner (Simulator) wirken Störungen als **erwarteter Durchsatzabzug** je Linie; in der Item-Simulation als echte Ereignisse (blockiertes Segment = `seg_blocked`-Flag, Lager-Abzug).
- Koop: Ereignisse kommen aus dem gemeinsamen RNG im Gleichschritt; Beheben ist ein Befehl `incident_clear {id}` (Abstand ≤ 3 m).
- **Umgesetzt (M6 Teil 2):** Spielstand-Block `incidents` (nicht `maps.<karte>.factory.incident_rng`: er gilt für die ganze Partie, fehlt ohne Werk), Würfeln je 60 s, Ereignis `incident`; Abweichungen und Messwerte im Änderungslog von `docs/PLAN.md`. Der Baum hält das Teil an, dessen Zubringerband er trifft; das Waldrand-Kriterium entfällt (das Werksgelände ist frei von Wald).

### 17.5 Tag-Nacht, Regen, Licht

- **Keine Spielwirkung** von Tageszeit und Regen auf Raten (das Werk ist Konzernlogik: „Wir arbeiten wetterunabhängig.“); Ausnahme: Gewitter-Störung (17.4) und Fake-Solar (nachts 0).
- **Lichter:** Jede Maschine, Station und Annahme hat emissive Lampen (Material-Parameter, kostet nichts) und Statusleuchten, die nachts strahlen; **echte Lichtquellen** nur für die nächsten 24 Bauteile und Fahrzeug-Scheinwerfer (≤ 8) – bei Forward+ (Entscheidung 19) als OmniLight ohne Schatten, im Compatibility-Renderer 8 Lichter. Hallenstrahler (`flood_light`, neues kleines Modell, Deko 50 $) für eigene Beleuchtung.
- **Regen:** nasse Materialien (Glanz-Parameter), Tropfen-Partikel nur um den Spieler, Pfützen-Decals auf Fundamenten; Bänder spritzen (Partikel nur < 20 m).
- **Leistung:** Das Budget 10.3 bleibt; Forward+ verbessert Schatten und Licht, die Dreiecks- und Draw-Call-Grenzen gelten weiter (Benchmark zusätzlich nachts und bei Regen).

### 17.6 Koop 2–4 Spieler im Werk

- Bauen, Abreißen, Einstellen und Zuweisen sind Befehle (9.5, 17.3); jeder Spieler hat seinen eigenen Bau-Modus, Ghosts anderer sind als Teil der Körpermeldung sichtbar (MULTIPLAYER 4.3).
- Das Undo jedes Spielers betrifft nur seine Befehle; ein Gegenbefehl auf ein inzwischen von einem anderen geändertes Teil wird abgelehnt.
- Tragen, Einlegen per E, Beheben von Störungen: je Spieler; Waren auf der Trage gehören dem Spieler, ihr Erlös dem Konzern.
- Simulator-Profile „koop2“/„koop4“ (MULTIPLAYER 4.6) bauen mit zwei bzw. vier parallelen Bau-Zeitbudgets: Durchlauf ≥ 0,4 × normal, alle W-Asserts bleiben gültig.
