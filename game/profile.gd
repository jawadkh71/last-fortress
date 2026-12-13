extends RefCounted

const SCHEMA = 2
const Campaign = preload("res://game/progression/campaign.gd")
const Guide = preload("res://game/field_guide.gd")
var paths: Array[String]
var state := {"revision":0, "best":0, "speed_unlocked":false, "checkpoint":{},
	"music":0.63, "sfx":0.76, "haptics":true, "reduced_motion":false}
var recovered := false
var unreadable := false

func _init(filename: String = "fortress-v1") -> void:
	paths = ["user://" + filename + ".json", "user://" + filename + ".new", "user://" + filename + ".bak"]

func load_latest() -> void:
	var valid := false
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var candidate := _read(path)
		if candidate.is_empty():
			recovered = true
			continue
		valid = true
		if candidate.revision >= state.revision:
			state.merge(candidate, true)
	unreadable = not valid and recovered
	Campaign.migrate(state)
	if not state.has("guide"): state.guide = {}
	Guide.migrate(state)
	state.effects = clampi(int(state.get("effects",1)),0,2)
	state.frame_rate = 30 if int(state.get("frame_rate",60))==30 else 60
	state.camera_shake = bool(state.get("camera_shake",true))

func _read(path: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var envelope = parser.data
	if not envelope is Dictionary or int(envelope.get("schema", 0)) not in [1,SCHEMA] or not envelope.get("payload") is String:
		return {}
	var payload: String = envelope.payload
	if payload.sha256_text() != envelope.get("checksum"):
		return {}
	if parser.parse(payload) != OK:
		return {}
	var record = parser.data
	if not record is Dictionary or not record.get("revision") is float or not record.get("checkpoint") is Dictionary:
		return {}
	for key in ["best", "music", "sfx"]:
		if not record.get(key) is float:
			return {}
	for key in ["speed_unlocked", "haptics", "reduced_motion"]:
		if not record.get(key) is bool:
			return {}
	if record.has("campaign") and (not record.campaign is Dictionary or not record.campaign.get("seals") is float or record.campaign.seals < 0 or not record.campaign.get("research") is Dictionary):
		return {}
	return record

func commit(next: Dictionary = {}) -> bool:
	if unreadable:
		return false
	var stranded := _read(paths[1]) if FileAccess.file_exists(paths[1]) else {}
	if not stranded.is_empty():
		if not _promote():
			return false
	var candidate := (state if next.is_empty() else next).duplicate(true)
	candidate.revision = int(state.revision) + 1
	var body := JSON.stringify(candidate,"",true,true)
	var stage := FileAccess.open(paths[1], FileAccess.WRITE)
	if stage == null:
		return false
	stage.store_string(JSON.stringify({"schema":SCHEMA, "checksum":body.sha256_text(), "payload":body}))
	stage.flush()
	var status := stage.get_error()
	stage.close()
	if status != OK or _read(paths[1]).is_empty():
		return false
	state = candidate
	_promote()
	return true

func _promote() -> bool:
	var primary := ProjectSettings.globalize_path(paths[0])
	var staging := ProjectSettings.globalize_path(paths[1])
	var backup := ProjectSettings.globalize_path(paths[2])
	if FileAccess.file_exists(paths[0]):
		if not _read(paths[0]).is_empty():
			if FileAccess.file_exists(paths[2]) and DirAccess.remove_absolute(backup) != OK:
				return false
			if DirAccess.rename_absolute(primary, backup) != OK:
				return false
		elif DirAccess.remove_absolute(primary) != OK:
			return false
	return DirAccess.rename_absolute(staging, primary) == OK

func allow_confirmed_recovery() -> bool:
	# Keep damaged records readable for recovery while giving a confirmed reset a clean profile.
	for path in paths:
		if FileAccess.file_exists(path):
			var archived := path + ".damaged-" + str(Time.get_ticks_usec())
			if DirAccess.rename_absolute(ProjectSettings.globalize_path(path),ProjectSettings.globalize_path(archived)) != OK:
				return false
	unreadable = false
	return true
