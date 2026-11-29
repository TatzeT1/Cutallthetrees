# Credits & Lizenzen

Jedes Drittanbieter-Asset wird hier eingetragen, sobald es ins Repo kommt (nur CC0/CC-BY).

## Engine & Werkzeuge
| Komponente | Lizenz | Quelle |
|---|---|---|
| Godot Engine 4.7.2 | MIT (+ Drittlizenzen der Engine) | https://godotengine.org/license |
| GUT 9.7.1 (nur Entwicklung, nicht im Build) | MIT | https://github.com/bitwes/Gut |

## Assets
| Asset | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| UI-Icons `assets/icons/*.svg` (Kapital, Bäume/s, Erlös pro Baum, Wahrzeichen, Baum, Beschaffung, Pfeile, Schloss, Umweltprüfer, Widerstand, Uhr; seit M4 auch Erfolg/Medaille, Quartalsbericht, Ticker, Nanobot, Abschlussbericht) | Projekt (selbst erstellt, M2/M4) | CC0 | dieses Repository | HUD, Shop, Ereignis-Karten, Dialog „Während du weg warst“, schwebende Zahlen, Erfolgs-Toast, Quartalsbericht, News-Ticker, Replikationssteuerung im Nanobot-Finale, Abschlussbericht |
| Prozedurale Geometrie der Ego-Welt (Werkzeug: Äxte und Motorsäge im Low-Poly-Stil der Quaternius-Pakete, `src/world/tool_models.gd`, M3 Teil C; Späne- und Staub-Partikel; Umweltprüfer, Cockpitrahmen der neun Standorte, Kronendach-Hügel der fernen Baumgruppen, Boden-Shader mit Rodungsmuster, Kronendach-Impostor, stilisiertem Amazonas-Umriss, Flüssen und Atmosphären-Saum; `src/world/`). Die prozeduralen Platzhalter-Bäume und -Stümpfe aus M2 sind seit M3 durch Paket-Modelle ersetzt. | Projekt (selbst erstellt, M2/M3) | CC0 | dieses Repository | Ego-Sicht |
| Stylized Nature MegaKit (`assets/vendor/quaternius_nature/`) | Quaternius | CC0 | https://quaternius.com | Bäume, Pflanzen, Felsen; ab M3 Nah-Bäume (`CommonTree_3/4/5`) und Unterholz (`Fern_1`, `Plant_1_Big`, `Bush_Common_Flowers`, `Flower_3_Group`) über `data/asset_map.json`, Laub per Shader in die Regenwald-Palette umgefärbt |
| Ultimate Animated Animals (`assets/vendor/quaternius_animals/`) | Quaternius | CC0 | https://quaternius.com | Tiere; ab M3 Teil C fliehende Tiere am Waldrand (`Deer`, `Fox`, `Stag` mit ihrer `Gallop`-Animation, Rollen `animal_deer`/`animal_fox`/`animal_stag` in `data/asset_map.json`) |
| Universal Animation Library (`assets/vendor/quaternius_anim_library/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Figuren und Animationen |
| Animated Mech Pack (`assets/vendor/quaternius_mechs/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Maschinen |
| Farm Buildings (`assets/vendor/quaternius_farm/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Gebäude |
| Medieval Village MegaKit (`assets/vendor/quaternius_medieval/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Gebäude, Requisiten (enthält keine Axt; M3 Teil C hat die Requisiten durchsucht, das Werkzeug ist deshalb prozedural, siehe oben) |
| Ultimate Space Kit (`assets/vendor/quaternius_space/`) | Quaternius | CC0 | https://quaternius.com | Orbitalstation, Raumfahrt; ab M3 im Cockpitrahmen der Orbitalstation (`SolarPanel_Structure`, `Roof_Antenna`, Rollen `station_solar`/`station_antenna` in `data/asset_map.json`) |
| Car Kit (`assets/vendor/kenney_car/`) | Kenney | CC0 | https://kenney.nl | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Fahrzeuge |
| Nature Kit (`assets/vendor/kenney_nature/`) | Kenney | CC0 | https://kenney.nl | Natur-Ergänzungen; ab M3 Mittel-/Fern-Bäume und Palmen (`tree_default`, `tree_oak`, `tree_plateau`, `tree_fat`, `tree_palmTall`, `tree_palmDetailedTall`), Kronen der Baumgruppen-Kacheln, Stümpfe (`stump_roundDetailed`, `stump_old`) und Stämme (`log_large`) über `data/asset_map.json`, umgefärbt |
