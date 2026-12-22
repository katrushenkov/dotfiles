# Hammerspoon (перенесено из ~/CLAUDE.md, 2026-12-05)

Общее (Hyper = CapsLock, обязательные настройки, reload, хоткеи) — в `~/.local/src/datagrip/private/claude/macos.md` (глобальный CLAUDE.md на Mac).

## Hyper: `hyper_f18.lua`

- Глобальный `hyperF18`. CapsLock → F18 через `hidutil --matching` (на каждый HID-сервис, вместе с Fn→Ctrl). Пока F18 зажат, активен `hs.hotkey.modal`. Тап короче 0.3 с = Escape.
- Хоткеи: `bindHyper(key, fn)` или `bindHyper(mods, key, fn)`. Hyper видит только Hammerspoon.
- Глобальный `hidutil property --set` (без `--matching`) не работает: маппинги отдельных устройств имеют приоритет.
- Маппинг переприменяется после сна и при появлении новой клавиатуры (опрос `hidutil list --ndjson` каждые 10 с; `hs.usb.watcher` не видит Bluetooth). Вручную: `hs -c 'hyperF18.reapply()'`.
- Если понадобится Hyper системно (OmniWM, Raycast), запасной вариант — Karabiner-Elements. Его DriverKit-драйвер остался в системе, он безвреден, удалять только через Uninstall в переустановленном Karabiner.

## Подвохи `hs.task`

- Без streaming-колбэка вывод больше ~64 КБ вешает процесс. Фильтруй в `sh -c '… | grep'`.
- Объект task без ссылки соберёт GC. Запускай через `require("util").task(path, args, onDone)`: задача хранится до завершения. В `hyper_f18.lua` свой `runTask`, он не допускает повторного запуска по имени.
- Путь к `omniwmctl` задан один раз, в `util.OMNIWMCTL`; `init.lua` и `chooser_items.lua` берут его оттуда.

## Chooser (Hyper+X, `text_chooser.lua`)

- Записи в `chooser_items.lua`, файл перечитывается при каждом открытии.
- Типы записей: `paste`, `shell`, `open`, `app`, `fn` (без типа вставляется `text`). Плейсхолдеры: `{date}`, `{time}`, `{datetime}`, `{clipboard}`, `{input[:подсказка]}`.
- Enter вставляет, ⌥Enter копирует, ⇧Enter набирает посимвольно. ⌘Enter до колбэка не доходит.
- Поиск идёт и по subText. Частые записи поднимаются наверх (`hs.settings` `textChooser.usage`, сброс `textChooser.resetUsage()`).
- `pasteText` глобальный, живёт здесь.

## Раскладка по приложениям (`input_by_app.lua`, 2026-12-05)

- Глобальный `inputByApp`. Каждое приложение (по bundle ID) помнит последнюю раскладку, при активации она восстанавливается. Новому приложению ставится US (`DEFAULT`).
- Hyper+Space сразу сохраняет успешно выбранную раскладку. Системные смены раскладки отслеживаются через единственный `hs.keycodes.inputSourceChanged` и записываются только для активной сессии приложения. Если сохранённый источник больше недоступен, используется US.
- Память хранится в `hs.settings` (`inputByApp.memory`). Отладка: `inputByApp.dump()`, сброс: `inputByApp.reset()`.
- `force` задаёт приложению фиксированную раскладку (popup пикеров — US), `ignore` исключает его совсем. Не переключай раскладку перед открытием popup: смена запишется за исходным приложением.

## Окна приложений и reload

- Hyper+E запускает `doom-mac` или фокусирует последнее окно Emacs через OmniWM. Без доступного окна запрашивает графический фрейм через `emacsclient`.
- Hyper+Return открывает OS-окно Kitty через сокет; если сокет недоступен, отправляет ⌘N после подтверждения фокуса Kitty.
- Hyper+Shift+S меняет Scratchpad у конкретного окна по OmniWM ID. Навигация OmniWM ограничивает автоповтор, пока выполняется предыдущая команда.
- Autoreload проверяет синтаксис всех Lua-модулей конфигурации перед reload. `chooser_items.lua` по-прежнему читается при открытии chooser.
