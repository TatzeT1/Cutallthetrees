class_name FactorySalvage
extends RefCounted
## Inhalt beim Abriss (M5.9 Paket F/D; `docs/HOLZWIRTSCHAFT.md` 7.5): Was in Lagern, Puffern und
## auf Bändern der abgerissenen Teile liegt, geht ins nächste Lager im Umkreis von
## [constant RADIUS_M] m mit Platz (Abstand, dann ID); der Rest wird abgeschrieben (Ticker
## „Bestandsbereinigung“). Reine Logik ohne Nodes.
##
## Ablauf in zwei Schritten, weil die Item-Simulation die Teile erst beim Umbau
## ([method FactoryWorks.changed]) vergisst: [method harvest] liest den Inhalt, solange die
## Simulation noch die alten Knoten kennt (die Karte ist schon geändert), [method relocate] legt
## ihn nach dem Umbau in die verbleibenden Lager.

## Umkreis in m um die Mitte des abgerissenen Teils.
const RADIUS_M: float = 50.0


## Inhalt eines abgerissenen Teils.
class Load:
	extends RefCounted
	## Mitte des Teils in m (Weltraster der Karte).
	var at: Vector2i = Vector2i.ZERO
	## Teile als Codes (Gut | Etikett << 12).
	var codes: PackedInt32Array = []
	## Nicht umlagerbarer Inhalt (Annahme-Lose), wird abgeschrieben.
	var lost: int = 0


## Ergebnis von [method relocate].
class Result:
	extends RefCounted
	var moved: int = 0
	var written_off: int = 0


## Liest den Inhalt der abgerissenen Teile [param rows] (Zeilen von [method
## FactoryMap.Part.to_array]) aus der Simulation; Lager werden dabei geleert.
static func harvest(w: FactoryWorks, rows: Array[Array]) -> Array[Load]:
	var out: Array[Load] = []
	for row: Array in rows:
		var part: FactoryMap.Part = FactoryMap.Part.from_array(row)
		if part == null:
			continue
		var pd: DefsFactory3.PartDef = w.fd.part(part.type)
		if pd == null:
			continue
		var l: Load = Load.new()
		l.at = FactoryMap.center_m(pd, part)
		_read(w, part, l)
		if not l.codes.is_empty() or l.lost > 0:
			out.append(l)
	return out


static func _read(w: FactoryWorks, part: FactoryMap.Part, l: Load) -> void:
	var sim: FactorySim = w.sim
	var slot: int = sim.slot_of.get(part.id, -1)
	if slot < 0:
		_read_belt(w, part.id, l)
		return
	match sim.n_kind[slot]:
		FactorySim.K_STORE:
			var goods: PackedInt32Array = PackedInt32Array()
			var tags: PackedByteArray = PackedByteArray()
			sim.take_codes(part.id, sim.store_count(part.id), goods, tags)
			for i: int in goods.size():
				l.codes.append(goods[i] | (tags[i] << 12))
		FactorySim.K_MACHINE:
			var tag: int = sim.m_tag[slot]
			var inside: Dictionary = sim.part_contents(part.id)
			var keys: Array = inside.keys()
			keys.sort()
			for g: Variant in keys:
				var code: int = sim.code_of(g as String, tag)
				for _k: int in inside[g] as int:
					l.codes.append(code)
		FactorySim.K_INTAKE:
			for n: Variant in sim.part_contents(part.id).values():
				l.lost += n as int
		_:
			if sim.n_buf[slot] >= 0:
				l.codes.append(sim.n_buf[slot])


## Teile auf dem Band [param id] (jede Spur), noch im alten Netz.
static func _read_belt(w: FactoryWorks, id: int, l: Load) -> void:
	var segs: FactorySegments = w.sim.segs
	var seen: Dictionary[int, bool] = {}
	for lane: int in FactoryNet.MAX_LANES:
		var seg: FactoryNet.Segment = w.net.segment_of_belt(id, lane)
		if seg == null or seen.has(seg.id):
			continue
		seen[seg.id] = true
		var sl: int = segs.slot_of.get(seg.id, -1)
		if sl < 0:
			continue
		var ps: PackedInt32Array = segs.positions(sl)
		var bl: PackedInt32Array = segs.belts[sl]
		var ln: PackedInt32Array = segs.belt_len[sl]
		var la: PackedInt32Array = segs.belt_lane[sl]
		var bi: int = 0
		var start: int = 0
		for i: int in range(ps.size() - 1, -1, -1):
			while bi < bl.size() - 1 and ps[i] >= start + ln[bi]:
				start += ln[bi]
				bi += 1
			if bl[bi] == id and la[bi] == lane:
				l.codes.append(segs.items[sl][i])


## Legt den Inhalt [param loads] in die verbleibenden Lager (nach dem Umbau der Simulation).
static func relocate(w: FactoryWorks, loads: Array[Load]) -> Result:
	var r: Result = Result.new()
	var stores: Array[Dictionary] = []
	for id: int in w.map.ids():
		var p: FactoryMap.Part = w.map.part(id)
		var pd: DefsFactory3.PartDef = w.fd.part(p.type)
		if pd != null and pd.kind == DefsFactory3.KIND_STORAGE:
			stores.append({"id": id, "at": FactoryMap.center_m(pd, p)})
	for l: Load in loads:
		r.written_off += l.lost
		var near: Array[int] = _nearest(stores, l.at)
		for code: int in l.codes:
			var good: String = w.sim.good_of(code)
			var done: bool = false
			for sid: int in near:
				if w.sim.store_add(sid, good, 1, code >> 12) == 1:
					done = true
					break
			if done:
				r.moved += 1
			else:
				r.written_off += 1
	return r


## IDs der Lager im Umkreis, nächstes zuerst (bei gleichem Abstand die kleinere ID).
static func _nearest(stores: Array[Dictionary], at: Vector2i) -> Array[int]:
	var cand: Array[Vector3i] = []
	for s: Dictionary in stores:
		var c: Vector2i = s["at"]
		var d2: int = (c.x - at.x) * (c.x - at.x) + (c.y - at.y) * (c.y - at.y)
		if float(d2) <= RADIUS_M * RADIUS_M:
			cand.append(Vector3i(d2, s["id"] as int, 0))
	cand.sort_custom(
		func(a: Vector3i, b: Vector3i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y)
	)
	var out: Array[int] = []
	for c: Vector3i in cand:
		out.append(c.y)
	return out
