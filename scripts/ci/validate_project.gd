extends SceneTree

## Headless project integrity check for CI.
## Run with: godot --headless --path . --script res://scripts/ci/validate_project.gd

const SCRIPT_DIRS: PackedStringArray = ["scripts", "tests"]
const SCENE_ROOT: String = "res://scenes"
const SHADER_ROOT: String = "res://assets"


func _initialize() -> void:
	var failures: Array[String] = []
	var script_paths: Array[String] = []
	for dir_name: String in SCRIPT_DIRS:
		var root_dir: String = "res://".path_join(dir_name)
		if DirAccess.dir_exists_absolute(root_dir):
			script_paths.append_array(_collect_files(root_dir, ".gd"))
	script_paths.sort()

	var scene_paths: Array[String] = _collect_files(SCENE_ROOT, ".tscn")
	var shader_paths: Array[String] = _collect_files(SHADER_ROOT, ".gdshader")

	if script_paths.is_empty():
		failures.append("No .gd scripts found under %s" % ", ".join(SCRIPT_DIRS))
	if scene_paths.is_empty():
		failures.append("No .tscn scenes found under %s" % SCENE_ROOT)

	for path: String in script_paths:
		var res: Resource = ResourceLoader.load(path)
		if res == null or not (res is GDScript):
			failures.append("Failed to load GDScript: %s" % path)
			continue
		var gd_script: GDScript = res as GDScript
		if not gd_script.can_instantiate():
			failures.append("GDScript failed validation (cannot instantiate): %s" % path)

	for path: String in scene_paths:
		var res: Resource = ResourceLoader.load(path)
		if res == null or not (res is PackedScene):
			failures.append("Failed to load PackedScene: %s" % path)
			continue
		var packed: PackedScene = res as PackedScene
		if not packed.can_instantiate():
			failures.append("PackedScene cannot instantiate: %s" % path)
			continue
		var instance: Node = packed.instantiate()
		if instance == null:
			failures.append("PackedScene.instantiate() returned null: %s" % path)
		else:
			instance.free()

	for path: String in shader_paths:
		var res: Resource = ResourceLoader.load(path)
		if res == null or not (res is Shader):
			failures.append("Failed to load Shader: %s" % path)

	var autoload_count: int = _validate_autoloads(failures)

	var main_scene_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene_path.is_empty() or not ResourceLoader.exists(main_scene_path):
		failures.append("Invalid main_scene setting: %s" % main_scene_path)

	if not failures.is_empty():
		for msg: String in failures:
			push_error(msg)
		printerr("CI validation failed with %d error(s)." % failures.size())
		quit(1)
		return

	print("CI validation passed: %d scripts, %d scenes, %d shaders, %d autoloads." % [
		script_paths.size(),
		scene_paths.size(),
		shader_paths.size(),
		autoload_count,
	])
	quit(0)


func _validate_autoloads(failures: Array[String]) -> int:
	var count: int = 0
	for prop: Dictionary in ProjectSettings.get_property_list():
		var prop_name: String = str(prop.get("name", ""))
		if not prop_name.begins_with("autoload/"):
			continue
		count += 1
		var raw_path: String = str(ProjectSettings.get_setting(prop_name, ""))
		var target_path: String = raw_path.trim_prefix("*")
		if target_path.is_empty() or not ResourceLoader.exists(target_path):
			failures.append("Invalid autoload %s -> %s" % [prop_name, raw_path])
			continue
		if ResourceLoader.load(target_path) == null:
			failures.append("Failed to load autoload %s -> %s" % [prop_name, target_path])
	return count


func _collect_files(root_dir: String, extension: String) -> Array[String]:
	var results: Array[String] = []
	_scan_dir(root_dir, extension, results)
	results.sort()
	return results


func _scan_dir(dir_path: String, extension: String, out_files: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_scan_dir(full_path, extension, out_files)
			elif entry.ends_with(extension):
				out_files.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
