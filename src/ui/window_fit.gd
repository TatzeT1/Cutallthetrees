class_name WindowFit
extends RefCounted
## Passform für Fenster, die in einem Overlay zentriert stehen (Kasino, Kartentisch, Inventar,
## Einstellungen): Ist die Mindestgröße des Fensters größer als der Platz im Overlay, wird es
## gleichmäßig verkleinert (Skalierung um die Mitte), statt über den Rand zu ragen. Das gilt auch
## für Inhalt mit festen Pixelmaßen (Roulette-Tisch). Vorbild ist `ShopWindow._fit()`, das statt
## der Skalierung Spalten und Breiten anpasst.

## Abstand zum Rand des Overlays.
const MARGIN: float = 16.0
## Kleinster Maßstab (darunter wäre nichts mehr lesbar).
const MIN_SCALE: float = 0.4


## Verbindet [param panel] mit [param host]: Das Fenster wird zentriert und bei Bedarf
## verkleinert, wenn sich Overlay oder Fenstergröße ändern, sein Inhalt wächst oder es sichtbar
## wird. [param panel] steht in einem schlichten `Control` (kein Container): Ein zentrierender
## Container würde sich auf die Mindestgröße des Fensters vergrößern und über den Rand ragen.
static func bind(host: Control, panel: Control, margin: float = MARGIN) -> void:
	var refit: Callable = func() -> void: apply(host, panel, margin)
	host.resized.connect(refit)
	host.visibility_changed.connect(refit)
	panel.minimum_size_changed.connect(refit)
	panel.ready.connect(refit)


## Maßstab (höchstens 1) für ein Fenster mit [param min_size] in [param avail].
static func scale_for(min_size: Vector2, avail: Vector2) -> float:
	if min_size.x <= 0.0 or min_size.y <= 0.0 or avail.x <= 0.0 or avail.y <= 0.0:
		return 1.0
	return clampf(minf(avail.x / min_size.x, avail.y / min_size.y), MIN_SCALE, 1.0)


## Fenster [param panel] in der Mitte des Overlays [param host] platzieren und skalieren.
static func apply(host: Control, panel: Control, margin: float = MARGIN) -> void:
	if not is_instance_valid(host) or not is_instance_valid(panel):
		return
	var min_size: Vector2 = panel.get_combined_minimum_size()
	var s: float = scale_for(min_size, host.size - Vector2(margin, margin) * 2.0)
	panel.size = min_size
	panel.pivot_offset = min_size * 0.5
	panel.position = (host.size - min_size) * 0.5
	panel.scale = Vector2(s, s)


## Sichtbares Rechteck von [param c] in Welt-/Bildschirmkoordinaten (mit Skalierung; anders als
## [method Control.get_global_rect]).
static func visual_rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)
