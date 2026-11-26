--[[
    Seamless Intro — Общая конфигурация (Client + Server)
    Цвета и размеры логотипа синхронизированы с loading_screen/config.js
]]

if SERVER then
    AddCSLuaFile()
end

SeamlessIntro = SeamlessIntro or {}

SeamlessIntro.Config = {
    -- =========================================================================
    -- РЕЖИМ ИГРЫ И СИНХРОНИЗАЦИЯ
    -- =========================================================================
    -- "auto"       — автоопределение (MilitaryRP/CharacterSystem -> Helix -> DarkRP -> Sandbox)
    -- "militaryrp" — сборка ft-2-0-test с CharacterSystem
    -- "darkrp"     — ожидание спавна игрока в DarkRP
    -- "helix"      — интеграция с Helix (см. HelixExitTarget ниже)
    -- "sandbox"    — ожидание PlayerInitialSpawn / PlayerSpawn
    Gamemode = "auto",

    -- Куда выходить при работе с CharacterSystem (MilitaryRP) или Helix:
    -- "char_menu"       — плавно растворить заставку в меню выбора персонажа
    -- "character_spawn" — держать заставку до выбора и спавна персонажа в мире
    MilitaryRPExitTarget = "char_menu",
    HelixExitTarget = "char_menu",

    -- В MilitaryRP: после выбора персонажа в CharacterSystem запускать плавный
    -- облет и пикирование камеры в глаза игрока вместо чёрного ScreenFade
    SeamlessCharSpawnSwoop = true,

    -- Защита игрока от урона и блокировка движения на время вступительной заставки
    ProtectDuringIntro = true,
    FreezeInputDuringIntro = true,

    -- Аварийный таймаут (в секундах), если серверное net-сообщение не пришло
    ServerReadyTimeout = 25,

    -- =========================================================================
    -- ВИЗУАЛЬНОЕ ОФОРМЛЕНИЕ И ЦВЕТА (СИНХРОН С LOADING_SCREEN)
    -- =========================================================================
    Visuals = {
        -- Цвет подложки (соответствует #0b0c10 в веб-экране)
        BackgroundColor = Color(11, 12, 16),
        -- Акцентный цвет заливки квадрата (соответствует #e63946 в веб-экране)
        AccentColor = Color(230, 57, 70),
        -- Основной и второстепенный цвет текста
        TextColor = Color(245, 247, 250),
        SubTextColor = Color(245, 247, 250, 175),
        -- Полупрозрачное затемнение поверх размытого мира (альфа 0..255)
        WorldTintAlpha = 95,
        -- Интенсивность виньетки по краям экрана (0..255)
        VignetteAlpha = 185,

        -- Базовый размер квадрата логотипа при разрешении 1920x1080
        -- Масштабируется пропорционально ScrH() / 1080 (совпадает с 13.7037vh в CSS)
        LogoSizeBase = 148,
        LogoBorderThickness = 2,

        -- Плейсхолдер-логотип (геометрический знак "N" + подпись внутри квадрата).
        -- Если указать путь к материалу (например "sincopa/fthud/logo.png"),
        -- вместо встроенной векторной эмблемы будет отрисована ваша картинка.
        LogoMaterial = nil,
        LogoSubText = "FRONT TEAM",

        -- Тексты статуса под логотипом
        TextInitializing = "СИНХРОНИЗАЦИЯ С СЕРВЕРОМ...",
        TextWaitingCharacter = "ПОДГОТОВКА ПЕРСОНАЖА...",
        TextEnteringWorld = "ВХОД В ИГРУ"
    },

    -- =========================================================================
    -- РАЗМЫТИЕ ЭКРАНА (pp/blurscreen)
    -- =========================================================================
    Blur = {
        Enabled = true,
        -- Максимальная сила размытия ($blur)
        MaxStrength = 7.5,
        -- Количество проходов рендера блюра (4-5 оптимально по качеству и FPS)
        Passes = 5
    },

    -- =========================================================================
    -- ТАЙМИНГИ И ДЛИТЕЛЬНОСТЬ АНИМАЦИЙ (В СЕКУНДАХ)
    -- =========================================================================
    Timings = {
        -- Пауза сплошного тёмного экрана на первых кадрах, пока мир стабилизируется,
        -- прежде чем плавно проявится размытый облет камеры
        RevealBlurDelay = 0.35,
        -- Ждать стабилизации FPS после загрузки карты (убирает лаги при раскрытии мира)
        WaitForStableFPS = true,
        MaxInitFreezeWait = 2.0,
        -- Длительность проявления размытого фона из сплошной темноты
        RevealBlurDuration = 0.9,
        -- Минимальное время удержания заставки после InitPostEntity
        MinHoldDuration = 1.4,
        -- Длительность плавного выхода в игру (блюр -> 0, лого -> 0, перелёт камеры -> глаза)
        FadeOutDuration = 2.8
    },

    -- =========================================================================
    -- КАМЕРА И МАРШРУТ ОБЛЕТА
    -- Используйте консольную команду `seamless_intro_getpos` в игре,
    -- чтобы скопировать точные координаты Vector и Angle.
    -- =========================================================================
    Camera = {
        -- Длительность одного прохода от StartPos к EndPos (плавное пинг-понг движение)
        FlyCycleDuration = 18,
        -- Лёгкое покачивание камеры для кинематографичности
        SubtleSway = true,
        SwayAmplitude = 6,
        -- Лёгкий кинематографичный наклон (Roll) при пикировании в глаза игрока
        ExitRollAmount = 2.2,

        -- Пресеты координат для конкретных карт (ключ = game.GetMap() в нижнем регистре)
        MapPresets = {
            ["rp_ft_kharkiv_v1"] = {
                StartPos = Vector(-1500, -900, 620),
                EndPos   = Vector(-750, -350, 480),
                StartAng = Angle(16, 40, 0),
                EndAng   = Angle(12, 56, 0),
                FOV      = 72
            },
            ["rp_ft_izum"] = {
                StartPos = Vector(-1200, -750, 560),
                EndPos   = Vector(-600, -250, 430),
                StartAng = Angle(15, 42, 0),
                EndAng   = Angle(11, 58, 0),
                FOV      = 72
            },
            ["rp_cherno_v3"] = {
                StartPos = Vector(-1420, -680, 520),
                EndPos   = Vector(-860, -220, 410),
                StartAng = Angle(14, 38, 0),
                EndAng   = Angle(10, 52, 0),
                FOV      = 72
            },
            ["rp_downtown_v4c_v2"] = {
                StartPos = Vector(-1420, -680, 480),
                EndPos   = Vector(-920, -180, 390),
                StartAng = Angle(14, 38, 0),
                EndAng   = Angle(10, 52, 0),
                FOV      = 72
            },
            ["gm_construct"] = {
                StartPos = Vector(-1850, -1200, 460),
                EndPos   = Vector(-1100, -520, 360),
                StartAng = Angle(12, 35, 0),
                EndAng   = Angle(8, 48, 0),
                FOV      = 72
            }
        },

        -- Запасной маршрут, если текущая карта не указана в MapPresets
        -- (при UsePlayerEyeOffset = true камера начнет облет выше точки спавна игрока)
        Default = {
            UsePlayerEyeOffset = true,
            StartOffset = Vector(-340, -260, 260),
            EndOffset   = Vector(-180, -110, 180),
            StartAng    = Angle(22, 38, 0),
            EndAng      = Angle(15, 48, 0),
            FOV         = 72
        }
    },

    -- =========================================================================
    -- СКРЫТИЕ СТАНДАРТНОГО HUD НА ВРЕМЯ ЗАСТАВКИ
    -- =========================================================================
    HUD = {
        -- Скрывать все элементы HUD (включая кастомный HUD через CHudGMod) во время пикирования камеры
        HideAll = true,
        Whitelist = {}
    }
}

--- Определяет активный игровой режим на основе конфигурации и глобальных таблиц.
function SeamlessIntro.GetDetectedGamemode()
    local configured = string.lower(SeamlessIntro.Config.Gamemode or "auto")
    if configured ~= "auto" then
        return configured
    end

    if istable(CharacterSystem) or istable(mopp) then
        return "militaryrp"
    end
    if istable(ix) then
        return "helix"
    end
    if istable(DarkRP) then
        return "darkrp"
    end
    return "sandbox"
end

--- Возвращает пресет камеры для текущей карты.
function SeamlessIntro.GetMapCameraConfig()
    local mapName = string.lower(game.GetMap() or "")
    local presets = SeamlessIntro.Config.Camera.MapPresets or {}
    return presets[mapName]
end
