class_name FactoryNet
extends RefCounted
## Graph des Werks (M5.9 Teil 1, Paket A; Konzept `docs/HOLZWIRTSCHAFT.md` 9.1, 9.2): aus den
## Teilen einer [FactoryMap] werden Knoten (Maschinen, Kraftwerke, Verteiler, Lager, Annahmen,
## Stationen) und Bandsegmente. Ein Segment ist die maximale Kette von Bandfeldern gleicher
## Stufe ohne Verzweigung zwischen zwei Knoten; direkt aneinanderstoßende Knoten verbindet ein
## Segment der Länge 0 (Link). Endet ein Segment an einem Band anderer Stufe, steht dessen
## Teil-ID als Gegenstelle ([member Segment.to_id] bzw. [member Segment.from_id]).
##
## Verbindung: Ein Ausgang liegt auf derselben Stelle (Meter, Höhe in cm) wie ein Eingang mit
## entgegengesetzter Normale. Segment-ID ([member Segment.id]) ist stabil und kanonisch:
## Bandsegment = 2 × (Teil-ID des ersten Bands × 4 + Spur), Link = 2 × (Teil-ID × 16 + Port) + 1.
## [method update] ergibt immer dasselbe wie [method build] (gleiche Segmente, gleiche Reihenfolge
## nach ID); es fasst nur betroffene Segmente neu zusammen.
##
## Deterministisch, ganzzahlig, ohne Nodes. Dictionaries dienen nur dem Nachschlagen.

## Alle Port-Namen in fester Reihenfolge (Eingänge, dann Ausgänge).
const PORT_NAMES: PackedStringArray = [
	"in",
	"in_2",
	"in_left",
	"in_side",
	"in_upper",
	"out_main",
	"out_left",
	"out_side",
	"out_upper",
]
## Spuren je Band-Teil höchstens.
const MAX_LANES: int = 4

## Knoten-IDs aufsteigend.
var nodes: PackedInt32Array = []
## Segmente nach [member Segment.id] aufsteigend.
var segments: Array[Segment] = []
## Revision der [FactoryMap] beim letzten Aufbau/Update.
var map_rev: int = 0
## Segment-IDs, die das letzte [method build]/[method update] neu angelegt oder verändert hat bzw.
## entfernt hat (aufsteigend); für die Simulation (Teile umsetzen).
var last_added: PackedInt64Array = []
var last_removed: PackedInt64Array = []

var _fd: DefsFactory3.Factory3Def
var _info: Dictionary[int, PartInfo] = {}
var _port_at: Dictionary[Vector3i, Array] = {}
var _segs: Dictionary[int, Segment] = {}
var _seg_ids: PackedInt64Array = []
var _seg_of_lane: Dictionary[int, int] = {}
var _seg_from: Dictionary[int, int] = {}
var _seg_to: Dictionary[int, int] = {}
var _new_ids: Array[int] = []


## Ein Port eines gesetzten Teils: Lage in Metern (x, z) und Höhe in cm, Außen-Normale (x, z).
class Port:
	extends RefCounted
	var part_id: int = 0
	var name: String = ""
	var pos: Vector3i = Vector3i.ZERO
	var normal: Vector2i = Vector2i.ZERO
	var is_input: bool = false


## Ein Bandsegment oder Link.
class Segment:
	extends RefCounted
	## Kanonische ID (siehe Kopf der Datei).
	var id: int = 0
	## Quelle: Knoten-ID (oder ID des Bands anderer Stufe) bzw. −1 (offenes Ende) und Port.
	var from_id: int = -1
	var from_port: String = ""
	## Ziel: Knoten-ID (oder ID des Bands anderer Stufe) bzw. −1 (offenes Ende) und Port.
	var to_id: int = -1
	var to_port: String = ""
	## Länge in Einheiten (Summe der Bandteile; Link 0).
	var len_u: int = 0
	## Bandstufe (Link 0).
	var mk: int = 0
	## Bandteile in Flussrichtung und die benutzte Spur je Teil.
	var belts: PackedInt32Array = []
	var lanes: PackedInt32Array = []

	func is_link() -> bool:
		return belts.is_empty()

	## Kurztext zum Vergleichen und für Digests.
	func signature() -> String:
		return (
			"%d|%d:%s>%d:%s|%d|%d|%s|%s"
			% [
				id,
				from_id,
				from_port,
				to_id,
				to_port,
				len_u,
				mk,
				FactoryNet.join_ints(belts),
				FactoryNet.join_ints(lanes)
			]
		)


## Was das Netz über ein Teil gemerkt hat (nötig, um entfernte Teile zu verarbeiten).
class PartInfo:
	extends RefCounted
	var is_belt: bool = false
	var is_node: bool = false
	var mk: int = 1
	var len_u: int = 0
	var ports: Array[Port] = []
	var lanes: Array[PackedStringArray] = []


## Zahlen mit Komma verbunden (für Signaturen).
static func join_ints(v: PackedInt32Array) -> String:
	var parts: PackedStringArray = []
	for n: int in v:
		parts.append(str(n))
	return ",".join(parts)


# --- Aufbau ----------------------------------------------------------------------------------


## Baut das Netz der Teile von [param map] komplett neu.
static func build(fd: DefsFactory3.Factory3Def, map: FactoryMap) -> FactoryNet:
	var n: FactoryNet = FactoryNet.new()
	n._fd = fd
	n.update(map, map.ids())
	return n


## Übernimmt die Änderungen an den Teilen [param changed_ids] (neu, entfernt oder verändert) in
## das Netz; Ergebnis wie [method build] auf [param map]. Nicht genannte Teile müssen
## unverändert sein.
func update(map: FactoryMap, changed_ids: PackedInt32Array) -> void:
	var dropped_sig: Dictionary[int, String] = {}
	var dirty: Dictionary[int, bool] = {}
	var work: Array[int] = []
	_new_ids = []
	for id: int in changed_ids:
		var old: PartInfo = _info.get(id)
		if old != null:
			_mark_peers(old.ports, dirty, work)
			_invalidate(id, old, dirty, work, dropped_sig)
			_deindex(id, old)
		_mark(id, dirty, work)
		var p: FactoryMap.Part = map.part(id)
		if p != null:
			var info: PartInfo = _make_info(p)
			_index(id, info)
			_mark_peers(info.ports, dirty, work)
	var i: int = 0
	while i < work.size():
		var wid: int = work[i]
		i += 1
		var winfo: PartInfo = _info.get(wid)
		if winfo != null:
			_invalidate(wid, winfo, dirty, work, dropped_sig)
	var ids: Array[int] = []
	ids.assign(work)
	ids.sort()
	_rebuild(ids)
	_finish(map, dropped_sig)


## Verwirft die Segmente, die Spuren oder Ports von Teil [param id] enthalten; die Bandteile
## verworfener Bandsegmente kommen auf die Arbeitsliste.
func _invalidate(
	id: int,
	info: PartInfo,
	dirty: Dictionary[int, bool],
	work: Array[int],
	dropped_sig: Dictionary[int, String]
) -> void:
	var hit: Array[int] = []
	for l: int in info.lanes.size():
		hit.append(_seg_of_lane.get(id * MAX_LANES + l, -1))
	for port: Port in info.ports:
		hit.append(_seg_registry(port).get(_pk(id, port.name), -1))
	for sid: int in hit:
		var s: Segment = _segs.get(sid)
		if s == null:
			continue
		for b: int in s.belts:
			_mark(b, dirty, work)
		_drop(sid, dropped_sig)


func _mark(id: int, dirty: Dictionary[int, bool], work: Array[int]) -> void:
	if not dirty.has(id):
		dirty[id] = true
		work.append(id)


func _mark_peers(ports: Array[Port], dirty: Dictionary[int, bool], work: Array[int]) -> void:
	for port: Port in ports:
		var q: Port = _peer(port)
		if q != null:
			_mark(q.part_id, dirty, work)


func _make_info(p: FactoryMap.Part) -> PartInfo:
	var info: PartInfo = PartInfo.new()
	var def: DefsFactory3.PartDef = _fd.part(p.type)
	if def == null:
		return info
	info.is_belt = def.is_belt()
	info.is_node = def.is_node()
	info.mk = p.mk
	info.len_u = def.len_u
	info.ports = ports_of(_fd, p)
	if def.is_belt():
		info.lanes = def.lanes.duplicate()
	return info


## Ports von [param p] in Weltlage, Eingänge zuerst in der Reihenfolge von [constant PORT_NAMES].
static func ports_of(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> Array[Port]:
	var out: Array[Port] = []
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return out
	var c: Vector2i = FactoryMap.center_m(def, p)
	var base_h: int = fd.level_height_cm(p.lvl)
	for name: String in PORT_NAMES:
		if not def.ports.has(name):
			continue
		var local: Vector2i = def.ports[name]
		var w: Vector2i = FactoryMap.rotate(local, p.rot)
		var port: Port = Port.new()
		port.part_id = p.id
		port.name = name
		port.pos = Vector3i(c.x + w.x, c.y + w.y, base_h + def.port_dh(name))
		port.normal = FactoryMap.rotate(DefsFactory3.normal_of(def.size, local), p.rot)
		port.is_input = DefsFactory3.is_input_port(name)
		out.append(port)
	return out


func _index(id: int, info: PartInfo) -> void:
	_info[id] = info
	for port: Port in info.ports:
		var list: Array = _port_at.get(port.pos, [])
		list.append(port)
		_port_at[port.pos] = list
	if info.is_node:
		nodes.insert(nodes.bsearch(id), id)


func _deindex(id: int, info: PartInfo) -> void:
	_info.erase(id)
	for port: Port in info.ports:
		var list: Array = _port_at.get(port.pos, [])
		list.erase(port)
		if list.is_empty():
			_port_at.erase(port.pos)
		else:
			_port_at[port.pos] = list
	if info.is_node:
		var i: int = nodes.bsearch(id)
		if i < nodes.size() and nodes[i] == id:
			nodes.remove_at(i)


## Gegenstelle von [param port]: ein Port mit entgegengesetzter Normale und Richtung an
## derselben Stelle, sonst null.
func _peer(port: Port) -> Port:
	var list: Array = _port_at.get(port.pos, [])
	for q: Port in list:
		if q.is_input != port.is_input and q.normal == -port.normal and q.part_id != port.part_id:
			return q
	return null


static func _pk(part_id: int, port: String) -> int:
	return part_id * 16 + PORT_NAMES.find(port)


func _seg_registry(port: Port) -> Dictionary[int, int]:
	return _seg_to if port.is_input else _seg_from


func _drop(sid: int, dropped_sig: Dictionary[int, String]) -> void:
	var s: Segment = _segs.get(sid)
	if s == null:
		return
	if not dropped_sig.has(sid):
		dropped_sig[sid] = s.signature()
	_segs.erase(sid)
	var i: int = _seg_ids.bsearch(sid)
	if i < _seg_ids.size() and _seg_ids[i] == sid:
		_seg_ids.remove_at(i)
	for k: int in s.belts.size():
		_seg_of_lane.erase(s.belts[k] * MAX_LANES + s.lanes[k])
	if s.from_id >= 0:
		_seg_from.erase(_pk(s.from_id, s.from_port))
	if s.to_id >= 0:
		_seg_to.erase(_pk(s.to_id, s.to_port))


func _add(s: Segment) -> void:
	_new_ids.append(s.id)
	_segs[s.id] = s
	_seg_ids.insert(_seg_ids.bsearch(s.id), s.id)
	for k: int in s.belts.size():
		_seg_of_lane[s.belts[k] * MAX_LANES + s.lanes[k]] = s.id
	if s.from_id >= 0:
		_seg_from[_pk(s.from_id, s.from_port)] = s.id
	if s.to_id >= 0:
		_seg_to[_pk(s.to_id, s.to_port)] = s.id


## Baut Bandsegmente und Links für die Teile [param ids] (aufsteigend) neu.
func _rebuild(ids: Array[int]) -> void:
	var lane_keys: Array[int] = []
	for id: int in ids:
		var info: PartInfo = _info.get(id)
		if info != null and info.is_belt:
			for l: int in info.lanes.size():
				lane_keys.append(id * MAX_LANES + l)
	var visited: Dictionary[int, bool] = {}
	for lk: int in lane_keys:
		if not visited.has(lk) and _is_start(lk):
			_walk(lk, visited)
	for lk: int in lane_keys:
		if not visited.has(lk):
			_walk(lk, visited)
	for id: int in ids:
		var info: PartInfo = _info.get(id)
		if info == null or not info.is_node:
			continue
		for port: Port in info.ports:
			if port.is_input or _seg_from.has(_pk(id, port.name)):
				continue
			var q: Port = _peer(port)
			if q == null:
				continue
			var qi: PartInfo = _info.get(q.part_id)
			if qi == null or not qi.is_node:
				continue
			var s: Segment = Segment.new()
			s.id = (_pk(id, port.name)) * 2 + 1
			s.from_id = id
			s.from_port = port.name
			s.to_id = q.part_id
			s.to_port = q.name
			_add(s)


func _lane_ports(lk: int) -> PackedStringArray:
	var info: PartInfo = _info[lk >> 2]
	return info.lanes[lk & 3]


func _lane_port(lk: int, input: bool) -> Port:
	var names: PackedStringArray = _lane_ports(lk)
	var want: String = names[0] if input else names[1]
	for port: Port in (_info[lk >> 2] as PartInfo).ports:
		if port.name == want:
			return port
	return null


## Spur, die an [param port] (Band-Teil) anschließt, oder −1.
func _lane_of_port(port: Port) -> int:
	var info: PartInfo = _info.get(port.part_id)
	if info == null or not info.is_belt:
		return -1
	for l: int in info.lanes.size():
		if info.lanes[l][0 if port.is_input else 1] == port.name:
			return port.part_id * MAX_LANES + l
	return -1


## Vorgänger-Spur (Band gleicher Stufe) oder −1.
func _prev_lane(lk: int) -> int:
	var q: Port = _peer(_lane_port(lk, true))
	if q == null:
		return -1
	var pl: int = _lane_of_port(q)
	if pl < 0 or (_info[pl >> 2] as PartInfo).mk != (_info[lk >> 2] as PartInfo).mk:
		return -1
	return pl


func _next_lane(lk: int) -> int:
	var q: Port = _peer(_lane_port(lk, false))
	if q == null:
		return -1
	var nl: int = _lane_of_port(q)
	if nl < 0 or (_info[nl >> 2] as PartInfo).mk != (_info[lk >> 2] as PartInfo).mk:
		return -1
	return nl


func _is_start(lk: int) -> bool:
	return _prev_lane(lk) < 0


func _walk(start: int, visited: Dictionary[int, bool]) -> void:
	var s: Segment = Segment.new()
	var mk: int = (_info[start >> 2] as PartInfo).mk
	s.id = start * 2
	s.mk = mk
	var lk: int = start
	while lk >= 0 and not visited.has(lk) and not _seg_of_lane.has(lk):
		visited[lk] = true
		var info: PartInfo = _info[lk >> 2]
		s.belts.append(lk >> 2)
		s.lanes.append(lk & 3)
		s.len_u += info.len_u
		lk = _next_lane(lk)
	var first_in: Port = _lane_port(start, true)
	var last: int = s.belts[s.belts.size() - 1] * MAX_LANES + s.lanes[s.lanes.size() - 1]
	var last_out: Port = _lane_port(last, false)
	var src: Port = _peer(first_in)
	if src != null:
		s.from_id = src.part_id
		s.from_port = src.name
	var dst: Port = _peer(last_out)
	if dst != null:
		s.to_id = dst.part_id
		s.to_port = dst.name
	_add(s)


func _finish(map: FactoryMap, dropped_sig: Dictionary[int, String]) -> void:
	segments = []
	for id: int in _seg_ids:
		segments.append(_segs[id])
	map_rev = map.rev
	last_added = PackedInt64Array()
	last_removed = PackedInt64Array()
	var gone: Array[int] = []
	for sid: int in dropped_sig.keys():
		gone.append(sid)
	gone.sort()
	for sid: int in gone:
		if not _segs.has(sid):
			last_removed.append(sid)
	for sid: int in _new_ids:
		var s: Segment = _segs.get(sid)
		if s != null and not (dropped_sig.has(sid) and dropped_sig[sid] == s.signature()):
			last_added.append(sid)
	last_added.sort()


# --- Abfragen --------------------------------------------------------------------------------


## Segment mit der ID [param id] oder null.
func segment(id: int) -> Segment:
	return _segs.get(id)


## Segment, das am Ausgang [param port] von Teil [param part_id] beginnt, oder null (offen).
func segment_from(part_id: int, port: String) -> Segment:
	return _segs.get(_seg_from.get(_pk(part_id, port), -1))


## Segment, das am Eingang [param port] von Teil [param part_id] endet, oder null.
func segment_into(part_id: int, port: String) -> Segment:
	return _segs.get(_seg_to.get(_pk(part_id, port), -1))


## Segment, das die Spur [param lane] des Band-Teils [param part_id] enthält, oder null.
func segment_of_belt(part_id: int, lane: int = 0) -> Segment:
	return _segs.get(_seg_of_lane.get(part_id * MAX_LANES + lane, -1))


## true, wenn Teil [param part_id] ein Knoten ist.
func is_node(part_id: int) -> bool:
	var info: PartInfo = _info.get(part_id)
	return info != null and info.is_node


## Ports von Teil [param part_id] in Weltlage (leer, wenn unbekannt).
func ports_at(part_id: int) -> Array[Port]:
	var info: PartInfo = _info.get(part_id)
	var out: Array[Port] = []
	if info != null:
		out.assign(info.ports)
	return out


## Verbundener Gegen-Port von [param port] (Teil und Name) oder null.
func peer_of(port: Port) -> Port:
	return _peer(port)


## Text über alle Knoten und Segmente: gleich genau dann, wenn die Netze gleich sind.
func signature() -> String:
	var parts: PackedStringArray = []
	parts.append("nodes:" + join_ints(nodes))
	for s: Segment in segments:
		parts.append(s.signature())
	return "\n".join(parts)
