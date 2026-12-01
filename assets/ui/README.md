# UI-Grafiken (vom User mit einem Bildgenerator erzeugt, CC0 gewidmet)

Vom User am 2026-11-29 nach Prompts aus der Entwicklungssession erzeugt und für das Projekt bereitgestellt;
als eigene Werke unter **CC0 1.0** gewidmet. Ausgeschnitten (eingebrannter Karo-Hintergrund entfernt) mit
einem Hilfsskript; keine weitere Bearbeitung.

- `skill_icons/<id>.png` (max. 256 px, RGBA): Icons der Skill-Pfade.
  - Produzenten `p1`…`p10`; Fahrzeuge `vehicle_pickup`, `vehicle_helicopter`, `vehicle_small_plane`,
    `vehicle_cargo_jet`, `vehicle_space_glider`, `vehicle_orbital_shuttle` (Bulldozer/Harvester: `p3`/`p4`).
  - Veredelung `ref_<id>` (IDs aus `data/balance.json` → `refinements`).
  - Weichen-Optionen `c1_subcontractor` … `c4_exchange` (IDs aus `choices`).
  - Sonderknoten `p5_charcoal`, `p6_lobby1`, `p6_lobby2`, `p8_factory`; Leistung `efficiency`, Rang `rank_up`,
    Werkzeug `tool_axe`, `tool_hammer`, `tool_grip`; Konzernzentrale `hq` (Alternative `hq_alt`);
    Zustände `locked`, `recommended`, `choice`; Reserve `growth`, `speed`, `stopwatch`, `income`, `cycle`,
    `upgrade_up`, `briefcase_alt`, `scale_alt`.
  - Pfad-Plaketten `path_workforce`, `path_efficiency`, `path_tools`, `path_fleet`, `path_refinement`,
    `path_choice`; `badge_blank`, `badge_locked`, `badge_recommended`.
- `hud/*.png` (max. 512 px): Cartoon-HUD-Rahmen `plaque`, `signboard`, `compass_ring`, `log_bar`,
  `speech_bubble`, `round_button`, Knoten-Rahmen `node_locked`, `node_available`, `node_owned`.
- `backgrounds/skill_paths_bg.jpg`: Hintergrund des Skill-Bildschirms (Dschungel links, Rodung rechts).
- `backgrounds/title_bg.jpg`: Titelbild-Hintergrund (Hauptmenü, ab M5.6b mit langsamem Kameraschwenk).
- `backgrounds/bg_night.jpg`, `bg_factory.jpg`, `bg_aerial.jpg`, `bg_boardroom.jpg`: weitere Menü-Hintergründe (Nachtlager, Werk, Luftbild, Vorstandsetage), 1920x1080; Hauptmenü und Ladebildschirm wählen zufällig (ab M5.7).
- `factory_icons/<id>.png` (max. 256 px, RGBA, 2. Lieferung 2026-11-29): Icons der Holzwirtschaft (`docs/HOLZWIRTSCHAFT.md` 12.3):
  Güter `item_*` (log, debarked, bark, planks, chips, chair, table, cabinet, fine_furniture, flatpack, pellets, paper,
  securities, pallet, firewood, container); Maschinen/Bauteile `mach_*` (intake, sawmill, carpentry, paint, pulp, print,
  debarker, pellet, dock), `trader`, `belt_straight`, `belt_curve`, `belt_splitter`, `belt_bridge`, `spill_pile`,
  `path_factory` (auch in `skill_icons/`); Bau-Werkzeuge `tool_build`, `tool_rotate`, `tool_demolish`, `tool_pipette`,
  `tool_blueprint`, `tool_undo`; Anzeigen `warn_bottleneck`, `gauge_utilization`; Upgrades `upg_lot`,
  `upg_machine_level`, `upg_belt_fast`, `upg_area`, `upg_plant_manager`, `upg_remote`, `upg_haul`, `upg_haul_cart`,
  `upg_log_pickup`; Reserve `cycle_gear`.
- `hud_icons/<id>.png` (max. 128 px, 3. Lieferung 2026-11-29, minimalistisches Comic-HUD): `capital`, `trees_per_second`,
  `price_tag`, `landmark_flag`, `cycle`, `species_lost`, `overview_clipboard`, `settings`, `speaker`, `speaker_mute`,
  `pause` (+`pause_alt`), `axe`, `factory`, `news`, `medal`, `alert` (+`alert_alt`), `stopwatch`, `trophy`, `search` (+`search_alt`).
- `hud/progress_bar.png` (schlanke Fortschrittsleiste mit Stumpf/Baum, NinePatch in der Mitte) und `hud/clipboard.png`
  (Klemmbrett-Hintergrund der Übersicht, FREIE_WELT 0b Punkt 5).

## Shop (M5.10, 2026-12-01)

- `shop_src/*.webp`: Quellbilder des Users (Bildgenerator, CC0): `shop_banner` (Kopfbanner), `shop_logo`, `shop_bg` (kachelbar),
  `shop_categories` (2x2: Werkzeuge, Ausrüstung, Fahrzeuge, Verbrauch), `shop_items_a/b/c` (je 2x2, Reihenfolge siehe `tools/shop_icons.gd`).
- `shop/*.png` (256 px, RGBA): daraus von `tools/shop_icons.gd` geschnitten (`cat_*`, Artikel-IDs, `logo`, `bg_tile`) bzw. aus den
  Modellen gerendert (Werkzeuge, Fahrzeuge, Schaufel, Handkarren; 3/4-Ansicht mit Tinten-Kontur). Neu erzeugen:
  `godot --rendering-driver opengl3 res://tools/shop_icons.tscn` (Fenster nötig).
