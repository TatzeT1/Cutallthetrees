class_name ConsumeOverlay
extends ColorRect
## Dezente Nebenwirkungs-Effekte der Verbrauchsgüter (M6 Teil 1, FORTSCHRITT 3.6): nach Bier und
## Flachmann ein warmer Farbstich mit weicher Unschärfe zum Bildrand (leichtes Doppelbild), beim
## Rauchen ein grauer Dunst. Liegt als unterste Ebene im HUD, sieht also nur die 3D-Welt (Texte
## bleiben scharf), fängt keine Eingaben und blendet weich ein und aus. Die Werte liefert
## [ConsumeFx.look]; abschaltbar über [BodyFxSetting].

const SHADER_CODE: String = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float tint = 0.0;
uniform float blur = 0.0;
uniform float haze = 0.0;
uniform float phase = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = (uv - 0.5) * vec2(1.0, 0.85);
	float edge = smoothstep(0.12, 0.75, length(d));
	float lod = blur * edge * 2.4 + haze * 0.6;
	vec2 off = vec2(sin(phase * 0.9), cos(phase * 0.7)) * 0.0035 * blur;
	vec3 a = textureLod(screen_tex, uv + off, lod).rgb;
	vec3 b = textureLod(screen_tex, uv - off, lod).rgb;
	vec3 col = mix(a, (a + b) * 0.5, 0.5 * blur);
	col = mix(col, col * vec3(1.1, 0.97, 0.8), tint);
	float g = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 grey = vec3(g) * vec3(0.96, 0.96, 0.93) + vec3(0.035);
	col = mix(col, grey, haze * (0.35 + 0.35 * edge));
	COLOR = vec4(col, 1.0);
}
"""

## Wie schnell die Werte dem Ziel folgen (Anteil je Sekunde).
const RATE: float = 0.25

## true: Werte springen sofort zum Ziel (Screenshot-Werkzeug).
static var instant: bool = false

var _mat: ShaderMaterial = null
var _target: ConsumeFx.Look = ConsumeFx.Look.new()
var _tint: float = 0.0
var _blur: float = 0.0
var _haze: float = 0.0
var _time: float = 0.0


func _init() -> void:
	name = "ConsumeOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color.WHITE
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat
	visible = false


## Zielwerte setzen ([param look] = null: aus); sie werden weich angefahren.
func set_look(look: ConsumeFx.Look) -> void:
	_target = look if look != null else ConsumeFx.Look.new()


## Werte sofort übernehmen (Screenshots, Tests), ohne Überblenden.
func snap(look: ConsumeFx.Look) -> void:
	set_look(look)
	_tint = _target.tint
	_blur = _target.blur
	_haze = _target.haze
	_apply()


## Aktuelle Werte (Tests): [Farbstich, Unschärfe, Dunst].
func values() -> PackedFloat32Array:
	return PackedFloat32Array([_tint, _blur, _haze])


func _process(delta: float) -> void:
	_time += delta
	var step: float = 10.0 if instant else RATE * delta
	_tint = move_toward(_tint, _target.tint, step)
	_blur = move_toward(_blur, _target.blur, step)
	_haze = move_toward(_haze, _target.haze, step)
	_apply()


func _apply() -> void:
	visible = _tint > 0.001 or _blur > 0.001 or _haze > 0.001
	if visible:
		_mat.set_shader_parameter("tint", _tint)
		_mat.set_shader_parameter("blur", _blur)
		_mat.set_shader_parameter("haze", _haze)
		_mat.set_shader_parameter("phase", _time)
