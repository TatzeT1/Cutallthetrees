class_name BuildSpace
extends RefCounted
## Ort, an dem gebaut wird (Paket B8): Elternknoten für Ghost und Kreise, Render-Ursprung, Spieler,
## Boden und Eingabe-Freigabe. Der Bau-Modus ([BuildMode]) kennt nur diese Schnittstelle; die
## Basis ([BaseWorld]) füllt sie mit ebenem Raumboden (Höhe 0, Ursprung 0).

## Knoten, unter dem Ghost und Kreise hängen (sie leben und sterben mit dem Ort).
var parent: Node3D = null
var origin: WorldOrigin = WorldOrigin.new()
var rig: PlayerRig = null
## Bodenhöhe (x, z) → m; ohne Angabe flach auf 0.
var ground: Callable = Callable()
## Frei für Eingaben? `func() -> bool`.
var input_ok: Callable = Callable()


func input_enabled() -> bool:
	return input_ok.is_valid() and input_ok.call()


## Bodenhöhe an (x, z).
func height(wx: float, wz: float) -> float:
	return ground.call(wx, wz) if ground.is_valid() else 0.0
