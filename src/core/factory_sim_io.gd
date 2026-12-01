class_name FactorySimIO
extends RefCounted
## Zustand der Item-Simulation als JSON-Dictionary und SHA-256-Digest (M5.9 Teil 1, Paket B;
## `docs/HOLZWIRTSCHAFT.md` 9.6, 9.7). Nur Ganzzahlen und Texte; das Laden ist tolerant
## (kaputte Zeilen werden übersprungen) und setzt voraus, dass Teile und Netz schon stimmen.


## Zustand von [param sim].
static func to_dict(sim: FactorySim) -> Dictionary:
	var seg_rows: Array = []
	for sg: FactoryNet.Segment in sim.net.segments:
		var sl: int = sim.segs.slot_of.get(sg.id, -1)
		if sl >= 0:
			seg_rows.append(sim.segs.row(sl))
	var rows: Array = []
	for id: int in sim.node_ids:
		rows.append(_node_row(sim, sim.slot_of[id]))
	var hist: Array = []
	for h: PackedInt32Array in sim.st_hist:
		hist.append(Array(h))
	return {
		"tick": sim.tick_no,
		"seg": seg_rows,
		"nodes": rows,
		"power": sim.power.to_dict(),
		"stats":
		{
			"cur": Array(sim.st_cur),
			"tot": Array(sim.st_tot),
			"hist": hist,
			"pos": sim.st_pos,
			"filled": sim.st_filled,
		},
	}


static func _node_row(sim: FactorySim, s: int) -> Array:
	var extra: Array = []
	var kind: int = sim.n_kind[s]
	if kind == FactorySim.K_MACHINE:
		var r: int = sim.m_rec[s]
		extra = [
			sim.fd.recipes[r].id if r >= 0 else "",
			sim.m_run[s],
			sim.m_prog[s],
			sim.m_tag[s],
			sim.m_in0[s],
			sim.m_in1[s],
			sim.m_outm[s],
			sim.m_outs[s],
			Array(sim.m_tagq[s]),
		]
	elif kind == FactorySim.K_STORE:
		extra = (sim.n_obj[s] as FactoryNodes.Store).row()
	elif kind == FactorySim.K_INTAKE:
		extra = (sim.n_obj[s] as FactoryNodes.Intake).row()
	return [
		sim.n_id[s],
		sim.n_ptr[s],
		sim.n_buf[s],
		[sim.n_ibuf[s * 5], sim.n_ibuf[s * 5 + 2], sim.n_ibuf[s * 5 + 3]],
		sim.n_spill[s],
		extra,
	]


## SHA-256 (Hex) über [method to_dict].
static func digest(sim: FactorySim) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(JSON.stringify(to_dict(sim), "", true).to_utf8_buffer())
	return ctx.finish().hex_encode()


## Lädt [param v] in die frische Simulation [param sim].
static func load_dict(sim: FactorySim, v: Variant) -> void:
	if typeof(v) != TYPE_DICTIONARY:
		return
	var d: Dictionary = v
	sim.tick_no = maxi(_i(d.get("tick", 0)), 0)
	var segs: Variant = d.get("seg", [])
	if typeof(segs) == TYPE_ARRAY:
		for r: Variant in segs as Array:
			_load_seg(sim, r)
	var rows: Variant = d.get("nodes", [])
	if typeof(rows) == TYPE_ARRAY:
		for r: Variant in rows as Array:
			_load_node(sim, r)
	sim.power.load_dict(d.get("power", {}))
	var st: Variant = d.get("stats", {})
	if typeof(st) == TYPE_DICTIONARY:
		_load_stats(sim, st as Dictionary)


static func _i(v: Variant) -> int:
	var n: int = FactoryMap.as_int(v)
	return 0 if n == FactoryMap.BAD_INT else n


static func _load_seg(sim: FactorySim, r: Variant) -> void:
	if typeof(r) != TYPE_ARRAY or (r as Array).size() != 4:
		return
	var a: Array = r
	var sl: int = sim.segs.slot_of.get(_i(a[0]), -1)
	if sl < 0 or _i(a[1]) != sim.segs.len_u[sl]:
		return
	if typeof(a[2]) == TYPE_ARRAY and typeof(a[3]) == TYPE_ARRAY:
		sim.segs.load_row(sl, a[2] as Array, a[3] as Array)


static func _load_node(sim: FactorySim, r: Variant) -> void:
	if typeof(r) != TYPE_ARRAY or (r as Array).size() != 6:
		return
	var a: Array = r
	var s: int = sim.slot_of.get(_i(a[0]), -1)
	if s < 0:
		return
	sim.n_ptr[s] = maxi(_i(a[1]), 0)
	var buf: int = FactoryMap.as_int(a[2])
	sim.n_buf[s] = buf if buf != FactoryMap.BAD_INT else -1
	if typeof(a[3]) == TYPE_ARRAY and (a[3] as Array).size() == 3:
		var ib: Array = a[3]
		sim.n_ibuf[s * 5] = _ibuf(ib[0])
		sim.n_ibuf[s * 5 + 2] = _ibuf(ib[1])
		sim.n_ibuf[s * 5 + 3] = _ibuf(ib[2])
	sim.n_spill[s] = maxi(_i(a[4]), 0)
	if typeof(a[5]) != TYPE_ARRAY:
		return
	var extra: Array = a[5]
	var kind: int = sim.n_kind[s]
	if kind == FactorySim.K_MACHINE:
		_load_machine(sim, s, extra)
	elif kind == FactorySim.K_STORE:
		(sim.n_obj[s] as FactoryNodes.Store).load_row(extra)
	elif kind == FactorySim.K_INTAKE:
		(sim.n_obj[s] as FactoryNodes.Intake).load_row(extra)


static func _ibuf(v: Variant) -> int:
	var n: int = FactoryMap.as_int(v)
	return n if n != FactoryMap.BAD_INT else -1


static func _load_machine(sim: FactorySim, s: int, e: Array) -> void:
	if e.size() != 9 or typeof(e[0]) != TYPE_STRING or typeof(e[8]) != TYPE_ARRAY:
		return
	var r: int = sim.rt.index_of(e[0] as String)
	if r < 0 or r != sim.m_rec[s]:
		return
	sim.m_run[s] = clampi(_i(e[1]), 0, 1)
	sim.m_prog[s] = maxi(_i(e[2]), 0)
	sim.m_tag[s] = clampi(_i(e[3]), 0, 255)
	sim.m_in0[s] = clampi(_i(e[4]), 0, sim.rt.cap0[r])
	sim.m_in1[s] = clampi(_i(e[5]), 0, sim.rt.cap1[r])
	sim.m_outm[s] = clampi(_i(e[6]), 0, sim.rt.capm[r])
	sim.m_outs[s] = clampi(_i(e[7]), 0, sim.rt.caps[r])
	var q: PackedByteArray = PackedByteArray()
	for t: Variant in e[8] as Array:
		q.append(clampi(_i(t), 0, 255))
	sim.m_tagq[s] = q


static func _load_stats(sim: FactorySim, st: Dictionary) -> void:
	_fill_i32(st.get("cur", []), sim.st_cur)
	var tot: Variant = st.get("tot", [])
	if typeof(tot) == TYPE_ARRAY:
		var t: Array = tot
		for i: int in mini(t.size(), sim.st_tot.size()):
			sim.st_tot[i] = _i(t[i])
	var hist: Variant = st.get("hist", [])
	if typeof(hist) == TYPE_ARRAY:
		var h: Array = hist
		for i: int in mini(h.size(), sim.st_hist.size()):
			_fill_i32(h[i], sim.st_hist[i])
	sim.st_pos = clampi(_i(st.get("pos", 0)), 0, FactorySim.HIST - 1)
	sim.st_filled = clampi(_i(st.get("filled", 0)), 0, FactorySim.HIST)


static func _fill_i32(src: Variant, dst: PackedInt32Array) -> void:
	if typeof(src) != TYPE_ARRAY:
		return
	var a: Array = src
	for i: int in mini(a.size(), dst.size()):
		dst[i] = _i(a[i])
