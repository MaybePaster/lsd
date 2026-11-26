/**
 * Конфигурация веб-экрана загрузки (sv_loadingurl).
 * Значения цветов и размера логотипа синхронизированы с lua/autorun/sh_intro_config.lua.
 */
window.LOADING_CONFIG = {
    // Основной акцентный цвет (должен совпадать с SeamlessIntro.Config.Visuals.AccentColor)
    accentColor: '#e63946',
    // Цвет фона перехода (должен совпадать с SeamlessIntro.Config.Visuals.BackgroundColor)
    backgroundColor: '#0b0c10',

    // Подпись под SVG-логотипом (можно оставить пустой)
    logoSubtext: 'NX // RP',

    // Значения по умолчанию до вызова GMod GameDetails()
    defaultServerName: 'FRONT TEAM // MILITARY RP',
    defaultGamemode: 'MILITARY RP',

    // Статусы GMod, запускающие анимацию завершения и передачу эстафеты в Lua
    finishStatuses: [
        'sending client info',
        'starting lua',
        'client info sent'
    ],

    // Настройки сетки фона: количество ячеек (1, 2, 4 или 6) и интервал смены слайдов (мс)
    gridColumns: 3,
    gridRows: 2,
    slideIntervalMs: 5500,

    /**
     * Источники для видеосетки / слайдшоу.
     * Поддерживаются типы 'video' (mp4/webm) и 'image' (png/jpg/webp).
     * Если массив пуст или файлы недоступны, автоматически включается атмосферный процедурный фон.
     *
     * Пример добавления своих медиафайлов:
     * { type: 'video', src: 'media/clip1.webm' },
     * { type: 'image', src: 'media/shot1.jpg' },
     */
    mediaSlides: [
        // По умолчанию использует скриншоты карт из родительской папки ../maps/,
        // если loading_screen развёрнут рядом с ними. Замените на media/*.webm при желании.
        { type: 'image', src: '../maps/rp_ft_kharkiv_v1.png' },
        { type: 'image', src: '../maps/rp_ft_izum.png' },
        { type: 'image', src: '../maps/rp_cherno_v3.png' },
        { type: 'image', src: '../maps/ft_belostock_v1.png' },
        { type: 'image', src: '../maps/awm_nikaleninsk.png' },
        { type: 'image', src: '../maps/rp_ft_snow_pripyat.png' }
    ],

    // Элементы бегущей новостной строки внизу экрана
    newsTicker: [
        'ДОБРО ПОЖАЛОВАТЬ НА FRONT TEAM MILITARY RP — ПЕРЕХОД В ИГРУ ВЫПОЛНЯЕТСЯ АВТОМАТИЧЕСКИ',
        'СОБЛЮДАЙТЕ СУБОРДИНАЦИЮ, ПРИКАЗЫ КОМАНДОВАНИЯ И ПРАВИЛА ПРОЕКТА',
        'ВЫБОР И СОЗДАНИЕ ПЕРСОНАЖА ОТКРОЕТСЯ СРАЗУ ПОСЛЕ СИНХРОНИЗАЦИИ',
        'ПЕРЕКЛЮЧЕНИЕ РЕЖИМА ГОЛОСА (КРИК / РАЗГОВОР / ШЁПОТ) — КЛАВИША I',
        'СЛЕДИТЕ ЗА НОВОСТЯМИ И ОБНОВЛЕНИЯМИ СЕРВЕРА В НАШЕМ DISCORD'
    ],

    // Перевод стандартных статусов GMod (опционально; оставьте пустым для оригинала)
    statusTranslations: {
        'Retrieving server info...': 'Получение информации о сервере...',
        'Getting Addon info': 'Проверка аддонов Workshop...',
        'Mounting Addons': 'Монтирование аддонов...',
        'Workshop Complete': 'Загрузка Workshop завершена',
        'Client info sent!': 'Информация о клиенте отправлена...',
        'Sending client info...': 'Отправка данных клиента...',
        'Starting Lua...': 'Запуск клиентского Lua...'
    },

    // Автоматический демо-режим при открытии index.html в обычном браузере (не в GMod)
    enableBrowserDemo: true
};

