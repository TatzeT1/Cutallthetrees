# CLAUDE.md – Cut All the Trees (früher KAHLSCHLAG)

Satirisches 3D-Incremental-Game in Godot: Rode den Amazonas (390 Mrd. Bäume).
**Die Quelle der Wahrheit ist `docs/PLAN.md`.** Lies ihn vor jeder Arbeit. Gearbeitet wird Meilenstein für Meilenstein (Abschnitt 5).

## Arbeitsweise
- Code-Überblick: zuerst `docs/CODEMAP.md` lesen; nach Code-Änderungen `python tools/codemap.py` ausführen.
- Pro Session genau einen Meilenstein (oder den Teil, den der Prompt nennt) umsetzen. Nichts aus späteren Meilensteinen vorziehen.
- Vor jedem Commit muss `scripts/verify.sh` grün sein (ab M0). Fehlgeschlagene Schritte ehrlich melden.
- Am Ende: Branch pushen, PR mit Abnahme-Checkliste des Meilensteins und Playtest-Fragen für den User.
- Zwischen-Branches von Agenten dürfen nach grünem lokalem Lauf gepusht werden (nie Force), damit die
  CI den vollen Lauf übernimmt; lokal nur die eigenen Screenshot-Zustände rendern (User-Wunsch 2026-12-02).
  Ablauf für Merge, Prüfung, exe und PR: Skill `integrieren`.
- Weichst du vom Plan ab, trag die Abweichung samt Begründung in `docs/PLAN.md` ein (Abschnitt „Änderungslog“).

## Technik-Konventionen
- Godot **4.7.2**, GDScript, **statische Typisierung überall** (Warnungen gelten als Fehler).
- Renderer: **Forward+ (Vulkan)** (User-Entscheidung 2026-12-02, M5.12); Mobile-Methode `mobile`. Headless-Tests laufen mit dem Dummy-Renderer.
- `src/core/` = reine Logik (`RefCounted`), **keine Nodes und keine Szenen-Abhängigkeiten**. Hier liegen die meisten Tests.
- Statische Spieldaten nur in `data/balance.json` (Loader + Validator in `src/core/defs.gd`).
- Spielstände nur als JSON. Niemals `Resource`, `str_to_var` oder `get_var(true)` für Spielstände.
- Keine hart codierten UI-Texte: nur Übersetzungs-Keys (`data/i18n/strings.csv`). Keine Emojis im UI.
- Neue Assets nur CC0/CC-BY, sofort in `docs/CREDITS.md` eintragen.

## Ton-Regeln (Satire)
- Zielscheibe ist allein die Konzernlogik, nicht der Spieler.
- Keine realen Firmen, Marken oder Politiker. Keine Witze über Indigene oder Opfer.
- Nüchtern und euphemistisch statt predigend. Kein Moral-Text am Ende.
- Gags werden pro Sprache neu geschrieben, nicht übersetzt.

## Befehle (ab M0)
- `scripts/verify.sh` – Import, Parse-Prüfung, Linter, GUT-Tests, Balancing-Simulator, Smoke-Test.
  Standard ist der **Standardlauf (≤ 5 min)**: GUT in Teilen, Simulator und Smoke-Test laufen parallel;
  Benchmark, Screenshots und Spike entfallen. Er ist **Pflicht vor jedem Commit/PR**.
  `SHOTS="frei_*,gelaende_*"` rendert zusätzlich passende Screenshot-Zustände (DE 1280x720) – nötig bei visueller Arbeit.
  **`VERIFY_FULL=1 scripts/verify.sh`** (~25 min, alles inkl. aller Screenshots und Spike) läuft in der CI und nur auf Anfrage,
  z. B. wenn der User ein Problem meldet (User-Wunsch 2026-11-30).
  **Teile (kein Befehl > 15 min):** `VERIFY_PART=import|gut|sim_1|sim_2|sim_3|sim_4|bench|spike|shots` (sim = alles zusammen, Standardlauf/CI; sim_1/2/3 = Simulator in Gruppen a/c/b, alle Verhältnis-Checks erhalten, sim_4 = Smoke-Tests + Export-Ton) (mit `VERIFY_FULL=1`, shots mit `SHOT_SHARD=i/n`)
  führt je einen Teil aus; `scripts/verify_full_parts.sh` ruft alle nacheinander mit `timeout 900` auf, schreibt
  `build/verify_parts/<teil>.log` und druckt eine Tabelle. Nie den vollen Lauf als einen Befehl starten.
- Screenshots landen in `build/screenshots/`. Sieh sie dir mit dem Read-Tool an, bevor du visuelle Arbeit als fertig meldest.
