--[[
    Seamless Intro — Серверная часть
    Синхронизирует готовность клиента (InitPostEntity) и готовность персонажа
    (MilitaryRP CharacterSystem / DarkRP / Helix / Sandbox), а также плавный перелёт
    при выборе персонажа в CharacterSystem.
]]

util.AddNetworkString("SeamlessIntro_ClientReady")
util.AddNetworkString("SeamlessIntro_StartExit")
util.AddNetworkString("SeamlessIntro_StartSwoop")
util.AddNetworkString("SeamlessIntro_ClientFinished")
util.AddNetworkString("SeamlessIntro_AdminPreview")

local function GetCfg()
    return SeamlessIntro and SeamlessIntro.Config or {}
end

local function TryDispatchExit(ply)
    if not IsValid(ply) or ply.SeamlessIntroExitSent then return end
    if not ply.SeamlessIntroClientReady or not ply.SeamlessIntroServerReady then return end

    ply.SeamlessIntroExitSent = true

    if ply.SeamlessIntroToMenu then
        ply.SeamlessIntroAwaitingCharSelect = true
        ply.SeamlessIntroActive = false
        ply:SetNWBool("SeamlessIntro_Active", false)
    end

    net.Start("SeamlessIntro_StartExit")
        net.WriteBool(ply.SeamlessIntroToMenu == true)
    net.Send(ply)
end

local function MarkServerReady(ply, toMenu)
    if not IsValid(ply) or ply.SeamlessIntroServerReady then return end
    ply.SeamlessIntroServerReady = true
    ply.SeamlessIntroToMenu = (toMenu == true)
    TryDispatchExit(ply)
end

hook.Add("PlayerInitialSpawn", "SeamlessIntro_InitPlayer", function(ply)
    if not IsValid(ply) or ply:IsBot() then return end

    local cfg = GetCfg()
    local gm = SeamlessIntro.GetDetectedGamemode()

    ply.SeamlessIntroActive = true
    ply.SeamlessIntroClientReady = false
    ply.SeamlessIntroServerReady = false
    ply.SeamlessIntroExitSent = false
    ply.SeamlessIntroToMenu = false
    ply.SeamlessIntroAwaitingCharSelect = false
    ply:SetNWBool("SeamlessIntro_Active", true)

    -- Для MilitaryRP (CharacterSystem) и Helix даём 1.25с на отправку меню выбора персонажа
    if gm == "militaryrp" and cfg.MilitaryRPExitTarget == "char_menu" then
        timer.Simple(1.25, function()
            if not IsValid(ply) then return end
            if ply.IsChoosingChar then
                MarkServerReady(ply, true)
            elseif ply:Alive() then
                MarkServerReady(ply, false)
            end
        end)
    elseif gm == "helix" and cfg.HelixExitTarget == "char_menu" then
        timer.Simple(0.8, function()
            if IsValid(ply) then
                MarkServerReady(ply, true)
            end
        end)
    end

    local timeout = tonumber(cfg.ServerReadyTimeout) or 25
    timer.Create("SeamlessIntro_Timeout_" .. ply:SteamID64(), timeout, 1, function()
        if not IsValid(ply) or ply.SeamlessIntroExitSent then return end
        ply.SeamlessIntroClientReady = true
        MarkServerReady(ply, ply.IsChoosingChar == true)
    end)
end)

hook.Add("PlayerSpawn", "SeamlessIntro_PlayerSpawn", function(ply)
    if not IsValid(ply) or ply:IsBot() then return end

    local cfg = GetCfg()
    local gm = SeamlessIntro.GetDetectedGamemode()

    -- Плавный облет и пикирование сразу после выбора/создания персонажа в CharacterSystem
    if gm == "militaryrp" and ply.SeamlessIntroAwaitingCharSelect and cfg.SeamlessCharSpawnSwoop then
        timer.Simple(0.12, function()
            if not IsValid(ply) or ply.IsChoosingChar then return end
            ply.SeamlessIntroAwaitingCharSelect = false
            ply.SeamlessIntroActive = true
            ply:SetNWBool("SeamlessIntro_Active", true)
            -- Убираем резкую чёрную вспышку ScreenFade из sv_core.lua
            ply:ScreenFade(SCREENFADE.PURGE, color_black, 0, 0)

            net.Start("SeamlessIntro_StartSwoop")
            net.Send(ply)
        end)
        return
    end

    if ply.SeamlessIntroServerReady or ply.SeamlessIntroExitSent then return end

    timer.Simple(0.35, function()
        if not IsValid(ply) or ply.SeamlessIntroServerReady then return end

        if gm == "militaryrp" then
            if ply.IsChoosingChar then return end
            MarkServerReady(ply, false)
            return
        end

        if gm == "helix" then
            if cfg.HelixExitTarget == "character_spawn" then
                if ply.GetCharacter and not ply:GetCharacter() then return end
                MarkServerReady(ply, false)
            end
            return
        end

        MarkServerReady(ply, false)
    end)
end)

hook.Add("PlayerIsLoaded", "SeamlessIntro_MilitaryRPLoaded", function(ply)
    if not IsValid(ply) or ply:IsBot() then return end
    if ply.SeamlessIntroServerReady or ply.SeamlessIntroExitSent then return end

    local cfg = GetCfg()
    if SeamlessIntro.GetDetectedGamemode() ~= "militaryrp" then return end

    timer.Simple(0.4, function()
        if not IsValid(ply) or ply.SeamlessIntroServerReady then return end
        if not ply.IsChoosingChar then
            MarkServerReady(ply, false)
        elseif cfg.MilitaryRPExitTarget == "char_menu" then
            timer.Simple(0.9, function()
                if IsValid(ply) and not ply.SeamlessIntroServerReady then
                    MarkServerReady(ply, true)
                end
            end)
        end
    end)
end)

hook.Add("PlayerLoadedChar", "SeamlessIntro_HelixCharLoaded", function(ply)
    if not IsValid(ply) or ply:IsBot() then return end
    local cfg = GetCfg()
    if cfg.HelixExitTarget == "character_spawn" then
        timer.Simple(0.25, function()
            if IsValid(ply) then
                MarkServerReady(ply, false)
            end
        end)
    end
end)

hook.Add("PlayerDisconnected", "SeamlessIntro_CleanupPlayer", function(ply)
    if IsValid(ply) and ply:SteamID64() then
        timer.Remove("SeamlessIntro_Timeout_" .. ply:SteamID64())
    end
end)

net.Receive("SeamlessIntro_ClientReady", function(_, ply)
    if not IsValid(ply) or ply.SeamlessIntroClientReady then return end
    ply.SeamlessIntroClientReady = true
    TryDispatchExit(ply)
end)

net.Receive("SeamlessIntro_ClientFinished", function(_, ply)
    if not IsValid(ply) then return end
    ply.SeamlessIntroActive = false
    ply:SetNWBool("SeamlessIntro_Active", false)
    if ply:SteamID64() then
        timer.Remove("SeamlessIntro_Timeout_" .. ply:SteamID64())
    end
end)

hook.Add("EntityTakeDamage", "SeamlessIntro_SpawnProtect", function(ent)
    if not IsValid(ent) or not ent:IsPlayer() then return end
    local cfg = GetCfg()
    if cfg.ProtectDuringIntro and ent.SeamlessIntroActive then
        return true
    end
end)

hook.Add("StartCommand", "SeamlessIntro_FreezeInput", function(ply, cmd)
    if not IsValid(ply) or not ply.SeamlessIntroActive then return end
    local cfg = GetCfg()
    if cfg.FreezeInputDuringIntro then
        cmd:ClearMovement()
        cmd:ClearButtons()
    end
end)

local function IsAllowedAdmin(ply)
    if not IsValid(ply) then return true end
    return ply:IsAdmin() or ply:IsSuperAdmin() or ply:GetUserGroup() == "founder"
end

concommand.Add("seamless_intro_getpos", function(ply)
    if not IsValid(ply) or not IsAllowedAdmin(ply) then return end

    local pos = ply:EyePos()
    local ang = ply:EyeAngles()
    local mapName = string.lower(game.GetMap() or "unknown")

    local snippet = string.format(
        '["%s"] = {\n    StartPos = Vector(%.2f, %.2f, %.2f),\n    EndPos   = Vector(%.2f, %.2f, %.2f),\n    StartAng = Angle(%.2f, %.2f, 0),\n    EndAng   = Angle(%.2f, %.2f, 0),\n    FOV      = 72\n},',
        mapName,
        pos.x, pos.y, pos.z,
        pos.x + 250, pos.y + 150, pos.z - 60,
        ang.p, ang.y,
        ang.p, ang.y + 12
    )

    ply:ChatPrint("[SeamlessIntro] Координаты выведены в консоль (~).")
    ply:PrintMessage(HUD_PRINTCONSOLE, "\n--- SeamlessIntro Camera Preset ---\n" .. snippet .. "\n-----------------------------------\n")
end)

concommand.Add("seamless_intro_preview", function(ply)
    if not IsValid(ply) or not IsAllowedAdmin(ply) then return end

    net.Start("SeamlessIntro_AdminPreview")
    net.Send(ply)
end)
