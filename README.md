# Draggle

Нативная чёрная панель в вырезе MacBook. Клик по центру открывает плеер. В настройках можно включить дополнительные функции по отдельности.

[Скачать последний выпуск для Apple Silicon](https://github.com/tnaumovv/Draggle/releases/latest). Требуется macOS 14.6 или новее. Распакуйте ZIP, перенесите Draggle.app в «Программы» и откройте. В первом запуске вы выбираете плеер и оформление. Для управления Apple Music или Spotify macOS может запросить автоматизацию выбранного плеера. Сборки подписаны ad hoc, без нотариальной заверки Apple.

## Сборка

Установите Xcode с Metal Toolchain и выполните `scripts/build-app.sh`. Приложение появится в `build/Draggle.app`. Производственный проект находится в `AtollBase/DynamicIsland.xcodeproj`.

Первый выпуск — **v0.5**. После успешных проверок каждого нового изменения в main GitHub Actions публикует следующий выпуск (v0.6, v0.7 и далее). Версия ZIP, тег и версия приложения совпадают.

Основа — [Atoll 3.1.0](https://github.com/Ebullioscopic/Atoll). Логотип Draggle создан для этого проекта. [Лицензия](AtollBase/LICENSE) и [сведения об авторах](AtollBase/NOTICE).
