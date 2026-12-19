extends "res://tests/test_case.gd"

## Пресеты экспорта на месте: Web (играть по ссылке), Android (debug-APK из CI)
## и Android Release (AAB для Google Play, P-18).


func _presets() -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load("res://export_presets.cfg")
	return cf


func _find(cf: ConfigFile, platform: String, name: String = "") -> String:
	for sec in cf.get_sections():
		if not sec.ends_with(".options") and cf.get_value(sec, "platform", "") == platform:
			if name == "" or cf.get_value(sec, "name", "") == name:
				return sec
	return ""


func test_android_preset() -> bool:
	var cf := _presets()
	var sec := _find(cf, "Android", "Android")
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



## Релиз для Google Play: Gradle → AAB, подпись ключом загрузки из секретов CI,
## обе 32/64-битные ARM, свой пакет (прототип и релиз стоят на телефоне рядом),
## имя — из названия проекта по языку; ключей и паролей в файле нет.
func test_release_preset() -> bool:
	var cf := _presets()
	var sec := _find(cf, "Android", "Android Release")
	check(sec != "", "пресет Android Release есть")
	if sec == "":
		return ok()
	check_eq(sec, "preset.2", "индекс — его правит tools/ci_export_release.sh")
	var opt := sec + ".options"
	check_eq(cf.get_value(opt, "gradle_build/use_gradle_build"), true, "Gradle")
	check_eq(cf.get_value(opt, "gradle_build/export_format"), 1, "формат AAB")
	check_eq(cf.get_value(opt, "package/unique_name"), "com.badalov.planirovka", "пакет релиза")
	check(cf.get_value(opt, "package/unique_name") != cf.get_value("preset.1.options", "package/unique_name"), "пакет не как у прототипа")
	check_eq(cf.get_value(opt, "package/name"), "", "имя — из config/name и name_localized")
	check_eq(cf.get_value(opt, "package/signed"), true, "подписан")
	check(cf.get_value(opt, "architectures/arm64-v8a") and cf.get_value(opt, "architectures/armeabi-v7a"), "arm64 и armv7")
	check_eq(cf.get_value(opt, "permissions/vibrate"), true, "вибрация — только она")
	for key in ["keystore/release", "keystore/release_user", "keystore/release_password"]:
		check_eq(String(cf.get_value(opt, key, "")), "", "секрета %s в файле нет" % key)
	for key in ["launcher_icons/main_192x192", "launcher_icons/adaptive_foreground_432x432", "launcher_icons/adaptive_background_432x432", "launcher_icons/adaptive_monochrome_432x432"]:
		var path := String(cf.get_value(opt, key, ""))
		check(FileAccess.file_exists(path), "иконка %s: %s" % [key, path])
	var names = ProjectSettings.get_setting("application/config/name_localized", {})
	check_eq(names.get("en", ""), "Floor Plan", "имя en")
	check_eq(names.get("az", ""), "Layihələndirmə", "имя az (values-az кладёт ci_export_release.sh)")
	check_eq(names.get("ru", ""), "Планировка", "имя ru")
	check_eq(ProjectSettings.get_setting("application/config/name"), "Floor Plan", "имя по умолчанию — для остальных языков")
	return ok()
