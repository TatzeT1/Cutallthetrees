class_name SpikeFrameLog
extends RefCounted
## Schreibt pro Frame eine CSV-Zeile (Frame-Time-Log) nach user://.

const HEADER: String = (
	"time_s,frame_ms,fps,visible_triangles,triangles,draw_calls,objects,"
	+ "visible_trees,cleared_pct,zoom,lod,scenario"
)

var path: String = ""
var lines_written: int = 0
var _file: FileAccess
var _last_flush_ms: int = 0


func open(file_path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	_file = FileAccess.open(file_path, FileAccess.WRITE)
	if _file == null:
		push_warning("Frame-Log nicht schreibbar: %s" % file_path)
		return false
	path = file_path
	_file.store_line(HEADER)
	return true


func is_open() -> bool:
	return _file != null


func log_frame(row: PackedStringArray) -> void:
	if _file == null:
		return
	_file.store_line(",".join(row))
	lines_written += 1
	var now: int = Time.get_ticks_msec()
	if now - _last_flush_ms > 1000:
		_file.flush()
		_last_flush_ms = now


func close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null
