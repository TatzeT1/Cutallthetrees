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
- `backgrounds/title_bg.jpg`: Titelbild-Hintergrund.
