class_name CommandResult
extends RefCounted
## Ergebnis von [method GameSession.apply] (M5.6 Koop-Fundament): angenommen oder abgelehnt
## mit Grund, dazu die Nutzdaten des Befehls (z. B. gefällte Bäume eines Schlags) und die
## Ereignisse, die er ausgelöst hat. Alles JSON-tauglich (Bestätigung an den Absender, M6.5).

## Gründe für eine Ablehnung.
const BAD_COMMAND: String = "bad_command"
const UNKNOWN_PLAYER: String = "unknown_player"
const FINISHED: String = "finished"
const NO_TREE: String = "no_tree"
const OUT_OF_RANGE: String = "out_of_range"
const NOT_POSSIBLE: String = "not_possible"
const MIRROR: String = "mirror"

var ok: bool = false
## Grund der Ablehnung ("" bei Erfolg).
var reason: String = ""
## Laufende Nummer des Befehls (vom Absender).
var seq: int = 0
## Nutzdaten (je Befehlstyp, siehe [method GameSession.apply]).
var data: Dictionary = {}
## Vom Befehl ausgelöste Ereignisse ([GameEvent]).
var events: Array[Dictionary] = []


static func fail(p_reason: String, p_seq: int = 0) -> CommandResult:
	var r: CommandResult = CommandResult.new()
	r.reason = p_reason
	r.seq = p_seq
	return r


## Zahl aus [member data] (0, wenn sie fehlt).
func number(key: String) -> float:
	var v: Variant = data.get(key, 0.0)
	return v if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else 0.0


func to_dict() -> Dictionary:
	return {"ok": ok, "reason": reason, "seq": seq, "data": data}
