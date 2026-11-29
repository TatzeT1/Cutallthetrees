class_name SpikeHud
extends CanvasLayer
## Overlay des Spikes (Wegwerf-Code: Texte ausnahmsweise hart codiert).
## Oben links: Messwerte. Unten: Wald-Regler und Knöpfe. Mitte: Benchmark-Ergebnis.

signal forest_changed(remaining_fraction: float)
signal zoom_pressed
signal auto_pressed
signal benchmark_pressed
signal folder_pressed
signal reset_pressed

const HELP: String = (
	"Z Zoomstufe  |  Leertaste 1 % roden  |  +/- 5 %  |  A Auto-Rodung  |  Klick: Baum roden"
	+ "  |  Q/E drehen  |  R Reset\n"
	+ "B Benchmark  |  V VSync  |  F11 Vollbild  |  L LOD  |  S Schatten  |  O Log-Ordner"
	+ "  |  F1 Overlay  |  Esc Ergebnis schließen"
)

var stats_label: Label
var result_label: Label
var _slider: HSlider
var _result_panel: PanelContainer
var _bench_banner: Label
var _overlay: Control
var _stats_panel: PanelContainer
var _controls: Array[BaseButton] = []


func _ready() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_build_stats()
	_build_bottom_bar()
	_build_banner()
	_build_result_panel()


func set_stats_text(text: String) -> void:
	stats_label.text = text


func set_forest_value(remaining_fraction: float) -> void:
	_slider.set_value_no_signal(remaining_fraction * 100.0)


func set_benchmark_banner(text: String) -> void:
	_bench_banner.text = text
	_bench_banner.visible = not text.is_empty()


## Ergebnis anzeigen; das Messwert-Overlay wird solange ausgeblendet, damit die
## Tabelle zum Ablesen sauber ist.
func show_result(text: String) -> void:
	result_label.text = text
	_result_panel.visible = true
	_stats_panel.visible = false


func hide_result() -> void:
	_result_panel.visible = false
	_stats_panel.visible = true


## Sperrt/entsperrt Regler und Knöpfe der unteren Leiste (während des Benchmarks).
func set_controls_enabled(enabled: bool) -> void:
	_slider.editable = enabled
	for b: BaseButton in _controls:
		b.disabled = not enabled


func is_result_visible() -> bool:
	return _result_panel.visible


func toggle_overlay() -> void:
	_overlay.visible = not _overlay.visible


func _build_stats() -> void:
	_stats_panel = PanelContainer.new()
	_stats_panel.position = Vector2(12, 12)
	_stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_panel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.62)))
	stats_label = Label.new()
	stats_label.add_theme_font_size_override("font_size", 15)
	stats_label.add_theme_font_override("font", _mono())
	_stats_panel.add_child(stats_label)
	_overlay.add_child(_stats_panel)


func _build_bottom_bar() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.55)))
	var vbox: VBoxContainer = VBoxContainer.new()
	panel.add_child(vbox)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)
	var lbl: Label = Label.new()
	lbl.text = "Wald übrig:"
	row.add_child(lbl)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 100.0
	_slider.step = 0.1
	_slider.value = 100.0
	_slider.custom_minimum_size = Vector2(320, 24)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(func(v: float) -> void: forest_changed.emit(v / 100.0))
	row.add_child(_slider)
	for b: Button in [
		_button("Zoomstufe (Z)", zoom_pressed),
		_button("Auto-Rodung (A)", auto_pressed),
		_button("Reset (R)", reset_pressed),
		_button("Benchmark (B)", benchmark_pressed),
	]:
		_controls.append(b)
		row.add_child(b)
	row.add_child(_button("Log-Ordner (O)", folder_pressed))
	var help: Label = Label.new()
	help.text = HELP
	help.add_theme_font_size_override("font_size", 13)
	help.modulate = Color(1, 1, 1, 0.8)
	vbox.add_child(help)
	_overlay.add_child(panel)


func _build_banner() -> void:
	_bench_banner = Label.new()
	_bench_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_bench_banner.position.y = 16
	_bench_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bench_banner.add_theme_font_size_override("font_size", 22)
	_bench_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_bench_banner.add_theme_constant_override("outline_size", 6)
	_bench_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bench_banner.visible = false
	add_child(_bench_banner)


func _build_result_panel() -> void:
	_result_panel = PanelContainer.new()
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_result_panel.add_theme_stylebox_override("panel", _box(Color(0.05, 0.07, 0.06, 0.93)))
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_result_panel.add_child(vbox)
	result_label = Label.new()
	result_label.add_theme_font_override("font", _mono())
	result_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(result_label)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_button("Ordner öffnen (O)", folder_pressed))
	var close: Button = Button.new()
	close.text = "Schließen (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide_result)
	row.add_child(close)
	vbox.add_child(row)
	_result_panel.visible = false
	add_child(_result_panel)


func _button(text: String, sig: Signal) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: sig.emit())
	return b


func _box(color: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(4)
	return sb


func _mono() -> SystemFont:
	var f: SystemFont = SystemFont.new()
	f.font_names = PackedStringArray(
		["Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace"]
	)
	return f
