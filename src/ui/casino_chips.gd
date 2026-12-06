class_name CasinoChips
extends HBoxContainer
## Chip-Auswahl des Kasino-Fensters: ein Knopf je Stufe (Vielfaches des Mindesteinsatzes aus
## [member DefsCasino.CasinoDef.chips]); die gewählte Stufe steht in [member value]. Stufen über
## dem Höchsteinsatz oder dem Kapital sind gesperrt.

signal changed

## Gewählter Chip-Wert ($).
var value: float = 0.0

var _def: DefsCasino.CasinoDef = null
var _buttons: Array[Button] = []
var _values: Array[float] = []
var _picked: int = 0


func _init() -> void:
	name = "Chips"
	add_theme_constant_override("separation", 8)


## Knöpfe für die Chip-Stufen von [param c] anlegen.
func setup(c: DefsCasino.CasinoDef) -> void:
	_def = c
	for b: Button in _buttons:
		remove_child(b)
		b.queue_free()
	_buttons.clear()
	_values.clear()
	for i: int in c.chips.size():
		var v: float = c.min_bet * float(c.chips[i])
		_values.append(v)
		var b: Button = ToonTheme.buy_button(86.0, ToonTheme.COLOR_ROW)
		b.toggle_mode = false
		b.text = GameManager.number_format.compact(v)
		b.pressed.connect(_pick.bind(i))
		add_child(b)
		_buttons.append(b)
	_picked = 0
	value = _values[0] if not _values.is_empty() else 0.0


## Sperren nach [param capital] nachführen; fällt die Wahl heraus, springt sie auf die größte
## erlaubte Stufe.
func refresh(capital: float) -> void:
	if _def == null:
		return
	var limit: float = minf(_def.max_bet(capital), capital)
	var best: int = -1
	for i: int in _values.size():
		var ok: bool = _values[i] <= limit
		_buttons[i].disabled = not ok
		if ok:
			best = i
	if best < 0:
		_picked = 0
	elif _buttons[_picked].disabled:
		_picked = best
	value = _values[_picked] if not _values.is_empty() else 0.0
	_mark()


func _pick(i: int) -> void:
	_picked = i
	value = _values[i]
	_mark()
	changed.emit()


func _mark() -> void:
	for i: int in _buttons.size():
		ToonTheme.style_button(
			_buttons[i], ToonTheme.COLOR_SUN if i == _picked else ToonTheme.COLOR_ROW
		)
