extends Node
## Frame-Log des Teleporter-Warps (Basis-Umbau B14), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/warp_frames.tscn
## Läuft den echten Ablauf (Vorwärmen beim Start, Basis -> Welt, Welt -> Basis) in Echtzeit und
## misst die Bildzeit jedes Bildes. Ausgabe `WARPFRAMES:` je Abschnitt: Anzahl Bilder, Mittel,
## 99. Perzentil und Maximum in ms. Abschnitt `nach` = die zwei Sekunden nach dem Warp (Abnahme:
## kein Bild über 100 ms). Exit-Code 1, wenn ein Bild nach dem Warp über 100 ms liegt.

const SIZE: Vector2i = Vector2i(1280, 720)
const AFTER_S: float = 2.0
const LIMIT_MS: float = 100.0
const SEGMENTS: PackedStringArray = [
	"start",
	"nach_start",
	"warp_welt",
	"nach_welt",
	"warp_heim",
	"nach_heim",
	"warp_welt2",
	"nach_welt2"
]

var _host: SceneHost = null
var _seg: int = 0
var _seg_t: float = 0.0
var _last_us: int = 0
var _frames: Array[PackedFloat64Array] = []
var _failed: bool = false
var _started: bool = false


func _ready() -> void:
	AudioManager.enabled = false
	TranslationServer.set_locale("de")
	get_window().size = SIZE
	get_window().content_scale_size = Vector2i(1600, 900)
	for _i: int in SEGMENTS.size():
		_frames.append(PackedFloat64Array())
	GameManager.start_new(false)
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node = packed.instantiate()
	main.set("start_in_base", true)
	add_child(main)
	_host = main.get("scene_host") as SceneHost
	_last_us = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = (now - _last_us) / 1000.0
	_last_us = now
	if not _started:
		_started = true  # erstes Bild (Szenenaufbau) zählt nicht
		return
	_frames[_seg].append(ms)
	if ms > 60.0:
		print(
			(
				"WARPFRAMES: Haenger %.0f ms in %s, Bild %d, busy=%s"
				% [ms, SEGMENTS[_seg], _frames[_seg].size(), _host.busy()]
			)
		)
	_seg_t += ms / 1000.0
	match _seg:
		0:
			if not _host.busy():
				_next()
		1, 3, 5:
			if _seg_t >= AFTER_S:
				_next()
		2, 4, 6:
			if not _host.busy():
				_next()
		7:
			if _seg_t >= AFTER_S:
				_report()
				return


func _next() -> void:
	_seg += 1
	_seg_t = 0.0
	if _seg in [2, 4, 6]:
		var dest: Callable = _host.go_home if _seg == 4 else _host.go_world
		dest.call()


func _report() -> void:
	set_process(false)
	for i: int in SEGMENTS.size():
		var f: PackedFloat64Array = _frames[i]
		if f.is_empty():
			continue
		var sorted: PackedFloat64Array = f.duplicate()
		sorted.sort()
		var sum: float = 0.0
		for v: float in f:
			sum += v
		var p99: float = sorted[mini(int(sorted.size() * 0.99), sorted.size() - 1)]
		var mx: float = sorted[sorted.size() - 1]
		print(
			(
				"WARPFRAMES: %-11s %4d Bilder, Mittel %6.2f ms, p99 %6.2f ms, max %7.2f ms"
				% [SEGMENTS[i], f.size(), sum / f.size(), p99, mx]
			)
		)
		if SEGMENTS[i].begins_with("nach_") and mx > LIMIT_MS:
			_failed = true
	print(
		(
			"WARPFRAMES: letzter Warp %.2f s, Szenentausch %d ms"
			% [_host.last_warp_s, _host.last_swap_ms]
		)
	)
	print(
		(
			"WARPFRAMES: %s"
			% ("FEHLER: Bild über %d ms nach dem Warp" % int(LIMIT_MS) if _failed else "OK")
		)
	)
	AudioManager.quit_tree(1 if _failed else 0)
