class_name FinaleVignette
extends ColorRect
## Bildrand im Nanobot-Finale (M4 Teil C): Je höher die Wärmelast, desto kräftiger glüht der
## Rand in der Farbe des Bandes (grün bis rot). Bei der Notabschaltung blitzt er hell auf und
## bleibt danach kühl grau, bis die Replikation wieder läuft. Fängt keine Maus ab.

const SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float strength = 0.0;
void fragment() {
	vec2 d = (UV - vec2(0.5)) * vec2(1.0, 0.82);
	float v = smoothstep(0.34, 0.74, length(d));
	COLOR = vec4(tint.rgb, clamp(v * strength, 0.0, 1.0));
}
"""
## Grundstärke je Wärmelast und Stärke des Blitzes bei der Notabschaltung.
const HEAT_STRENGTH: float = 0.75
const FLASH_STRENGTH: float = 1.0
const FLASH_DECAY_PER_S: float = 1.6
const COLOR_SHUTDOWN: Color = Color(0.62, 0.72, 0.8)
const COLOR_FLASH: Color = Color(1.0, 0.95, 0.85)

var _mat: ShaderMaterial
var _flash: float = 0.0


func _init() -> void:
	name = "FinaleVignette"
	color = Color(1, 1, 1, 1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	material = _mat
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameManager.finale_shutdown.connect(flash)


## Heller Blitz (Notabschaltung).
func flash() -> void:
	_flash = 1.0
	_apply()


## Aktuelle Stärke des Randes (Tests).
func strength() -> float:
	return _mat.get_shader_parameter("strength") as float


## Stand halten (Screenshots): kein Abklingen des Blitzes.
func set_frozen(on: bool) -> void:
	set_process(not on)


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta * FLASH_DECAY_PER_S, 0.0)
	_apply()


func _apply() -> void:
	if not GameManager.is_running():
		visible = false
		return
	var f: GameSession.FinaleStatus = GameManager.session.finale()
	visible = f.active or _flash > 0.0
	if not visible:
		return
	var c: Color = HeatGauge.band_color(f.band)
	var s: float = f.heat * HEAT_STRENGTH
	if f.is_shut_down():
		c = COLOR_SHUTDOWN
		s = 0.35
	if _flash > 0.0:
		c = c.lerp(COLOR_FLASH, _flash)
		s = maxf(s, _flash * FLASH_STRENGTH)
	_mat.set_shader_parameter("tint", c)
	_mat.set_shader_parameter("strength", s)
