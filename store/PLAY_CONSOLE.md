# Выкладка «Планировки» в Google Play — по шагам

Путь тот же, что у «Давления» (`master-pressure/store/PLAY_CONSOLE.md`).

## 0. Один раз: ключ загрузки (ключ подписи хранит Google — Play App Signing)
Ключ создаётся на компьютере владельца и попадает только в секреты GitHub репо planning:
`UPLOAD_KEYSTORE_BASE64`, `UPLOAD_KEYSTORE_PASSWORD`, `UPLOAD_KEY_ALIAS`.
Файл ключа и пароль хранить в менеджере паролей. В репозиторий не класть.
Отдельный ключ для этой игры, не ключ «Давления».

## 1. Сборка AAB
- Проверочная: GitHub → Actions → release → Run workflow (ветка develop) → через ~8 минут в артефактах `floor-plan-1.0.0-dev.N.aab`.
- Релиз: тег `v1.0.0` на main → AAB прикрепляется к релизу GitHub.
Суффикс `-check` значит, что секретов нет и файл подписан временным ключом — такой не загружать.

## 2. Создать приложение
Play Console → Create app: имя «Планировка», язык по умолчанию — русский, Game, Free.
Пакет задаётся первой загрузкой AAB: `com.badalov.planirovka` — потом не меняется.

## 3. Настройка приложения (Dashboard → Set up your app)
| Раздел | Ответ |
|---|---|
| Privacy policy | URL из `store/ru-RU/listing.md` |
| App access | Всё доступно без входа |
| Ads | Нет рекламы |
| Content rating | Категория «Игры»; насилия, страха, азарта, нецензурной лексики, наркотиков, секса нет; пользователи не общаются, нет покупок, нет передачи местоположения. Ожидаемо: 3+ / PEGI 3 / Everyone |
| Target audience | 13+ (не выбирать возраст до 13 — иначе программа «Для семьи» с доп. требованиями) |
| News app | Нет |
| Data safety | Не собирает и не передаёт данные. Шифрование при передаче — не применимо. Удаление — вместе с приложением |
| Government app / Financial / Health | Нет |
| Category | Игры → Головоломки; контакты из `listing.md` |

## 4. Страница магазина
Тексты — `store/<язык>/listing.md` (ru-RU по умолчанию, плюс en-US и az-AZ как переводы).

| Поле в Play Console | Файл | Размер |
|---|---|---|
| Значок приложения | `store/icon_512.png` (один на все языки) | 512×512 PNG |
| Картинка для описания (баннер) | `store/<язык>/feature_graphic.png` | 1024×500, без альфы |
| Скриншоты телефона | `store/<язык>/phone/1_order … 6_3d.png` | 1080×1920 |

Загружать по порядку 1→6. Скриншоты планшета не обязательны — пока не делали.

Пересобрать графику (нужны xvfb и godot):
```
for l in ru en az; do xvfb-run -a -s "-screen 0 900x1640x24" godot --rendering-driver opengl3 --resolution 900x1600 -s tools/store_shots.gd -- /tmp/store_raw $l; done
python3 tools/make_store_screens.py /tmp/store_raw store
python3 tools/make_store_icon.py 512 store/icon_512.png
python3 tools/make_store_banner.py /tmp/store_raw/ru_1_order.png store/icon_512.png store/ru-RU/feature_graphic.png ru   # и az-AZ/az, en-US/en
```

## 5. Закрытый тест (обязателен для новых личных аккаунтов)
Testing → Closed testing → Create track → Testers: ≥ 12 человек (лучше 15–20). Загрузить AAB, выпустить на проверку. Тестеры ставят игру по ссылке «opt-in».
Доступ к продакшену: ≥ 12 тестеров непрерывно ≥ 14 дней, затем Apply for production.
Если аккаунт тот же, что у «Давления», и он уже прошёл это требование — уточнить в Console, нужен ли тест снова (не подтверждено).

## 6. Обновления
Каждый запуск release даёт новый versionCode (100 + номер запуска) — загружать в тот же трек.
