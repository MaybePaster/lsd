--[[
    Seamless Intro — Клиентская часть (v2: плавная кинематографичная хореография)
    1. Мгновенный перехват первого кадра через DrawOverlay (1-в-1 с финалом sv_loadingurl)
    2. Плавное проявление размытого 3D-мира через pp/blurscreen + мягкая виньетка
    3. Облет камеры (CalcView) и беспрерывный EaseInOutQuart перелёт прямо в глаза игрока
    4. Синхронное растворение логотипа, расфокуса и удаление временных хуков (hook.Remove)
]]

local blurMat  = Material("pp/blurscreen")
local gradUp   = Material("vgui/gradient-u")
local gradDown = Material("vgui/gradient-d")
local gradLeft = Material("vgui/gradient-l")
local gradRight = Material("vgui/gradient-r")

local STATE_HOLDING = 1
local STATE_EXITING = 2
local STATE_DONE    = 3

local HOOK_CALC_VIEW   = "SeamlessIntro_CalcView"
local HOOK_HUD_SHOULD  = "SeamlessIntro_HUDShouldDraw"
local HOOK_HIDE_VM     = "SeamlessIntro_HideViewModel"
local HOOK_OVERLAY     = "SeamlessIntro_DrawOverlay"
local HOOK_THINK       = "SeamlessIntro_Think"

local fontScaleBuilt = 0
local function EnsureFonts()
    local h = ScrH()
    if fontScaleBuilt == h then return end
    fontScaleBuilt = h

    local scale = h / 1080
    surface.CreateFont("SeamlessIntro_Sub", {
        font = "Montserrat Medium",
        size = math.max(10, math.Round(11 * scale)),
        weight = 700,
        antialias = true,
        extended = true
    })
    surface.CreateFont("SeamlessIntro_Status", {
        font = "Montserrat Regular",
        size = math.max(11, math.Round(12 * scale)),
        weight = 500,
        antialias = true,
        extended = true
    })
end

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
    exitStartVeil = nil,
    exitStartBlur = nil,
    exitStartFill = nil,

    blurStrength = 7.5,
    logoAlpha = 255,
    logoScale = 1,
    logoOffsetY = 0,
    logoFill = 1,
    veilAlpha = 255,
    vignetteAlpha = 0,
    camBlend = 0,

    cachedLogoMat = nil,
    cachedLogoPath = nil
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

-- Нулевая скорость в начале (t=0) и в конце (t=1) — никаких рывков камеры
local function EaseInOutQuart(t)
    t = math.Clamp(t, 0, 1)
    if t < 0.5 then
        return 8 * t * t * t * t
    end
    return 1 - math.pow(-2 * t + 2, 4) * 0.5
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

local function DrawVignette(scrW, scrH, alpha)
    if alpha <= 1 then return end
    local a = math.Clamp(math.Round(alpha), 0, 255)
    local edgeH = math.Round(scrH * 0.34)
    local edgeW = math.Round(scrW * 0.22)

    surface.SetDrawColor(11, 12, 16, a)
    if gradUp and not gradUp:IsError() then
        surface.SetMaterial(gradUp)
        surface.DrawTexturedRect(0, scrH - edgeH, scrW, edgeH)
    end
    if gradDown and not gradDown:IsError() then
        surface.SetMaterial(gradDown)
        surface.DrawTexturedRect(0, 0, scrW, edgeH)
    end
    if gradLeft and not gradLeft:IsError() then
        surface.SetMaterial(gradLeft)
        surface.DrawTexturedRect(0, 0, edgeW, scrH)
    end
    if gradRight and not gradRight:IsError() then
        surface.SetMaterial(gradRight)
        surface.DrawTexturedRect(scrW - edgeW, 0, edgeW, scrH)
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

    surface.DrawRect(math.Round(ox + 14 * s), math.Round(oy + 16 * s), math.max(2, math.Round(7.5 * s)), math.Round(32 * s))
    surface.DrawRect(math.Round(ox + 42.5 * s), math.Round(oy + 16 * s), math.max(2, math.Round(7.5 * s)), math.Round(32 * s))

    surface.DrawPoly({
        { x = ox + 21.5 * s, y = oy + 16 * s },
        { x = ox + 42.5 * s, y = oy + 39 * s },
        { x = ox + 42.5 * s, y = oy + 48 * s },
        { x = ox + 21.5 * s, y = oy + 25 * s }
    })
end

-- Угловые тактические засечки (совпадают с CSS .corner-* в loading_screen/style.css)
local function DrawCornerBrackets(x, y, size, offset, len, thick, col)
    surface.SetDrawColor(col.r, col.g, col.b, col.a)
    local x1 = x - offset
    local y1 = y - offset
    local x2 = x + size + offset
    local y2 = y + size + offset

    -- Top-Left
    surface.DrawRect(x1, y1, len, thick)
    surface.DrawRect(x1, y1, thick, len)
    -- Top-Right
    surface.DrawRect(x2 - len, y1, len, thick)
    surface.DrawRect(x2 - thick, y1, thick, len)
    -- Bottom-Left
    surface.DrawRect(x1, y2 - thick, len, thick)
    surface.DrawRect(x1, y2 - len, thick, len)
    -- Bottom-Right
    surface.DrawRect(x2 - len, y2 - thick, len, thick)
    surface.DrawRect(x2 - thick, y2 - len, thick, len)
end

local function ComputeFlyoverView(ply)
    local cfg = GetCfg()
    local camCfg = cfg.Camera or {}
    local mapPreset = SeamlessIntro.GetMapCameraConfig and SeamlessIntro.GetMapCameraConfig() or nil

    local cycle = math.max(4, tonumber(camCfg.FlyCycleDuration) or 18)
    local elapsed = RealTime() - state.startTime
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

    -- Непрерывно обновляем точку облёта, чтобы переход в перелёт был без скачка скорости
    local flyPos, flyAng, flyFOV = ComputeFlyoverView(ply)

    if state.phase == STATE_HOLDING then
        return {
            origin = flyPos,
            angles = flyAng,
            fov = flyFOV,
            drawviewer = false
        }
    end

    -- STATE_EXITING: плавное EaseInOutQuart пикирование прямо в глаза игрока (0 рывка в начале и конце)
    local cfg = GetCfg()
    local rollMax = tonumber(cfg.Camera and cfg.Camera.ExitRollAmount) or 2.2
    local t = EaseInOutQuart(state.camBlend)

    local targetPos = ply:EyePos()
    local targetAng = ply:EyeAngles()
    local targetFOV = fov or 90

    local blendedAng = LerpAngle(t, flyAng, targetAng)
    blendedAng.r = blendedAng.r + math.sin(state.camBlend * math.pi) * rollMax

    return {
        origin = LerpVector(t, flyPos, targetPos),
        angles = blendedAng,
        fov = Lerp(t, flyFOV, targetFOV),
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
    if state.phase == STATE_HOLDING or state.camBlend < 0.82 then
        return true
    end
end

local function OnDrawOverlay()
    if state.phase == STATE_DONE then return end
    EnsureFonts()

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
        DrawScreenBlur(state.blurStrength, math.max(1, tonumber(blurCfg.Passes) or 5))
    end

    -- 2. Затемняющая подложка + мягкая виньетка по краям
    if state.veilAlpha > 0.5 then
        surface.SetDrawColor(bgCol.r, bgCol.g, bgCol.b, math.Clamp(math.Round(state.veilAlpha), 0, 255))
        surface.DrawRect(0, 0, scrW, scrH)
    end
    DrawVignette(scrW, scrH, state.vignetteAlpha)

    -- 3. Центральный квадратный логотип с плавной анимацией заливки и засечек
    if state.logoAlpha > 0.5 then
        local lAlpha = math.Clamp(math.Round(state.logoAlpha), 0, 255)
        local scale = scrH / 1080
        local boxSize = math.max(96, math.Round((vis.LogoSizeBase or 148) * scale * state.logoScale))
        local border = math.max(1, math.Round((vis.LogoBorderThickness or 2) * scale))

        local x = math.Round((scrW - boxSize) * 0.5)
        local y = math.Round((scrH - boxSize) * 0.5 + state.logoOffsetY * scale)
        local cx = x + boxSize * 0.5
        local cy = y + boxSize * 0.5

        -- Полупрозрачная подложка рамки (как в .logo-square)
        surface.SetDrawColor(bgCol.r, bgCol.g, bgCol.b, math.Round(lAlpha * 0.78))
        surface.DrawRect(x, y, boxSize, boxSize)

        -- Акцентная заливка снизу вверх (плавно опускается при раскрытии мира)
        if state.logoFill > 0.005 then
            local fillH = math.Round(boxSize * math.Clamp(state.logoFill, 0, 1))
            surface.SetDrawColor(accCol.r, accCol.g, accCol.b, lAlpha)
            surface.DrawRect(x, y + (boxSize - fillH), boxSize, fillH)
        end

        -- Рамка квадрата (переходит от акцентной к тонкой белой по мере спада заливки)
        local br = Lerp(state.logoFill, 255, accCol.r)
        local bg = Lerp(state.logoFill, 255, accCol.g)
        local bb = Lerp(state.logoFill, 255, accCol.b)
        local ba = Lerp(state.logoFill, 0.28, 1.0)
        surface.SetDrawColor(br, bg, bb, math.Round(lAlpha * ba))
        surface.DrawOutlinedRect(x, y, boxSize, boxSize, border)

        -- Бегущая полоска активности внизу квадрата во время ожидания мира
        if state.phase == STATE_HOLDING and state.logoFill < 0.35 then
            local sweep = (RealTime() * 0.85) % 1
            local barW = math.Round(boxSize * 0.35)
            local barX = x + math.Round((boxSize - barW) * sweep)
            surface.SetDrawColor(accCol.r, accCol.g, accCol.b, math.Round(lAlpha * 0.9))
            surface.DrawRect(barX, y + boxSize - border, barW, border)
        end

        -- Тактические угловые засечки
        local bracketOffset = math.Round(8 * scale)
        local bracketLen = math.max(8, math.Round(12 * scale))
        DrawCornerBrackets(
            x, y, boxSize, bracketOffset, bracketLen, border,
            Color(br, bg, bb, math.Round(lAlpha * Lerp(state.logoFill, 0.55, 0.95)))
        )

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
                    "SeamlessIntro_Sub",
                    cx,
                    y + boxSize - math.Round(boxSize * 0.14),
                    Color(txtCol.r, txtCol.g, txtCol.b, math.Round(lAlpha * 0.85)),
                    TEXT_ALIGN_CENTER,
                    TEXT_ALIGN_CENTER
                )
            end
        end

        -- Статусная подпись под логотипом
        local statusText = vis.TextInitializing or "СИНХРОНИЗАЦИЯ С СЕРВЕРОМ..."
        if state.phase == STATE_EXITING then
            statusText = vis.TextEnteringWorld or "ВХОД В ИГРУ"
        elseif state.clientInitialized and not state.serverReady then
            statusText = vis.TextWaitingCharacter or "ПОДГОТОВКА ПЕРСОНАЖА..."
        end

        draw.SimpleText(
            statusText,
            "SeamlessIntro_Status",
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
    local maxBlur = tonumber(blurCfg.MaxStrength) or 7.5
    local tintAlpha = tonumber(vis.WorldTintAlpha) or 95
    local vigMax = tonumber(vis.VignetteAlpha) or 185

    if state.phase == STATE_HOLDING then
        state.logoAlpha = 255
        state.logoScale = 1
        state.logoOffsetY = 0
        state.camBlend = 0

        if state.clientInitialized and state.initTime then
            local sinceInit = now - state.initTime
            local revealDelay = tonumber(timings.RevealBlurDelay) or 0.35
            local revealDur = math.max(0.15, tonumber(timings.RevealBlurDuration) or 0.95)

            if sinceInit <= revealDelay then
                state.veilAlpha = 255
                state.vignetteAlpha = 0
                state.blurStrength = maxBlur
                state.logoFill = 1
            else
                local revealT = EaseOutCubic((sinceInit - revealDelay) / revealDur)
                state.veilAlpha = Lerp(revealT, 255, tintAlpha)
                state.vignetteAlpha = Lerp(revealT, 0, vigMax)
                state.blurStrength = maxBlur
                -- Акцентная заливка мягко стекает вниз, открывая обводку и размытый мир
                state.logoFill = Lerp(revealT, 1, 0)
            end

            local minHold = tonumber(timings.MinHoldDuration) or 1.4
            if state.serverReady and sinceInit >= minHold then
                state.phase = STATE_EXITING
                state.exitStartTime = now
                state.exitStartVeil = state.veilAlpha
                state.exitStartBlur = state.blurStrength
                state.exitStartFill = state.logoFill
            end
        else
            state.veilAlpha = 255
            state.vignetteAlpha = 0
            state.blurStrength = maxBlur
            state.logoFill = 1
        end
    elseif state.phase == STATE_EXITING then
        local fadeDur = math.max(0.8, tonumber(timings.FadeOutDuration) or 2.8)
        local rawT = math.Clamp((now - (state.exitStartTime or now)) / fadeDur, 0, 1)

        -- 1. Логотип уходит первым (0.0 -> 0.62): лёгкое сжатие и уход вверх
        local logoT = EaseOutCubic(math.Clamp(rawT / 0.62, 0, 1))
        state.logoAlpha = Lerp(logoT, 255, 0)
        state.logoScale = Lerp(logoT, 1.0, 0.88)
        state.logoOffsetY = Lerp(logoT, 0, -16)
        state.logoFill = Lerp(logoT, state.exitStartFill or 0, 0)

        -- 2. Размытие и затемнение растворяются плавно вслед за логотипом (0.1 -> 1.0)
        local blurT = SmoothStep(math.Clamp((rawT - 0.1) / 0.9, 0, 1))
        state.blurStrength = Lerp(blurT, state.exitStartBlur or maxBlur, 0)
        state.veilAlpha = Lerp(blurT, state.exitStartVeil or tintAlpha, 0)
        state.vignetteAlpha = Lerp(blurT, vigMax, 0)

        -- 3. Камера непрерывно пикирует в глаза игрока (кривая EaseInOutQuart в CalcView)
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
    state.exitStartVeil = nil
    state.exitStartBlur = nil
    state.exitStartFill = nil

    state.blurStrength = tonumber(cfg.Blur and cfg.Blur.MaxStrength) or 7.5
    state.logoAlpha = 255
    state.logoScale = 1
    state.logoOffsetY = 0
    state.logoFill = 1
    state.veilAlpha = 255
    state.vignetteAlpha = 0
    state.camBlend = 0

    RegisterHooks()

    local holdTime = (tonumber(timings.MinHoldDuration) or 1.4) + 2.0
    timer.Simple(holdTime, function()
        state.serverReady = true
    end)
end)
