extends "res://tests/test_case.gd"

## Пресеты экспорта на месте: Web (играть по ссылке) и Android (debug-APK из CI).


func _presets() -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load("res://export_presets.cfg")
	return cf


func _find(cf: ConfigFile, platform: String) -> String:
	for sec in cf.get_sections():
		if not sec.ends_with(".options") and cf.get_value(sec, "platform", "") == platform:
			return sec
	return ""


func test_android_preset() -> bool:
	var cf := _presets()
	var sec := _find(cf, "Android")
	check(sec != "", "пресет Android есть")
	if sec == "":
		return ok()
	check_eq(cf.get_value(sec, "name"), "Android", "имя пресета — его ищет tools/ci_export_android.sh")
	var opt := sec + ".options"
	check_eq(cf.get_value(opt, "package/unique_name"), "com.badalov.planning", "имя пакета")
	check_eq(cf.get_value(opt, "gradle_build/use_gradle_build"), false, "сборка без Gradle — как в «Давлении»")
	check_eq(cf.get_value(opt, "architectures/arm64-v8a"), true, "arm64 для Pixel 9")
	for key in ["launcher_icons/main_192x192", "launcher_icons/adaptive_foreground_432x432", "launcher_icons/adaptive_background_432x432"]:
		var path := String(cf.get_value(opt, key, ""))
		check(FileAccess.file_exists(path), "иконка %s: %s" % [key, path])
	return ok()


func test_web_preset() -> bool:
	var cf := _presets()
	check(_find(cf, "Web") != "", "пресет Web есть")
	return ok()
