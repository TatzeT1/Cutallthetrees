class_name FactorySimBuild
extends RefCounted
## Aufbau und Umbau der Item-Simulation (M5.9 Teil 1, Paket B): Knoten und Segmente aus Netz und
## Teilen anlegen, verdrahten, bei Netzänderungen Teile umsetzen. Ausgelagert aus [FactorySim].


static func sync(sim: FactorySim, p_net: FactoryNet, full: bool) -> void:
	sim.net = p_net
	var removed: PackedInt64Array = PackedInt64Array() if full else sim.net.last_removed
	var added: PackedInt64Array = PackedInt64Array()
	if full:
		for sg: FactoryNet.Segment in sim.net.segments:
			added.append(sg.id)
	else:
		added = sim.net.last_added
	var moved: Array[PackedInt32Array] = []
	for sid: int in removed:
		_drop_segment(sim, sid, moved)
	for sid: int in added:
		_drop_segment(sim, sid, moved)
	_sync_nodes(sim)
	sim.power.rebuild(sim.map)
	sim.phi = sim.power.phi_arr
	_assign_power(sim)
	for sid: int in added:
		_add_segment(sim, sid)
	_relocate(sim, moved)
	if not added.is_empty() or not removed.is_empty() or full:
		_build_junctions(sim)
	sim.work.fill(1)
	sim.segs.wake_all()


static func _assign_power(sim: FactorySim) -> void:
	for id: int in sim.node_ids:
		var s: int = sim.slot_of[id]
		if sim.n_kind[s] == FactorySim.K_MACHINE:
			sim.m_net[s] = sim.power.net_index(id)
			var p: FactoryMap.Part = sim.map.part(id)
			var def: DefsFactory3.PartDef = sim.fd.part(p.type)
			sim.m_pow[s] = sim.power.machine_kw(def.power_kw, p.shift)
			sim.m_hand[s] = FactoryNodes.idiv(def.unpowered_pct * 1024, 100)
		elif sim.n_kind[s] == FactorySim.K_PLANT:
			sim.n_aux[s] = sim.power.plant_index(id)


static func _drop_segment(sim: FactorySim, sid: int, moved: Array[PackedInt32Array]) -> void:
	var seg: FactoryNet.Segment = sim.known.get(sid)
	if seg == null:
		return
	_wire(sim, seg, false)
	var sl: int = sim.segs.slot_of.get(sid, -1)
	if sl >= 0:
		var ps: PackedInt32Array = sim.segs.positions(sl)
		var bl: PackedInt32Array = sim.segs.belts[sl]
		var ln: PackedInt32Array = sim.segs.belt_len[sl]
		var la: PackedInt32Array = sim.segs.belt_lane[sl]
		var bi: int = 0
		var start: int = 0
		for i: int in range(ps.size() - 1, -1, -1):
			while bi < bl.size() - 1 and ps[i] >= start + ln[bi]:
				start += ln[bi]
				bi += 1
			moved.append(PackedInt32Array([bl[bi], la[bi], ps[i] - start, sim.segs.items[sl][i]]))
		sim.segs.release(sl)
	sim.known.erase(sid)


static func _add_segment(sim: FactorySim, sid: int) -> void:
	var seg: FactoryNet.Segment = sim.net.segment(sid)
	if seg == null:
		return
	sim.known[sid] = seg
	if not seg.is_link():
		var def: DefsFactory3.BeltDef = sim.fd.belt(seg.mk)
		var sl: int = sim.segs.alloc(sid, seg.len_u, def.speed_u if def != null else 1)
		sim.segs.belts[sl] = seg.belts.duplicate()
		sim.segs.belt_lane[sl] = seg.lanes.duplicate()
		var ln: PackedInt32Array = PackedInt32Array()
		for b: int in seg.belts:
			var p: FactoryMap.Part = sim.map.part(b)
			var pd: DefsFactory3.PartDef = sim.fd.part(p.type) if p != null else null
			ln.append(pd.len_u if pd != null else 0)
		sim.segs.belt_len[sl] = ln
		sim.segs.seg_src[sl] = sim.slot_of.get(seg.from_id, -1)
		sim.segs.seg_dst[sl] = sim.slot_of.get(seg.to_id, -1)
	_wire(sim, seg, true)


## Verdrahtet ([param on]) bzw. löst die Anschlüsse von [param seg] an den Knoten.
static func _wire(sim: FactorySim, seg: FactoryNet.Segment, on: bool) -> void:
	var sl: int = sim.segs.slot_of.get(seg.id, -1)
	var fs: int = sim.slot_of.get(seg.from_id, -1)
	var ts: int = sim.slot_of.get(seg.to_id, -1)
	var o: int = FactoryNet.PORT_NAMES.find(seg.from_port) - 5
	var ip: int = FactoryNet.PORT_NAMES.find(seg.to_port)
	var link: bool = seg.is_link()
	if fs >= 0 and o >= 0 and o < 4:
		if link:
			var want: int = ts * 8 + ip if ts >= 0 and ip >= 0 else -1
			if on:
				sim.n_lnk[fs * 4 + o] = want
			elif sim.n_lnk[fs * 4 + o] == want:
				sim.n_lnk[fs * 4 + o] = -1
		elif not on:
			if sim.n_out[fs * 4 + o] == sl:
				sim.n_out[fs * 4 + o] = -1
		else:
			sim.n_out[fs * 4 + o] = sl
	if ts >= 0 and ip >= 0 and ip < 5 and not link:
		if on:
			sim.n_in[ts * 5 + ip] = sl
		elif sim.n_in[ts * 5 + ip] == sl:
			sim.n_in[ts * 5 + ip] = -1


## Setzt Teile aus entfernten Segmenten auf die neuen Segmente um.
static func _relocate(sim: FactorySim, moved: Array[PackedInt32Array]) -> void:
	var per: Dictionary[int, Array] = {}
	var order: PackedInt32Array = PackedInt32Array()
	for m: PackedInt32Array in moved:
		var seg: FactoryNet.Segment = sim.net.segment_of_belt(m[0], m[1])
		if seg == null:
			continue
		var sl: int = sim.segs.slot_of.get(seg.id, -1)
		if sl < 0:
			continue
		var start: int = 0
		var bl: PackedInt32Array = sim.segs.belts[sl]
		for i: int in bl.size():
			if bl[i] == m[0] and sim.segs.belt_lane[sl][i] == m[1]:
				break
			start += sim.segs.belt_len[sl][i]
		if not per.has(sl):
			per[sl] = []
			order.append(sl)
		(per[sl] as Array).append(Vector2i(start + m[2], m[3]))
	for sl: int in order:
		var list: Array = per[sl]
		list.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool: return a.x > b.x or (a.x == b.x and a.y < b.y)
		)
		var codes: PackedInt32Array = PackedInt32Array()
		var pos: PackedInt32Array = PackedInt32Array()
		for v: Vector2i in list:
			pos.append(v.x)
			codes.append(v.y)
		sim.segs.load_items(sl, codes, pos)


## Übergänge zwischen Bandstufen: Segment A endet an einem Band, an dem Segment B beginnt.
static func _build_junctions(sim: FactorySim) -> void:
	sim.junc_a = PackedInt32Array()
	sim.junc_b = PackedInt32Array()
	for seg: FactoryNet.Segment in sim.net.segments:
		if seg.is_link() or seg.to_id < 0 or sim.slot_of.has(seg.to_id):
			continue
		var p: FactoryMap.Part = sim.map.part(seg.to_id)
		var pd: DefsFactory3.PartDef = sim.fd.part(p.type) if p != null else null
		if pd == null or not pd.is_belt():
			continue
		for l: int in pd.lanes.size():
			if pd.lanes[l][0] != seg.to_port:
				continue
			var b: FactoryNet.Segment = sim.net.segment_of_belt(seg.to_id, l)
			var a: int = sim.segs.slot_of.get(seg.id, -1)
			var bs: int = sim.segs.slot_of.get(b.id, -1) if b != null else -1
			if a >= 0 and bs >= 0:
				sim.junc_a.append(a)
				sim.junc_b.append(bs)


static func _new_slot(sim: FactorySim) -> int:
	var s: int
	if not sim.free_nodes.is_empty():
		s = sim.free_nodes[sim.free_nodes.size() - 1]
		sim.free_nodes.resize(sim.free_nodes.size() - 1)
	else:
		s = sim.n_id.size()
		sim.n_id.append(0)
		sim.n_kind.append(0)
		for i: int in 5:
			sim.n_in.append(-1)
			sim.n_ibuf.append(-1)
		for i: int in 4:
			sim.n_out.append(-1)
			sim.n_lnk.append(-1)
		sim.n_ptr.append(0)
		sim.segs.node_work.append(1)
		sim.segs.node_want.append(0)
		sim.n_buf.append(-1)
		sim.n_obj.append(null)
		sim.n_spill.append(0)
		sim.n_aux.append(-1)
		for arr: PackedInt32Array in [
			sim.m_rec,
			sim.m_run,
			sim.m_prog,
			sim.m_tag,
			sim.m_in0,
			sim.m_in1,
			sim.m_outm,
			sim.m_outs,
			sim.m_stat,
			sim.m_cnt,
			sim.m_net,
			sim.m_pow,
			sim.m_shift,
			sim.m_hand
		]:
			arr.append(0)
		sim.m_tagq.append(PackedByteArray())
	for i: int in 5:
		sim.n_in[s * 5 + i] = -1
		sim.n_ibuf[s * 5 + i] = -1
	for i: int in 4:
		sim.n_out[s * 4 + i] = -1
		sim.n_lnk[s * 4 + i] = -1
	sim.n_ptr[s] = 0
	sim.n_buf[s] = -1
	sim.n_obj[s] = null
	sim.n_spill[s] = 0
	sim.n_aux[s] = -1
	sim.work[s] = 1
	sim.want_out[s] = 0
	_reset_machine(sim, s)
	return s


static func _reset_machine(sim: FactorySim, s: int) -> void:
	sim.m_rec[s] = -1
	for arr: PackedInt32Array in [
		sim.m_run,
		sim.m_prog,
		sim.m_tag,
		sim.m_in0,
		sim.m_in1,
		sim.m_outm,
		sim.m_outs,
		sim.m_stat,
		sim.m_cnt,
		sim.m_pow
	]:
		arr[s] = 0
	sim.m_net[s] = -1
	sim.m_shift[s] = 100
	sim.m_tagq[s] = PackedByteArray()


static func _kind_of(def: DefsFactory3.PartDef) -> int:
	match def.kind:
		DefsFactory3.KIND_MACHINE:
			return FactorySim.K_MACHINE
		DefsFactory3.KIND_SPLITTER:
			return FactorySim.K_SPLIT
		DefsFactory3.KIND_OVERFLOW:
			return FactorySim.K_OVER
		DefsFactory3.KIND_SORTER:
			return FactorySim.K_SORT
		DefsFactory3.KIND_MERGER:
			return FactorySim.K_MERGE
		DefsFactory3.KIND_INTAKE:
			return FactorySim.K_INTAKE
		DefsFactory3.KIND_PLANT:
			return FactorySim.K_PLANT
	return FactorySim.K_STORE


## Gleicht die Knoten mit [member FactoryNet.nodes] ab (neu, entfernt, geändert).
static func _sync_nodes(sim: FactorySim) -> void:
	var ids: PackedInt32Array = sim.net.nodes
	var old: PackedInt32Array = sim.node_ids
	var i: int = 0
	var j: int = 0
	while i < old.size() or j < ids.size():
		if j >= ids.size() or (i < old.size() and old[i] < ids[j]):
			_free_node(sim, old[i])
			i += 1
		elif i >= old.size() or ids[j] < old[i]:
			_create_node(sim, ids[j])
			j += 1
		else:
			var p: FactoryMap.Part = sim.map.part(ids[j])
			if not p.same_as(sim.parts_cache.get(ids[j]) as FactoryMap.Part):
				_configure(sim, sim.slot_of[ids[j]], p)
				sim.parts_cache[ids[j]] = p.clone()
			i += 1
			j += 1
	sim.node_ids = ids.duplicate()
	sim.mach_order = PackedInt32Array()
	sim.node_order = PackedInt32Array()
	for id: int in sim.node_ids:
		var s: int = sim.slot_of[id]
		if sim.n_kind[s] == FactorySim.K_MACHINE or sim.n_kind[s] == FactorySim.K_PLANT:
			sim.mach_order.append(s)
		else:
			sim.node_order.append(s)


static func _free_node(sim: FactorySim, id: int) -> void:
	var s: int = sim.slot_of.get(id, -1)
	if s < 0:
		return
	sim.slot_of.erase(id)
	sim.parts_cache.erase(id)
	sim.n_id[s] = -1
	sim.n_obj[s] = null
	sim.free_nodes.append(s)


static func _create_node(sim: FactorySim, id: int) -> void:
	var p: FactoryMap.Part = sim.map.part(id)
	var def: DefsFactory3.PartDef = sim.fd.part(p.type)
	var s: int = _new_slot(sim)
	sim.slot_of[id] = s
	sim.n_id[s] = id
	sim.n_kind[s] = _kind_of(def)
	match sim.n_kind[s]:
		FactorySim.K_INTAKE:
			sim.n_obj[s] = FactoryNodes.Intake.new(
				def.buffer if def.buffer > 0 else sim.fd.intake_buffer, sim.fd.lot_stems
			)
		FactorySim.K_STORE:
			if def.kind == DefsFactory3.KIND_STATION:
				var per: int = maxi(
					FactoryNodes.idiv(
						def.buffer + FactorySim.STATION_STACKS - 1, FactorySim.STATION_STACKS
					),
					1
				)
				sim.n_obj[s] = FactoryNodes.Store.new(FactorySim.STATION_STACKS, per)
			else:
				var st: FactoryNodes.Store = FactoryNodes.Store.new(def.stacks, def.stack_size)
				st.market = def.market
				sim.n_obj[s] = st
	_configure(sim, s, p)
	sim.parts_cache[id] = p.clone()


## Übernimmt Rezept, Schicht und Filter von [param p] (Änderung des Rezepts leert die Puffer).
static func _configure(sim: FactorySim, s: int, p: FactoryMap.Part) -> void:
	var kind: int = sim.n_kind[s]
	if kind == FactorySim.K_MACHINE:
		var r: int = sim.rt.index_of(p.recipe)
		if r != sim.m_rec[s]:
			_reset_machine(sim, s)
			sim.m_rec[s] = r
		sim.m_shift[s] = p.shift
	elif kind == FactorySim.K_SORT:
		var cfg: FactorySim.SorterCfg = FactorySim.SorterCfg.new()
		if not p.filters.is_empty():
			for idx: int in 3:
				var f: String = p.filters[idx]
				if f == "":
					cfg.types[idx] = 0
				elif f == "*":
					cfg.types[idx] = 2
				elif f == "!":
					cfg.types[idx] = 3
				else:
					cfg.types[idx] = 1
					for g: String in f.split("|"):
						cfg.goods[idx].append(sim.fd.item_index(g))
		sim.n_obj[s] = cfg
