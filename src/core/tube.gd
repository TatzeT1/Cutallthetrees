class_name Tube
extends RefCounted
## Röhre von den Welt-Annahmestellen in die Basis (Paket B3, `docs/PLAN_BASIS.md` 4.3). Zustand
## im Spielstand (`base.tube`): fertige Lose (nur ihre Etiketten, wie [FactoryNodes.Intake]), das
## angefangene Los, die Durchsatz-Stufe und der Takt-Zähler. Puffergröße und Durchsatz je Stufe
## stehen in [DefsTube]; die Röhre selbst kennt keine Daten, jede Methode bekommt sie mit.
##
## Fluss: [method offer] (Welt-Annahme, [WorldIntakes]) füllt das angefangene Los und bildet Lose
## à `lot_stems` Stämme mit dem Etikett ihres mittleren Werts; [method step] bringt je Takt mit dem
## Durchsatz der Stufe Lose zum Schacht (Teil `chute`, [method FactoryWorks.feed_from_tube]).
## Alles ganzzahlig, also auf jedem Rechner gleich.

## Obergrenzen beim Laden (Schutz vor absurden Werten).
const MAX_LEVEL: int = DefsTube.MAX_LEVELS
const MAX_ACC: int = 1_000_000_000
## Tausendstel je ganzem Los im Takt-Zähler.
const MILLI: int = 1000

## Durchsatz-Stufe (Index in [member DefsTube.TubeDef.rate_lots_per_min]).
var level: int = 0
## Etiketten der fertigen Lose, älteste zuerst.
var lots: PackedByteArray = []
## Angefangenes Los: Tausendstel-Stämme und Wert in Hundertstel Statistik-Bäumen.
var acc_stems: int = 0
var acc_value: int = 0
## Takt-Zähler des Durchsatzes in Tausendstel Losen.
var carry: int = 0


## Ganze Lose im Puffer (ohne das angefangene).
func lot_count() -> int:
	return lots.size()


## Stämme in der Röhre einschließlich des angefangenen Loses.
func stems(lot_stems: int) -> int:
	return lots.size() * lot_stems + FactoryNodes.idiv(acc_stems, 1000)


## Freier Platz in Tausendstel-Stämmen bei den Daten [param t].
func free_milli(t: DefsTube.TubeDef, lot_stems: int) -> int:
	return maxi((t.buffer_at(level) - lots.size()) * lot_stems * 1000 - acc_stems, 0)


## Nimmt höchstens [param stems_milli] (Tausendstel-Weltstämme) mit dem Wert [param value_h]
## (Hundertstel Statistik-Bäume) an; gibt die angenommene Menge zurück.
func offer(t: DefsTube.TubeDef, lot_stems: int, stems_milli: int, value_h: int) -> int:
	if stems_milli <= 0:
		return 0
	var take: int = mini(stems_milli, free_milli(t, lot_stems))
	if take <= 0:
		return 0
	var v: int = (
		value_h if take == stems_milli else FactoryNodes.mul_div(value_h, take, stems_milli)
	)
	acc_stems += take
	acc_value += v
	_form(t, lot_stems)
	return take


## Nimmt einen ganzen Stamm aus der Röhre (Spieler am Schacht, [ChuteTake]) und gibt seinen Wert
## in Hundertstel Statistik-Bäumen zurück; -1, wenn nicht ein ganzer Stamm da ist. Zuerst aus dem
## angefangenen Los, sonst wird das jüngste fertige Los aufgelöst.
func take_stem(lot_stems: int) -> int:
	if acc_stems < 1000 and not lots.is_empty():
		var tag: int = lots[lots.size() - 1]
		lots.resize(lots.size() - 1)
		acc_stems += lot_stems * 1000
		acc_value += FactoryNodes.tag_value_h(tag)
	if acc_stems < 1000:
		return -1
	var v: int = FactoryNodes.mul_div(acc_value, 1000, acc_stems)
	acc_stems -= 1000
	acc_value -= v
	return v


## Bildet Lose, solange ein ganzes Los im Zähler steckt und Platz im Puffer ist.
func _form(t: DefsTube.TubeDef, lot_stems: int) -> void:
	var lot_milli: int = lot_stems * 1000
	var cap: int = t.buffer_at(level)
	while acc_stems >= lot_milli and lots.size() < cap:
		var lot_h: int = FactoryNodes.mul_div(acc_value, lot_milli, acc_stems)
		var tag: int = FactoryNodes.tag_from_h(lot_h)
		lots.append(tag)
		acc_stems -= lot_milli
		acc_value -= FactoryNodes.tag_value_h(tag)


## Ein Takt: der Durchsatz der Stufe läuft auf; für jedes volle Los ruft die Röhre [param push]
## mit dem Etikett (`Callable(tag: int) -> bool`, true = der Schacht hat es genommen). Gibt die
## Zahl der übergebenen Lose zurück. Nimmt der Schacht nichts, staut sich der Zähler höchstens
## auf ein Los (kein Stoß später).
func step(t: DefsTube.TubeDef, lot_stems: int, tick_hz: int, push: Callable) -> int:
	var per_tick: int = roundi(t.rate_at(level) * float(MILLI) / (60.0 * float(tick_hz)))
	carry = mini(carry + per_tick, maxi(MILLI, per_tick))
	var moved: int = 0
	while carry >= MILLI and not lots.is_empty():
		if not (push.call(lots[0]) as bool):
			break
		lots.remove_at(0)
		carry -= MILLI
		moved += 1
	if moved > 0:
		_form(t, lot_stems)
	if lots.is_empty():
		carry = mini(carry, MILLI)
	return moved


## Spielstand-Darstellung (Block `base.tube`).
func to_dict() -> Dictionary:
	var buf: Array = []
	for tag: int in lots:
		buf.append(tag)
	return {
		"buffer": buf,
		"rate_level": level,
		"acc_stems": acc_stems,
		"acc_value": acc_value,
		"carry": carry,
	}


## Liest die Röhre tolerant (fehlende oder kaputte Felder fallen auf Startwerte, Lose werden auf
## [param cap_lots] gekürzt, wenn bekannt).
static func from_dict(d: Dictionary, cap_lots: int = 1_000_000) -> Tube:
	var t: Tube = Tube.new()
	t.level = clampi(GameState._int(d, "rate_level", 0), 0, MAX_LEVEL)
	var buf: Variant = d.get("buffer", [])
	if typeof(buf) == TYPE_ARRAY:
		for v: Variant in buf as Array:
			var tag: int = FactoryMap.as_int(v)
			if tag >= 0 and tag < FactoryNodes.TAGS and t.lots.size() < cap_lots:
				t.lots.append(tag)
	t.acc_stems = clampi(GameState._int(d, "acc_stems", 0), 0, MAX_ACC)
	t.acc_value = clampi(GameState._int(d, "acc_value", 0), 0, MAX_ACC)
	t.carry = clampi(GameState._int(d, "carry", 0), 0, MILLI * 1000)
	return t
