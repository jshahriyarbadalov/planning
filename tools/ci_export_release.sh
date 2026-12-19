#!/bin/sh
# Релизный AAB для Google Play (Gradle-сборка). Аргументы: путь_к_godot путь_к_aab код_версии имя_версии
# Нужны: JAVA_HOME (JDK 17), ANDROID_HOME, шаблоны экспорта 4.7.2 с android_source.zip.
# Ключ загрузки берётся из окружения (секреты GitHub), в репозитории его нет:
#   UPLOAD_KEYSTORE_BASE64, UPLOAD_KEYSTORE_PASSWORD, UPLOAD_KEY_ALIAS
# Без секретов AAB подписывается временным ключом — только чтобы проверить сборку
# (такой файл в Play загружать нельзя, имя у него с суффиксом -check).
set -e
GODOT="$1"
OUT="$2"
CODE="$3"
NAME="$4"
mkdir -p "$(dirname "$OUT")"
KS="$RUNNER_TEMP/upload.keystore"
[ -n "$RUNNER_TEMP" ] || KS="/tmp/upload.keystore"
if [ -n "$UPLOAD_KEYSTORE_BASE64" ]; then
  echo "$UPLOAD_KEYSTORE_BASE64" | base64 -d > "$KS"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KS"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$UPLOAD_KEY_ALIAS"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$UPLOAD_KEYSTORE_PASSWORD"
else
  echo "Секретов ключа нет — проверочная сборка с временным ключом"
  rm -f "$KS"
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KS" -storepass checkcheck -alias check \
    -keypass checkcheck -keyalg RSA -validity 1000 -dname "CN=Check" >/dev/null 2>&1
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KS"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="check"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="checkcheck"
fi
# пути SDK/JDK в настройки редактора (как в ci_export_android.sh)
"$GODOT" --headless --editor --quit >/dev/null 2>&1 || true
ES=$(ls "$HOME"/.config/godot/editor_settings-4*.tres | head -1)
grep -v -e '^export/android/android_sdk_path' -e '^export/android/java_sdk_path' "$ES" > "$ES.tmp"
{
  cat "$ES.tmp"
  echo "export/android/android_sdk_path = \"$ANDROID_HOME\""
  echo "export/android/java_sdk_path = \"$JAVA_HOME\""
} > "$ES"
rm "$ES.tmp"
# версия: код растёт с каждой сборкой, имя — из тега
sed -i -e "/^\[preset.2.options\]/,\$ s/^version\/code=.*/version\/code=$CODE/" \
       -e "/^\[preset.2.options\]/,\$ s/^version\/name=.*/version\/name=\"$NAME\"/" export_presets.cfg
# шаблон Gradle-сборки в res://android/build (не коммитим, ставим в CI).
# Флаг установки работает только вместе с --export-*.
rm -rf android
"$GODOT" --headless --install-android-build-template --export-release "Android Release" "$OUT"
test -f "$OUT"
# Названия под значком по языку пишет Godot из config/name_localized, но только для
# своего списка языков — азербайджанского там нет. Кладём values-az в шаблон сами
# и собираем ещё раз (шаблон уже стоит, Godot его не перезаписывает).
AZ=$(sed -n 's/^"az": "\(.*\)",\{0,1\}$/\1/p' project.godot | head -1)
if [ -n "$AZ" ]; then
  mkdir -p android/build/res/values-az
  printf '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n\t<string name="godot_project_name_string">%s</string>\n</resources>\n' "$AZ" \
    > android/build/res/values-az/godot_project_name_string.xml
  rm -f "$OUT"
  "$GODOT" --headless --export-release "Android Release" "$OUT"
  test -f "$OUT"
fi
rm -f "$KS"
echo "AAB: $OUT"
