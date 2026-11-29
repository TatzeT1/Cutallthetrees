# Credits & Lizenzen

Jedes Drittanbieter-Asset wird hier eingetragen, sobald es ins Repo kommt (nur CC0/CC-BY, Schriften OFL).

**Im Spiel:** Einstellungen (Esc) → „Lizenzen & Mitwirkende“ zeigt alle Einträge samt CC-BY-Pflichtnennungen, den OFL-Volltext der Schriften, die MIT-Lizenz der Godot Engine und die Drittkomponenten der Engine. Die Spieldaten dafür stehen in `data/credits.json` (Loader/Validator `src/core/credits.gd`); der GUT-Test `test_credits.gd` prüft, dass jede Datei unter `assets/` dort erfasst ist und jeder Urheber auch hier steht.

## Engine & Werkzeuge
| Komponente | Lizenz | Quelle |
|---|---|---|
| Godot Engine 4.7.2 | MIT (+ Drittlizenzen der Engine) | https://godotengine.org/license |
| GUT 9.7.1 (nur Entwicklung, nicht im Build) | MIT | https://github.com/bitwes/Gut |

## Assets
| Asset | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| UI-Icons `assets/icons/*.svg` (Kapital, Bäume/s, Erlös pro Baum, Wahrzeichen, Baum, Beschaffung, Pfeile, Schloss, Umweltprüfer, Widerstand, Uhr; seit M4 auch Erfolg/Medaille, Quartalsbericht, Ticker, Nanobot, Abschlussbericht; seit M5.5 Teil 5 Platzhalter-Icons der Wachstumsstrategie je Knotenart unter `assets/icons/skill/`) | Projekt (selbst erstellt, M2/M4) | CC0 | dieses Repository | HUD, Shop, Ereignis-Karten, Dialog „Während du weg warst“, schwebende Zahlen, Erfolgs-Toast, Quartalsbericht, News-Ticker, Replikationssteuerung im Nanobot-Finale, Abschlussbericht |
| Prozedurale Geometrie der Ego-Welt (Werkzeuge im Quaternius-Stil: Äxte, Motorsäge, Harvester-Fällkopf mit Kranarm und Tablet mit Freigabe-App, `src/world/tool_models.gd`; Cockpitrahmen der neun Standorte im Cartoon-Stil, `src/world/cockpit_frames.gd`; Baukasten `src/world/toon_mesh.gd`; Rauchsäulen der Brandrodung und Strahlen des Orbitallasers, `src/world/machine_extras_view.gd`; Späne- und Staub-Partikel; Umweltprüfer, Kronendach-Hügel der fernen Baumgruppen, Boden-Shader mit Rodungsmuster, Kronendach-Impostor, stilisiertem Amazonas-Umriss, Flüssen, Wolken und Atmosphären-Saum; `src/world/`). Die prozeduralen Platzhalter-Bäume und -Stümpfe aus M2 sind seit M3 durch Paket-Modelle ersetzt, die Platzhalter-Cockpits aus M3 seit M5 durch neue Rahmen mit Paket-Teilen. | Projekt (selbst erstellt, M2/M3/M5) | CC0 | dieses Repository | Ego-Sicht |
| Stylized Nature MegaKit (`assets/vendor/quaternius_nature/`) | Quaternius | CC0 | https://quaternius.com | Bäume, Pflanzen, Felsen; ab M3 Nah-Bäume (`CommonTree_3/4/5`) und Unterholz (`Fern_1`, `Plant_1_Big`, `Bush_Common_Flowers`, `Flower_3_Group`) über `data/asset_map.json`, Laub per Shader in die Regenwald-Palette umgefärbt |
| Ultimate Animated Animals (`assets/vendor/quaternius_animals/`) | Quaternius | CC0 | https://quaternius.com | Tiere; ab M3 Teil C fliehende Tiere am Waldrand (`Deer`, `Fox`, `Stag` mit ihrer `Gallop`-Animation, Rollen `animal_deer`/`animal_fox`/`animal_stag` in `data/asset_map.json`) |
| Universal Animation Library (`assets/vendor/quaternius_anim_library/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Figuren und Animationen |
| Animated Mech Pack (`assets/vendor/quaternius_mechs/`) | Quaternius | CC0 | https://quaternius.com | ab M5 Teil B Riesen-Mechs der Roboterfabrik als Maschinen-Statisten (`Stan`, `Mike` mit ihrer `Punch`-Animation, Rollen `extra_mech_a/b` in `data/asset_map.json`); `George` und `Leela` ungenutzt und nicht exportiert |
| Farm Buildings (`assets/vendor/quaternius_farm/`) | Quaternius | CC0 | https://quaternius.com | ab M5 Teil B Betriebshof der Tochterfirma als Maschinen-Statisten (`Silo_House`, `BigBarn`, `WaterTower`, umgefärbt, Rollen `extra_silo_house`/`extra_barn`/`extra_water_tower`); übrige Gebäude ungenutzt und nicht exportiert |
| Medieval Village MegaKit (`assets/vendor/quaternius_medieval/`) | Quaternius | CC0 | https://quaternius.com | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); vorgesehen für Gebäude, Requisiten (enthält keine Axt; M3 Teil C hat die Requisiten durchsucht, das Werkzeug ist deshalb prozedural, siehe oben) |
| Ultimate Space Kit (`assets/vendor/quaternius_space/`) | Quaternius | CC0 | https://quaternius.com | Cockpit der Orbitalstation (`SolarPanel_Structure`, `Roof_Antenna`, seit M5 auch `Roof_Radar`, `House_Cylinder`), Astronauten-Maskottchen in der Kapsel (`Astronaut_FinnTheFrog`, `Idle`-Animation), ab M5 Teil B Maschinen-Statisten: Drohnenschwarm (`Spaceship_RaeTheRedPanda`, `Spaceship_FinnTheFrog`) und Roboterfabrik (`Base_Large`, `GeodesicDome`); Rollen `station_*`, `cockpit_*`, `extra_*` in `data/asset_map.json` |
| Car Kit (`assets/vendor/kenney_car/`) | Kenney | CC0 | https://kenney.nl | ab M5 Teil B Maschinen-Statisten im Diorama (`truck` als Pick-up der Tagelöhner, `truck-flat` der Kettensägen-Trupps, `delivery-flat` als Holz-Lkw, `tractor-shovel` als Bulldozer, `tractor` als Harvester) und Teile der Cockpitrahmen (`box` als Frachtkiste, `cone` als Leitkegel); Farben aus der Paletten-Textur `Textures/colormap.png`; übrige Fahrzeuge ungenutzt und nicht exportiert |
| Nature Kit (`assets/vendor/kenney_nature/`) | Kenney | CC0 | https://kenney.nl | Natur-Ergänzungen; ab M3 Mittel-/Fern-Bäume und Palmen (`tree_default`, `tree_oak`, `tree_plateau`, `tree_fat`, `tree_palmTall`, `tree_palmDetailedTall`), Kronen der Baumgruppen-Kacheln, Stümpfe (`stump_roundDetailed`, `stump_old`) und Stämme (`log_large`) über `data/asset_map.json`, umgefärbt; ab M5 Teil B zusätzlich die gebogene Palme `tree_palmBend` als fünfte Baumart, Zwergpalmen `tree_palmDetailedShort` im Unterholz und Holzpolter `log_stackLarge` (Statisten und Laderaum des Frachtflugzeugs); ab M5.5 Teil 2 Felsbrocken und Steine (`stone_largeA`, `stone_smallC`) |
| KayKit Character Animations 1.1 (`assets/vendor/kaykit_character_animations/`, nur glTF-Animationen und Mannequin-GLB) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | im Repo, derzeit ungenutzt und nicht exportiert (`exclude_filter` in `export_presets.cfg`); die Crews nutzen die Animationen der Quaternius-Figuren (vom User bereitgestellt) |
| KayKit Forest Nature Pack 1.0 FREE (`assets/vendor/kaykit_forest/`, nur glTF) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | ab M5.5 vorgesehen: Gelände-Requisiten (vom User bereitgestellt) |
| Blocky Characters 2.0 (`assets/vendor/kenney_blocky_characters/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Figuren (vom User bereitgestellt) |
| Mini Characters (`assets/vendor/kenney_mini_characters/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Figuren (vom User bereitgestellt) |
| Survival Kit (`assets/vendor/kenney_survival_kit/`, nur GLB) | Kenney | CC0 | https://kenney.nl | ab M5.5 vorgesehen: Werkzeuge, Requisiten (vom User bereitgestellt) |
| Space Kit (`assets/vendor/kenney_space_kit/`, nur glTF) | Kenney | CC0 | https://kenney.nl | seit M5.5 Teil 3 Außenmodelle des Fuhrparks: Raumgleiter (`craft_speederA`), Orbitalfähre (`craft_cargoA`); Rollen `vehicle_*` in `data/asset_map.json`; die übrigen Modelle sind per `exclude_filter` nicht im Export (vom User bereitgestellt) |
| Ultimate Animated Character Pack, Auswahl von 13 Figuren (`assets/vendor/quaternius_characters/`) | Quaternius | CC0 | https://quaternius.com | seit M5.5 Teil 4 Crew-Figuren (`Worker_Male`, `Worker_Female`, `Suit_Male`, `Suit_Female` mit ihren Animationen, `src/world/crew_figures.gd`); die übrigen neun Figuren sind ungenutzt und nicht exportiert (vom User bereitgestellt) |
| poly.pizza-Modelle (`assets/vendor/polypizza/`, Einzelnachweise in `CREDITS.txt` dort): Axe, Truck, Pickup Truck (Quaternius, CC0); Hand Saw, Chainsaw pole (CreativeTrio, CC0); Helicopter, Airplane (Poly by Google, CC-BY 3.0); Drone (NateGazzard, CC-BY 3.0); Little Drone (Nick Olson, CC-BY 3.0); Dump truck, Saw (jeremy, CC-BY 3.0); Small Airplane (Vojtěch Balák, CC-BY 3.0) | siehe links | CC0 / CC-BY 3.0 | https://poly.pizza | seit M5.5 Teil 3 Außenmodelle des Fuhrparks: Pick-up (Pickup Truck), Hubschrauber (Helicopter), Kleinflugzeug (Small Airplane), Frachtjet (Airplane); Rollen `vehicle_*` in `data/asset_map.json`. Seit Teil 4 die Drohne (NateGazzard, CC-BY 3.0, nennungspflichtig, steht im Lizenz-Screen) als Rolle `crew_drone`. Axt, Handsäge, Sägen, Lkw, Kipper und Little Drone sind ungenutzt und nicht im Export (vom User bereitgestellt). Ein Hubschrauber mit ungeklärter Lizenz (poly.pizza/m/EQJ2MECUbx) wurde bewusst nicht übernommen. |
| Texturen Grass004, Ground037, Ground111, Rock030 (`assets/textures/ambientcg/`, 1K, Color/NormalGL/Roughness) | ambientCG | CC0 | https://ambientcg.com | Quelle der Bodenhelligkeit (die Originale werden nicht exportiert) |
| Bodenhelligkeit `assets/textures/ground/ground_luma.png` (512², RGBA = Helligkeit von Ground037, Grass004, Ground111, Rock030; erzeugt mit `tools/gen_ground_tex.py`) | ambientCG (Bearbeitung: dieses Projekt) | CC0 | https://ambientcg.com | ab M5.5 Teil 2: Boden-Shader (Helligkeit in drei Stufen unter der Palette) |

## Schriften
| Schrift | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| Fredoka (Variable, `assets/fonts/Fredoka-Variable.ttf`, Lizenztext `OFL-Fredoka.txt`) | The Fredoka Project Authors | SIL Open Font License 1.1 | https://github.com/google/fonts/tree/main/ofl/fredoka | ab M5 Einstellungsmenü und Lizenz-Screen; ab M5.5 Cartoon-HUD |
| Baloo 2 (Variable, `assets/fonts/Baloo2-Variable.ttf`, Lizenztext `OFL-Baloo2.txt`) | The Baloo Project Authors | SIL Open Font License 1.1 | https://github.com/google/fonts/tree/main/ofl/baloo2 | ab M5.5 vorgesehen: Alternative für Zahlen/Überschriften |

## Audio
Alle Dateien nach OGG Vorbis umgewandelt, lange Aufnahmen gekürzt (`assets/audio/`); Einzelnachweise in `assets/audio/CREDITS_*.txt`. Vom User bereitgestellt. Ab M5 im Spiel verwendet (Zuordnung in `src/core/audio_cues.gd` und `src/core/music_plan.gd`): Axt-Treffer und Baumfall aus `chop_tree_fall_kheetor` (Ausschnitte), Baumfall-Variante `tree_fall_aabbccddee123`, Motorsäge `chainsaw_druki` (kurze Ausschnitte), Fällkopf `buzzsaw_springspring`, Widerstand `alarm_01`, Notabschaltung `alarm_03`, Finale `weird_02` und Brummen `machine_08` (rubberduck), Ambiente `rainforest_4cairnz`, `rainforest_birds_coalcon`, `forest_bird_sama66`, alle zehn Musikstücke. Seit M5.5 Teil 3 Motortöne am eigenen Fahrzeug (`src/core/audio_cues.gd`, `ENGINES`): Hubschrauber `heli_wuxiascrub`, Kleinflugzeug `propeller_cartoon_mish7913`, Bodenfahrzeuge `machine_06`, Frachtjet `noise_01`, Raumgleiter und Orbitalfähre `ambient_01` (rubberduck). Seit M5.5 Teil 4 Ton der Crews (`CREW_LOOPS`, `CREW_AXE`): Kettensäge `chainsaw_druki`, Fällkopf `buzzsaw_springspring`, Motor `machine_06`, Drohne `propeller_cartoon_mish7913` als 3D-Schleifen, Axthiebe aus `chop_tree_fall_kheetor`. Die übrigen Hubschrauber-Aufnahmen, `birds_wind_springspring` und die restlichen Schleifen sind weiterhin ungenutzt und nicht im Export.
| Datei(en) | Autor | Lizenz | Quelle |
|---|---|---|---|
| `sfx/gen/ui_click.wav`, `ui_tap.wav`, `cash.wav`, `success.wav`, `gong.wav` (UI-Klick, Tablet-Tipp, Kasse, Erfolgs-Jingle, Gong zum Quartalsbericht; synthetisiert mit `tools/gen_audio.py`, M5) | Projekt (selbst erstellt) | CC0 | dieses Repository |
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

## UI-Grafiken
| Asset | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| Skill-Icons, HUD-Rahmen, Hintergründe (`assets/ui/`, Details in `assets/ui/README.md`) | vom User mit einem Bildgenerator erzeugt | CC0 (vom User gewidmet) | dieses Repository | ab M5.5 Teil 5: Skill-Pfade „Wachstumsstrategie“ (Icons, Schild, Hintergrund), Cartoon-HUD (Plaketten-Icons, Stamm-Leiste, Sprechblase, Klemmbrett für Kennzahlen und Quartalsbericht); Holzwirtschaft-Icons und Titelbild noch ungenutzt (nicht im Export) |

## Holzwirtschaft (vom User am 2026-11-29 bereitgestellt; ab dem Meilenstein Holzwirtschaft vorgesehen)
| Asset | Autor | Lizenz | Quelle | Verwendet in |
|---|---|---|---|---|
| Factory Kit 3.0 inkl. Förderbänder (`assets/vendor/kenney_factory_kit/`, nur GLB) | Kenney | CC0 | https://kenney.nl | Werk, Förderbänder |
| City Kit Industrial 2.0 (`assets/vendor/kenney_city_industrial/`, nur GLB) | Kenney | CC0 | https://kenney.nl | Hallen, Schornsteine |
| Fantasy Town Kit 2.0 (`assets/vendor/kenney_fantasy_town/`, nur GLB) | Kenney | CC0 | https://kenney.nl | Händlerstand, Requisiten |
| Furniture Kit (`assets/vendor/kenney_furniture_kit/`, nur glTF) | Kenney | CC0 | https://kenney.nl | Möbel-Produkte |
| Furniture Bits 1.0 FREE (`assets/vendor/kaykit_furniture_bits/`, nur glTF) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | Möbel-Produkte |
| Ultimate Furniture, Ultimate House Interior, Survival, Cars (`assets/vendor/quaternius_ultimate_furniture/`, `quaternius_house_interior/`, `quaternius_survival/`, `quaternius_cars/`, nur FBX) | Quaternius | CC0 | https://quaternius.com | Möbel, Requisiten, Fahrzeuge |
| poly.pizza-Modelle Fabrik/Logistik (`assets/vendor/polypizza_factory/`, 37 GLB; Autor und Lizenz im Dateinamen, Liste in `CREDITS.txt` dort): u. a. Sawmill, Saw Blade, Market Stall, Pallet, Crate, Shipping Container, Silo, Pipe, Log Pile, Wood Planks (Quaternius, CC0); Workbench (Kenney, CC0); Circular Saw (KelecikDev, CC0); Crane (cg_world, CC0); Crate (BlenderVoyage, CC0); Conveyor Belt (Josh; Sierra-Maple), Factory (Poly by Google; Robert Schlyter), Warehouse (Lavender Harmony), Forklift/Generator/Shipping Container (KolosStudios), Crane/Pipe (J-Toastie), Log Pile (matt bower), Lumber (K-H-Kash), Wood Planks (Justin Randall), Workbench (sirkitree), Pallet/Chimney (Jarlan Perez), Chimney (Pixel), Silo/Tractor Trailer (Poly by Google), Generator (miro art studio) – alle CC-BY 3.0 | siehe links | CC0 / CC-BY 3.0 | https://poly.pizza | Werk, Logistik |
| City Builder Bits, Resource Bits, Restaurant Bits 1.0 FREE (`assets/vendor/kaykit_city_builder/`, `kaykit_resource_bits/`, `kaykit_restaurant_bits/`, nur glTF) | Kay Lousberg (KayKit) | CC0 | https://kaylousberg.itch.io | Werk, Rohstoffe (Holz, Bretter, Kisten), Requisiten |
| Impact Sounds, Interface Sounds (`assets/audio/sfx/kenney_impact/`, `kenney_interface/`) | Kenney | CC0 | https://kenney.nl | Holz-/Metall-Schläge, UI-Klicks |
