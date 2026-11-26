--[[
    Seamless Intro — Клиентская часть
    1. Мгновенный перехват первого кадра через DrawOverlay (синхронно с финалом sv_loadingurl)
    2. Размытие фона в реальном времени через pp/blurscreen + render.UpdateScreenEffectTexture()
    3. Кинематографичный облет камеры через CalcView и скрытие HUD (HUDShouldDraw)
    4. Плавный 2.5с выход в глаза игрока (или в меню выбора персонажа) с удалением всех хуков
]]

local blurMat = Material("pp/blurscreen")

local STATE_HOLDING = 1
local STATE_EXITING = 2
local STATE_DONE    = 3

local HOOK_CALC_VIEW   = "SeamlessIntro_CalcView"
local HOOK_HUD_SHOULD  = "SeamlessIntro_HUDShouldDraw"
local HOOK_HIDE_VM     = "SeamlessIntro_HideViewModel"
local HOOK_OVERLAY     = "SeamlessIntro_DrawOverlay"
local HOOK_THINK       = "SeamlessIntro_Think"

local state = {
    phase = STATE_HOLDING,
    hooksActive = false,
    clientInitialized = false,
    clientReadySent = false,
    serverReady = false,
    exitToMenu = false,

    startTime = RealTime(),
    initTime = nil,
    exitStartTime = nil,

    blurStrength = 0,
    logoAlpha = 255,
    veilAlpha = 255,
    camBlend = 0,

    cachedLogoMat = nil,
    cachedLogoPath = nil,

    lastCamPos = nil,
    lastCamAng = nil,
    lastCamFOV = nil,
    exitStartVeil = nil
}

local function GetCfg()
    return SeamlessIntro and SeamlessIntro.Config or {}
end

local function SmoothStep(t)
    t = math.Clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

local function EaseOutCubic(t)
    t = math.Clamp(t, 0, 1)
    return 1 - math.pow(1 - t, 3)
end

local function GetLogoMaterial(path)
    if not path or path == "" then return nil end
    if state.cachedLogoPath ~= path then
        state.cachedLogoPath = path
        state.cachedLogoMat = Material(path, "smooth mips")
    end
    return state.cachedLogoMat
end

local function DrawScreenBlur(amount, passes)
    if amount <= 0.02 or not blurMat or blurMat:IsError() then return end

    local scrW, scrH = ScrW(), ScrH()
    surface.SetDrawColor(255, 255, 255, 255)
    surface.SetMaterial(blurMat)

    for i = 1, passes do
        blurMat:SetFloat("$blur", (i / passes) * amount)
        blurMat:Recompute()
        render.UpdateScreenEffectTexture()
        surface.DrawTexturedRect(0, 0, scrW, scrH)
    end
end

-- Отрисовка векторной буквы "N" 1-в-1 по пропорциям SVG-плейсхолдера из loading_screen/index.html
local function DrawVectorLogoMark(cx, cy, size, col)
    local svgSize = size * 0.48
    local ox = cx - svgSize * 0.5
    local oy = cy - svgSize * 0.5
    local s = svgSize / 64

    surface.SetDrawColor(col.r, col.g, col.b, col.a)
    draw.NoTexture()

    -- Левая вертикаль (14..21.5, 16..48)
    surface.DrawRect(math.Round(ox + 14 * s), math.Round(oy + 16 * s), math.max(2, math.Round(7.5 * s)), math.Round(32 * s))
    -- Правая вертикаль (42.5..50, 16..48)
    surface.DrawRect(math.Round(ox + 42.5 * s), math.Round(oy + 16 * s), math.max(2, math.Round(7.5 * s)), math.Round(32 * s))

    -- Диагональ N: (21.5,16) -> (42.5,39) -> (42.5,48) -> (21.5,25)
    surface.DrawPoly({
        { x = ox + 21.5 * s, y = oy + 16 * s },
        { x = ox + 42.5 * s, y = oy + 39 * s },
        { x = ox + 42.5 * s, y = oy + 48 * s },
        { x = ox + 21.5 * s, y = oy + 25 * s }
    })
end

local function ComputeFlyoverView(ply)
    local cfg = GetCfg()
    local camCfg = cfg.Camera or {}
    local mapPreset = SeamlessIntro.GetMapCameraConfig and SeamlessIntro.GetMapCameraConfig() or nil

    local cycle = math.max(4, tonumber(camCfg.FlyCycleDuration) or 18)
    local elapsed = RealTime() - state.startTime
    -- Пинг-понг 0 -> 1 -> 0 без скачков
    local rawWave = 0.5 - 0.5 * math.cos((elapsed / cycle) * math.pi * 2)

    local startPos, endPos, startAng, endAng, fov

    if mapPreset then
        startPos = mapPreset.StartPos
        endPos = mapPreset.EndPos
        startAng = mapPreset.StartAng
        endAng = mapPreset.EndAng
        fov = mapPreset.FOV or 72
    else
        local def = camCfg.Default or {}
        local basePos = IsValid(ply) and ply:EyePos() or Vector(0, 0, 128)
        startPos = basePos + (def.StartOffset or Vector(-340, -260, 260))
        endPos = basePos + (def.EndOffset or Vector(-180, -110, 180))
        startAng = def.StartAng or Angle(22, 38, 0)
        endAng = def.EndAng or Angle(15, 48, 0)
        fov = def.FOV or 72
    end

    local pos = LerpVector(rawWave, startPos, endPos)
    local ang = LerpAngle(rawWave, startAng, endAng)

    if camCfg.SubtleSway then
        local amp = tonumber(camCfg.SwayAmplitude) or 6
        pos = pos + Vector(
            math.sin(elapsed * 0.45) * amp,
            math.cos(elapsed * 0.35) * amp,
            math.sin(elapsed * 0.6) * (amp * 0.5)
        )
    end

    return pos, ang, fov
end

local function CleanupHooks()
    if not state.hooksActive then return end
    state.hooksActive = false
    state.phase = STATE_DONE

    hook.Remove("CalcView", HOOK_CALC_VIEW)
    hook.Remove("HUDShouldDraw", HOOK_HUD_SHOULD)
    hook.Remove("PreDrawViewModel", HOOK_HIDE_VM)
    hook.Remove("DrawOverlay", HOOK_OVERLAY)
    hook.Remove("Think", HOOK_THINK)

    if state.clientReadySent then
        net.Start("SeamlessIntro_ClientFinished")
        net.SendToServer()
    end
end

local function OnCalcView(ply, origin, angles, fov, znear, zfar)
    if state.phase == STATE_DONE or not state.clientInitialized then return end
    if not IsValid(ply) then return end

    local flyPos, flyAng, flyFOV = ComputeFlyoverView(ply)

    if state.phase == STATE_HOLDING or state.exitToMenu then
        state.lastCamPos = flyPos
        state.lastCamAng = flyAng
        state.lastCamFOV = flyFOV

        return {
            origin = flyPos,
            angles = flyAng,
            fov = flyFOV,
            drawviewer = false
        }
    end

    -- STATE_EXITING -> плавно возвращаем камеру из точки облета прямо в глаза игрока
    local t = EaseOutCubic(state.camBlend)
    local basePos = state.lastCamPos or flyPos
    local baseAng = state.lastCamAng or flyAng
    local baseFOV = state.lastCamFOV or flyFOV

    local targetPos = ply:EyePos()
    local targetAng = ply:EyeAngles()
    local targetFOV = fov or 90

    return {
        origin = LerpVector(t, basePos, targetPos),
        angles = LerpAngle(t, baseAng, targetAng),
        fov = Lerp(t, baseFOV, targetFOV),
        drawviewer = false
    }
end

local function OnHUDShouldDraw(name)
    if state.phase == STATE_DONE then return end
    local cfg = GetCfg()
    local hudCfg = cfg.HUD or {}

    if hudCfg.Whitelist and hudCfg.Whitelist[name] then
        return
    end
    if hudCfg.HideAll ~= false then
        return false
    end
end

local function OnPreDrawViewModel()
    if state.phase == STATE_DONE then return end
    if state.phase == STATE_HOLDING or state.camBlend < 0.85 then
        return true
    end
end

local function OnDrawOverlay()
    if state.phase == STATE_DONE then return end

    local cfg = GetCfg()
    local vis = cfg.Visuals or {}
    local blurCfg = cfg.Blur or {}

    local scrW, scrH = ScrW(), ScrH()
    local bgCol = vis.BackgroundColor or Color(11, 12, 16)
    local accCol = vis.AccentColor or Color(230, 57, 70)
    local txtCol = vis.TextColor or Color(245, 247, 250)
    local subCol = vis.SubTextColor or Color(245, 247, 250, 175)

    -- 1. Размытие мира в реальном времени (pp/blurscreen)
    if state.clientInitialized and blurCfg.Enabled ~= false and state.blurStrength > 0.02 then
        DrawScreenBlur(state.blurStrength, math.max(1, tonumber(blurCfg.Passes) or 4))
    end

    -- 2. Затемняющая подложка (в первые кадры 255 альфа, затем плавно открывает размытый мир)
    if state.veilAlpha > 0.5 then
        surface.SetDrawColor(bgCol.r, bgCol.g, bgCol.b, math.Clamp(math.Round(state.veilAlpha), 0, 255))
        surface.DrawRect(0, 0, scrW, scrH)
    end

    -- 3. Центральный квадратный логотип (синхронный размер 148 * ScrH / 1080)
    if state.logoAlpha > 0.5 then
        local lAlpha = math.Clamp(math.Round(state.logoAlpha), 0, 255)
        local scale = scrH / 1080
        local boxSize = math.max(96, math.Round((vis.LogoSizeBase or 148) * scale))
        local border = math.max(1, math.Round((vis.LogoBorderThickness or 2) * scale))

        local x = math.Round((scrW - boxSize) * 0.5)
        local y = math.Round((scrH - boxSize) * 0.5)
        local cx = x + boxSize * 0.5
        local cy = y + boxSize * 0.5

        -- Залитый акцентным цветом квадрат (подхватывает финал анимации веб-экрана)
        surface.SetDrawColor(accCol.r, accCol.g, accCol.b, lAlpha)
        surface.DrawRect(x, y, boxSize, boxSize)

        -- Внутренняя рамка
        surface.SetDrawColor(255, 255, 255, math.Round(lAlpha * 0.25))
        surface.DrawOutlinedRect(x, y, boxSize, boxSize, border)

        local customMat = GetLogoMaterial(vis.LogoMaterial)
        if customMat and not customMat:IsError() then
            local pad = math.Round(boxSize * 0.18)
            surface.SetDrawColor(255, 255, 255, lAlpha)
            surface.SetMaterial(customMat)
            surface.DrawTexturedRect(x + pad, y + pad, boxSize - pad * 2, boxSize - pad * 2)
        else
            local hasSub = isstring(vis.LogoSubText) and vis.LogoSubText ~= ""
            local markOffsetY = hasSub and math.Round(-boxSize * 0.06) or 0
            DrawVectorLogoMark(cx, cy + markOffsetY, boxSize, Color(txtCol.r, txtCol.g, txtCol.b, lAlpha))

            if hasSub then
                draw.SimpleText(
                    vis.LogoSubText,
                    "DermaDefaultBold",
                    cx,
                    y + boxSize - math.Round(boxSize * 0.14),
                    Color(txtCol.r, txtCol.g, txtCol.b, math.Round(lAlpha * 0.9)),
                    TEXT_ALIGN_CENTER,
                    TEXT_ALIGN_CENTER
                )
            end
        end

        -- Статусная подпись под логотипом
        local statusText = vis.TextInitializing or "СИНХРОНИЗАЦИЯ С СЕРВЕРОМ..."
        if state.phase == STATE_EXITING then
            statusText = vis.TextEnteringWorld or "ДОБРО ПОЖАЛОВАТЬ"
        elseif state.clientInitialized and not state.serverReady then
            statusText = vis.TextWaitingCharacter or "ПОДГОТОВКА ПЕРСОНАЖА..."
        end

        draw.SimpleText(
            statusText,
            "DermaDefaultBold",
            cx,
            y + boxSize + math.Round(24 * scale),
            Color(subCol.r, subCol.g, subCol.b, math.Round(lAlpha * 0.85)),
            TEXT_ALIGN_CENTER,
            TEXT_ALIGN_TOP
        )
    end
end

local function OnThink()
    if state.phase == STATE_DONE then return end

    local cfg = GetCfg()
    local vis = cfg.Visuals or {}
    local blurCfg = cfg.Blur or {}
    local timings = cfg.Timings or {}

    local now = RealTime()
    local maxBlur = tonumber(blurCfg.MaxStrength) or 6.5
    local tintAlpha = tonumber(vis.WorldTintAlpha) or 115

    if state.phase == STATE_HOLDING then
        if state.clientInitialized and state.initTime then
            local sinceInit = now - state.initTime
            local revealDelay = tonumber(timings.RevealBlurDelay) or 0.45
            local revealDur = math.max(0.1, tonumber(timings.RevealBlurDuration) or 0.75)

            if sinceInit <= revealDelay then
                state.veilAlpha = 255
                state.blurStrength = maxBlur
            else
                local revealT = SmoothStep((sinceInit - revealDelay) / revealDur)
                state.veilAlpha = Lerp(revealT, 255, tintAlpha)
                state.blurStrength = maxBlur
            end

            local minHold = tonumber(timings.MinHoldDuration) or 1.6
            if state.serverReady and sinceInit >= minHold then
                state.phase = STATE_EXITING
                state.exitStartTime = now
                state.exitStartVeil = state.veilAlpha
            end
        else
            state.veilAlpha = 255
            state.blurStrength = maxBlur
        end
    elseif state.phase == STATE_EXITING then
        local fadeDur = math.max(0.5, tonumber(timings.FadeOutDuration) or 2.5)
        local rawT = math.Clamp((now - (state.exitStartTime or now)) / fadeDur, 0, 1)
        local eased = SmoothStep(rawT)

        -- Плавное скручивание силы блюра, прозрачности логотипа и подложки в 0 через Lerp
        state.blurStrength = Lerp(eased, maxBlur, 0)
        state.logoAlpha = Lerp(eased, 255, 0)
        state.veilAlpha = Lerp(rawT, state.exitStartVeil or tintAlpha, 0)
        state.camBlend = rawT

        if rawT >= 1 then
            CleanupHooks()
        end
    end
end

local function RegisterHooks()
    if state.hooksActive then return end
    state.hooksActive = true

    hook.Add("CalcView", HOOK_CALC_VIEW, OnCalcView)
    hook.Add("HUDShouldDraw", HOOK_HUD_SHOULD, OnHUDShouldDraw)
    hook.Add("PreDrawViewModel", HOOK_HIDE_VM, OnPreDrawViewModel)
    hook.Add("DrawOverlay", HOOK_OVERLAY, OnDrawOverlay)
    hook.Add("Think", HOOK_THINK, OnThink)
end

-- Мгновенный запуск при инициализации клиентского Lua (до InitPostEntity).
-- При горячей перезагрузке скрипта на уже загруженном клиенте не блокируем экран.
if not IsValid(LocalPlayer()) then
    RegisterHooks()
else
    state.phase = STATE_DONE
    state.clientInitialized = true
end

hook.Add("InitPostEntity", "SeamlessIntro_InitPostEntity", function()
    state.clientInitialized = true
    state.initTime = RealTime()

    if not state.clientReadySent then
        state.clientReadySent = true
        net.Start("SeamlessIntro_ClientReady")
        net.SendToServer()
    end
end)

net.Receive("SeamlessIntro_StartExit", function()
    local toMenu = net.ReadBool()
    state.serverReady = true
    state.exitToMenu = toMenu

    -- На случай если пакет пришёл до срабатывания InitPostEntity
    if not state.clientInitialized and IsValid(LocalPlayer()) then
        state.clientInitialized = true
        state.initTime = RealTime()
    end
end)

-- Превью заставки для администраторов: `seamless_intro_preview`
net.Receive("SeamlessIntro_AdminPreview", function()
    local cfg = GetCfg()
    local timings = cfg.Timings or {}

    state.phase = STATE_HOLDING
    state.clientInitialized = true
    state.serverReady = false
    state.exitToMenu = false
    state.startTime = RealTime()
    state.initTime = RealTime()
    state.exitStartTime = nil
    state.blurStrength = tonumber(cfg.Blur and cfg.Blur.MaxStrength) or 6.5
    state.logoAlpha = 255
    state.veilAlpha = 255
    state.camBlend = 0
    state.lastCamPos = nil
    state.lastCamAng = nil
    state.lastCamFOV = nil

    RegisterHooks()

    local holdTime = (tonumber(timings.MinHoldDuration) or 1.6) + 2.0
    timer.Simple(holdTime, function()
        state.serverReady = true
    end)
end)
