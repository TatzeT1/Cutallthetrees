class_name ForestChunkView
extends RefCounted
## Darstellung eines geladenen Wald-Chunks im [ForestStreamer] (Knoten werden
## wiederverwendet; aus forest_streamer.gd ausgelagert, Dateigrenze).

var key: Vector2i = Vector2i.ZERO
var built: ForestChunkBuilder.Built
var mids: Array[MultiMeshInstance3D] = []
## Fern-Daten je Baumart (M5.5b, gleiche Silhouette wie Nah/Mittel): Puffer und Ränge fließen
## in die Fern-Gruppe ([ForestFar]); der Chunk hat dafür keine eigenen Knoten mehr.
var far_bufs: Array[PackedFloat32Array] = []
## true: Die Mittel-Modelle sind dran (Gruppen-Modus von [ForestFar]), sonst das Fern-Modell.
var use_mid: bool = true
var stumps: Array[MultiMeshInstance3D] = []
var logs: MultiMeshInstance3D
var unders: Array[MultiMeshInstance3D] = []
var rocks: Array[MultiMeshInstance3D] = []
## Nachwuchs-Schicht (Mittel- und Fern-Modell) und ihre Ränge (relativ, aufsteigend).
var plant_mid: MultiMeshInstance3D
var plant_buf: PackedFloat32Array = PackedFloat32Array()
var plant_asc: PackedFloat64Array = PackedFloat64Array()
## Geschriebene Ränge (absteigend) je Mittel- bzw. Fern-Gruppe.
var mid_ranks: Array[PackedFloat64Array] = []
var far_ranks: Array[PackedFloat64Array] = []
## Stumpf-Ränge (aufsteigend) und davor so viele von Hand gefällte (immer sichtbar).
var stump_ranks: Array[PackedFloat64Array] = []
var stump_hand: PackedInt32Array = PackedInt32Array()
var log_ranks: PackedFloat64Array = PackedFloat64Array()
var log_hand: int = 0
## true: Die Puffer enthalten Ausschlüsse (Hand, Nah) und müssen ggf. neu geschrieben
## werden, wenn diese sich ändern.
var custom: bool = false
## true: Die Shader-Werte der Fall-Welle sind gesetzt (zurücksetzen, wenn nichts mehr fällt).
var wave_on: bool = false


func all_nodes() -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	out.append_array(mids)
	out.append_array(stumps)
	out.append(logs)
	out.append_array(unders)
	out.append_array(rocks)
	out.append(plant_mid)
	return out
