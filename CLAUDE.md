# CLAUDE.md – Cut All the Trees (früher KAHLSCHLAG)

Satirisches 3D-Incremental-Game in Godot: Rode den Amazonas (390 Mrd. Bäume).
**Die Quelle der Wahrheit ist `docs/PLAN.md`.** Lies ihn vor jeder Arbeit. Gearbeitet wird Meilenstein für Meilenstein (Abschnitt 5).

## Arbeitsweise
- Pro Session genau einen Meilenstein (oder den Teil, den der Prompt nennt) umsetzen. Nichts aus späteren Meilensteinen vorziehen.
- Vor jedem Commit muss `scripts/verify.sh` grün sein (ab M0). Fehlgeschlagene Schritte ehrlich melden.
- Am Ende: Branch pushen, PR mit Abnahme-Checkliste des Meilensteins und Playtest-Fragen für den User.
- Weichst du vom Plan ab, trag die Abweichung samt Begründung in `docs/PLAN.md` ein (Abschnitt „Änderungslog“).

## Technik-Konventionen
- Godot **4.7.2**, GDScript, **statische Typisierung überall** (Warnungen gelten als Fehler).
- Renderer: Compatibility (OpenGL 3).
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
- `scripts/verify.sh` – Import, Parse-Prüfung, Linter, GUT-Tests, Balancing-Simulator, Smoke-Test, Screenshots.
  Standard ist der **Schnellmodus** (Screenshots nur DE 1280x720, ohne Spike) für Zwischenprüfungen;
  `SHOTS="frei_*,gelaende_*"` rendert nur passende Zustände. **Vor jedem Commit/PR: `VERIFY_FULL=1 scripts/verify.sh`** (voller Lauf, wie in der CI).
- Screenshots landen in `build/screenshots/`. Sieh sie dir mit dem Read-Tool an, bevor du visuelle Arbeit als fertig meldest.
