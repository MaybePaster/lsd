(function () {
    'use strict';

    const cfg = window.LOADING_CONFIG || {};

    // Синхронизация CSS-переменных с конфигом
    const rootStyle = document.documentElement.style;
    if (cfg.accentColor) {
        rootStyle.setProperty('--accent', cfg.accentColor);
        rootStyle.setProperty('--accent-glow', hexToRgba(cfg.accentColor, 0.55));
    }
    if (cfg.backgroundColor) {
        rootStyle.setProperty('--bg', cfg.backgroundColor);
    }

    const dom = {
        bgGrid: document.getElementById('bg-grid'),
        logoSubtext: document.getElementById('logo-subtext'),
        handoffCaption: document.getElementById('handoff-caption'),
        gamemodeBadge: document.getElementById('gamemode-badge'),
        serverName: document.getElementById('server-name'),
        mapName: document.getElementById('map-name'),
        maxPlayers: document.getElementById('max-players'),
        statusText: document.getElementById('status-text'),
        filesCount: document.getElementById('files-count'),
        progressPercent: document.getElementById('progress-percent'),
        progressFill: document.getElementById('progress-fill'),
        progressTrack: document.querySelector('.progress-track'),
        tickerTrack: document.getElementById('ticker-track')
    };

    const state = {
        totalFiles: 0,
        neededFiles: 0,
        isFinishing: false,
        gmodCalled: false,
        slideTimer: null
    };

    function hexToRgba(hex, alpha) {
        const clean = String(hex).replace('#', '').trim();
        if (clean.length !== 6) return 'rgba(230, 57, 70, ' + alpha + ')';
        const r = parseInt(clean.slice(0, 2), 16);
        const g = parseInt(clean.slice(2, 4), 16);
        const b = parseInt(clean.slice(4, 6), 16);
        return `rgba(${r}, ${g}, ${b}, ${alpha})`;
    }

    // Инициализация статических текстов
    if (dom.logoSubtext) {
        dom.logoSubtext.textContent = cfg.logoSubtext || '';
        dom.logoSubtext.style.display = cfg.logoSubtext ? 'block' : 'none';
    }
    if (cfg.defaultServerName) dom.serverName.textContent = cfg.defaultServerName;
    if (cfg.defaultGamemode) dom.gamemodeBadge.textContent = cfg.defaultGamemode;

    // =========================================================
    // ФОНОВАЯ ВИДЕОСЕТКА / СЛАЙДШОУ
    // =========================================================
    function initBackgroundGrid() {
        const cols = Math.max(1, Number(cfg.gridColumns) || 3);
        const rows = Math.max(1, Number(cfg.gridRows) || 2);
        const tileCount = cols * rows;

        dom.bgGrid.style.setProperty('--grid-cols', cols);
        dom.bgGrid.style.setProperty('--grid-rows', rows);
        dom.bgGrid.innerHTML = '';

        const slides = Array.isArray(cfg.mediaSlides) ? cfg.mediaSlides : [];
        const tiles = [];

        for (let i = 0; i < tileCount; i++) {
            const tile = document.createElement('div');
            tile.className = 'bg-tile';

            const proc = document.createElement('div');
            proc.className = 'bg-tile-procedural';
            proc.style.setProperty('--px', ((i * 29 + 20) % 80) + '%');
            proc.style.setProperty('--py', ((i * 43 + 15) % 80) + '%');
            proc.style.animationDelay = (-i * 2.1) + 's';
            proc.setAttribute('data-code', 'CAM-0' + (i + 1));
            tile.appendChild(proc);

            dom.bgGrid.appendChild(tile);
            tiles.push({ el: tile, activeLayer: null, index: i });
        }

        if (slides.length === 0) return;

        function mountSlide(tileObj, slide) {
            let layer;
            if (slide.type === 'video') {
                layer = document.createElement('video');
                layer.src = slide.src;
                layer.autoplay = true;
                layer.muted = true;
                layer.loop = true;
                layer.playsInline = true;
            } else {
                layer = document.createElement('img');
                layer.src = slide.src;
                layer.alt = '';
            }
            layer.className = 'bg-tile-layer';

            const activate = () => {
                requestAnimationFrame(() => {
                    layer.classList.add('is-active');
                    if (tileObj.activeLayer && tileObj.activeLayer !== layer) {
                        const old = tileObj.activeLayer;
                        old.classList.remove('is-active');
                        setTimeout(() => {
                            if (old.parentNode) old.parentNode.removeChild(old);
                        }, 1500);
                    }
                    tileObj.activeLayer = layer;
                });
            };

            if (slide.type === 'video') {
                layer.addEventListener('loadeddata', activate, { once: true });
            } else {
                layer.addEventListener('load', activate, { once: true });
            }
            layer.addEventListener('error', () => {
                if (layer.parentNode) layer.parentNode.removeChild(layer);
            }, { once: true });

            tileObj.el.appendChild(layer);
        }

        tiles.forEach((tileObj, idx) => {
            mountSlide(tileObj, slides[idx % slides.length]);
        });

        if (slides.length > 1) {
            let tick = 1;
            const interval = Math.max(2500, Number(cfg.slideIntervalMs) || 5500);
            state.slideTimer = setInterval(() => {
                if (state.isFinishing) return;
                const targetTile = tiles[(tick - 1) % tiles.length];
                const nextSlide = slides[(targetTile.index + tick) % slides.length];
                mountSlide(targetTile, nextSlide);
                tick++;
            }, interval);
        }
    }

    // =========================================================
    // БЕГУЩАЯ НОВОСТНАЯ СТРОКА
    // =========================================================
    function initTicker() {
        const items = Array.isArray(cfg.newsTicker) && cfg.newsTicker.length > 0
            ? cfg.newsTicker
            : ['ДОБРО ПОЖАЛОВАТЬ НА СЕРВЕР'];

        const buildItems = () => {
            const frag = document.createDocumentFragment();
            items.forEach((text) => {
                const span = document.createElement('span');
                span.className = 'ticker-item';
                span.textContent = text;
                frag.appendChild(span);
            });
            return frag;
        };

        // Дублируем содержимое для бесшовного зацикливания
        dom.tickerTrack.innerHTML = '';
        dom.tickerTrack.appendChild(buildItems());
        dom.tickerTrack.appendChild(buildItems());

        const duration = Math.max(18, items.length * 7);
        dom.tickerTrack.style.setProperty('--ticker-duration', duration + 's');
    }

    // =========================================================
    // ЛОГИКА ПРОГРЕССА И ЗАВЕРШЕНИЯ
    // =========================================================
    function setProgress(percent, downloaded, total) {
        const clamped = Math.max(0, Math.min(100, Math.round(percent)));
        dom.progressFill.style.width = clamped + '%';
        dom.progressPercent.textContent = clamped + '%';
        dom.progressTrack.setAttribute('aria-valuenow', String(clamped));

        if (typeof downloaded === 'number' && typeof total === 'number' && total > 0) {
            dom.filesCount.textContent = downloaded + ' / ' + total;
        }
    }

    function updateProgressFromFiles() {
        if (state.totalFiles <= 0) return;
        const downloaded = Math.max(0, state.totalFiles - state.neededFiles);
        const pct = (downloaded / state.totalFiles) * 100;
        setProgress(pct, downloaded, state.totalFiles);
    }

    function triggerFinishAnimation() {
        if (state.isFinishing) return;
        state.isFinishing = true;

        setProgress(100, state.totalFiles || 1, state.totalFiles || 1);
        document.body.classList.add('is-finishing');
        if (dom.handoffCaption) {
            dom.handoffCaption.textContent = 'ПЕРЕХОД В ИГРУ';
        }
    }

    function checkFinishStatus(rawStatus) {
        if (!rawStatus) return;
        const lower = String(rawStatus).toLowerCase();
        const triggers = Array.isArray(cfg.finishStatuses)
            ? cfg.finishStatuses
            : ['sending client info', 'starting lua'];

        for (let i = 0; i < triggers.length; i++) {
            if (lower.indexOf(String(triggers[i]).toLowerCase()) !== -1) {
                triggerFinishAnimation();
                return;
            }
        }
    }

    // =========================================================
    // СТАНДАРТНЫЕ CALLBACK-ФУНКЦИИ GARRY'S MOD
    // =========================================================
    window.GameDetails = function (servername, serverurl, mapname, maxplayers, steamid, gamemode) {
        state.gmodCalled = true;

        if (servername) {
            dom.serverName.textContent = servername;
        }
        if (mapname) {
            dom.mapName.textContent = 'КАРТА: ' + mapname.toUpperCase();
        }
        if (maxplayers) {
            dom.maxPlayers.textContent = 'СЛОТЫ: ' + maxplayers;
        }
        if (gamemode) {
            dom.gamemodeBadge.textContent = gamemode.toUpperCase();
        }
    };

    window.SetFilesTotal = function (total) {
        state.gmodCalled = true;
        state.totalFiles = Math.max(0, Number(total) || 0);
        updateProgressFromFiles();
    };

    window.SetFilesNeeded = function (needed) {
        state.gmodCalled = true;
        state.neededFiles = Math.max(0, Number(needed) || 0);
        updateProgressFromFiles();
    };

    window.SetStatusChanged = function (status) {
        state.gmodCalled = true;
        const dict = cfg.statusTranslations || {};
        const displayStatus = dict[status] || status || 'Загрузка...';
        dom.statusText.textContent = displayStatus;

        if (dom.handoffCaption && !state.isFinishing) {
            dom.handoffCaption.textContent = displayStatus;
        }

        checkFinishStatus(status);
    };

    window.DownloadingFile = function (fileName) {
        state.gmodCalled = true;
        if (fileName) {
            const shortName = String(fileName).split('/').pop();
            dom.statusText.textContent = 'Загрузка: ' + shortName;
        }
    };

    // Хелпер для ручного тестирования в браузере
    window.__demoFinish = triggerFinishAnimation;

    function runBrowserDemoIfNeeded() {
        const isGMod = /Awesomium|Valve|GMod/i.test(navigator.userAgent);
        const forceDemo = window.location.search.indexOf('demo=1') !== -1;
        if (isGMod || (!cfg.enableBrowserDemo && !forceDemo)) return;

        setTimeout(() => {
            if (state.gmodCalled) return;

            window.GameDetails('FRONT TEAM // MILITARY RP', '', 'rp_ft_kharkiv_v1', 128, '', 'militaryrp');
            window.SetFilesTotal(120);

            const steps = [
                { needed: 110, status: 'Retrieving server info...', delay: 400 },
                { needed: 82, status: 'Mounting Addons', delay: 1300 },
                { needed: 46, status: 'Workshop Complete', delay: 2200 },
                { needed: 12, status: 'Sending client info...', delay: 3200 },
                { needed: 0, status: 'Starting Lua...', delay: 4000 }
            ];

            steps.forEach((step) => {
                setTimeout(() => {
                    window.SetFilesNeeded(step.needed);
                    window.SetStatusChanged(step.status);
                }, step.delay);
            });
        }, 250);
    }

    initBackgroundGrid();
    initTicker();
    runBrowserDemoIfNeeded();
})();

