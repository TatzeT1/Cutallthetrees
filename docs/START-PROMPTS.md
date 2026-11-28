# Start-Prompts pro Meilenstein

Für jeden Meilenstein eine neue Claude-Code-Session auf dem Repo `kahlschlag` starten und den passenden Prompt einfügen. Feedback aus dem letzten Playtest einfach unten anhängen.

## Grundprompt (für jeden Meilenstein gleich)
> Lies `CLAUDE.md` und `docs/PLAN.md`. Setze **Meilenstein {MX}** vollständig um, gemäß den Schritten und dem Abnahmekriterium in Abschnitt 5. Lass `scripts/verify.sh` grün laufen und sieh dir die Screenshots an. Pushe auf den Branch `milestone/{mx}` und erstelle einen PR mit Abnahme-Checkliste und Playtest-Fragen für mich.
>
> Feedback aus dem letzten Playtest: {…oder „keins“}

## Zusätze pro Meilenstein
- **M0:** „Installiere Godot 4.7.2 (offizielles GitHub-Release), Xvfb, Mesa und gdtoolkit. Wenn alles läuft, schlag ein Setup-Skript für die Cloud-Umgebung vor, damit spätere Sessions das nicht wiederholen müssen.“
- **M0.5:** „Wegwerf-Spike in `spikes/rendering/`, nicht in `src/`. Liefere mir einen Windows-Build über die CI und eine Anleitung, welche fps-Werte ich zurückmelden soll.“
- **M1:** „Noch keine Grafik. Schwerpunkt: Simulator-Asserts aus 2.3. Dokumentiere die Kurven in `docs/BALANCING.md`.“
- **M2–M7:** Grundprompt genügt, plus Playtest-Feedback.

## Nach jedem Meilenstein
1. PR ansehen. Optional: „Lass einen unabhängigen Review-Agenten den PR prüfen“ (`/code-review`).
2. Build aus den GitHub-Actions-Artefakten oder `git pull` + Godot-Editor → spielen.
3. Playtest-Antworten notieren → in den nächsten Prompt.
4. PR mergen.
