# Seamless Loading & Intro System (NxServ-inspired)

Двухкомпонентная синхронизированная система бесшовного входа для Garry's Mod (`MilitaryRP / ft-2-0-test`, `DarkRP`, `Helix`).

## Структура проекта

1. `loading_screen/` — веб-экран для `sv_loadingurl`:
   - `index.html`, `style.css`, `script.js`, `config.js`
   - Адаптивная фоновая видеосетка / слайдшоу с затемнением и виньеткой (плюс процедурный fallback-фон)
   - Центральный минималистичный логотип в квадратной рамке (`13.7037vh` — совпадает по размеру с Lua-оверлеем `148 * ScrH() / 1080`)
   - Нижняя панель: статус (`SetStatusChanged`), прогресс-бар (`SetFilesTotal` / `SetFilesNeeded`), информация о сервере/карте (`GameDetails`) и бегущая новостная строка
   - Финальная анимация: при получении статуса `"Sending client info..."` или `"Starting Lua..."` квадрат логотипа плавно заливается акцентным цветом (`#e63946`), а экран переходит в тёмную вуаль (`#0b0c10`) для бесшовной передачи управления клиентскому Lua.

2. `seamless_intro/` — серверный и клиентский Lua-аддон (также установлен в `D:\sborkaftbackup\ft-2-0-test\garrysmod\addons\seamless_intro`):
   - `lua/autorun/sh_intro_config.lua` — единый конфиг координат камеры, цветов, текстов и таймингов
   - `lua/autorun/server/sv_intro.lua` — синхронизация готовности клиента и персонажа (`MilitaryRP CharacterSystem`, `DarkRP`, `Helix`, `Sandbox`), защита от урона/движения на время заставки, админ-команды
   - `lua/autorun/client/cl_intro.lua` — мгновенный перехват первого кадра (`DrawOverlay`), размытие мира в реальном времени (`pp/blurscreen` + `render.UpdateScreenEffectTexture()`), плавный облет камеры (`CalcView`), скрытие HUD (`HUDShouldDraw`) и 2.5-секундный выход в игру или меню выбора персонажа с удалением всех временных хуков (`hook.Remove`).

## Установка и настройка

### 1. Веб-экран (`sv_loadingurl`)
1. Разместите содержимое папки `loading_screen/` на вашем веб-сервере (например, `https://yourdomain.com/loading/`).
2. В `server.cfg` укажите:
   ```cfg
   sv_loadingurl "https://yourdomain.com/loading/"
   ```
3. Настройте `loading_screen/config.js`:
   - `mediaSlides` — добавьте пути к вашим `.webm`/`.mp4` роликам или скриншотам карт
   - `newsTicker` — отредактируйте бегущую новостную строку
   - `accentColor` / `backgroundColor` — при изменении продублируйте те же RGB-значения в `sh_intro_config.lua`.
4. Чтобы заменить логотип на собственную картинку, замените блок `<div id="logo-mark">` в `loading_screen/index.html` на `<img src="your_logo.png">`, а в `sh_intro_config.lua` укажите `LogoMaterial = "путь/к/вашему_лого.png"`.

### 2. Настройка координат камеры в игре
Зайдите на сервер с правами администратора, подлетите в `noclip` в нужную точку над картой и введите в консоль:
- `seamless_intro_getpos` — выведет готовый блок `StartPos` / `EndPos` / `StartAng` / `EndAng` для вставки в `Camera.MapPresets` в `sh_intro_config.lua`.
- `seamless_intro_preview` — запустит тестовый проигрыш всей заставки и плавного выхода прямо в игре без переподключения.
