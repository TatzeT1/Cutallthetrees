class_name BaseKit
extends RefCounted
## Modul-Kit der Basis (Paket B8, `docs/PLAN_BASIS.md` 4.4): die Kit-Modelle
## `assets/models/base/base_s<N>_*.glb` als einzelne Meshes, je Stufe N = 1 bis 4. Fehlt ein
## Modell, gibt es null (die Darstellung lässt es dann aus).

const SUBDIR: String = "base/"
## Kantenlänge eines Moduls (m) und Höhe einer Wandlage (m).
const MODULE_M: float = 4.0
const LAYER_M: float = 3.0

static var _tris: Dictionary[Mesh, int] = {}


## Modell `base_s<stage>_<name>` (Stufe 1 bis 4); ohne Datei der Stufe 1 als Ersatz.
static func part(stage: int, part_name: String) -> Mesh:
	var m: Mesh = mesh("base_s%d_%s" % [stage, part_name])
	return m if m != null or stage == 1 else mesh("base_s1_%s" % part_name)


## Mesh des Modells [param model] (Dateiname ohne `.glb`); null, wenn es nicht existiert. Lädt
## über [FactoryMeshes] (Toon-Materialien wie die Bauteile).
static func mesh(model: String) -> Mesh:
	return FactoryMeshes.mesh(SUBDIR + model) if FactoryMeshes.exists(SUBDIR + model) else null


## Anzahl Dreiecke von [param m] (0 bei null).
static func tris(m: Mesh) -> int:
	if m == null:
		return 0
	if _tris.has(m):
		return _tris[m]
	var n: int = 0
	for i: int in m.get_surface_count():
		var arr: Array = m.surface_get_arrays(i)
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		if idx != null:
			n += roundi(float((idx as PackedInt32Array).size()) / 3.0)
		else:
			n += roundi(float((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3.0)
	_tris[m] = n
	return n
