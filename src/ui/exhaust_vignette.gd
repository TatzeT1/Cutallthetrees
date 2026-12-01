class_name ExhaustVignette
extends ColorRect
## Erschöpfungs-Effekt (M5.10 B3): ein roter Bildrand, der mit [member strength] (0..1)
## einblendet und leicht „atmet“. Überdeckt den ganzen Bildschirm, fängt keine Eingaben.

const SHADER_CODE: String = """
shader_type canvas_item;
uniform float strength = 0.0;
uniform float breath = 0.0;
uniform vec4 tint : source_color = vec4(0.62, 0.07, 0.05, 1.0);
void fragment() {
	vec2 uv = (UV - 0.5) * vec2(1.0, 0.85);
	float v = smoothstep(0.22, 0.78, length(uv));
	COLOR = vec4(tint.rgb, v * strength * (0.8 + 0.2 * breath) * 0.8);
}
"""

## Stärke 0 (aus) bis 1 (erschöpft).
var strength: float = 0.0

var _mat: ShaderMaterial = null
var _time: float = 0.0


func _init() -> void:
	name = "ExhaustVignette"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color.WHITE
	var sh: Shader = Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat
	visible = false


func _process(delta: float) -> void:
	_time += delta
	visible = strength > 0.001
	if visible:
		_mat.set_shader_parameter("strength", strength)
		_mat.set_shader_parameter("breath", 0.5 + 0.5 * sin(_time * 3.2))
