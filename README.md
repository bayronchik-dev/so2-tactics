# SO2 Tactics

Мобильное приложение (Flutter) со сборником тактик по картам: режим
«Соревновательный» / «Союзники», сторона T/CT, категории закупа, пошаговые
инструкции, картинки и видео с таймингом.

## Структура репозитория

| Файл | Что внутри |
| --- | --- |
| `lib/main.dart` | модели (`GameMap`, `Tactic`), база `Db`, экраны карт/тактик, UI импорта |
| `lib/tactic_importer.dart` | выбор файла и парсинг TXT / PDF / DOCX в список пунктов |
| `lib/video_screen.dart` | экран открытия видео-момента по ссылке |
| `assets/tactics.json` | встроенная база карт и тактик |
| `.github/workflows/build.yml` | сборка APK в GitHub Actions и публикация в Releases |

Android-проект в репозитории не лежит: CI генерирует его командой
`flutter create --platforms=android`, копирует туда `lib/` и `assets/`,
добавляет зависимости и собирает APK.

## Импорт тактик

1. На экране карты выберите категорию (раскид, пистолетка, эко, …) и сторону.
2. Нажмите «Импорт (TXT, PDF, DOCX)» и выберите документ.
3. Проверьте название в диалоге (его можно поправить) и нажмите «Добавить».

Пункты тактики берутся из строк документа: чистится BOM, `\r\n`, лишние
пробелы, маркеры списков (`-`, `•`, `1.`, `2)`) и номера страниц; «рваные»
переносы строк из PDF склеиваются обратно в один пункт. TXT читается в UTF-8,
а если файл сохранён «Блокнотом» в cp1251 — он тоже распознаётся.

Импортированные тактики помечаются как пользовательские, хранятся в
`SharedPreferences` (ключ `custom_tactics_v1`) и удаляются кнопкой «Удалить»
в карточке. Ограничения: файл до 20 МБ, сканированный PDF без текстового слоя
не поддерживается (нужен OCR).

## Локальный запуск

```bash
flutter create --platforms=android --project-name so2_tactics app_build
rm -rf app_build/lib && cp -r lib app_build/lib
cp -r assets/. app_build/assets/
cd app_build
flutter pub add url_launcher "file_picker:^13.6.3" syncfusion_flutter_pdf docx_to_text shared_preferences
flutter run
```

Не забудьте объявить `assets/` и `assets/images/` в секции `flutter:` файла
`pubspec.yaml` (CI делает это через `sed`).
