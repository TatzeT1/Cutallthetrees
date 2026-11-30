class_name WorldOrigin
extends RefCounted
## Gleitender Render-Ursprung (M5.5 Teil 1, Konzept `docs/FREIE_WELT.md` 1.2). Reine Logik.
##
## Auf der GPU sind Positionen `float32`; 1.000 km vom Ursprung entfernt löst das nur noch
## ~6 cm auf, zu Fuß zittert dann alles. Deshalb rechnet die Core-Logik in **Weltmetern**
## (`float`, 64 bit, als getrennte Skalare – `Vector3` ist 32 bit) und nur `src/world/` in
## lokalen Render-Koordinaten:
##
##   p_lokal = p_welt − Ursprung
##
## Der Ursprung liegt immer auf einem Raster von [constant CELL] Metern (Periode der späteren
## Detailkachel, damit gekachelte Texturen nicht springen) und wird verlagert, sobald der
## Spieler mehr als [constant REBASE_DISTANCE] vom Render-Ursprung entfernt ist. Shader
## bekommen den Ursprung in ganzen Zellen ([method cells]), damit er in `float32` exakt ist.

## Rasterweite des Ursprungs (m).
const CELL: float = 2048.0
## Ab dieser waagerechten Entfernung vom Render-Ursprung wird verlagert (m).
const REBASE_DISTANCE: float = 3000.0

## Ursprung in Weltmetern (Vielfache von [constant CELL]).
var x: float = 0.0
var z: float = 0.0


## Ursprung in ganzen Rasterzellen (für Shader-Uniforms).
func cells() -> Vector2i:
	return Vector2i(roundi(x / CELL), roundi(z / CELL))


## Lokale Render-Koordinate zu einer Weltkoordinate (x, z); y bleibt.
func to_local(wx: float, wy: float, wz: float) -> Vector3:
	return Vector3(wx - x, wy, wz - z)


## Weltkoordinate (x, z) einer lokalen Position, in 64 bit.
func world_x(local: Vector3) -> float:
	return float(local.x) + x


func world_z(local: Vector3) -> float:
	return float(local.z) + z


## Setzt den Ursprung auf die Rasterzelle, die (wx, wz) am nächsten liegt. Gibt die
## Verschiebung der lokalen Koordinaten zurück (neu − alt; jede lokale Position muss um
## −Ergebnis verschoben werden).
func recenter(wx: float, wz: float) -> Vector3:
	var nx: float = snappedf(wx, CELL)
	var nz: float = snappedf(wz, CELL)
	var delta: Vector3 = Vector3(nx - x, 0.0, nz - z)
	x = nx
	z = nz
	return delta


## true, wenn die lokale Position [param local] so weit vom Render-Ursprung entfernt ist,
## dass verlagert werden soll.
func needs_rebase(local: Vector3) -> bool:
	return Vector2(local.x, local.z).length() > REBASE_DISTANCE


## Verlagert, falls nötig, auf die Zelle unter der lokalen Position [param local]. Gibt die
## Verschiebung zurück (Vector3.ZERO, wenn nichts zu tun war).
func maybe_rebase(local: Vector3) -> Vector3:
	if not needs_rebase(local):
		return Vector3.ZERO
	return recenter(world_x(local), world_z(local))


func reset() -> void:
	x = 0.0
	z = 0.0
