## Writes what a playtester does as JSON lines, one file per launch. Local only: nothing is sent.
## Each line is flushed at once, so closing or crashing the game keeps everything so far.
## tools/playtest/summary.py turns these files into a report.
extends RefCounted

var path := ""  ## where the file really is, for showing to the player; "" if it can't be written
var _file: FileAccess


## Playtest builds log next to the .exe so testers can find it; the project logs to user://.
static func default_dirs() -> Array:
	var dirs := ["user://playtest_logs"]
	if OS.has_feature("playtest"):  # set by the export preset
		dirs.push_front(OS.get_executable_path().get_base_dir().path_join("playtest_logs"))
	return dirs


func _init(dirs: Array = default_dirs()) -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	for dir in dirs:
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			continue
		var p: String = dir.path_join("playtest_%s.jsonl" % stamp)
		_file = FileAccess.open(p, FileAccess.WRITE)
		if _file != null:
			path = ProjectSettings.globalize_path(p)
			return


func add(event: String, fields: Dictionary = {}) -> void:
	if _file == null:
		return
	var line := {"event": event, "sec": snappedf(Time.get_ticks_msec() / 1000.0, 0.1)}
	line.merge(fields)
	_file.store_line(JSON.stringify(line, "", false))
	_file.flush()
