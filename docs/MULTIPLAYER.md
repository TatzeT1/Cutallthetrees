# KAHLSCHLAG – Konzept „Koop-Modus“ (Multiplayer-Architektur)

Stand: 2026-11-29 · Grundlage: `CLAUDE.md`, `docs/PLAN.md` (2.6, 3.x, 5, Änderungslog), `docs/FREIE_WELT.md` (0b–0d, 1.2–1.4, 2.2–2.4, 3, 5), `docs/HOLZWIRTSCHAFT.md` (0, 1.2, 3.4, 5, 7.2, 15), der Code unter `src/` im Working Tree. Außer dieser Datei wurde nichts geändert.

Nicht geprüft: Es wurde kein Code ausgeführt (kein `verify.sh`, kein Netzwerk-Versuch). Alle Bandbreiten sind Überschlagsrechnungen. Ob GodotSteam bzw. das WebRTC-Plugin zu Godot 4.7.2 passen, ist offen und in Teil 6 des Meilensteins zu prüfen. Die Größe der „kompakten Welt“ (FREIE_WELT 0d) steht noch nicht fest; gerechnet wird hier mit etwa 4 km². Der Working Tree wird gerade parallel bearbeitet; Zeilennummern in Abschnitt 3 können sich verschoben haben.

---

## 0. Kurzfassung

| Frage | Antwort |
|---|---|
| Was für ein Multiplayer? | **Koop für 2 bis 4 Spieler in einer gemeinsamen Welt.** Ein Konzern, ein Konto, ein Wald. Kein PvP, keine getrennten Wirtschaften. |
| Wer rechnet? | **Der Host ist autoritativ** (Listen-Server: der Host spielt selbst mit). Clients schicken Befehle und bekommen Zustand zurück. Kein Lockstep. |
| Wo liegt der Spielstand? | **Nur beim Host**, als JSON wie heute, erweitert um eine Spielerliste. |
| Welche Technik? | Godot High-Level-Multiplayer mit `ENetMultiplayerPeer`, dahinter eine dünne eigene Transportschicht. Für das Spielen über das Internet später Steam-Relay (Empfehlung) oder WebRTC. |
| Was kostet das jetzt? | **Etwa eine Session Vorarbeit** (Abschnitt 2 und 3) plus Disziplin in jedem weiteren Meilenstein. Der eigentliche Netzcode kommt am Ende als eigener Meilenstein (Abschnitt 5, 6 bis 8 Sessions). |
| Was kostet es, wenn man jetzt nichts tut? | Nach Holzwirtschaft, Bauen und kompakter Welt geschätzt **5 bis 8 Sessions Umbau** quer durch `src/world` und `src/ui`, bevor die erste Netzwerkzeile geschrieben ist. |

**Die drei tragenden Entscheidungen**

1. **Host-autoritativ mit Zustands-Abbildern statt Lockstep.** Der Wirtschaftszustand ist winzig (ein paar hundert Bytes) und wird in geschlossener Form gerechnet. Der Host schickt ihn zweimal pro Sekunde komplett. Damit muss die Simulation nicht bitgleich über Betriebssysteme hinweg laufen (`pow`, `log`, `sin` sind das nicht garantiert), und ein später beitretender Spieler ist kein Sonderfall.
2. **Jeder Client hält eine vollständige Spiegel-Partie** (`GameSession` mit eigenem `GameState`). HUD, Skill-Tree und Welt lesen daraus genau wie heute. Geschrieben wird nur noch über Befehle. Deshalb bleibt fast der gesamte Darstellungscode unverändert.
3. **Die Welt bleibt „Funktion weniger Zahlen plus Deltas“.** Die automatische Rodung ist weiter eine reine Funktion von `(gefällt, seed)` und kostet im Netz nichts. Repliziert werden nur die Abweichungen: von Hand gefällte Bäume, Schneisen, liegende Stämme, planierter Boden, Fundamente, Werkszellen.

---

## 1. Zielbild

### 1.1 Spielmodus

- **Koop, 2 bis 4 Spieler**, technisch ausgelegt auf höchstens 4 (Obergrenze als Konstante, nicht als Annahme im Code). Einzelspiel bleibt der Normalfall und ist einfach „Host ohne Gäste“: derselbe Codepfad, kein zweiter Modus.
- **Jederzeit beitreten und gehen.** Der Host öffnet seine laufende Partie („Partie öffnen“), Freunde treten bei. Verlässt ein Gast die Partie, bleibt seine Figur im Spielstand gespeichert (Position, Trage); sein Fahrzeug wird abgestellt.
- **Endet die Sitzung des Hosts, endet die Partie für alle.** Keine Host-Übergabe im laufenden Betrieb (zu teuer für den Nutzen). Der Host kann seinen Spielstand als Datei weitergeben; das ist JSON und damit trivial.

### 1.2 Gemeinsame Wirtschaft

**Ein Konzern, ein Konto.** Kapital, Produzenten, Upgrades, Veredelung, Werk, Fuhrpark, Fortschritt und Ereignisse gehören allen. Begründung:

- Das Ziel ist endlich und gemeinsam (390 Mrd. Bäume, ein Wald). Getrennte Konten bräuchten Handel, Aufteilung der Einnahmen und zwei Balancing-Kurven.
- Der Balancing-Simulator und seine Asserts bleiben gültig. Koop ändert nur die Zahl der Hände (Abschnitt 4.6).
- Es passt zur Satire: alle sind Angestellte desselben Konzerns.

Pro Spieler getrennt sind nur Körper und Kleinkram: Position, Blick, Sitzplatz, Rückentrage, angefangene Kerbe am Baum, persönliche Statistik. Die genaue Aufteilung steht in Regel R4.

Kaufkonflikte löst die Reihenfolge beim Host: Wer zuerst ankommt, kauft; der zweite bekommt „nicht mehr bezahlbar“ zurück. Optional (Teil 5 des Meilensteins): Der Host kann Käufe auf sich selbst beschränken („Zeichnungsberechtigung“).

### 1.3 Host-Modell und Transport

**Listen-Server, Host-autoritativ.** Der Host führt die einzige maßgebliche `GameSession`. Clients senden Befehle, der Host prüft sie mit derselben Logik, die heute Käufe und Schläge prüft, und verteilt das Ergebnis. Kein dedizierter Server im MVP; er fällt später fast umsonst ab, weil `src/core` ohne Nodes läuft (`--headless`).

**Godot High-Level-Multiplayer, aber schmal benutzt.** Ein einziger Node (`NetBridge`, künftig unter `src/net/`) hält den `MultiplayerPeer` und eine Handvoll RPC-Methoden, die `PackedByteArray`-Nachrichten transportieren. `MultiplayerSynchronizer` und `MultiplayerSpawner` werden **nicht** über die Szenen verteilt: Der Zustand liegt in `RefCounted`-Klassen in `src/core`, nicht in Node-Eigenschaften, und soll dort bleiben. So ist der Transport austauschbar und der Netzcode ohne Sockets testbar (Abschnitt 5, Teil 1).

**Verbindungsaufbau (NAT) – Optionen**

| Option | Vorteile | Nachteile | Urteil |
|---|---|---|---|
| ENet direkt (IP und Port, dazu UPnP-Versuch über Godots `UPNP`-Klasse) | In Godot eingebaut, keine Abhängigkeit, headless in der CI testbar, funktioniert im LAN und über VPN-Overlays | Über das Internet braucht der Host eine Portfreigabe; UPnP klappt nicht bei jedem Router, bei CGNAT gar nicht | **Stufe 1, Pflicht.** Entwicklungs- und Testtransport, LAN-Modus |
| Steam-Relay (Steam Networking Sockets über GodotSteam, `SteamMultiplayerPeer`) | Kein NAT-Problem, Einladen über die Freundesliste, Lobbys, keine eigenen Server | Braucht eine Steam-App-ID und die GDExtension; nur für Steam-Nutzer; Versionsstand zu 4.7.2 prüfen | **Stufe 2, Empfehlung für das Release**, sobald Steam ohnehin kommt (PLAN „Nach dem MVP“) |
| WebRTC (`WebRTCMultiplayerPeer`) | Funktioniert ohne Plattform, auch im Web-Export | Braucht einen eigenen Signalisierungsdienst und STUN, für schwierige Netze zusätzlich ein TURN-Relay mit laufenden Kosten; am Desktop eine GDExtension | Nur wenn es kein Steam gibt oder der Web-Export Koop bekommen soll |
| Eigenes Relay | Volle Kontrolle | Serverbetrieb, Kosten, Wartung | Nein |

**Empfehlung:** Jetzt nichts davon einbauen, aber die Transportschicht so schneiden, dass sie nur einen `MultiplayerPeer` erwartet. Im Koop-Meilenstein zuerst ENet (Teile 1 bis 5), dann in Teil 6 Steam-Relay als zweiten Peer. Solange es keine Steam-Seite gibt, spielen Freunde über Portfreigabe oder ein VPN-Overlay; das steht dann ehrlich im Beitreten-Dialog.

### 1.4 Speichern

- **Nur der Host speichert.** Autosave alle 30 s wie heute, gleiches Format, gleicher Slot-Mechanismus (FREIE_WELT 0c.6). Clients schreiben keinen Spielstand, nur ihre Einstellungen.
- Der Spielstand enthält eine Liste aller Spieler, die je in dieser Partie waren (Regel R10). Ein zurückkehrender Freund steht wieder dort, wo er war.
- **Spieler-ID:** eine zufällige Kennung je Installation, einmal erzeugt und in `user://settings.cfg` abgelegt (keine Hardware-Daten, kein Konto). Mit Steam später zusätzlich die Steam-ID als Zuordnung.
- Der Beitritts-Schnappschuss ist derselbe Text wie der Spielstand (`GameState.to_dict()`). Es gibt also nur einen Serialisierer, und er ist schon getestet.

---

## 2. Architektur-Regeln ab sofort

Diese Regeln gelten für alle Meilensteine ab jetzt (kompakte Welt, Holzwirtschaft, Bauen, M6). Sie sind so formuliert, dass ein Test oder ein Review sie prüfen kann. „Aufwand jetzt“ meint den Mehraufwand gegenüber dem Vorgehen ohne Regel; „Umbau später“ meint die Kosten, wenn die Regel erst im Koop-Meilenstein eingeführt wird.

### R1 – Der Core bleibt node-frei, uhr-frei und bei gleichem Build deterministisch

`src/core/` greift auf keine Autoloads, kein `Input`, kein `Time`, kein `OS` und keinen Szenenbaum zu. Zeit und Zufall kommen als Parameter bzw. aus dem Zustand. Gleicher Startzustand plus gleiche Befehlsfolge ergibt auf derselben Maschine denselben Zustand.

- Gilt schon (CLAUDE.md, PLAN 3.2). Neu ist nur die Prüfung: ein GUT-Test, der die Quelltexte in `src/core/` nach `GameManager`, `SaveManager`, `AudioManager`, `Input.`, `Time.`, `OS.`, `Engine.get_main_loop` durchsucht (Kommentare ausgenommen).
- Bitgleichheit über Betriebssysteme hinweg wird **nicht** verlangt; deshalb gibt es kein Lockstep.
- Aufwand jetzt: ein Test, 15 Minuten. Umbau später: entfällt, solange die Regel hält.

### R2 – Spieleraktionen sind serialisierbare Befehle

Jede Änderung am Spielstand, die ein Spieler auslöst, läuft über **eine** Stelle: `GameSession.apply(cmd) -> CommandResult`. Ein Befehl ist ein flaches, JSON-taugliches Dictionary: Typ, Spieler-ID, laufende Nummer, Argumente. Er enthält keine Node-Referenzen, keine `Callable`s, keine lokalen (ursprungsrelativen) Koordinaten und keine Objekte. `src/world/` und `src/ui/` schreiben nie direkt in `GameState` und rufen keine verändernden Methoden von `Economy`, `ShopModel`, `SkillTree`, `Fleet`, `HandFelled`, `Factory` usw. auf. Lesen ist frei.

- Der Aufrufer schickt den Befehl an `GameManager.submit(cmd)`. Im Einzelspiel und beim Host wird er sofort angewendet, beim Client später über das Netz geschickt. Der Darstellungscode merkt den Unterschied nicht.
- Der Core prüft jeden Befehl vollständig selbst (bezahlbar, freigeschaltet, Baum steht, in Reichweite der gespeicherten Spielerposition). Die Welt-Seite darf vorab prüfen, um Feedback zu geben, aber das Ergebnis des Cores gilt.
- Reine Ansichtseinstellungen sind keine Befehle und stehen nicht im Core-Zustand (Kaufmodus ×1/×10/×Max, geöffnete Menüs, gewählter Reiter). Der Kaufmodus wird Argument des Kaufbefehls.
- Prüfbar: (a) je Befehlstyp ein Test „JSON hin und zurück, anwenden, Ergebnis“; (b) ein Quelltext-Test, der in `src/world/` und `src/ui/` Zuweisungen an Felder von `state`/`st` und Aufrufe einer Verbotsliste verändernder Methoden findet (mit kurzer Erlaubnisliste, die schrumpfen muss); (c) ein Wiederholungstest: aufgezeichnete Befehlsfolge zweimal abspielen, gleicher Zustands-Hash.
- Aufwand jetzt: etwa eine halbe Session für die vorhandenen rund zehn Einstiegspunkte (Schlag, Kauf eines Knotens, Entweder-oder, Umweltprüfer, Widerstand, Übertakten, Fahrzeug anfordern/einsteigen/aussteigen, Dienstreise, Debug-Aktionen). Jede neue Aktion kostet danach praktisch nichts extra.
- Umbau später: Die Holzwirtschaft bringt allein rund 15 weitere Aktionen (setzen, drehen, abreißen, Band ziehen, Rezept, Losgröße, Stufe, Musterwerk, planieren, Fundament, Stamm aufnehmen/abgeben). Nachträglich alle Aufrufstellen in UI und Welt umzuhängen kostet 2 bis 3 Sessions und bricht Tests. **Das ist die wichtigste Regel.** Nebenbei liefert sie einen Wiederholungs-Mitschnitt für Fehlerberichte.

### R3 – Es gibt nicht „den Spieler“

Der Core kennt eine Menge von Spielern (`PlayerState`, Schlüssel = Spieler-ID). Keine Core-Funktion nimmt stillschweigend „die Spielerposition“ an; sie bekommt eine Spieler-ID oder eine Position als Parameter. In `src/world/` ist der eigene Körper (`PlayerRig`) eine Instanz von vielen möglichen; nichts sucht ihn über einen globalen Namen, Gruppen-Singleton oder `get_node("…/PlayerRig")` quer durch den Baum.

- Betrifft besonders: Reichweitenprüfung, Stämme aufnehmen, Händlerzone, Bau-Vorschau, Einsatzstellen der Crews, Feldbüro, Umweltprüfer, Ambiente „Waldanteil im Umkreis“.
- Fahrzeuge sind Instanzen mit eigener ID und einem Feld „Besetzt von“. Empfehlung für Koop: Der Fuhrpark gehört dem Konzern; jeder Spieler kann jedes besessene Modell anfordern und bekommt seine eigene Instanz. So gibt es keinen Streit um den einen Hubschrauber, und der Kaufpreis bleibt unverändert.
- Prüfbar: `GameState` hat `players`, keine `player_*`-Felder auf oberster Ebene; ein Test legt zwei Spieler an und lässt beide einen Baum schlagen, Stämme tragen und in je ein Fahrzeug steigen.
- Aufwand jetzt: eine halbe Session (Datenmodell, Migration, Parameter durchreichen); danach null. Umbau später: 1 bis 2 Sessions, weil sich die Annahme in jede neue Mechanik einschreibt (Trage, Händlerzone, Bau-Modus).

### R4 – Drei Töpfe: Konzernzustand, Spielerzustand, Client-Zustand

| Topf | Inhalt | Wo | Im Spielstand | Im Netz |
|---|---|---|---|---|
| **Konzern/Welt** (geteilt) | Kapital, Fortschritt, Produzenten, Upgrades, Weichen, Werkzeugstufe, Veredelung, Fuhrpark-Besitz, Fahrzeug-Instanzen, Werk (Layout, Werksnorm, Blaupausen; seit M5.7 ohne Losgröße), Waldbörse-Wetten samt RNG, von Hand gefällte Bäume, Schneisen, liegende Stämme, planierter Boden, Fundamente, Bauten, Ereignis-Timer samt Ort, Finale, Wahrzeichen, Quartale, Zufallszustand, Feldbüro | `GameState` | ja | Host an alle |
| **Spieler** | ID, Anzeigename, Position, Blick, Sitzplatz, Rückentrage, angefangene Kerbe, eigene Zähler (Schläge, selbst gefällt) | `PlayerState` in `GameState.players` | ja | eigener Körper: Client an Host; alles andere: Host an alle |
| **Client** | Kaufmodus, offene Menüs, Sprache, Lautstärken, gleitender Ursprung, Füllmeldungen des Tickers, Partikel, Kamera-Wackler, Telemetrie | Nodes bzw. `settings.cfg` | nein | nie |

- Prüfbar: Review-Frage bei jedem neuen Feld „welcher Topf?“; der Zustands-Hash (Abschnitt 5) umfasst genau die ersten beiden Töpfe.
- Aufwand jetzt: null, es ist eine Einordnung. Umbau später: mittel; falsch einsortierte Felder (Beispiel heute: Kaufmodus im `ShopModel` der Partie) fallen erst auf, wenn zwei Spieler sie gegenseitig umschalten.

### R5 – Zufall nur aus geseedeten Quellen, deren Zustand im Spielstand steht

Spielrelevanter Zufall (Ereignis-Abstände, Art des Widerstands, künftig Aufträge, Nachwachsen, Baumklassen) kommt entweder aus einem RNG, dessen Seed **und** laufender Zustand in `GameState` stehen, oder aus einem Hash von `(Welt-Seed, stabile ID)`. Kein `randf()`/`randi()` ohne eigenen Generator in `src/core/`. In der Darstellung ist freier Zufall nur für Dinge erlaubt, die kein Mitspieler als abweichend bemerken kann (Partikel, Tonhöhe, Animationsversatz); alles mit Ort oder Wirkung gehört in den Core.

- Der Welt-Seed (heute die Konstante `ForestRenderer.LAYOUT_SEED`) wird Teil des Spielstands, sobald die kompakte Welt kommt; der Wert bleibt.
- Prüfbar: Test „laden, 10 Minuten simulieren“ gegen „10 Minuten simulieren ohne Speichern“ ergibt denselben Hash; Quelltext-Test auf freie Zufallsfunktionen im Core.
- **Umgesetzt für den Gegenwind (M6 Teil 2):** `IncidentState.rng` (Block `incidents`, Seed und Zustand als Hex-Text); Test „Laden mitten im Ereignis = durchgelaufen“ (`test_incidents.gd`), Personal ändert nie die Würfelfolge.
- Aufwand jetzt: klein (zwei Felder, als Hex-Text gespeichert, weil JSON keine 64-bit-Ganzzahlen trägt; das Muster `exact_bits` gibt es schon). Umbau später: klein, aber bis dahin sind Fehlerberichte nicht reproduzierbar.

### R6 – Welt-Änderungen sind Deltas aus dem Core

Jede dauerhafte Veränderung der Welt (fällen, Schneise, Stamm entsteht/verschwindet, planieren, Stumpf roden, Fundament, Maschine, Band, Bauteil, Nachwachsen) ist eine Operation in `src/core/`, die den Zustand ändert **und** einen kompakten Delta-Eintrag liefert: Art, Chunk bzw. Rasterzelle, ganzzahlige IDs, kleine Nutzlast. Die Darstellung baut sich ausschließlich aus Zustand plus Deltas auf. Kein Weltzustand lebt nur in einem Node, einem MultiMesh-Puffer oder einem Shader-Uniform.

- Die automatische Rodung bleibt eine reine Funktion weniger Zahlen (heute `gefällt`, künftig je Konzessionsgebiet eine Rang-Schwelle und ein Nachwachs-Zähler). Dafür gibt es keine Deltas und keinen Netzverkehr. Diese Eigenschaft darf die kompakte Welt nicht aufgeben; wer sie ändern will, muss zuerst dieses Dokument anpassen.
- Die Frage „steht dieser Baum?“ beantwortet eine Core-Klasse (Vorschlag `ForestState`), nicht der Streamer.
- Alles ist chunk- bzw. zellenweise adressiert und hat Obergrenzen (wie heute `MAX_TREES`, `MAX_SWATHS`, 200 Stämme, 384 Werkszellen). Das begrenzt Spielstand und Bandbreite zugleich.
- Der Spielstand muss die Welt **verlustfrei** wiedergeben. Kürzungen, die das Bild ändern, sind nicht erlaubt (siehe Abschnitt 3, `HandFelled.SAVE_TREES`).
- Prüfbar: je Operation ein Test „Zustand A plus Delta-Folge = Zustand B“ (ein zweiter Zustand, der nur die Deltas bekommt, hat denselben Hash); Rundlauf im Spielstand bitgleich.
- Aufwand jetzt: gering, weil die Renderer schon so arbeiten (`refresh_trees`, `refresh_area`, `take_felled`). Für Planieren und Fundamente ist es ohnehin der vorgesehene Weg („Deltas im Spielstand-JSON“, HOLZWIRTSCHAFT 15.1). Umbau später: hoch (2 Sessions und mehr), wenn Bau- und Geländezustand erst einmal in Nodes steckt.

### R7 – Stabile IDs und Weltkoordinaten; der gleitende Ursprung gehört dem Client

Alles, worauf sich ein Befehl oder Delta bezieht, hat eine stabile, ganzzahlige oder kurze Text-ID: Baum = Zellenschlüssel, Chunk = Chunkschlüssel, Werkszelle = `(x, y)`, Fundament = Rasterzelle plus Ebene, Fahrzeug = Instanz-ID, Spieler = Spieler-ID. An der Grenze zu Core und Netz gibt es nur **Weltkoordinaten** (64 bit bzw. gerastert). Ursprungsrelative Koordinaten verlassen `src/world/` nie. Jeder Client hat seinen eigenen `WorldOrigin`; Mitspieler und ihre Fahrzeuge werden aus Weltkoordinaten in den lokalen Ursprung umgerechnet.

- Gilt im Kern schon (`WorldOrigin` in `src/core`, „Core rechnet immer in Weltkoordinaten“, FREIE_WELT 1.2). Auch wenn die kompakte Welt den gleitenden Ursprung überflüssig macht, bleibt die Regel: keine lokalen Koordinaten in Zustand, Befehlen oder Deltas.
- Keine Referenz über Array-Index eines Renderers, Instanznummer im MultiMesh oder Node-Pfad.
- Aufwand jetzt: null. Umbau später: klein bis mittel, je nachdem wie viele Bau-IDs bis dahin Node-Namen sind.

### R8 – Ein ganzzahliger Simulations-Takt, der Host bestimmt die Zeit

`GameState` führt einen Zähler `sim_tick` (10 Hz, ganzzahlig). Befehle, Ereignisse und Schnappschüsse tragen ihn. Spiellogik hängt nie an der Bildrate oder an `get_tree().paused`. Zeitraffer, Einfrieren und Vorspulen sind Host-Funktionen. Offene Menüs halten die Simulation nicht an (ist heute schon so: `PROCESS_MODE_ALWAYS`).

- Bewegung des eigenen Körpers (`PlayerMotion`, `VehicleMotion`) rechnet jeder Client selbst mit seinem Bildtakt; das ist Darstellung plus gemeldete Position, kein Simulationszustand.
- Aufwand jetzt: ein Feld und zwei Zeilen. Umbau später: klein, aber ohne Takt lassen sich Befehle und Abbilder nicht ordnen.

### R9 – Der Core meldet Ereignisse als Liste, die Darstellung reagiert nur darauf

Was passiert ist (Wahrzeichen erreicht, Quartal fertig, Widerstand begonnen/beendet, Finale gestartet, Notabschaltung, Kauf, Baum von Spieler X gefällt, Feldbüro umgezogen, Engpass im Werk), liefert der Core als Liste typisierter, JSON-tauglicher Ereignisse mit Takt und laufender Nummer. HUD, Ton, Ticker und Telemetrie hängen an dieser Liste, nicht an eigenem Vergleichen von Vorher und Nachher und nicht an Rückgabewerten einzelner Methoden.

- Heute ist das mit `AdvanceResult` und den Signalen des `GameManager` zu drei Vierteln so. Es fehlt die einheitliche Form und die Trennung „Ereignis erzeugen“ (nur Host) von „Ereignis anzeigen“ (alle).
- Prüfbar: Jedes Signal des `GameManager` lässt sich aus genau einem Ereignistyp ableiten; Test spielt eine Ereignisliste in eine Spiegel-Partie ein und erhält dieselben Signale.
- **Umgesetzt für den Gegenwind (M6 Teil 2):** Ereignistyp `incident` (start, end, clear, burn) → Signal `incident_changed`, Ticker-Meldung über `push_for_event`; `incident_clear` ist ein Befehl (R2) mit Formprüfung und Wiederholungstest.
- Aufwand jetzt: klein (eine Klasse, vorhandene Felder umhängen). Umbau später: mittel; jede neue Meldung, die direkt in UI-Code entsteht (Beispiel heute: Ticker-Meldung in `fleet_control.gd`), muss gesucht werden.

### R10 – Spielstand-Schema mit Spieler-IDs; Schnappschuss = Spielstand

Der Spielstand hat einen Block `players` (Schlüssel = Spieler-ID) und das Feld `host_player`. Alles, was ein beitretender Client braucht, um die Welt identisch aufzubauen, steht in `GameState.to_dict()`. Es gibt keinen zweiten Serialisierer für das Netz.

```json
"host_player": "p-4f2a9c",
"players": {
  "p-4f2a9c": {
    "name": "", "x": 12.5, "z": -3.0, "yaw": 0.6, "vehicle": "",
    "logs": [1, 1, 258], "truck": [], "notch": [41, -7, 0.43], "strikes": 812, "felled": 131
  }
},
"vehicles": [["v1", "pickup", 40.0, 12.0, 1.57, ""]],
"world": {"seed": 20261128},
"sim": {"tick": 184220, "rng_state": "9f3c…", "rng_seed": "0000…"}
```

- Handholz (M5.7 Teil 2): `logs` ist die Trage, `truck` die Pritsche des eigenen Pick-ups, jeweils als Liste von Stamm-Codes (Klasse + 256 × bezahlt, im Beispiel zwei unbezahlte Stämme der Klasse 1 und ein bezahlter der Klasse 2); liegende Stämme stehen im geteilten Block `hand_logs` (`docs/archiv/HOLZWIRTSCHAFT_F2.md` Abschnitt 9.3).
- Die Migration hebt den heutigen Block `player` in `players[<eigene ID>]` und `fleet.parked` in `vehicles`. Sie wird mit der nächsten ohnehin fälligen Versionsanhebung zusammengelegt (Slots aus FREIE_WELT 0c.6 bzw. Holzwirtschaft „vN+1“), damit es nur eine Migration gibt.
- Aufwand jetzt: Teil von R3 und R5 (zusammen eine halbe bis ganze Session einschließlich Checkpoints). Umbau später: gleiche Arbeit, aber mit mehr Feldern und mehr ausgelieferten Spielständen.

### R11 – UI und Texte setzen keinen Einzelspieler voraus

HUD und Dialoge lesen den Zustand über die Partie und lösen Befehle aus; sie halten keinen eigenen Spielzustand. Texte, die „du“ für eine Handlung verwenden, die im Koop auch ein Kollege ausgelöst haben kann (Kauf, Bestechung, Beilegen), werden neutral formuliert oder bekommen einen Platzhalter für den Namen. Dialoge, die heute das Spiel „besitzen“ (Quartalsbericht, „Während du weg warst“, Endsequenz), dürfen andere Spieler nicht blockieren.

- Aufwand jetzt: Aufmerksamkeit beim Schreiben neuer Texte (M6 schreibt die englischen ohnehin neu). Umbau später: klein.

### Zusammenfassung Aufwand

| Regel | jetzt | später |
|---|---|---|
| R1 Core rein | Test, Minuten | – |
| R2 Befehle | 0,5 Session | 2–3 Sessions |
| R3 Spielermenge | 0,5 Session | 1–2 Sessions |
| R4 Drei Töpfe | – | mittel, schleichend |
| R5 Zufall im Zustand | klein | klein, bis dahin nicht reproduzierbar |
| R6 Welt-Deltas | gering, ist der geplante Weg | 2+ Sessions |
| R7 IDs, Weltkoordinaten | – | klein bis mittel |
| R8 Takt | Minuten | klein |
| R9 Ereignisliste | klein | mittel |
| R10 Schema | in R3/R5 enthalten | gleich, mit mehr Altlasten |
| R11 UI neutral | – | klein |
| **Summe** | **etwa 1 bis 1,5 Sessions einmalig** | **5 bis 8 Sessions plus Fehlersuche** |

---

## 3. Bestandsaufnahme: Was verletzt die Regeln heute?

**Was schon passt** (und so bleiben muss): `src/core` ist node-frei und liest keine Uhr (`GameSession.advance` bekommt die Zeit hereingereicht); die Simulation rechnet in geschlossener Form; der Spielstand ist tolerantes JSON mit `sanitize`; Waldlayout, Gelände und Rodungsmuster sind Hashes bzw. Funktionen eines Seeds; die Fall-Welle hängt nur an `gefällt`; `WorldOrigin` liegt im Core und trennt Welt- von lokalen Koordinaten; die Renderer nehmen Änderungen schon als Listen entgegen; alle Mengen haben Obergrenzen.

| # | Datei | Verstoß | Regel | Korrektur | Aufwand |
|---|---|---|---|---|---|
| 1 | `src/core/game_state.gd` | `player_x`, `player_z`, `player_yaw`, `player_vehicle` als Einzelfelder; `fleet_parked` kennt je Fahrzeugmodell genau ein Exemplar | R3, R10 | `PlayerState`, `players`, Fahrzeug-Instanzen, Migration | 0,5 Session, zusammen mit der nächsten Versionsanhebung |
| 2 | `src/core/hand_felled.gd` | `notch`/`notch_key`: genau **eine** angefangene Kerbe für die ganze Welt. Zwei Spieler an zwei Bäumen setzen sich gegenseitig zurück | R3, R4 | Kerbe je Spieler (in `PlayerState`) | klein |
| 3 | `src/core/hand_felled.gd` | `to_dict` speichert nur die jüngsten 2.000 Einzelbäume (`SAVE_TREES`), im Speicher bis 20.000. Nach dem Laden weicht die Welt vom Stand davor ab; ein beitretender Client sähe andere Bäume als der Host | R6, R10 | Verlustfrei speichern. Mit der kompakten Welt am besten als Bitset je Chunk (Abschnitt 4.3), dann entfällt die Kappung | klein, sinnvoll im Zuge von 0d |
| 4 | `src/core/hand_felled.gd` | `strike(…, is_standing: Callable, …)` bekommt die Stehprüfung aus einem Node | R1, R2, R6 | Stehprüfung in den Core (`ForestState`) | mit Punkt 5 |
| 5 | `src/world/forest_streamer.gd` (`is_standing`, `felled_eff`, `hand`) | Die maßgebliche Antwort „steht der Baum?“ liegt im Streamer | R6 | nach `src/core` ziehen, Streamer fragt nur noch | 0,25 Session |
| 6 | `src/world/game_world.gd` (`strike_tree`, `strike_empty`, `use_tool`) | Der Schlag wird im Node zusammengesetzt: `GameManager.click()` (Geld, Fortschritt), danach `_hand.strike(...)` (Welt), danach Renderer. Zwei Zustandsänderungen ohne gemeinsame Prüfung, keine Spieler-ID, keine Reichweitenprüfung im Core | R2, R3, R6 | ein Befehl `strike(spieler, baum)` im Core, Ergebnis trägt gefällte Bäume, Schneise, Ertrag | 0,5 Session mit Punkt 4/5 |
| 7 | `src/world/game_world.gd` (`_store_player`, `teleport`, `_adopt_state`) | schreibt Position und Fahrzeug bei jedem `sync` direkt in den Spielstand | R2, R3 | Befehl bzw. eigener Kanal „Körper melden“ | klein |
| 8 | `src/world/game_world.gd` (`_rng`, `_sync_inspector`) | Der Umweltprüfer wird mit ungeseedetem Zufall „vor dem Spieler“ aufgestellt; sein Ort steht nicht im Zustand | R3, R5 | Ort und Bezugsspieler beim Erscheinen im Core festlegen | klein |
| 9 | `src/world/fleet_control.gd` (u. a. `store`, Ein-/Aussteigen, `_update_office`) | setzt `st.player_vehicle` an mehreren Stellen direkt; `_update_office` berechnet das Feldbüro aus der lokalen Spielerposition und Renderer-Werten, schreibt `field_office_rho/angle` und schiebt eine Ticker-Meldung in die Partie | R2, R3, R9 | Befehle für Sitzplatz; Feldbüro-Regel in den Core (Bezug: Host oder nächster Spieler), Meldung als Ereignis | 0,5 Session |
| 10 | `src/main.gd` (Schnellkauf), `src/ui/skill_tree_view.gd` (`buy_node`, `set_buy_mode`) | UI ruft `tree.buy(id)` und `shop.set_buy_mode()` direkt und meldet danach `notify_purchased` | R2, R4 | Befehl `buy_node(id, modus)`; Kaufmodus wird Client-Zustand | klein, sobald es Befehle gibt |
| 11 | `src/core/shop_model.gd` (`buy_mode`), `src/core/skill_tree.gd` (`clicks_per_s`) | Ansichts- bzw. Spielereinstellung in einem Objekt, das der Partie gehört | R4 | als Parameter hereinreichen | klein |
| 12 | `src/autoload/game_manager.gd` | `click()`, `bribe_inspector()`, `pay_resistance()`, `overclock()`, `notify_purchased()` sind Einzelspieler-Einstiege ohne Spieler-ID; `_seed()` nimmt die Uhr | R2, R5 | `submit(cmd)`; die alten Methoden werden dünne Hüllen und entfallen dann | klein |
| 13 | `src/core/simulation.gd` (`rng`) | Seed kommt von außen, der laufende Zustand wird nicht gespeichert. Laden und Weiterspielen ergibt andere Ereignisse als Durchspielen | R5 | `rng.state` in den Spielstand | klein |
| 14 | `src/core/game_session.gd` | kein ganzzahliger Takt (nur `_tick_acc` und `play_time_s`); Ereignisse entstehen durch `poll_*`-Vergleiche mit `_seen`-Feldern, einige davon verändern den Zustand (`Achievements.collect_new`, `QuarterlyReport.poll`, `rate_notice_level`). Auf einer Spiegel-Partie würde das doppelt bzw. gegen den Host laufen | R8, R9 | `sim_tick`; Ereignisliste; Schalter „Spiegel: nichts erzeugen“ | 0,5 Session |
| 15 | `src/core/crew_plan.gd` (`px`, `pz`) | Einsatzstellen hängen an einer einzigen Spielerposition | R3 | Liste von Bezugspunkten oder bewusst „je Client lokal“ (Abschnitt 4.5) | klein |
| 16 | `src/core/news_ticker.gd` | eigener RNG je Partie; Füllmeldungen unterscheiden sich zwischen Clients | R4 | so lassen und als Client-Zustand führen; Vorrangmeldungen kommen aus Ereignissen | null |
| 17 | `src/core/game_state.gd` (`clicks`) | nur ein globaler Zähler | R4 | zusätzlich je Spieler (Endstatistik „Mitarbeiter“) | klein, optional |
| 18 | `tools/smoke_test.gd`, `tools/screenshot.gd` | greifen breit auf `GameManager.session` zu und ändern Zustand direkt | – | erlaubt (Werkzeuge spielen Host); neue Werkzeug-Aktionen aber über Befehle | null |

**Stand nach M5.6 (2026-11-28, Lauf M5.5b Teil 2):** Punkte 1, 2, 4–14 und 17 sind erledigt (Befehle über `GameSession.apply`, `players`/`PlayerState`, Fahrzeug-Instanzen, `ForestState`, Prüfer und Feldbüro im Core, RNG-Zustand und `sim_tick` im Spielstand, Ereignisliste, Digest, Spielstand v3). Punkt 3: Spielstand verlustfrei (keine Kappung beim Speichern mehr), das Bitset je Chunk folgt mit der kompakten Welt. Punkt 15 bewusst „je Client lokal“, 16 und 18 wie beschrieben. Quelltext-Tests: `test/unit/test_coop_rules.gd`.

**Stand nach der kompakten Welt (2026-11-28, Lauf M5.5b Teil 3):** Punkt 3 ist erledigt. Von Hand gefällte Bäume stehen im Spielstand als Bitset je Chunk und Rotation (`[cx, cz, Revision, Rotation, 256 Bit als Hex]`), Rang und Gewicht entstehen beim Laden aus Zelle, Seed und Baumklasse neu (`HandFelled.resolve`); jeder Schlag liefert Welt-Deltas je Chunk mit Revision (`HandFelled.Strike.deltas`, Test „Zustand A plus Deltas = Zustand B“). Die automatische Rodung bleibt eine reine Funktion weniger Zahlen: kumuliertes „gefällt in der Welt“ C aus der Konzernstatistik, Rotationen und Nachwuchs (`src/core/concession.gd`), keine Deltas. Baumklasse und Holzwert kommen aus dem Hash von Seed und Zelle (Abschnitt 4.3). Die Kerbe bleibt je Spieler (in Ä, Holzwert relativ zum Mittel); die Tabelle „angefangene Bäume“ für mehrere Spieler an einem Urwaldriesen folgt mit M6.5.

**Gesamt:** etwa 2 bis 2,5 Sessions, wenn man es isoliert macht. Legt man es mit ohnehin geplanter Arbeit zusammen (Spielstand-Slots, kompakte Welt mit neuem Waldzustand, Holzwirtschaft Teil 1), bleibt etwa **eine Session Mehraufwand**. Vorschlag: ein kurzer Vorbereitungsteil „Koop-Fundament“ **vor** Holzwirtschaft Teil 1 und vor dem Umbau zur kompakten Welt, mit den Punkten 1, 2, 6, 10 bis 14 (Befehle, Spielermenge, Schema, Zufall, Takt, Ereignisliste, Zustands-Hash, die Prüf-Tests aus R1 und R2). Die Punkte 3 bis 5 fallen in die kompakte Welt, 7 bis 9 und 15 in die jeweils nächste Berührung der Datei.

---

## 4. Synchronisation im Detail

### 4.1 Rollen und Datenfluss

```
Client                                   Host
------                                   ----
Eingabe -> Befehl -------------------->  prüfen, GameSession.apply()
eigener Körper (15 Hz) -------------->  PlayerState aktualisieren, weiterverteilen
                                         10-Hz-Takt: Simulation.tick()
Spiegel-Partie  <----------------------  Wirtschafts-Abbild (2 Hz, komplett)
Spiegel-Partie  <----------------------  Welt-Deltas + Ereignisse (zuverlässig, geordnet)
Avatare         <----------------------  Körper der anderen (15 Hz, unzuverlässig)
```

- **Kanäle:** (0) zuverlässig und geordnet: Handschlag, Beitritts-Schnappschuss, Befehle, Bestätigungen, Deltas, Ereignisse. (1) unzuverlässig, nur das Neueste zählt: Körper und Fahrzeuge. (2) unzuverlässig: Wirtschafts-Abbild (das nächste kommt in einer halben Sekunde).
- **Handschlag:** Protokollversion, Spielversion und ein Hash von `data/balance.json`. Weicht etwas ab, wird der Beitritt mit Klartext abgelehnt.
- **Sicherheit:** Es wird nie mit Objekt-Dekodierung gelesen (`allow_object_decoding` bleibt aus, kein `get_var(true)`, kein `str_to_var`), genau wie beim Spielstand. Nachrichten haben eine Größengrenze; jede Nachricht läuft durch dieselbe tolerante Prüfung wie ein geladener Spielstand (`from_dict`, `sanitize`). Schutz vor Schummeln unter Freunden ist kein Ziel, Schutz vor Absturz und Code-Ausführung schon.

### 4.2 Was repliziert wird

| Daten | Richtung | Form | Takt | Zuverlässig |
|---|---|---|---|---|
| **Befehle** (Kauf, Schlag, Bestechen, Beilegen, Übertakten, Fahrzeug, Bauen, Planieren, Stamm abgeben …) | Client → Host | Typ-Byte, laufende Nummer, wenige Zahlen/IDs | bei Eingabe | ja |
| **Bestätigung** | Host → Absender | laufende Nummer, ok/Grund | je Befehl | ja |
| **Wirtschafts-Abbild** (Kapital, gefällt, Bestände, Timer, Finale, Takt) | Host → alle | alle Zahlen des Konzern-Topfs ohne Listen, binär | 2 Hz | nein |
| **Struktur-Änderungen** (Upgrade gekauft, Weiche gewählt, Fahrzeug gekauft, Wahrzeichen) | Host → alle | als Ereignis mit ID | bei Änderung | ja |
| **Welt-Deltas** (Abschnitt 4.3) | Host → alle | Chunk/Zelle plus IDs | bei Änderung, gebündelt je Takt | ja |
| **Körper** (Position, Blick, Zustand) | Client → Host → andere | 20 Bytes | 15 Hz (in Ruhe 2 Hz) | nein |
| **Fahrzeuge** | wie Körper des Fahrers; abgestellte nur bei Änderung | Position, Lage, Tempo | 15 Hz bzw. Ereignis | nein / ja |
| **Ereignisse** (R9) | Host → alle | Typ, Takt, Nutzlast | bei Auftreten | ja |
| **Beitritts-Schnappschuss** | Host → neuer Client | `GameState.to_dict()` als JSON, komprimiert | einmal | ja, in Stücken |

Zwischen zwei Abbildern rechnet die Spiegel-Partie mit derselben `Simulation.tick()` weiter, damit die Zahlen im HUD flüssig hochlaufen. Das ist reine Kosmetik: Das nächste Abbild überschreibt alles. Der Client erzeugt dabei keine Ereignisse und zieht keinen Zufall.

**Eigene Schläge fühlen sich sofort an:** Schwung, Späne, Ton und Kamera-Wackler spielt der Client ohne zu warten. Der Baum kippt, sobald der Host bestätigt (im LAN wenige Millisekunden, über Relay typisch unter 100 ms; die Fäll-Animation beginnt ohnehin mit einem Knacken). Lehnt der Host ab (Baum stand schon nicht mehr), entfällt nur das Kippen.

### 4.3 Bäume und Welt

**Automatische Rodung:** kein Netzverkehr. Jeder Client rechnet aus `gefällt` (im Abbild) und dem Seed, welche Bäume stehen; die Fall-Welle im Shader läuft lokal. Das gilt auch für die kompakte Welt, solange Regel R6 hält (Rang-Schwelle je Gebiet, Nachwachsen als Zähler bzw. Zeitstempel je Gebiet).

**Von Hand gefällte Bäume:** Baum-ID = Zellenschlüssel `(gx, gz)`. Zwei Darstellungen, je nach Zweck:

- **Laufend (Delta):** Liste der in diesem Takt gefällten Bäume als Chunkschlüssel plus Index im Chunk (1 Byte bei 16 × 16 Zellen) plus Spieler-Nummer. Ein Schlag mit Kette (bis 20 Bäume) sind rund 30 Bytes. Schneisen als `(Mitte, Radius, Rang, Anzahl)` wie heute, 20 Bytes.
- **Im Schnappschuss und Spielstand:** je berührtem Chunk ein **Bitset** mit 256 Bit (32 Bytes): Bit gesetzt = von Hand gefällt. Chunks ohne Abweichung fehlen. Bei einer kompakten Welt von etwa 4 km² (rund 1.100 Chunks, 280.000 Bäume) sind das im schlimmsten Fall 35 kB, praktisch wenige kB, weil die Front die meisten Handbäume überholt. Das ersetzt die heutige Kappung auf 2.000 gespeicherte Bäume.
- Jeder Chunk führt eine **Revisionsnummer**. Der Zustands-Hash eines Chunks ist damit billig zu prüfen, und bei einem erkannten Unterschied schickt der Host nur diesen Chunk neu.

**Baumklassen und Holzwert (FREIE_WELT 0d.3):** Klasse und Festmeter kommen aus dem Hash von `(Seed, Zelle)` und brauchen keinen Netzverkehr. Braucht ein Urwaldriese mehrere Schläge mehrerer Spieler, wird die Kerbe je Baum statt je Spieler geführt (kleine Tabelle „angefangene Bäume“, höchstens 64 Einträge, als Delta).

**Liegende Stämme (HOLZWIRTSCHAFT 1.2):** höchstens 200, je Stamm ID und Position; entstehen und verschwinden als Delta. „Aufnehmen im Vorbeigehen“ entscheidet der Host anhand der gemeldeten Körperposition; bei zwei Spielern am selben Stamm gewinnt der, dessen Meldung zuerst ankommt.

**Planieren, Stümpfe, Steine:** Höhen-Deltas je Geländezelle, gerastert (z. B. Zentimeter als 16-bit-Zahl), chunkweise gebündelt; im Spielstand nur bearbeitete Zellen (so sieht es HOLZWIRTSCHAFT 15.1 schon vor).

**Fundamente, Bauteile, Werk:** Zelle `[x, y, Ebene, Typ, Drehung, Stufe]`, also der Eintrag, der ohnehin im Spielstand steht. Setzen und Abreißen sind Befehle; der Host antwortet mit dem Delta und dem neuen Ergebnis des Fluss-Lösers (oder jeder Client löst selbst: der Löser ist deterministisch, rechnet mit kleinen Zahlen und braucht unter 1 ms; das Ergebnis `u` kommt zur Sicherheit trotzdem im Abbild). Die Lose auf den Bändern sind zustandslose Darstellung (`factory_visual.gd`) und werden nie übertragen. Bau-Vorschauen (Ghosts) anderer Spieler: optional als Teil der Körpermeldung (Typ, Zelle, Drehung, 6 Bytes).

### 4.4 Spieler und Fahrzeuge

- **Der Client bestimmt seinen eigenen Körper** (Position, Blick, Sprung, Fahrzeugbewegung) mit `PlayerMotion`/`VehicleMotion` wie heute und meldet ihn. Der Host prüft nur grob (Höchsttempo des Fahrzeugs plus Toleranz, Teleport nur per Befehl). Für ein Koop-Spiel ohne Kollision zwischen Spielern ist das die richtige Wahl: keine Eingabeverzögerung, keine Korrekturen, kein Vorhersage- und Rückspul-Code.
- **Darstellung der anderen:** Zwischenspeicher der letzten Meldungen, Anzeige etwa 100 ms in der Vergangenheit, linear interpoliert (Winkel über den kürzeren Weg); bei fehlenden Paketen höchstens 250 ms weiterführen, dann anhalten. Avatare nutzen die Figuren und Animationen der Crews. Sehr schnelle Flieger werden über die gemeldete Geschwindigkeit geglättet.
- **Meldung (20 Bytes):** Position als drei 32-bit-Zahlen in Weltmetern (in der kompakten Welt genügt das auf Millimeter; in einer kontinentgroßen Welt zusätzlich die Ursprungszelle als zwei 16-bit-Zahlen), Gier und Nick als je 16 bit, ein Zustandsbyte (am Boden, sprintet, schwimmt, Fallschirm, schlägt), ein Fahrzeugbyte, zwei Bytes Takt.
- **Sitzplatz:** Ein- und Aussteigen sind Befehle; der Host vergibt das Fahrzeug. Solange jeder Spieler eigene Instanzen bekommt (R3), gibt es keine Konkurrenz. Mitfahren (Beifahrer im Pick-up) ist eine spätere Zugabe, im Datenmodell aber vorgesehen (Liste von Sitzen).
- **Werkzeuge der Fahrzeuge** (Schild des Bulldozers, Greifarm): der Befehl trägt Fahrzeug und Zielbaum bzw. Zielpunkt; der Host rechnet Kette oder Schneise.
- **Gleitender Ursprung:** je Client eigen. Netz und Zustand kennen nur Weltkoordinaten (R7).

### 4.5 Crews, Lkw, Tiere, Statisten

Crews **folgen** der Simulation und steuern sie nicht (FREIE_WELT 5.2). Sie werden deshalb nicht übertragen, sondern auf jedem Client aus denselben Eingaben berechnet: Bestand und Raten (Abbild), Rodungsradius (aus `gefällt`), Widerstand (Abbild), Seed, Waldzustand (Deltas) und Bezugspunkte.

- **Bezugspunkte:** Empfehlung „alle Spielerpositionen, grob gerastert“ statt „meine Position“. Dann sieht ein Spieler, der zu einem Kollegen fliegt, dort dieselben Trupps am selben Baum. Die Obergrenzen je Art (Animationsbudget) gelten für die Summe; jeder Client zeichnet nur, was bei ihm in Sichtweite liegt.
- **Einzelheiten dürfen abweichen:** Animationsphase, genaue Fußposition, Reihenfolge innerhalb eines Trupps. Gleich sein müssen Ort der Einsatzstelle, Art und ungefähre Zahl, und dass eine Figur an einem Baum steht, der tatsächlich als Nächster fällt (das ergibt sich aus dem gemeinsamen Rang).
- **Helden-Fälle, Späne, fliehende Tiere, Füllmeldungen des Tickers:** rein lokal.
- **Umweltprüfer:** eine Welt-Figur mit Ort im Zustand. Der Host stellt ihn bei einem Spieler auf (reihum); jeder darf bestechen, der Bonus gilt für den Konzern. Aus der Luft bleibt es die Funk-Karte für alle.
- **Widerstände:** Karte bei allen; wer zuerst beilegt, zahlt vom gemeinsamen Konto.

### 4.6 Incremental-Takt, Offline-Fortschritt und Finale im Koop

- **Takt:** Nur der Host führt die 10-Hz-Simulation. Seine Uhr ist die Spielzeit. Der Zeitraffer des Debug-Menüs wirkt beim Host auf alle; Clients haben keinen.
- **Keine Pause:** Menüs, Skill-Tree und Dialoge halten nichts an (heute schon so). Der Quartalsbericht öffnet sich bei jedem Spieler nach dessen eigener Regel (zu Fuß, untätig) und blockiert niemanden.
- **Offline-Fortschritt:** bleibt eine Eigenschaft des **Spielstands des Hosts**. Er wird berechnet, wenn der Host die Partie lädt (2 h / 50 %, wie heute), und der Dialog „Während du weg warst“ erscheint nur beim Host. Ein Client, der später beitritt, löst nichts aus; er sieht den aktuellen Stand. Wer als Gast mitgespielt hat und geht, bekommt nichts gutgeschrieben, weil es kein eigenes Konto gibt. Solange der Host nicht spielt, läuft die Welt nicht (kein dedizierter Server).
- **Lange Unterbrechung beim Host** (Ruhezustand, angehaltener Prozess): `GameSession.advance` rechnet den Überhang wie heute über die Offline-Regel ab. Die Clients bekommen danach ein Abbild; ihre Verbindung ist bis dahin meist ohnehin abgelaufen (Zeitüberschreitung 10 bis 15 s, dann Dialog „Verbindung verloren“ mit „Erneut beitreten“).
- **Klicken mit mehreren Händen:** Der Werkzeug-Anteil eines Schlags (`trees_per_click`) zählt je Spieler voll. Der Raten-Anteil (`click_rate_pct` × Bäume/s) würde mit vier Spielern das Klick-Einkommen vervierfachen (heute 10 bis 13 % Zusatz, dann rund 50 %). Vorschlag: neuer Abschnitt `coop` in `balance.json` mit einem Faktor je Spielerzahl für den Raten-Anteil (Startwerte 1,0 / 0,7 / 0,55 / 0,45, also zusammen etwa ×1,4 bis ×1,8 statt ×2 bis ×4). Der Simulator bekommt die Profile „koop2“ und „koop4“; Asserts: Gesamtzeit nicht unter 1,5 h, alle Pacing-Ziele bleiben erfüllt. Die Handphase der Holzwirtschaft (Stämme tragen) wird durch mehr Hände schneller; das ist gewollt und wird über dieselben Profile geprüft.
- **Umweltprüfer-Intervall und Widerstandskosten** bleiben unabhängig von der Spielerzahl (ein Konzern).
- **Nanobot-Finale:** läuft weiter nur live, also solange der Host da ist. Übertakten ist ein Befehl; die Wärmelast ist Konzernzustand, mehrere Spieler heizen gemeinsam (das Risiko der Notabschaltung steigt entsprechend; Wärme je Klick über denselben `coop`-Faktor dämpfen). Der letzte Baum fällt vor den Augen aller Verbundenen; die Endsequenz startet der Host als Ereignis.
- **Autosave:** alle 30 s beim Host, zusätzlich wenn ein Spieler beitritt oder geht.

### 4.7 Bandbreite (Überschlag, 4 Spieler, Host mit 3 Clients)

Annahme: rund 30 Bytes Paketkopf (ENet, UDP, IP) je Nachricht, Körpermeldungen der anderen werden beim Host zu einem Paket je Empfänger gebündelt.

| Strom | Rechnung | je Client (ab Host) | Host gesamt (3 Clients) |
|---|---|---|---|
| Körper der anderen | 3 × 20 B + 30 B Kopf, 15 Hz | 1,35 kB/s | 4,1 kB/s |
| Wirtschafts-Abbild | etwa 60 Zahlen, binär rund 500 B + Kopf, 2 Hz | 1,1 kB/s | 3,2 kB/s |
| Welt-Deltas (Handphase, alle schlagen) | 4 Spieler × 8 Schläge/s × rund 6 B, gebündelt je Takt, 10 Pakete/s | 0,5 kB/s | 1,5 kB/s |
| Bauen, Planieren, Ereignisse | einzelne Pakete, selten | < 0,2 kB/s | < 0,6 kB/s |
| **Summe abwärts** | | **rund 3 kB/s** | **rund 9 bis 10 kB/s** |
| Client aufwärts | Körper 50 B × 15 Hz + Befehle | rund 1 kB/s | – |

Das sind unter 100 kbit/s Upload beim Host. Der Beitritts-Schnappschuss (Spielstand-JSON mit Werk, Bitsets, Gelände-Deltas, Bauten) liegt geschätzt bei 50 bis 300 kB roh, komprimiert bei einem Viertel davon, und wird in Stücken von etwa 16 kB über den zuverlässigen Kanal geschickt: wenige Sekunden. Wichtig für die Zukunft: Nichts in dieser Tabelle wächst mit der Produktionsrate. Diese Eigenschaft („keine Arbeit skaliert mit der Produktionsrate“, FREIE_WELT 0b.3) gilt auch für das Netz.

### 4.8 Abweichungen erkennen (Desync)

- `GameState.digest()`: SHA-256 über eine kanonische Serialisierung der Töpfe „Konzern/Welt“ und „Spieler“ (sortierte Schlüssel). **Diskrete Teile** (IDs, Zähler, Bitsets, Werkszellen, gerasterte Höhen) gehen exakt ein; **Gleitkommawerte** der Wirtschaft kommen vom Host und werden auf dem Client nach dem Abbild bitgleich übernommen, gehen also ebenfalls exakt ein. Körperpositionen sind ausgenommen.
- Der Host schickt alle 5 s `(Takt, Digest)` und je berührtem Chunk die Revisionsnummer. Der Client vergleicht direkt nach dem Anwenden des zugehörigen Abbilds. Bei Abweichung: Log-Eintrag mit beiden Teil-Hashes (Wirtschaft, Wald, Gelände, Werk, Spieler), dann fordert der Client den betroffenen Teil neu an. Im Debug-Build zusätzlich eine sichtbare Warnung, in Tests ein Fehlschlag.

---

## 5. Meilenstein „Koop“ (nach M6, vor M7 – das Release enthält den Koop-Modus)

Voraussetzung: Die Regeln aus Abschnitt 2 gelten seit dem Vorbereitungsteil und die Liste in Abschnitt 3 ist abgearbeitet. Dann ist dieser Meilenstein reine Netzarbeit. Aufwand: **6 Teile, 6 bis 8 Sessions.** Ohne die Vorarbeit kämen 5 bis 8 Sessions Umbau dazu.

### Teil 1 – Netz-Kern ohne Netz

- `src/core/net_codec.gd` (Nachrichten binär lesen/schreiben, Größengrenzen, tolerante Prüfung), `src/core/net_host.gd` und `src/core/net_client.gd` (Zustandsautomaten: Handschlag, Schnappschuss in Stücken, Befehle mit Bestätigung, Abbilder, Deltas, Ereignisse, Digest), alles `RefCounted` über eine Transport-Schnittstelle „Bytes senden/empfangen“.
- Schleifen-Transport im Speicher mit einstellbarer Verzögerung, Verlust und Umordnung.
- Spiegel-Modus der `GameSession`.
- **Abnahme:** GUT-Tests ohne Sockets: Host plus drei Spiegel, 10.000 zufällige Befehle (fester Seed) bei 150 ms Verzögerung und 5 % Verlust auf den unzuverlässigen Kanälen; danach sind alle Digests gleich. Beitritt mitten im Lauf ergibt denselben Digest. Kaputte und übergroße Nachrichten führen zu sauberer Ablehnung, nie zu einem Fehler im Log. Rauschtest (zufällige Bytes) über den Codec.

### Teil 2 – Transport, Lobby, Beitritt

- `src/net/net_bridge.gd` (einziger Node mit RPCs, `ENetMultiplayerPeer`), Startargumente `--mp-host`, `--mp-port=`, `--mp-join=`, `--mp-bot=`.
- Menü „Partie öffnen“ / „Beitreten“ (Adresse, Port, Name), UPnP-Versuch mit ehrlicher Meldung, Versions- und Balance-Hash-Prüfung, Spielerliste, Trennen, „Verbindung verloren“.
- **Abnahme:** neuer Schritt in `scripts/verify.sh` (**„6c Koop-Probe“**): zwei headless Instanzen auf `127.0.0.1`, eine als Host und eine als Client, beide mit Bot-Skript (laufen, schlagen, kaufen) für 60 s Spielzeit im Zeitraffer; beide schreiben bei festgelegten Takten ihren Digest in eine Datei, das Skript vergleicht. Fehlschlag bei Abweichung, bei Zeitüberschreitung oder bei `ERROR:` im Log. Im Schnellmodus eine Runde mit zwei Instanzen, mit `VERIFY_FULL=1` zusätzlich vier Instanzen und ein Beitritt nach 30 s. Der Schritt läuft auch in der CI (kein Bildschirm nötig).

### Teil 3 – Mitspieler sichtbar

- Avatare (Figur, Werkzeug in der Hand, Namensschild), Fahrzeuge der anderen mit Interpolation, Ein-/Aussteigen, Schlag-Animation und Fäll-Effekte für fremde Schläge, Markierungen der Kollegen in der Kompass-Leiste, 3D-Ton für fremde Werkzeuge.
- **Abnahme:** Screenshot-Posen „koop_zwei_am_baum“ und „koop_heli_vorbeiflug“ (zweite Instanz als Bot, DE 1280 × 720); Test der Interpolation (reine Logik: Pufferzeit, Winkel über den kurzen Weg, Verhalten bei Paketverlust); Bildzeit im Ego-Benchmark mit drei Bot-Avataren höchstens 5 % schlechter als ohne.

### Teil 4 – Die Welt gemeinsam verändern

- Fällen, Ketten, Schneisen, mehrschlägige Bäume, liegende Stämme und Händler, Planieren, Fundamente, Bauteile, Werk (Setzen, Abreißen, Bänder, Rezepte, Musterwerk), Bau-Vorschau der Kollegen, Crews mit gemeinsamen Bezugspunkten.
- **Abnahme:** Tests für Gleichzeitigkeit (zwei Spieler schlagen denselben Baum, heben denselben Stamm, setzen auf dieselbe Zelle, kaufen mit dem letzten Geld dasselbe: genau einer gewinnt, kein doppelter Ertrag, Summe `gefällt` exakt); Chunk-Bitsets und Revisionen im Rundlauf; Koop-Probe aus Teil 2 um Bauen und Planieren erweitert, Digests gleich.

### Teil 5 – Koop-Regeln und Balancing

- Abschnitt `coop` in `balance.json` samt Validator, Simulator-Profile „koop2“ und „koop4“, Ereignisse (Umweltprüfer reihum, Widerstand), Finale mit mehreren Heizern, Offline-Regel beim Host, Autosave bei Beitritt/Abgang, Endstatistik mit Spielerzeilen, optional „Zeichnungsberechtigung“, neutrale Texte (DE; EN neu geschrieben).
- **Abnahme:** alle bisherigen Simulator-Asserts grün; neue Asserts für die Koop-Profile (Gesamtzeit nicht unter 1,5 h, P10-Fortschritt im Fenster, nie länger als 3 min ohne Kauf); Spielstand mit vier Spielern im Rundlauf und Migration eines Einzelspieler-Stands; Ton-Regeln geprüft (Zielscheibe bleibt der Konzern, keine Witze über Mitspieler).

### Teil 6 – Robustheit, Internet, Abnahme

- Trennen und Wiederbeitreten mitten in Aktionen, Host beendet, Zeitüberschreitungen, künstlich schlechte Leitung (200 ms, 5 % Verlust, Sprünge) im Debug-Menü, Steam-Relay als zweiter Peer (wenn App-ID vorhanden; sonst Entscheidung WebRTC oder nur Direktverbindung dokumentieren), Hinweise im Beitreten-Dialog, Eintrag in `docs/CREDITS.md` für neue Abhängigkeiten.
- **Abnahme:** Dauerlauf 30 min mit vier headless Instanzen ohne Abweichung und ohne wachsenden Speicher; gemessene Bandbreite in `docs/MULTIPLAYER.md` nachgetragen (Ziel: Host unter 20 kB/s aufwärts bei vier Spielern); **Playtest mit dem User und mindestens einem Freund über das Internet**: 30 min ab Neustart, dazu Checkpoint P5 mit Werk, mit Fragenliste (Verzögerung beim Schlagen, Ruckeln der Kollegen, Beitritt, Verständlichkeit des gemeinsamen Kontos).

**Risiken des Meilensteins**

| Risiko | Gegenmaßnahme |
|---|---|
| Regeln aus Abschnitt 2 wurden in späteren Meilensteinen aufgeweicht | Quelltext-Tests aus R1/R2 laufen ab dem Vorbereitungsteil in `verify.sh`; Review-Punkt in jeder PR-Checkliste |
| Kompakte Welt gibt „Rodung als Funktion“ auf (jeder Baum einzeln simuliert) | R6 ist als harte Bedingung formuliert; falls doch nötig, Bitset je Chunk plus Revision (4.3) trägt auch das, kostet dann aber Bandbreite proportional zur Rodung in Sichtweite |
| GodotSteam/WebRTC passen nicht zu 4.7.2 | ENet bleibt vollwertig; Release notfalls mit Direktverbindung und Anleitung |
| Zwei Instanzen in der CI sind langsam oder wackelig | fester Port aus freiem Bereich mit Wiederholung, Zeitraffer, harter Timeout, Schleifen-Tests aus Teil 1 tragen die Hauptlast |
| Gleitkomma-Unterschiede zwischen Windows und Linux | kein Lockstep; Abbild überschreibt; Digest wird nach dem Abbild gebildet |
| Koop macht das Spiel zu kurz | `coop`-Faktoren, Simulator-Profile, Assert auf Mindestdauer |
| Umfang: Bauen im Koop zieht sich | Teil 4 zuerst Fällen und Stämme abnehmen, dann Bauen; Bau-Vorschau der Kollegen ist streichbar |

## 5a. Basis & Welten (Stand nach Paket B15, M6.2)

Die Basis-Umstellung erfüllt die Regeln R1–R10 durch ihre Struktur; der eigentliche Koop-Umbau bleibt **M6.5**. Koop ist weiter ausgeblendet.

**Ort je Spieler.** `PlayerState.loc` ist `base` oder `world:<id>`. Position und Blick (`x`, `z`, `yaw`) gelten am aktuellen Ort; beim Ortswechsel merkt sich der Spieler die Lage am alten Ort (`base_pos`, `world_pos`, nicht im Zustands-Hash). Neue Spieler und jedes Laden beginnen in der Basis. Ein Spieler in der Basis und einer in der Welt sind erlaubt; beide Welten laufen im Host, der Digest ist gleich (Zwei-Orte-Test).

**Neue Befehle** (alle laufen durch `GameSession.apply`, der Host simuliert, Clients senden nur die Absicht):

| Befehl | Argumente | Wirkung und Prüfung |
|---|---|---|
| `body` | `x`, `z`, `yaw`, optional Fahrzeug-Lage, `run` | Körpermeldung am aktuellen Ort (Basis oder Welt); Höchsttempo wird vom Kern begrenzt. |
| `travel` | `dest` (`base` oder Welt-ID) | In der Basis nur im Teleporter-Feld, aus der Welt von überall; nicht im Sprung, Fall oder fahrenden Fahrzeug. Getragene Stämme gehen als Lieferung in die Röhre. Ereignis `travelled`. |
| `room_unlock` | `room` | Raum der Basis freischalten (Preis, Voraussetzung aus `base.rooms`). |
| `base_stage_up` | – | nächste Ausbaustufe der Optik kaufen. |
| `base_bulb` | – | Upgrade „Leuchtmittel tauschen“ (Shop-Artikel `bulb`, 50 $): ruhiges, wärmeres Licht in allen Räumen. Einmalig, Grund `already_owned`/`too_expensive`. Besitz im Spielstand `base.bulb` (nur geschrieben, wenn gekauft, kein Versionssprung); auch über `shop_buy` mit `item` = `bulb` erreichbar. |
| `casino_bet_roulette` | `k0`/`a0`/`s0` ... `k4`/`a4`/`s4` (Art, Zahl, Einsatz je Wette, höchstens 5) | Roulette-Dreh im Raum `casino`: Zahl aus dem Kasino-Zufall (`company.casino`), Einsatz und Gewinn sofort ins Kapital. Nur in der Basis, im offenen Kasino-Raum, Einsatz je Wette zwischen `min_bet` und Höchsteinsatz (Anteil des Kapitals), Summe vom Kapital gedeckt. Ereignis `factory` mit `what` = Befehl. |
| `casino_bj_deal` | `stake` | Blackjack-Hand geben (Einsatz sofort gebucht); nur ohne laufende Hand. Ein Blackjack wird sofort abgerechnet. |
| `casino_bj_hit`, `casino_bj_stand`, `casino_bj_double` | – | Züge der laufenden Hand: Karte, Halten (Geber zieht bis 17, steht auf allen 17ern), Verdoppeln (nur auf zwei Karten, Einsatz wird nachgelegt, genau eine Karte). Die Hand liegt im Spielstand, ein zweiter Client sieht sie. Offline, Simulator und Bot spielen nie. |
| `tube_upgrade` | – | nächste Stufe „Röhren-Durchsatz I–V“ kaufen (Preis `tube.rate_cost`, hebt Durchsatz und Puffer; Stufe in `base.tube.rate_level`). Ereignis `factory` mit `what` = `tube_upgrade`. Grund bei Ablehnung: `no_tube`, `max_level`, `too_expensive`. |
| `station_place` | `station`, `cx`, `cz`, `rot` | Hand-Station kaufen und auf ein Feld in einem offenen Raum stellen. |
| `hand_work` | `station`, `grade` (0 normal, 1 perfekt), optional `recipe` | ein Arbeitsgang; der Kern prüft die Mindestdauer (`min_s`), Eingang und Trage. Das Minigame ist reine Darstellung, nur der Güte-Wert kommt an. |
| `station_upgrade` | `station` | Station zur Maschine umrüsten (Werk-Teil an derselben Stelle). |
| `intake_place` | `x`, `z` | weitere Annahmestelle in der Welt setzen (gerodeter Boden, Anzahl per Knoten). |
| `intake_hand_in` | `id` | Trage an der Annahme abgeben: Stämme gehen in die Röhre. |
| `intake_sell` | `id` | Trage an der Annahme roh verkaufen. |
| `world_reset` | `world` | Konzession erneuern; nur in der Basis, ab `reset_min_share` (0,12), nur wenn niemand in dieser Welt ist. |
| `world_rehire` | `world` | Besetzung der letzten Konzession wieder einstellen, solange das Budget reicht. |
| `tool_equip` | `tool` (Werkzeug-ID) | gekauftes Werkzeug aktiv schalten (Werkzeug-Rad, Inventar); lehnt unbekannte oder nicht gekaufte Werkzeuge ab (`not_owned`). Besitz (`company.owned_tools`) und aktives Werkzeug (`company.tool_level`) gehören dem **Konzern**, nicht dem Spieler (Entscheidung 2026-12-06, siehe Änderungslog): im Koop wechselt das Werkzeug für alle, bis ein Spieler-Block (`PlayerState`) die Klickformel pro Spieler führt (Kandidat M6.5). `shop_buy` auf ein Werkzeug fügt es der Menge hinzu und macht es aktiv. |
| `fell` | `gx`, `gz`, `dir` (Grad), `outcome` (`clean`/`rough`/`snap`), `quality` (0..1), `secs`, optional `quick` | Hand-Fällen als Minigame (`HandFellGame`, Entscheidung 2026-12-06): Ergebnis des Spiels als **ein** Befehl; der Core (`HandFellCommand`, `HandFellRules`) prüft Baum und Reichweite, streut die Richtung bei Pfusch (deterministisch aus Zelle und Güte), bewertet sie (Annahme-Bonus, Stamm hängt, Fall auf den Spieler = Ausdauer-Abzug) und führt einen Schlag mit mehreren Hiebe-Äquivalenten aus (`hits`, mindestens so viele, dass der Zielbaum fällt). Güte und Dauer sind geklemmt, zu kurz gemeldete Spiele zählen anteilig. `quick` (Schnellfällen) braucht die Lizenz `quick_saw` (Effekt `quick_fell`). Das Minigame selbst läuft nur beim Spieler; ein Server prüft nur das Ergebnis. Für einen strengen Server wäre eine Klammer `fell_start`/`fell` mit Tick-Abstand der nächste Schritt (Kandidat M6.5). Das Ergebnis trägt `fell` (`dir`, `tag`, `outcome`, `hits`, `mult`, `hung`), Ereignisse wie bei `strike` (`CLICKED`, `FELLED`). Mit der Lizenz `domino_1` bis `domino_3` (Spieler-Ausrüstung) kann ein sauberer Fall Nachbarn in Fallrichtung mitreißen (`DominoFall`, Würfe deterministisch aus Wald-Seed, Baum, `strikes` des Spielers und Kettentiefe); `cells` und `deltas` enthalten sie, `domino` zählt sie. |

**Regeln im Koop-Umbau (M6.5), schon jetzt festgelegt:**
1. Der Reset braucht „alle in der Basis“; der Host lehnt `world_reset` ab, solange irgendein `loc` auf der Welt steht (`PLAYER_IN_WORLD`).
2. Clients brauchen zwei Szenen (Basis und Welt) und laden je nach eigenem `loc`; der Host hält beide Zustände.
3. Beitreten startet immer in der Basis.
4. Das Werk gehört zur Basis, nicht zur Welt; Bau-Rechte gelten je Raum.
5. Weltdeltas (Bäume, Annahmen) hängen am Lauf der Welt (`WorldRun`), nicht am Spieler.
6. Die Einführung (`BaseTutorial`) ist reine Ableitung aus dem Spielstand und braucht keine Netz-Nachricht.

---

## 6. Änderungen an `docs/PLAN.md` (Textvorschlag, noch **nicht** eingetragen)

### 6.1 Abschnitt 2.6, Zeile „Bewusst weggelassen“

Alt: „Mehrere Währungen, tiefe Skill-Bäume, Multiplayer.“
Neu: „Mehrere Währungen, tiefe Skill-Bäume, PvP und getrennte Konten. **Koop für 2 bis 4 Spieler** kommt als eigener Meilenstein vor dem Release (Konzept: `docs/MULTIPLAYER.md`).“

### 6.2 Abschnitt 3.2 „Schichten“, neuer Absatz

> **Koop-Tauglichkeit (verbindlich ab sofort, Details und Begründung in `docs/MULTIPLAYER.md` Abschnitt 2):**
> 1. `src/core/` bleibt node-frei, liest keine Uhr und keine Autoloads und ist bei gleichem Build deterministisch (Quelltext-Test).
> 2. Jede Spieleraktion ist ein JSON-tauglicher Befehl und läuft über `GameSession.apply()` bzw. `GameManager.submit()`. `src/world/` und `src/ui/` lesen den Zustand, schreiben ihn aber nie direkt.
> 3. Es gibt eine Menge von Spielern (`GameState.players`, Schlüssel = Spieler-ID), nie „den Spieler“. Fahrzeuge sind Instanzen mit ID.
> 4. Jedes neue Feld gehört in genau einen Topf: Konzern/Welt (geteilt, im Spielstand), Spieler (im Spielstand unter seiner ID) oder Client (nur Einstellung/Darstellung).
> 5. Spielrelevanter Zufall nur aus einem RNG, dessen Zustand im Spielstand steht, oder aus einem Hash von Seed und stabiler ID.
> 6. Dauerhafte Welt-Änderungen (fällen, planieren, bauen) sind Core-Operationen mit kompaktem Delta, chunk- bzw. zellenweise adressiert und mit Obergrenze. Die automatische Rodung bleibt eine reine Funktion weniger Zahlen. Der Spielstand gibt die Welt verlustfrei wieder.
> 7. Befehle, Deltas und Zustand verwenden stabile IDs und Weltkoordinaten; der gleitende Ursprung ist Sache des Clients.
> 8. `GameState` führt einen ganzzahligen 10-Hz-Takt; Spiellogik hängt nie an Bildrate oder Szenen-Pause.
> 9. Der Core meldet Geschehenes als Ereignisliste; HUD, Ton, Ticker und Telemetrie reagieren nur darauf.
> 10. Der Beitritts-Schnappschuss ist der Spielstand; es gibt nur einen Serialisierer.

### 6.3 Abschnitt 5, neue Einträge

> ### M5.6 – Koop-Fundament (1 Session, vor Holzwirtschaft und vor dem Umbau zur kompakten Welt)
> Befehls-Schicht (`GameSession.apply`, `GameManager.submit`) für alle vorhandenen Aktionen; `PlayerState` und `players` im Spielstand samt Migration (zusammen mit den Spielstand-Slots); Fahrzeug-Instanzen; RNG-Zustand und `sim_tick` im Spielstand; Ereignisliste; `GameState.digest()`; Quelltext-Tests für die Regeln 1 und 2. Kein Netzcode, keine sichtbare Änderung.
> **Abnahme:** `verify.sh` grün, Wiederholungstest (Befehlsfolge zweimal, gleicher Digest), Test mit zwei Spielern im selben Zustand, alle Checkpoints neu erzeugt, Liste aus `docs/MULTIPLAYER.md` Abschnitt 3 Punkte 1, 2, 6, 10–14 erledigt.
>
> ### M6.5 – Koop (6–8 Sessions, nach M6, vor M7; Konzept: `docs/MULTIPLAYER.md`)
> 1. Netz-Kern ohne Netz (Codec, Host/Client-Automaten, Schleifen-Transport, Spiegel-Partie)
> 2. Transport, Lobby, Beitritt (ENet, Koop-Probe mit zwei headless Instanzen in `verify.sh`)
> 3. Mitspieler sichtbar (Avatare, Fahrzeuge, Interpolation)
> 4. Die Welt gemeinsam verändern (Fällen, Stämme, Planieren, Fundamente, Werk)
> 5. Koop-Regeln und Balancing (`coop` in `balance.json`, Simulator-Profile, Offline beim Host, Finale)
> 6. Robustheit, Internet (Steam-Relay bzw. Entscheidung dazu), Abnahme
> **Abnahme:** je Teil laut `docs/MULTIPLAYER.md` Abschnitt 5; am Ende Dauerlauf mit vier Instanzen ohne Abweichung und Playtest über das Internet mit mindestens zwei Personen.

Dazu in der Summenzeile die Sessions anpassen (plus 7 bis 9) und in M7 „Tag `v*`“ um „mit Koop“ ergänzen.

### 6.4 Abschnitt 6 „Risiken“, neue Zeilen

> - **Koop erzwingt Umbau, wenn die Regeln aus 3.2 nicht eingehalten werden** → Quelltext-Tests in `verify.sh`, Punkt in jeder PR-Checkliste („neue Aktion = Befehl? neues Feld = welcher Topf? Welt-Änderung = Delta?“).
> - **Verbindungsaufbau über das Internet (NAT)** → ENet direkt als Basis; Steam-Relay, sobald es eine Steam-Seite gibt; bis dahin Portfreigabe oder VPN-Overlay, ehrlich im Dialog beschrieben.

### 6.5 Abschnitt 7 „Offene Entscheidungen für den User“, neue Punkte

> - Koop: gemeinsames Konto für alle (Empfehlung) – einverstanden?
> - Koop: Darf jeder Mitspieler kaufen und bauen, oder soll der Host das einschränken können?
> - Koop: Kommt das Spiel auf Steam? Davon hängt ab, ob Freunde ohne Portfreigabe zusammenfinden (Steam-Relay) oder ob ein anderer Weg nötig ist.
> - Koop: Eigene Fahrzeug-Instanz je Spieler (Empfehlung) oder ein Exemplar je Modell, um das man sich abspricht?

### 6.6 Änderungslog-Eintrag

> - 2026-11-29 (Konzept Koop): **Multiplayer ist nicht mehr „bewusst weggelassen“.** Ziel des Users: am Ende mit Freunden spielen (Koop, 2 bis 4 Spieler). Konzept in `docs/MULTIPLAYER.md`: ein Konzern mit gemeinsamem Konto, Host-autoritativ (Listen-Server, Godot High-Level-Multiplayer über ENet, später Steam-Relay), Spielstand nur beim Host, Zustands-Abbilder statt Lockstep, Welt als „Funktion von `gefällt` plus Deltas“. **Plan:** 2.6 (Koop statt Ausschluss), 3.2 (zehn Regeln zur Koop-Tauglichkeit, ab sofort verbindlich für alle Meilensteine), Abschnitt 5 (neu M5.6 „Koop-Fundament“, eine Session vor Holzwirtschaft und kompakter Welt; neu M6.5 „Koop“ mit sechs Teilen vor M7), Risiken und offene Entscheidungen ergänzt. **Abweichung vom bisherigen Plan und Begründung:** Der Netzcode kommt bewusst erst am Ende; vorgezogen wird nur die Vorarbeit (Befehle statt direkter Zustandsänderung, Spielermenge statt Einzelspieler, RNG-Zustand und Takt im Spielstand, Ereignisliste, Zustands-Hash), weil sie jetzt etwa eine Session kostet und nach Holzwirtschaft und Bauen geschätzt fünf bis acht. Bestandsaufnahme der heutigen Verstöße mit Aufwand: `docs/MULTIPLAYER.md` Abschnitt 3.

### 6.7 Optional: eine Zeile für `CLAUDE.md` (Technik-Konventionen)

> - Koop-Tauglichkeit: Spieleraktionen nur als Befehle über `GameSession.apply()`, nie „der Spieler“ als Singleton, Welt-Änderungen als Deltas aus `src/core/`, Zufall nur mit Zustand im Spielstand (Regeln: `docs/PLAN.md` 3.2, Begründung: `docs/MULTIPLAYER.md`).

## 7. Entscheidungen (Orchestrator, 2026-11-29, im Auftrag des Users „entscheide selber“)
- Gemeinsames Konzernkonto für alle Spieler.
- Jeder darf kaufen und bauen; der Host kann das pro Spieler einschränken (Option, Standard: alle dürfen).
- Transport zuerst ENet direkt (CI-testbar); Steam-Relay bzw. WebRTC wird vor dem Release entschieden.
- Eigene Fahrzeug-Instanz je Spieler.
- M5.6 „Koop-Fundament“ wird vor der kompakten Welt und der Holzwirtschaft umgesetzt; die PLAN-Texte aus Abschnitt 6 werden nach Abschluss des Workflows „Freie Welt“ in `docs/PLAN.md` übernommen.
