class_name HitFx
extends RefCounted
## Treffer-Effekt am Stamm (Änderungslog 2026-11-30, „Treffer-Effekte“) als reine Tabelle: wie
## viele Splitter wie groß und wie schnell fliegen, wie groß Staubwolke und Treffer-Blitz sind.
## Keine Nodes; [FellingEffects] stellt damit seine Partikel ein.
##
## Je Werkzeug-Bewegung ([enum ToolSwing.Style]) ein Profil: Der Zahnstocher löst ein paar
## winzige Fasern, die Axt schlägt kräftige Späne heraus, Fuchsschwanz und Kettensäge werfen
## einen schmalen Strahl Sägemehl ([member Profile.stream]).


## Ein Treffer-Profil (Längen in m bei Maßstab 1, Geschwindigkeit in m/s, Winkel in Grad).
class Profile:
	extends RefCounted
	## Zahl der Splitter.
	var shards: int = 8
	## Länge eines Splitters.
	var length: float = 0.07
	## Höchste Anfangsgeschwindigkeit (die kleinste ist die Hälfte).
	var speed: float = 3.0
	## Streuwinkel um die Wurfrichtung.
	var spread: float = 50.0
	## Zahl der Staubflocken (weiche Quads).
	var puffs: int = 3
	## Durchmesser einer Staubflocke.
	var puff_size: float = 0.18
	## Durchmesser des Treffer-Blitzes (Ring).
	var flash_size: float = 0.24
	## Sägemehl-Strahl: hellere, feinere Teilchen über eine kurze Zeit statt eines Knalls.
	var stream: bool = false

	func _init(
		p_shards: int,
		p_length: float,
		p_speed: float,
		p_spread: float,
		p_puffs: int,
		p_puff_size: float,
		p_flash_size: float,
		p_stream: bool = false
	) -> void:
		shards = p_shards
		length = p_length
		speed = p_speed
		spread = p_spread
		puffs = p_puffs
		puff_size = p_puff_size
		flash_size = p_flash_size
		stream = p_stream


## Obergrenzen für die Partikel-Pools (Leistung: kleine Puffer, nie mehr als das).
const MAX_SHARDS: int = 24
const MAX_PUFFS: int = 6

static var _table: Dictionary[ToolSwing.Style, Profile] = {}


## Profil der Werkzeug-Bewegung [param style] (unbekannte Bewegungen wie die Axt).
static func profile(style: ToolSwing.Style) -> Profile:
	if _table.is_empty():
		_build()
	return _table.get(style, _table[ToolSwing.Style.AXE])


## Profil eines Schlags mit dem Werkzeug [param kind]; Handwerkzeuge nach ihrer Bewegung
## [param style] (Werkzeug-Leiter), Harvester-Fällkopf wie die Kettensäge, Tablet wie die Axt.
static func for_strike(kind: ToolSwing.Kind, style: ToolSwing.Style) -> Profile:
	match kind:
		ToolSwing.Kind.SAW, ToolSwing.Kind.HARVESTER:
			return profile(ToolSwing.Style.SAW)
		ToolSwing.Kind.TABLET:
			return profile(ToolSwing.Style.AXE)
	return profile(style)


static func _build() -> void:
	var s: Dictionary[ToolSwing.Style, Profile] = {}
	# Splitter, Länge, Tempo, Streuung, Flocken, Flockengröße, Blitz, Strahl
	s[ToolSwing.Style.POKE] = Profile.new(4, 0.035, 1.2, 35.0, 2, 0.05, 0.065)
	s[ToolSwing.Style.SNIP] = Profile.new(4, 0.035, 1.3, 35.0, 2, 0.06, 0.07)
	s[ToolSwing.Style.STAB] = Profile.new(4, 0.04, 1.5, 32.0, 2, 0.06, 0.075)
	s[ToolSwing.Style.SLICE] = Profile.new(5, 0.047, 1.7, 42.0, 3, 0.07, 0.085)
	s[ToolSwing.Style.CLIP] = Profile.new(5, 0.052, 1.9, 42.0, 3, 0.08, 0.09)
	s[ToolSwing.Style.SAW_STROKE] = Profile.new(10, 0.025, 1.8, 22.0, 4, 0.09, 0.07, true)
	s[ToolSwing.Style.CHOP] = Profile.new(7, 0.07, 2.5, 50.0, 3, 0.11, 0.12)
	s[ToolSwing.Style.AXE] = Profile.new(9, 0.09, 3.1, 55.0, 4, 0.13, 0.15)
	s[ToolSwing.Style.HEAVY] = Profile.new(12, 0.11, 3.7, 60.0, 5, 0.16, 0.19)
	s[ToolSwing.Style.SAW] = Profile.new(22, 0.025, 5.0, 14.0, 6, 0.14, 0.08, true)
	s[ToolSwing.Style.GRAPPLE] = s[ToolSwing.Style.SAW]
	s[ToolSwing.Style.TABLET] = s[ToolSwing.Style.AXE]
	_table = s
