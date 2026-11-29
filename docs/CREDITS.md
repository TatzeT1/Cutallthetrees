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
| Prozedurale Geometrie der Ego-Welt (Werkzeuge im Quaternius-Stil: Äxte, Motorsäge, Harvester-Fällkopf mit Kranarm und Tablet mit Freigabe-App, `src/world/tool_models.gd`; Cockpitrahmen der neun Standorte im Cartoon-Stil, `src/world/cockpit_frames.gd`; Baukasten `src/world/toon_mesh.gd`; Rauchsäulen der Brandrodung und Strahlen des Orbitallasers, `src/world/machine_extras_view.gd`; Späne- und Staub-Partikel; Umweltprüfer, Kronendach-Hügel der fernen Baumgruppen, Boden-Shader mit Rodungsmuster, Kronendach-Impostor, stilisiertem Amazonas-Umriss, Flüssen, Wolken und Atmosphären-Saum; `src/world/`). Die prozeduralen Platzhalter-Bäume und -Stümpfe aus M2 sind seit M3 durch Paket-Modelle ersetzt, die Platzhalter-Cockpits aus M3 seit M5 durch neue Rahmen mit Paket-Teilen. | Projekt (selbst erstellt, M2/M3/M5) | CC0 | dieses Repository | Ego-Sicht |
| Stylized Nature MegaKit (`assets/vendor/quaternius_nature/`) | Quaternius | CC0 | https://quaternius.com | Bäume, Pflanzen, Felsen; ab M3 Nah-Bäume (`CommonTree_3/4/5`) und Unterholz (`Fern_1`, `Plant_1_Big`, `Bush_Common_Flowers`, `Flower_3_Group`) über `data/asset_map.json`, Laub per Shader in die Regenwald-Palette umgefärbt |
| Ultimate Animated Animals (`assets/vendor/quaternius_animals/`) | Quaternius | CC0 | https://quaternius.com | Tiere; ab M3 Teil C fliehende Tiere am Waldrand (`Deer`, `Fox`, `Stag` mit ihrer `Gallop`-Animation, Rollen `animal_deer`/`animal_fox`/`animal_stag` in `data/asset_map.json`) |
| Universal Animation Library (`assets/vendor/quaternius_anim_library/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Figuren und Animationen |
| Animated Mech Pack (`assets/vendor/quaternius_mechs/`) | Quaternius | CC0 | https://quaternius.com | ab M5 Teil B Riesen-Mechs der Roboterfabrik als Maschinen-Statisten (`Stan`, `Mike` mit ihrer `Punch`-Animation, Rollen `extra_mech_a/b` in `data/asset_map.json`); `George` und `Leela` ungenutzt und nicht exportiert |
| Farm Buildings (`assets/vendor/quaternius_farm/`) | Quaternius | CC0 | https://quaternius.com | ab M5 Teil B Betriebshof der Tochterfirma als Maschinen-Statisten (`Silo_House`, `BigBarn`, `WaterTower`, umgefärbt, Rollen `extra_silo_house`/`extra_barn`/`extra_water_tower`); übrige Gebäude ungenutzt und nicht exportiert |
| Medieval Village MegaKit (`assets/vendor/quaternius_medieval/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Gebäude, Requisiten (enthält keine Axt; M3 Teil C hat die Requisiten durchsucht, das Werkzeug ist deshalb prozedural, siehe oben) |
| Ultimate Space Kit (`assets/vendor/quaternius_space/`) | Quaternius | CC0 | https://quaternius.com | Cockpit der Orbitalstation (`SolarPanel_Structure`, `Roof_Antenna`, seit M5 auch `Roof_Radar`, `House_Cylinder`), Astronauten-Maskottchen in der Kapsel (`Astronaut_FinnTheFrog`, `Idle`-Animation), ab M5 Teil B Maschinen-Statisten: Drohnenschwarm (`Spaceship_RaeTheRedPanda`, `Spaceship_FinnTheFrog`) und Roboterfabrik (`Base_Large`, `GeodesicDome`); Rollen `station_*`, `cockpit_*`, `extra_*` in `data/asset_map.json` |
| Car Kit (`assets/vendor/kenney_car/`) | Kenney | CC0 | https://kenney.nl | ab M5 Teil B Maschinen-Statisten im Diorama (`truck` als Pick-up der Tagelöhner, `truck-flat` der Kettensägen-Trupps, `delivery-flat` als Holz-Lkw, `tractor-shovel` als Bulldozer, `tractor` als Harvester) und Teile der Cockpitrahmen (`box` als Frachtkiste, `cone` als Leitkegel); Farben aus der Paletten-Textur `Textures/colormap.png`; übrige Fahrzeuge ungenutzt und nicht exportiert |
| Nature Kit (`assets/vendor/kenney_nature/`) | Kenney | CC0 | https://kenney.nl | Natur-Ergänzungen; ab M3 Mittel-/Fern-Bäume und Palmen (`tree_default`, `tree_oak`, `tree_plateau`, `tree_fat`, `tree_palmTall`, `tree_palmDetailedTall`), Kronen der Baumgruppen-Kacheln, Stümpfe (`stump_roundDetailed`, `stump_old`) und Stämme (`log_large`) über `data/asset_map.json`, umgefärbt; ab M5 Teil B zusätzlich die gebogene Palme `tree_palmBend` als fünfte Baumart, Zwergpalmen `tree_palmDetailedShort` im Unterholz und Holzpolter `log_stackLarge` (Statisten und Laderaum des Frachtflugzeugs) |
| KayKit Character Animations 1.1 (`assets/vendor/kaykit_character_animations/`, nur glTF-Animationen und Mannequin-GLB) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | ab M5.5 vorgesehen: Animationen der Crews (vom User bereitgestellt) |
| KayKit Forest Nature Pack 1.0 FREE (`assets/vendor/kaykit_forest/`, nur glTF) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | ab M5.5 vorgesehen: Gelände-Requisiten (vom User bereitgestellt) |
| Blocky Characters 2.0 (`assets/vendor/kenney_blocky_characters/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Figuren (vom User bereitgestellt) |
| Mini Characters (`assets/vendor/kenney_mini_characters/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Figuren (vom User bereitgestellt) |
| Survival Kit (`assets/vendor/kenney_survival_kit/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Werkzeuge, Requisiten (vom User bereitgestellt) |
| Space Kit (`assets/vendor/kenney_space_kit/`, nur glTF) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Raumgleiter, Orbit (vom User bereitgestellt) |
| Ultimate Animated Character Pack, Auswahl von 13 Figuren (`assets/vendor/quaternius_characters/`) | Quaternius | CC0 | https://quaternius.com | ab M5.5 vorgesehen: Crews, Manager-Figuren (vom User bereitgestellt) |
| poly.pizza-Modelle (`assets/vendor/polypizza/`, Einzelnachweise in `CREDITS.txt` dort): Axe, Truck, Pickup Truck (Quaternius, CC0); Hand Saw, Chainsaw pole (CreativeTrio, CC0); Helicopter, Airplane (Poly by Google, CC-BY 3.0); Drone (NateGazzard, CC-BY 3.0); Little Drone (Nick Olson, CC-BY 3.0); Dump truck, Saw (jeremy, CC-BY 3.0); Small Airplane (Vojtěch Balák, CC-BY 3.0) | siehe links | CC0 / CC-BY 3.0 | https://poly.pizza | ab M5.5 vorgesehen: Fahrzeuge, Werkzeuge, Drohnen (vom User bereitgestellt). Ein Hubschrauber mit ungeklärter Lizenz (poly.pizza/m/EQJ2MECUbx) wurde bewusst nicht übernommen. |
| Harvester und Drohne mit Animationen (`assets/models/machines/harvester.glb`, `drone.glb`; Vorschau `docs/art/preview_machines.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/machines.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`); vorgesehen als eigene Maschinen-Modelle (Harvester mit Kran/Fällkopf, Laser-Drohne) |
| Regenwald-Bäume mit LODs, Stümpfe und Stamm (`assets/models/trees/`: `tree_emergent`, `tree_canopy_a`, `tree_canopy_b`, `tree_blossom`, `tree_palm`, `tree_young` je mit `_mid`/`_far`, `stump_fresh`, `stump_old`, `log_cut`; Vorschau `docs/art/preview_rainforest_trees.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/rainforest_trees.py`) | CC0 | dieses Repository | im Repo als Alternative abgelegt, derzeit ungenutzt und nicht exportiert (`exclude_filter`); im Spiel bleiben die Paket-Bäume |
| Bodenfahrzeuge pickup, bulldozer, logging_truck, forwarder (`assets/models/vehicles/`; Vorschau `docs/art/preview_vehicles.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/vehicles.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Fluggeräte helicopter, small_plane, cargo_jet (`assets/models/aircraft/`; Vorschau `docs/art/preview_aircraft.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/aircraft.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Raumfahrzeuge space_glider, orbital_shuttle mit Station (`assets/models/spacecraft/`; Vorschau `docs/art/preview_spacecraft.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/spacecraft.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Gebäude site_office, garage_hangar, helipad, windsock, fuel_station, log_yard, watchtower (`assets/models/buildings/`; Vorschau `docs/art/preview_buildings.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/buildings.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Ego-Werkzeuge axe_basic, axe_steel, chainsaw, tablet (`assets/models/tools/`; Vorschau `docs/art/preview_tools.png`) | Projekt (selbst erstellt, prozedural per `scripts/blender/tools_fp.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Modulare Bausets: Fundament-Set (`assets/models/build/`, Vorschau `docs/art/preview_build_kit.png`) und Holzhaus-Set (`assets/models/build/house/`, Vorschau `docs/art/preview_house_kit.png`) | Projekt (selbst erstellt, prozedural per `tools/blender/build_kit.py` und `tools/blender/house_kit.py` mit `scripts/blender/kahl_kit.py`) | CC0 | dieses Repository | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter`) |
| Texturen Grass004, Ground037, Ground111, Rock030 (`assets/textures/ambientcg/`, 1K, Color/NormalGL/Roughness) | ambientCG | CC0 | https://ambientcg.com | ab M5.5 vorgesehen: Bodentexturen (Helligkeit unter der Palette) |

## Schriften
| Schrift | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| Fredoka (Variable, `assets/fonts/Fredoka-Variable.ttf`, Lizenztext `OFL-Fredoka.txt`) | The Fredoka Project Authors | SIL Open Font License 1.1 | https://github.com/google/fonts/tree/main/ofl/fredoka | ab M5.5 vorgesehen: Cartoon-HUD |
| Baloo 2 (Variable, `assets/fonts/Baloo2-Variable.ttf`, Lizenztext `OFL-Baloo2.txt`) | The Baloo Project Authors | SIL Open Font License 1.1 | https://github.com/google/fonts/tree/main/ofl/baloo2 | ab M5.5 vorgesehen: Alternative für Zahlen/Überschriften |

## Audio
Alle Dateien nach OGG Vorbis umgewandelt, lange Aufnahmen gekürzt (`assets/audio/`); Einzelnachweise in `assets/audio/CREDITS_*.txt`. Vom User bereitgestellt.
| Datei(en) | Autor | Lizenz | Quelle |
|---|---|---|---|
| `sfx/chainsaw_druki.ogg` | druki | CC0 | https://freesound.org/people/druki/sounds/595765/ |
| `sfx/tree_fall_aabbccddee123.ogg` | aabbccddee123 | CC0 | https://freesound.org/people/aabbccddee123/sounds/469441/ |
| `sfx/helicopter_bzamecnik.ogg` (gekürzt) | bzamecnik | CC0 | https://freesound.org/people/bzamecnik/sounds/348991/ |
| `ambience/rainforest_4cairnz.ogg` (gekürzt) | 4Cairnz | CC0 | https://freesound.org/people/4Cairnz/sounds/474703/ |
| `ambience/rainforest_birds_coalcon.ogg` (gekürzt) | coalcon | CC0 | https://freesound.org/people/coalcon/sounds/636072/ |
| `ambience/forest_bird_sama66.ogg` (gekürzt) | sama66 | CC0 | https://freesound.org/people/sama66/sounds/462137/ |
| `sfx/chop_tree_fall_kheetor.ogg` | kheetor | CC0 | https://opengameart.org/content/tree-chop-fall-thud |
| `sfx/buzzsaw_springspring.ogg` | Spring Spring | CC0 | https://opengameart.org/content/buzzsaw-sound-effect |
| `sfx/heli_wuxiascrub.ogg` | WuxiaScrub | CC0 | https://opengameart.org/content/helicopter-sfx |
| `sfx/helicopter_aquinn.ogg` | aquinn | CC0 | https://opengameart.org/content/helicopter-sounds |
| `sfx/propeller_cartoon_mish7913.ogg` | Mish7913 | CC0 | https://opengameart.org/content/propeller-cartoon-loop |
| `sfx/loops_rubberduck/*.ogg` | rubberduck | CC0 | https://opengameart.org/content/30-cc0-sfx-loops |
| `ambience/birds_wind_springspring.ogg` | Spring Spring | CC0 | https://opengameart.org/content/birds-and-wind-ambient-birds-wind-and-synth |
| `music/oga_elevator_music_prosensory.ogg`, `music/oga_elevator_music2_prosensory.ogg` | Pro Sensory | CC0 | https://opengameart.org/content/elevator-music |
| `music/oga_happy_adventure_tinyworlds.ogg` | TinyWorlds | CC0 | https://opengameart.org/content/happy-adventure-loop |
| `music/oga_happy_clappy_owlishmedia.ogg` | OwlishMedia | CC0 | https://opengameart.org/content/happy-clappy-loop |
| `music/incompetech_*.ogg`: „Local Forecast – Elevator“, „Monkeys Spinning Monkeys“, „Fluffing a Duck“, „Carefree“, „Wallpaper“, „Sneaky Snitch“ | Kevin MacLeod (incompetech.com) | CC BY 4.0 (Nennung Pflicht, im Lizenz-Screen) | https://incompetech.com |
