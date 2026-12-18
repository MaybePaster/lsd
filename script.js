/**
 * Front Team · Экран подключения
 * Интеграция с Garry's Mod Loading URL API + плавная анимация этапов
 */

(function () {
    const STAGES = [
        { id: 1, num: '01', title: 'Связь с сервером' },
        { id: 2, num: '02', title: 'Проверка ресурсов' },
        { id: 3, num: '03', title: 'Загрузка ресурсов' },
        { id: 4, num: '04', title: 'Вход в игру' }
    ];

    const stageItems = Array.from(document.querySelectorAll('.stage-item'));
    const segments = Array.from(document.querySelectorAll('.segment'));
    const activeSegmentFill = document.getElementById('active-segment-fill');
    const currentStageTitle = document.getElementById('current-stage-title');
    const stageCounter = document.getElementById('stage-counter');
    const loadingStatusNote = document.getElementById('loading-status-note');
    const progressBar = document.getElementById('progress-bar');
    const connectionPillText = document.getElementById('connection-pill-text');
    const mapBadgeText = document.getElementById('map-badge-text');
    const footerMeta = document.getElementById('footer-meta');

    let currentStage = 3; // По умолчанию как в макете (или обновляется коллбэками GMod)
    let stageProgress = 55; // Процент внутри активного сегмента (0..100)
    let totalFiles = 0;
    let neededFiles = 0;
    let hasGmodEvents = false;

    function setStage(stageIndex, progressPct) {
        currentStage = Math.max(1, Math.min(4, stageIndex));
        if (typeof progressPct === 'number') {
            stageProgress = Math.max(0, Math.min(100, progressPct));
        }

        const stageInfo = STAGES[currentStage - 1];
        currentStageTitle.textContent = stageInfo.title;
        stageCounter.textContent = `ЭТАП 0${currentStage} / 04`;

        stageItems.forEach((item) => {
            const idx = Number(item.dataset.stage);
            const numEl = item.querySelector('.stage-num');
            item.classList.remove('is-done', 'is-active', 'is-pending');

            if (idx < currentStage) {
                item.classList.add('is-done');
                numEl.textContent = '✓';
            } else if (idx === currentStage) {
                item.classList.add('is-active');
                numEl.textContent = STAGES[idx - 1].num;
            } else {
                item.classList.add('is-pending');
                numEl.textContent = STAGES[idx - 1].num;
            }
        });

        segments.forEach((seg) => {
            const idx = Number(seg.dataset.seg);
            const fill = seg.querySelector('.segment-fill');
            seg.classList.remove('is-done', 'is-active', 'is-pending');

            if (idx < currentStage) {
                seg.classList.add('is-done');
                fill.style.width = '100%';
            } else if (idx === currentStage) {
                seg.classList.add('is-active');
                fill.style.width = `${stageProgress}%`;
            } else {
                seg.classList.add('is-pending');
                fill.style.width = '0%';
            }
        });

        const totalPct = Math.round(((currentStage - 1) * 25) + (stageProgress * 0.25));
        if (progressBar) {
            progressBar.setAttribute('aria-valuenow', String(totalPct));
        }
    }

    function mapStatusToStage(status) {
        if (!status) return;
        const s = status.toLowerCase();

        if (
            s.includes('sending client info') ||
            s.includes('starting lua') ||
            s.includes('client info') ||
            s.includes('spawning')
        ) {
            setStage(4, 75);
            connectionPillText.textContent = 'ВХОД В ИГРУ';
            loadingStatusNote.textContent = 'Запуск клиента и вход на сервер…';
            return;
        }

        if (
            s.includes('downloading') ||
            s.includes('workshop') ||
            s.includes('extracting') ||
            s.includes('mounting')
        ) {
            setStage(3, stageProgress);
            connectionPillText.textContent = 'ЗАГРУЗКА';
            loadingStatusNote.textContent = 'Не закрывайте игру до завершения подключения.';
            return;
        }

        if (
            s.includes('retrieving') ||
            s.includes('getting') ||
            s.includes('checking') ||
            s.includes('server info')
        ) {
            setStage(2, 65);
            connectionPillText.textContent = 'ПРОВЕРКА';
            loadingStatusNote.textContent = 'Проверка списка ресурсов и аддонов сервера…';
            return;
        }

        if (s.includes('connecting') || s.includes('connect')) {
            setStage(1, 70);
            connectionPillText.textContent = 'ПОДКЛЮЧЕНИЕ';
        }
    }

    // GMod Loading URL API callbacks
    window.GameDetails = function (servername, serverurl, mapname, maxplayers, steamid, gamemode) {
        hasGmodEvents = true;
        if (mapname) {
            const cleanMap = String(mapname).toUpperCase();
            mapBadgeText.textContent = `FRONT TEAM  /  ${cleanMap}`;
            footerMeta.textContent = `ИГРОВОЙ СЕРВЕР  /  ${cleanMap}`;
        }
        setStage(2, 50);
    };

    window.SetFilesTotal = function (total) {
        hasGmodEvents = true;
        totalFiles = Number(total) || 0;
        if (totalFiles > 0) {
            setStage(3, 10);
        }
    };

    window.SetFilesNeeded = function (needed) {
        hasGmodEvents = true;
        neededFiles = Number(needed) || 0;
        if (totalFiles > 0) {
            const downloaded = Math.max(0, totalFiles - neededFiles);
            const pct = Math.min(100, Math.max(8, Math.round((downloaded / totalFiles) * 100)));
            setStage(3, pct);
            if (neededFiles === 0) {
                setStage(4, 50);
            }
        }
    };

    window.DownloadingFile = function (fileName) {
        hasGmodEvents = true;
        if (fileName) {
            const shortName = String(fileName).split(/[\\/]/).pop();
            loadingStatusNote.textContent = `Загрузка: ${shortName}`;
        }
        if (currentStage < 3) {
            setStage(3, 25);
        }
    };

    window.SetStatusChanged = function (status) {
        hasGmodEvents = true;
        mapStatusToStage(status);
    };

    // Начальное состояние (как в Figma: Этап 03 / 04) + плавная фоновая анимация прогресса до прихода реальных событий GMod
    setStage(3, 55);

    setInterval(() => {
        if (!hasGmodEvents && currentStage === 3) {
            const next = stageProgress >= 92 ? 42 : stageProgress + 0.6;
            setStage(3, next);
        }
    }, 180);
})();
