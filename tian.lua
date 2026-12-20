local __TIAN_SRC = [=[
local originalPrint = print
local function logQuiet(...) end
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer = Players.LocalPlayer

local TianHubState = getgenv().TianHubState or {}
getgenv().TianHubState = TianHubState
TianHubState.AutoCrouch = TianHubState.AutoCrouch == true

_G.TianMotionUpdate = function(tr, pos, now, eng)
    local buf = tr.buf
    if not buf then buf = {}; tr.buf = buf end
    buf[#buf + 1] = { t = now, p = Vector3.new(pos.X, 0, pos.Z) }
    while #buf > 2 and now - buf[1].t > 0.4 do table.remove(buf, 1) end
    local n = #buf
    local newest = buf[n]
    local function sampleAt(age)
        local best = buf[1]
        for i = 1, n do
            if now - buf[i].t >= age then best = buf[i] else break end
        end
        return best
    end
    local function velOver(age)
        local sm = sampleAt(age)
        local dt = newest.t - sm.t
        if dt < 0.015 then return nil end
        return (newest.p - sm.p) / dt
    end

    local vRecent = velOver(0.06)
    local vMid = velOver(0.15)
    local sOld, sMid = sampleAt(0.20), sampleAt(0.06)
    local vPrev
    if sMid.t - sOld.t > 0.04 then vPrev = (sMid.p - sOld.p) / (sMid.t - sOld.t) end

    if (not vRecent or vRecent.Magnitude < 2) and eng and eng.Magnitude >= 4 then vRecent = eng end
    if not vRecent then return tr.ema or Vector3.zero, 0.5 end

    local oldest = buf[1]
    if newest.t - oldest.t > 0.25 and (newest.p - oldest.p).Magnitude < 1.2 then
        tr.moving = false
        tr.ema = Vector3.zero
        return Vector3.zero, 1
    end

    local spd = vRecent.Magnitude
    if tr.moving then
        if spd < 2 then tr.moving = false end
    elseif spd > 4 then
        tr.moving = true
    end
    if not tr.moving then
        tr.ema = Vector3.zero
        return Vector3.zero, 1
    end

    local target = vMid or vRecent
    if not tr.ema or tr.ema.Magnitude < 1 then tr.ema = target end
    local dtm = math.clamp(now - (tr.emaT or now), 0, 0.1)
    tr.emaT = now

    if vPrev and vPrev.Magnitude > 3 and vRecent.Magnitude > 3
            and vRecent.Unit:Dot(vPrev.Unit) < 0.75
            and now - (tr.changeAt or -10) > 0.5 then
        tr.changeAt = now
        tr.ema = vRecent
    else
        tr.ema = tr.ema:Lerp(target, 1 - math.exp(-dtm * 10))
    end

    local since = now - (tr.changeAt or -10)
    local conf = since < 0.3 and (0.4 + 0.6 * (since / 0.3)) or 1
    return tr.ema, conf
end

pcall(function() if cleardrawcache then cleardrawcache() end end)

pcall(function()
    if _G.TianConns then
        for _, c in pairs(_G.TianConns) do pcall(function() c:Disconnect() end) end
    end
    _G.TianConns = {}
end)
pcall(function()
    for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
        local ch = plr.Character
        if ch then
            for _, n in ipairs({ "TianHub_PlayerESP", "TianHub_PlayerTag", "TianHub_ItemESP" }) do
                local o = ch:FindFirstChild(n)
                if o then o:Destroy() end
            end
        end
    end
end)

if CoreGui:FindFirstChild("TianHubUI") then
    CoreGui.TianHubUI:Destroy()
end

local UI = {}
do
    local player = LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local ContentProvider = game:GetService("ContentProvider")
    local function getGuiParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and cg then
            local okT = pcall(function() local t = Instance.new("Folder"); t.Parent = cg; t:Destroy() end)
            if okT then return cg end
        end
        return playerGui
    end
    local GUI_PARENT = getGuiParent()

    for _, container in ipairs({GUI_PARENT, playerGui, CoreGui}) do
        for _, n in ipairs({"TianHub", "TianHubUI"}) do
            local old = container:FindFirstChild(n)
            if old then old:Destroy() end
        end
    end

    local C = {
        -- Unified black menu shell; purple is reserved for accent/active indicators.
        bg = Color3.fromRGB(9, 9, 11),             -- #09090F
        sidebar = Color3.fromRGB(9, 9, 11),         -- black sidebar base
        panel = Color3.fromRGB(5, 5, 5),            -- #050505 GroupBox/tab base
        panel2 = Color3.fromRGB(5, 5, 5),            -- keep secondary surfaces black
        hover = Color3.fromRGB(5, 5, 5),             -- no purple/gray tab fill on hover/active
        line = Color3.fromRGB(62, 64, 70),
        text = Color3.fromRGB(245, 243, 255),
        muted = Color3.fromRGB(160, 163, 170),
        sub = Color3.fromRGB(205, 208, 215),
        off = Color3.fromRGB(38, 40, 46),
        red = Color3.fromRGB(235, 80, 120),
    }
    local DEFAULT_ACCENT = Color3.fromRGB(255, 255, 255) -- TianHub white

    local HUB_NAME = "TianHub"
    local HUB_VERSION = "v88888888888"

    -- ===== HOME TAB: isi sesuai kebutuhan (kosongkan link kalau belum ada) =====
    local HOME_CREATOR   = "TianHub"             -- nama pembuat script
    local HOME_GAME      = "Violence District"   -- game yang didukung
    local HOME_DISCORD   = ""                    -- link discord
    local HOME_LINK      = ""                    -- link lain (website / channel)
    local HOME_CHANGELOG = {
        "+ Tab Home, Anti AFK, Auto Rejoin, Server Hop",
        "+ HD Mode di LIGHTING",
        "+ Tombol floating jadi satu panel",
        "- Auto Farm dan Auto Generator dihapus",
    }

    -- Gambar untuk tombol menu GUI, banner menu GUI, dan semua tombol floating fitur.
    local TIANHUB_ASSET = "rbxassetid://87780910057088"
    local LOGO_ASSETS = {
        TIANHUB_ASSET,
    }

    -- Gambar background menu GUI.
    local BG_ASSET = "rbxassetid://114438604045565"
    local LOGO_BG = Color3.fromRGB(8, 8, 10)

    local LOGO_URL = ""
    local LOGO_BASE64 = ""

    local CONFIG_FOLDER = "TianHub"

    local TABS = {
        {Name = "Home",     Icon = "house",    Desc = "Welcome, about and session info"},
        {Name = "Main",     Icon = "layout-dashboard", Desc = "Movement, camera and utilities"},
        {Name = "Survivor", Icon = "user",     Desc = "Generator, parry and survivor abilities"},
        {Name = "Killer",   Icon = "swords",   Desc = "Combat, spear and killer abilities"},
        {Name = "ESP",      Icon = "eye",      Desc = "Players, map, information and world effects"},
        {Name = "Settings", Icon = "settings", Desc = "Interface, configs and session info"},
    }

    local DESIGN_W, DESIGN_H = 900, 550
    local SIDE_X, SIDE_W = 8, 184
    -- Sidebar and content touch edge-to-edge so the menu reads as one unified surface.
    local CONTENT_X = SIDE_X + SIDE_W

    local animationsEnabled = true
    local keptConnections = {}
    local accent = DEFAULT_ACCENT
    local accentListeners = {}

    local function keep(conn)
        table.insert(keptConnections, conn)
        return conn
    end

    local function onAccent(fn)
        table.insert(accentListeners, fn)
        pcall(fn)
    end

    local function accentText()
        return accent:Lerp(C.text, 0.3)
    end

    local function setAccent(color)
        accent = color
        for _, fn in ipairs(accentListeners) do
            pcall(fn)
        end
    end

    local function create(className, props, parent)
        local obj = Instance.new(className)
        props = props or {}

        -- TIANHUB: samakan transparansi seluruh panel/menu GUI menjadi 20%.
        -- Hanya berlaku untuk GuiObject di dalam ScreenGui, tidak menyentuh ESP/world objects.
        local insideScreenGui = false
        local ancestor = parent
        while ancestor do
            if ancestor:IsA("ScreenGui") then
                insideScreenGui = true
                break
            end
            ancestor = ancestor.Parent
        end

        if insideScreenGui
                and obj:IsA("GuiObject")
                and props.BackgroundColor3 ~= nil
                and props.BackgroundTransparency == nil then
            -- Apply the menu's default glass tint only when a component has no
            -- explicit transparency. Intentional transparent feature rows stay clear.
            props.BackgroundTransparency = 0.20
        end

        for k, v in pairs(props) do
            obj[k] = v
        end
        obj.Parent = parent
        return obj
    end

    local function round(parent, radius)
        return create("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
    end

    local function outline(parent, thickness, transparency, color)
        return create("UIStroke", {
            Color = color or C.line,
            Thickness = thickness or 1,
            Transparency = transparency or 0.85,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, parent)
    end

    -- Palet shimmer GroupBox: satu sumber warna dipakai bersama oleh GroupBox,
    -- cincin menu utama, status FPS, dan sinkronisasi tema. Tanpa local baru
    -- supaya batas 200 local per fungsi tidak terlewati.
    -- Shimmer default = putih premium. Warna tema/accent hanya dipakai saat Custom Background aktif.
    UI.WhiteShimmer = true
    UI.ShimmerBase = function(color)
        if UI.WhiteShimmer then return Color3.fromRGB(255, 255, 255) end
        return color
    end
    UI.ShimmerBannerColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new(Color3.fromRGB(255, 255, 255))
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.50, accent),
            ColorSequenceKeypoint.new(1.00, C.text),
        })
    end

    UI.ShimmerEdgeColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(92, 96, 106)),
                ColorSequenceKeypoint.new(0.18, Color3.fromRGB(232, 236, 244)),
                ColorSequenceKeypoint.new(0.31, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.43, Color3.fromRGB(232, 236, 244)),
                ColorSequenceKeypoint.new(0.68, Color3.fromRGB(92, 96, 106)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(92, 96, 106)),
            })
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.18, accent),
            ColorSequenceKeypoint.new(0.31, C.text),
            ColorSequenceKeypoint.new(0.43, accent),
            ColorSequenceKeypoint.new(0.68, C.line),
            ColorSequenceKeypoint.new(1.00, C.line),
        })
    end

    UI.ShimmerGlowColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(70, 73, 82)),
                ColorSequenceKeypoint.new(0.22, Color3.fromRGB(224, 229, 239)),
                ColorSequenceKeypoint.new(0.38, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.52, Color3.fromRGB(224, 229, 239)),
                ColorSequenceKeypoint.new(0.78, Color3.fromRGB(70, 73, 82)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(70, 73, 82)),
            })
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.22, accent),
            ColorSequenceKeypoint.new(0.38, C.text),
            ColorSequenceKeypoint.new(0.52, accent),
            ColorSequenceKeypoint.new(0.78, C.line),
            ColorSequenceKeypoint.new(1.00, C.line),
        })
    end

    -- Shimmer melingkar: warna, gradient, dan gerakan sama persis dengan outline GroupBox
    -- (garis tepi berputar + glow luar yang berputar berlawanan arah dan berdenyut).
    -- Dipakai di menu utama & status FPS. Warna otomatis ikut accent/tema.
    local function addShimmerRing(parent, ringThickness, glowThickness, period)
        ringThickness = ringThickness or 2.2
        glowThickness = glowThickness or 3.2
        period = period or 2.7

        local ring = Instance.new("UIStroke")
        ring.Name = "TianHubShimmerRingStroke"
        ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        ring.Color = UI.ShimmerBase(C.line)
        ring.Thickness = ringThickness
        ring.Transparency = 0.04
        ring.Parent = parent

        local ringGrad = Instance.new("UIGradient")
        ringGrad.Name = "TianHubShimmerRing"
        ringGrad.Color = UI.ShimmerEdgeColors()
        ringGrad.Parent = ring

        local glow = Instance.new("UIStroke")
        glow.Name = "TianHubShimmerGlowStroke"
        glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        glow.Color = UI.ShimmerBase(accent)
        glow.Thickness = glowThickness
        glow.Transparency = 0.56
        glow.Parent = parent

        local glowGrad = Instance.new("UIGradient")
        glowGrad.Name = "TianHubShimmerGlow"
        glowGrad.Color = UI.ShimmerGlowColors()
        glowGrad.Parent = glow

        onAccent(function()
            ring.Color = UI.ShimmerBase(C.line)
            glow.Color = UI.ShimmerBase(accent)
            ringGrad.Color = UI.ShimmerEdgeColors()
            glowGrad.Color = UI.ShimmerGlowColors()
        end)

        TweenService:Create(ringGrad,
            TweenInfo.new(period, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = 360 }):Play()
        TweenService:Create(glowGrad,
            TweenInfo.new(period * 1.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = -360 }):Play()
        TweenService:Create(glow,
            TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { Transparency = 0.34, Thickness = glowThickness * 1.25 }):Play()
        return ring, glow
    end

    local function tween(obj, duration, props)
        local d = animationsEnabled and (duration or 0.12) or 0
        local t = TweenService:Create(obj, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
        t:Play()
        return t
    end

    local function canHover()
        return UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
    end

    local function bar(parent, w, h, x, y, rot, color)
        local f = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(w, h),
            Position = UDim2.fromOffset(x, y),
            Rotation = rot or 0,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
        }, parent)
        round(f, math.max(1, h / 2))
        return f
    end

    local function makeChevron(parent, color, position, anchor)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(14, 14),
            Position = position,
            AnchorPoint = anchor or Vector2.new(0.5, 0.5),
            BackgroundTransparency = 1,
        }, parent)
        local a = bar(holder, 6.5, 2, 4.8, 6.2, 45, color)
        local b = bar(holder, 6.5, 2, 9.2, 6.2, -45, color)
        return {
            Holder = holder,
            SetColor = function(c)
                a.BackgroundColor3 = c
                b.BackgroundColor3 = c
            end,
        }
    end

    local function makeSearchIcon(parent, color, position)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(16, 16),
            Position = position,
            AnchorPoint = Vector2.new(0, 0.5),
            BackgroundTransparency = 1,
        }, parent)
        local ring = create("Frame", {
            Size = UDim2.fromOffset(10, 10),
            Position = UDim2.fromOffset(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, holder)
        round(ring, 5)
        outline(ring, 1.6, 0, color)
        bar(holder, 5, 1.8, 12.4, 12.4, 45, color)
        return holder
    end

    local ICON_PROVIDER_URL = "https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/refs/heads/main/source.lua"
    local IconProvider = nil
    local iconObjects = {}

    local function resolveIcon(name)
        if not IconProvider then return nil end
        local ok, asset = pcall(function()
            return IconProvider.GetAsset(name)
        end)
        if ok and type(asset) == "table" and asset.Url then
            return asset
        end
        return nil
    end

    local function makeIcon(parent, iconName, size, color, position, anchor, noLetter)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(size, size),
            Position = position or UDim2.new(),
            AnchorPoint = anchor or Vector2.new(0, 0),
            BackgroundTransparency = 1,
        }, parent)

        local img = create("ImageLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ImageColor3 = color,
            ScaleType = Enum.ScaleType.Fit,
            Image = "",
            Visible = false,
        }, holder)

        local letter = create("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            TextColor3 = color,
            TextSize = math.max(8, math.floor(size * 0.7)),
            Font = Enum.Font.GothamBold,
            Visible = not noLetter,
        }, holder)

        local currentName = iconName
        local obj = {Holder = holder}
        local curColor = color
        local drawn = create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
        }, holder)
        local parts = {}

        local function clearDrawn()
            for _, p in ipairs(parts) do pcall(function() p.inst:Destroy() end) end
            parts = {}
        end
        local function rect(w, h, cx, cy, rot, cr)
            local f = create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(cx, cy),
                Size = UDim2.fromOffset(math.max(1, w * size), math.max(1, h * size)),
                Rotation = rot or 0,
                BackgroundColor3 = curColor,
                BorderSizePixel = 0,
            }, drawn)
            create("UICorner", {CornerRadius = UDim.new(cr or 0, 0)}, f)
            if cr and cr > 0 and cr < 1 then
                f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, math.max(1, cr * size))
            end
            parts[#parts + 1] = {inst = f, kind = "bg"}
            return f
        end
        local function disc(d, cx, cy)
            local f = rect(d, d, cx, cy, 0, 0)
            f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
            return f
        end
        local function ring(d, cx, cy, th)
            local f = create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(cx, cy),
                Size = UDim2.fromOffset(d * size, d * size),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
            }, drawn)
            create("UICorner", {CornerRadius = UDim.new(1, 0)}, f)
            local st = create("UIStroke", {Color = curColor, Thickness = th}, f)
            parts[#parts + 1] = {inst = st, kind = "stroke"}
            return f
        end

        function obj.Set(name)
            currentName = name
            -- Prefer remote image assets for every icon. Do not render icons
            -- from primitive Frames; keep the frame-based drawing only as unused
            -- legacy code so existing callers remain compatible.
            local info = resolveIcon(name)
            if info then
                clearDrawn()
                drawn.Visible = false
                letter.Visible = false
                img.Visible = true
                img.Image = info.Url
                img.ImageRectSize = info.ImageRectSize or Vector2.new(0, 0)
                img.ImageRectOffset = info.ImageRectOffset or Vector2.new(0, 0)
            else
                img.Visible = false
                drawn.Visible = false
                letter.Visible = not noLetter
                letter.Text = string.upper(string.sub(tostring(name), 1, 1))
            end
        end

        function obj.Refresh()
            if holder.Parent then
                obj.Set(currentName)
            end
        end

        function obj.SetColor(c, animated)
            if animated then
                tween(img, 0.1, {ImageColor3 = c})
                tween(letter, 0.1, {TextColor3 = c})
            else
                img.ImageColor3 = c
                letter.TextColor3 = c
            end
            curColor = c
            for _, p in ipairs(parts) do
                if p.kind == "bg" then
                    p.inst.BackgroundColor3 = c
                elseif p.kind == "stroke" then
                    p.inst.Color = c
                end
            end
        end

        table.insert(iconObjects, obj)
        obj.Set(iconName)
        return obj
    end

    local ICON_PROVIDER_URLS = {
        ICON_PROVIDER_URL,
        "https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/main/source.lua",
        "https://cdn.jsdelivr.net/gh/deividcomsono/lucide-roblox-direct@main/source.lua",
    }
    local ICON_PROVIDER_CACHE = "TianHub_Lucide.lua"

    task.spawn(function()
        local function tryLoad(src)
            if type(src) ~= "string" or #src < 500 then return nil end
            local fn = loadstring(src)
            if type(fn) ~= "function" then return nil end
            local ok, lib = pcall(fn)
            if ok and type(lib) == "table" and lib.GetAsset then return lib end
            return nil
        end

        local lib
        -- 1) Cache lokal terlebih dahulu agar ikon tetap tersedia saat sumber remote tidak dapat diakses.
        if type(readfile) == "function" and type(isfile) == "function" then
            local okF, has = pcall(isfile, ICON_PROVIDER_CACHE)
            if okF and has then
                local okR, src = pcall(readfile, ICON_PROVIDER_CACHE)
                if okR then lib = tryLoad(src) end
            end
        end

        -- 2) Unduh dengan beberapa mirror dan ulangi sampai berhasil.
        local attempt = 0
        while not lib and attempt < 12 do
            attempt = attempt + 1
            for _, url in ipairs(ICON_PROVIDER_URLS) do
                local src
                local okGet = pcall(function() src = game:HttpGet(url) end)
                if not okGet or not src then pcall(function() src = game:HttpGetAsync(url) end) end
                lib = tryLoad(src)
                if lib then
                    if type(writefile) == "function" then pcall(writefile, ICON_PROVIDER_CACHE, src) end
                    break
                end
            end
            if not lib then task.wait(math.min(2 + attempt, 8)) end
        end

        if lib then
            IconProvider = lib
            for _ = 1, 3 do
                for _, o in ipairs(iconObjects) do pcall(o.Refresh) end
                task.wait(1) -- ikon yang dibuat belakangan ikut terpasang
            end
            logQuiet("[TianHub] aset ikon dimuat")
        else
            logQuiet("[TianHub] aset ikon gagal dimuat setelah beberapa percobaan")
        end
    end)

    local logoTargets = {}

    local function registerLogo(img, fallback)
        table.insert(logoTargets, {img = img, fallback = fallback})
        img.Image = LOGO_ASSETS[1]

        task.spawn(function()
            for _ = 1, 120 do
                if not img.Parent then return end
                if img.IsLoaded then
                    fallback.Visible = false
                    return
                end
                task.wait(0.25)
            end
        end)
    end

    local B64CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local function b64decode(data)
        data = string.gsub(data, "[^%w%+/=]", "")
        local out, buffer, bits = {}, 0, 0
        for i = 1, #data do
            local c = string.sub(data, i, i)
            if c == "=" then break end
            local v = string.find(B64CHARS, c, 1, true)
            if v then
                buffer = buffer * 64 + (v - 1)
                bits += 6
                if bits >= 8 then
                    bits -= 8
                    local div = 2 ^ bits
                    local byte = math.floor(buffer / div)
                    buffer = buffer - byte * div
                    table.insert(out, string.char(byte))
                end
            end
        end
        return table.concat(out)
    end

    local function prepareLocalLogo()
        if LOGO_URL == "" and LOGO_BASE64 == "" then return nil end
        if type(writefile) ~= "function" or type(getcustomasset) ~= "function" then
            logQuiet("[TianHub] executor tidak mendukung writefile/getcustomasset, logo lokal dilewati")
            return nil
        end
        local ok, result = pcall(function()
            local data
            if LOGO_BASE64 ~= "" then
                data = b64decode(LOGO_BASE64)
            else
                local okGet = pcall(function()
                    data = game:HttpGet(LOGO_URL)
                end)
                if not okGet or not data then
                    data = game:HttpGetAsync(LOGO_URL)
                end
            end
            if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(CONFIG_FOLDER) then
                makefolder(CONFIG_FOLDER)
            end
            local path = CONFIG_FOLDER .. "/logo.png"
            writefile(path, data)
            return getcustomasset(path)
        end)
        if ok and result then
            return result
        end
        logQuiet("[TianHub] logo lokal gagal dibuat: " .. tostring(result))
        return nil
    end

    local function startLogoResolver(parentGui)
        task.spawn(function()
            local localAsset = prepareLocalLogo()
            if localAsset then
                for _, t in ipairs(logoTargets) do
                    if t.img.Parent then
                        t.img.Image = localAsset
                        if t.img.Name == "FloatingLogoImage" then
                            t.img.ImageTransparency = 0
                        end

                        task.spawn(function()
                            for _ = 1, 40 do
                                if not t.img.Parent then return end
                                if t.img.IsLoaded then
                                    t.fallback.Visible = false
                                    return
                                end
                                task.wait(0.25)
                            end
                        end)
                    end
                end
                logQuiet("[TianHub] logo lokal dimuat")
                return
            end
            local function probeImage(content)
                local probe = create("ImageLabel", {
                    Size = UDim2.fromOffset(4, 4),
                    BackgroundTransparency = 1,
                    ImageTransparency = 0.98,
                    Image = content,
                }, parentGui)
                pcall(function()
                    ContentProvider:PreloadAsync({probe})
                end)
                local t0 = os.clock()
                while not probe.IsLoaded and os.clock() - t0 < 5 do
                    task.wait(0.2)
                end
                local good = probe.IsLoaded
                probe:Destroy()
                return good
            end

            local function applyLogo(content)
                for _, t in ipairs(logoTargets) do
                    if t.img.Parent then
                        t.img.Image = content
                        if t.img.Name == "FloatingLogoImage" then
                            t.img.ImageTransparency = 0
                        end
                    end
                end
            end

            local function decalToImage(content)
                local ok, objs = pcall(function()
                    return game:GetObjects(content)
                end)
                if not ok or type(objs) ~= "table" or not objs[1] then return nil end
                local obj = objs[1]
                local tex
                if obj:IsA("Decal") or obj:IsA("Texture") then
                    tex = obj.Texture
                else
                    local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
                    tex = d and d.Texture
                end
                pcall(function() obj:Destroy() end)
                if type(tex) == "string" and tex ~= "" then
                    return tex
                end
                return nil
            end

            for index, id in ipairs(LOGO_ASSETS) do
                if probeImage(id) then
                    if index ~= 1 then applyLogo(id) end
                    logQuiet("[TianHub] logo dimuat: " .. id)
                    return
                end
                local converted = decalToImage(id)
                if converted and probeImage(converted) then
                    applyLogo(converted)
                    logQuiet("[TianHub] logo dimuat (dari Decal): " .. converted)
                    return
                end
            end
            logQuiet("[TianHub] logo belum tersedia; mempertahankan gambar asset tanpa fallback teks")
        end)
    end

    local TianHubBackgroundSync
    local setTianHubBackgroundVisibility
    local applyTianHubBackgroundImage
    local restoreTianHubBackgrounds

    local gui = create("ScreenGui", {
        Name = "TianHub",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 100,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Enabled = false,
    }, GUI_PARENT)
    pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)

    keep(gui.Destroying:Connect(function()
        pcall(restoreTianHubBackgrounds)
        for _, c in ipairs(keptConnections) do
            c:Disconnect()
        end
    end))

    local isOpen = false
    local dragging = false
    local guiLocked = true

    local FLOAT_SIZE = 40
    local FLOAT_RADIUS = 20
    local openButton = create("TextButton", {
        Name = "FloatingOpen",
        Size = UDim2.fromOffset(FLOAT_SIZE, FLOAT_SIZE),
        Position = UDim2.new(0, 14, 0.42, 0),
        BackgroundColor3 = LOGO_BG,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 20,
    }, gui)
    round(openButton, FLOAT_RADIUS)
    local openStroke = outline(openButton, 1.5, 0.35)
    addShimmerRing(openButton, 1.8, 3.2, 2.7)

    local openFallback = create("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.text,
        TextSize = 20,
        Font = Enum.Font.GothamBold,
        Visible = false,
        ZIndex = 21,
    }, openButton)
    local openImage = create("ImageLabel", {
        Name = "FloatingLogoImage",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        -- Fill the whole floating menu button with the TIANHUB artwork.
        ScaleType = Enum.ScaleType.Crop,
        -- Wait for the resolved banner texture so the floating button never shows
        -- the raw decal/placeholder while the banner already shows the final image.
        ImageTransparency = 1,
        ZIndex = 22,
    }, openButton)
    round(openImage, FLOAT_RADIUS)
    registerLogo(openImage, openFallback)

    openButton.MouseEnter:Connect(function()
        tween(openButton, 0.1, {BackgroundColor3 = C.panel2})
    end)
    openButton.MouseLeave:Connect(function()
        tween(openButton, 0.1, {BackgroundColor3 = LOGO_BG})
    end)

    local statusPill = create("Frame", {
        Name = "TianHubFloatingStatus",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -10),
        Size = UDim2.fromOffset(220, 30),
        BackgroundColor3 = Color3.fromRGB(8, 8, 8),
        BackgroundTransparency = 0.28,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 15,
    }, gui)
    round(statusPill, 15)
    create("UIScale", {Scale = 0.75}, statusPill)   -- ukuran status FPS/ping (1 = ukuran asli)
    outline(statusPill, 1, 0.48)
    addShimmerRing(statusPill, 1.6, 3, 2.7)

    local statusLogoFallback = create("TextLabel", {
        Name = "LogoFallback",
        Position = UDim2.fromOffset(6, 5),
        Size = UDim2.fromOffset(19, 19),
        BackgroundColor3 = Color3.fromRGB(38, 38, 38),
        BackgroundTransparency = 0.08,
        Text = "T",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 14,
        Font = Enum.Font.GothamBold,
        ZIndex = 17,
    }, statusPill)
    round(statusLogoFallback, 12)

    local statusLogo = create("ImageLabel", {
        Name = "TianHubStatusLogo",
        Position = UDim2.fromOffset(6, 5),
        Size = UDim2.fromOffset(19, 19),
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 18,
    }, statusPill)
    round(statusLogo, 12)
    registerLogo(statusLogo, statusLogoFallback)

    local function makeStatusText(name, text, x, width, font, color, textSize)
        return create("TextLabel", {
            Name = name,
            Position = UDim2.fromOffset(x, 0),
            Size = UDim2.fromOffset(width, 30),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = color or C.text,
            TextSize = textSize or 11,
            Font = font or Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
            ZIndex = 17,
        }, statusPill)
    end

    makeStatusText("BrandName", "TIAN", 28, 32, Enum.Font.GothamBold, Color3.fromRGB(255, 255, 255), 9)
    makeStatusText("DividerBrand", "│", 60, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusClock = makeStatusText("Clock", "--:--:--", 67, 51, Enum.Font.Code, Color3.fromRGB(225, 225, 225), 8)
    makeStatusText("DividerClock", "│", 118, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusFpsLabel = makeStatusText("FpsValue", "60 FPS", 125, 40, Enum.Font.GothamSemibold, Color3.fromRGB(255, 255, 255), 8)
    makeStatusText("DividerFps", "│", 165, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusPingLabel = makeStatusText("PingValue", "0 ms", 173, 41, Enum.Font.GothamSemibold, Color3.fromRGB(255, 255, 255), 8)

    local currentFps, currentPing = 60, 0
    do
        local acc, frames = 0, 0
        keep(RunService.Heartbeat:Connect(function(dt)
            acc += dt
            frames += 1
            statusClock.Text = os.date("%H:%M:%S")
            if acc >= 0.5 then
                currentFps = math.floor(frames / acc + 0.5)
                acc, frames = 0, 0
                local okp, ping = pcall(function()
                    return player:GetNetworkPing()
                end)
                currentPing = okp and math.floor(ping * 1000 + 0.5) or 0
                statusFpsLabel.Text = string.format("%d FPS", currentFps)
                statusPingLabel.Text = string.format("%d ms", currentPing)
            end
        end))
    end

    local shell = create("Frame", {
        Name = "Shell",
        Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1,
    }, gui)

    local scale = create("UIScale", {Scale = 1}, shell)
    local userScale = 1
    local popValue = create("NumberValue", {Value = 1}, gui)

    local MIN_W, MIN_H = 560, 350
    local curW, curH = DESIGN_W, DESIGN_H
    local baseScale = 1

    local function setSize(w, h)
        local gs = gui.AbsoluteSize
        local sc = math.max(baseScale, 0.05)
        local maxW = math.max(MIN_W, math.floor(gs.X * 0.98 / sc))
        local maxH = math.max(MIN_H, math.floor(gs.Y * 0.98 / sc))
        curW = math.clamp(w, MIN_W, maxW)
        curH = math.clamp(h, MIN_H, maxH)
        shell.Size = UDim2.fromOffset(curW, curH)
    end

    local function updateScale()
        local fit = 1
        local size = gui.AbsoluteSize
        if size.X > 0 and size.Y > 0 then
            fit = math.min((size.X * 0.94) / DESIGN_W, (size.Y * 0.94) / DESIGN_H)
        end
        fit = math.clamp(fit, 0.4, 1.4)
        local s = fit * math.min(userScale, 1)
        baseScale = s
        scale.Scale = math.max(s * popValue.Value, 0.05)
        setSize(curW, curH)
    end
    updateScale()
    popValue.Changed:Connect(updateScale)
    keep(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale))

    local main = create("CanvasGroup", {
        Name = "Main",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- let the artwork show through the whole menu shell
        BorderSizePixel = 0,
        GroupTransparency = 0,
    }, shell)
    round(main, 14)
    -- Static thin outline: decorative outer glow and animated edge are disabled.
    local mainStroke = outline(main, 1, 0.35, C.line)
    -- Shimmer melingkar dipasang di overlay milik shell (bukan di CanvasGroup) supaya glow luar tidak terpotong.
    local shimmerOverlay = create("Frame", {
        Name = "TianHubShimmerOverlay",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 60,
    }, shell)
    round(shimmerOverlay, 14)
    addShimmerRing(shimmerOverlay, 2.4, 4.5, 2.7)

    local baseTransparency = 0

    local bgImage = create("ImageLabel", {
        Name = "Background",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = BG_ASSET,
        ImageTransparency = 0,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 0,
    }, main)
    round(bgImage, 14)
    local customBackgroundApplied = false

    task.spawn(function()
        local ok, objs = pcall(function()
            return game:GetObjects(BG_ASSET)
        end)
        if not ok or type(objs) ~= "table" or not objs[1] then return end
        local obj = objs[1]
        local tex
        if obj:IsA("Decal") or obj:IsA("Texture") then
            tex = obj.Texture
        else
            local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
            tex = d and d.Texture
        end
        pcall(function() obj:Destroy() end)
        if type(tex) == "string" and tex ~= "" and bgImage.Parent then
            if TianHubBackgroundSync then TianHubBackgroundSync.MainOriginal = tex end
            if not customBackgroundApplied then
                bgImage.Image = tex
            end
            logQuiet("[TianHub] background dimuat (dari Decal): " .. tex)
        end
    end)

    local sidebar = create("Frame", {
        Name = "Sidebar",
        Position = UDim2.fromOffset(SIDE_X, 8),
        Size = UDim2.new(0, SIDE_W, 1, -16),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.16,
        BorderSizePixel = 0,
    }, main)
    round(sidebar, 12)
    outline(sidebar, 1, 0.18, C.line)

    local brandCard = create("Frame", {
        Name = "BrandCard",
        Position = UDim2.fromOffset(8, 8),
        Size = UDim2.new(1, -16, 0, 68),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, sidebar)
    round(brandCard, 10)

    -- Banner artwork tetap memakai asset identitas asli TianHub.
    -- Hanya layout yang dibuat full-cover seperti referensi; tanpa logo/teks overlay.
    local bannerImage = create("ImageLabel", {
        Name = "TianHubBannerImage",
        Position = UDim2.fromScale(0, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = TIANHUB_ASSET,
        ImageTransparency = 0,
        -- Crop fills the entire banner rectangle; no empty/black letterbox bars.
        ScaleType = Enum.ScaleType.Crop,
        BorderSizePixel = 0,
    }, brandCard)
    round(bannerImage, 10)

    TianHubBackgroundSync = {
        Main = bgImage,
        Banner = bannerImage,
        MainOriginal = bgImage.Image,
        BannerOriginal = bannerImage.Image,
        MiniBackground = nil,
        MiniOriginal = nil,
        MiniAlbumArt = nil,
        MiniAlbumArtOriginal = nil,
        Visibility = 500,
        AppliedImage = nil,
        Active = true,
    }

    setTianHubBackgroundVisibility = function(value)
        local visibility = math.clamp(tonumber(value) or 500, 0, 500)
        TianHubBackgroundSync.Visibility = visibility
        local transparency = 1 - visibility / 500
        for _, image in ipairs({
            TianHubBackgroundSync.Main,
            TianHubBackgroundSync.Banner,
            TianHubBackgroundSync.MiniBackground,
        }) do
            if image and image.Parent then
                pcall(function() image.ImageTransparency = transparency end)
            end
        end
    end

    applyTianHubBackgroundImage = function(image)
        if type(image) ~= "string" or image == "" then return end
        TianHubBackgroundSync.AppliedImage = image
        for _, target in ipairs({
            TianHubBackgroundSync.Main,
            TianHubBackgroundSync.Banner,
            TianHubBackgroundSync.MiniBackground,
            TianHubBackgroundSync.MiniAlbumArt,
        }) do
            if target and target.Parent then
                pcall(function() target.Image = image end)
            end
        end
        setTianHubBackgroundVisibility(TianHubBackgroundSync.Visibility)
    end

    restoreTianHubBackgrounds = function()
        if not TianHubBackgroundSync.Active then return end
        TianHubBackgroundSync.Active = false
        local restoreTargets = {
            {TianHubBackgroundSync.Main, TianHubBackgroundSync.MainOriginal},
            {TianHubBackgroundSync.Banner, TianHubBackgroundSync.BannerOriginal},
            {TianHubBackgroundSync.MiniBackground, TianHubBackgroundSync.MiniOriginal},
            {TianHubBackgroundSync.MiniAlbumArt, TianHubBackgroundSync.MiniAlbumArtOriginal},
        }
        for _, entry in ipairs(restoreTargets) do
            local target, original = entry[1], entry[2]
            if target and target.Parent and type(original) == "string" then
                pcall(function() target.Image = original end)
            end
            if target and target.Parent then
                pcall(function()
                    if target == TianHubBackgroundSync.Main then
                        target.ImageTransparency = 0
                    elseif target == TianHubBackgroundSync.Banner then
                        target.ImageTransparency = 0
                    elseif target == TianHubBackgroundSync.MiniBackground then
                        target.ImageTransparency = 0.44
                    end
                end)
            end
        end
        TianHubBackgroundSync.AppliedImage = nil
    end

    _G.TianHubBackgroundSync = TianHubBackgroundSync

    outline(brandCard, 1, 0.55)

    -- Lightweight banner shimmer: one UIGradient tween, no per-frame loop.
    -- The overlay is clipped to the banner and does not intercept input.
    local bannerShimmer = create("Frame", {
        Name = "TianHubBannerShimmer",
        Position = UDim2.fromScale(0, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ZIndex = bannerImage.ZIndex + 1,
        Active = false,
        Selectable = false,
    }, brandCard)
    round(bannerShimmer, 10)

    local shimmerGradient = Instance.new("UIGradient")
    shimmerGradient.Name = "TianHubShimmerGradient"
    shimmerGradient.Rotation = 18
    shimmerGradient.Color = UI.ShimmerBannerColors()
    shimmerGradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 1.00),
        NumberSequenceKeypoint.new(0.40, 1.00),
        NumberSequenceKeypoint.new(0.50, 0.48),
        NumberSequenceKeypoint.new(0.60, 1.00),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    shimmerGradient.Offset = Vector2.new(-1.25, 0)
    shimmerGradient.Parent = bannerShimmer

    -- Slow sweep with a pause between passes keeps the effect subtle and cheap.
    local shimmerTween = TweenService:Create(
        shimmerGradient,
        TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 1.8),
        { Offset = Vector2.new(1.25, 0) }
    )
    shimmerTween:Play()

    -- Gambar tombol menu (FloatingLogoImage) mulai transparan dan baru ditampilkan setelah texture siap.
    -- Dulu cuma dicoba SEKALI (GetObjects tanpa retry + cek IsLoaded satu kali), jadi kalau saat itu
    -- gagal / belum selesai load, tombol tetap kosong selamanya -> kadang muncul kadang ngga.
    -- Sekarang: retry GetObjects, polling sampai gambar siap, dan failsafe terakhir selalu menampilkan gambar.
    local floatingLogoReady = false
    local function showFloatingLogo(image)
        if floatingLogoReady or customBackgroundApplied then return end
        if not (openImage and openImage.Parent) then return end
        if type(image) == "string" and image ~= "" then openImage.Image = image end
        openImage.ImageTransparency = 0
        floatingLogoReady = true
    end

    -- Resolve the original TianHub decal into its actual texture URL.
    -- ImageLabel.Image may show blank when given a Decal asset ID directly.
    task.spawn(function()
        for attempt = 1, 6 do
            if not bannerImage.Parent or floatingLogoReady then return end
            local ok, objs = pcall(function()
                return game:GetObjects(TIANHUB_ASSET)
            end)
            if ok and type(objs) == "table" and objs[1] then
                local obj = objs[1]
                local tex
                if obj:IsA("Decal") or obj:IsA("Texture") then
                    tex = obj.Texture
                else
                    local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
                    tex = d and d.Texture
                end
                pcall(function() obj:Destroy() end)
                if type(tex) == "string" and tex ~= "" and bannerImage.Parent then
                    TianHubBackgroundSync.BannerOriginal = tex
                    if not customBackgroundApplied then
                        bannerImage.Image = tex
                    end
                    -- texture hasil resolve lebih akurat: boleh menimpa gambar sementara dari jalur fallback
                    if openImage and openImage.Parent and not customBackgroundApplied then
                        openImage.Image = tex
                        openImage.ImageTransparency = 0
                        floatingLogoReady = true
                    end
                    logQuiet("[TianHub] banner/floating image dimuat dari texture yang sama")
                    return
                end
            end
            task.wait(1.5 * attempt)
        end
    end)

    -- Fallback: preload banner + tombol, tunggu sampai benar-benar loaded (polling), bukan cek sekali.
    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({bannerImage, openImage})
        end)
        for _ = 1, 80 do -- maks ~20 detik
            if not (bannerImage.Parent and openImage and openImage.Parent) then return end
            if floatingLogoReady or customBackgroundApplied then return end
            if bannerImage.IsLoaded and bannerImage.Image ~= "" then
                showFloatingLogo(bannerImage.Image)
                return
            end
            task.wait(0.25)
        end
        -- failsafe: sampai sini gambar belum kebukti loaded, tetap tampilkan daripada tombol kosong
        showFloatingLogo(TianHubBackgroundSync.BannerOriginal or TIANHUB_ASSET)
    end)

    local searchWrap = create("Frame", {
        Position = UDim2.fromOffset(10, 84),
        Size = UDim2.new(1, -20, 0, 32),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
    }, sidebar)
    round(searchWrap, 8)
    local searchStroke = outline(searchWrap, 1, 0.2, C.line)
    makeSearchIcon(searchWrap, C.muted, UDim2.new(0, 10, 0.5, 0))
    local search = create("TextBox", {
        Name = "Search",
        Position = UDim2.fromOffset(32, 0),
        Size = UDim2.new(1, -40, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = C.muted,
        TextColor3 = C.text,
        TextSize = 13,
        Font = Enum.Font.Gotham,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, searchWrap)
    search.Focused:Connect(function()
        tween(searchStroke, 0.1, {Transparency = 0})
    end)
    search.FocusLost:Connect(function()
        tween(searchStroke, 0.1, {Transparency = 0.2})
    end)

    local navWrap = create("Frame", {
        Position = UDim2.fromOffset(8, 126),
        Size = UDim2.new(1, -16, 1, -184),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, sidebar)

    local navHolder = create("ScrollingFrame", {
        Name = "NavigationScroll",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, navWrap)
    create("UIListLayout", {
        -- No gaps: all navigation items visually merge into the solid sidebar.
        Padding = UDim.new(0, 0),
        SortOrder = Enum.SortOrder.LayoutOrder,

        HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, navHolder)

    create("Frame", {
        Position = UDim2.new(0, 12, 1, -52),
        Size = UDim2.new(1, -24, 0, 1),
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.32,
        BorderSizePixel = 0,
    }, sidebar)

    local avatarBtn = create("ImageButton", {
        Position = UDim2.new(0, 10, 1, -44),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 0.12,
        AutoButtonColor = false,
        Image = "",
    }, sidebar)
    round(avatarBtn, 17)
    outline(avatarBtn, 1.2, 0.22, C.line)
    task.spawn(function()
        local ok, thumb = pcall(function()
            return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
        end)
        if ok and avatarBtn.Parent then
            avatarBtn.Image = thumb
        end
    end)

    local realName = player.Name
    local function maskName(n)
        local keepN = math.min(3, #n)
        return string.sub(n, 1, keepN) .. string.rep("*", math.clamp(#n - keepN, 3, 7))
    end
    local nameHidden = true

    local namePill = create("Frame", {
        Position = UDim2.new(0, 50, 1, -44),
        Size = UDim2.new(1, -60, 0, 34),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
    }, sidebar)
    round(namePill, 17)
    outline(namePill, 1, 0.24, C.line)

    local nameLabel = create("TextLabel", {
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -44, 1, 0),
        BackgroundTransparency = 1,
        Text = maskName(realName),
        TextColor3 = C.text,
        TextSize = 12,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, namePill)

    local eyeBtn = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -3, 0.5, 0),
        Size = UDim2.fromOffset(28, 28),
        BackgroundColor3 = C.hover,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    }, namePill)
    round(eyeBtn, 14)
    local eyeIcon = makeIcon(eyeBtn, "eye", 16, C.muted, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))

    local function refreshEye(hover)
        local color = hover and C.text or C.muted
        eyeIcon.Set(nameHidden and "eye-off" or "eye")
        eyeIcon.SetColor(color, false)
    end
    refreshEye(false)
    eyeBtn.MouseEnter:Connect(function()
        tween(eyeBtn, 0.1, {BackgroundTransparency = 0.3})
        refreshEye(true)
    end)
    eyeBtn.MouseLeave:Connect(function()
        tween(eyeBtn, 0.1, {BackgroundTransparency = 1})
        refreshEye(false)
    end)
    eyeBtn.Activated:Connect(function()
        nameHidden = not nameHidden
        nameLabel.Text = nameHidden and maskName(realName) or realName
        refreshEye(false)
    end)

    local content = create("Frame", {
        Name = "Content",
        Position = UDim2.new(0, CONTENT_X, 0, 0),
        Size = UDim2.new(1, -CONTENT_X, 1, 0),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
    }, main)

    local topbar = create("Frame", {
        Size = UDim2.new(1, 0, 0, 54),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
    }, content)
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(1, -24, 0, 1),
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
    }, topbar)

    local titleIcon = makeIcon(topbar, TABS[1].Icon, 20, C.text, UDim2.new(0, 28, 0.5, 0), Vector2.new(0.5, 0.5))
    onAccent(function()
        titleIcon.SetColor(accent, false)
    end)
    local pageTitle = create("TextLabel", {
        Position = UDim2.fromOffset(50, 7),
        Size = UDim2.new(1, -140, 0, 22),
        BackgroundTransparency = 1,
        Text = TABS[1].Name,
        TextColor3 = C.text,
        TextSize = 18,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, topbar)
    local pageDesc = create("TextLabel", {
        Position = UDim2.fromOffset(50, 29),
        Size = UDim2.new(1, -140, 0, 16),
        BackgroundTransparency = 1,
        Text = TABS[1].Desc,
        TextColor3 = C.muted,
        TextSize = 11,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, topbar)

    local function makeTopButton(posX, hoverColor, drawFn)
        local b = create("TextButton", {
            Size = UDim2.fromOffset(30, 30),
            Position = UDim2.new(1, posX, 0, 12),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 1, -- match transparent navigation tabs
            Text = "",
            AutoButtonColor = false,
        }, topbar)
        round(b, 8)
        drawFn(b)
        b.MouseEnter:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = hoverColor})
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
        end)
        return b
    end

    local minimize = makeTopButton(-76, C.hover, function(b)
        bar(b, 11, 2, 15, 15, 0, C.text)
    end)
    local close = makeTopButton(-40, C.red, function(b)
        bar(b, 13, 2, 15, 15, 45, C.text)
        bar(b, 13, 2, 15, 15, -45, C.text)
    end)
    -- Tombol minimize (-) dan close (x) disembunyikan (handler tetap ada supaya kode lain tidak error).
    minimize.Visible = false
    close.Visible = false

    -- Status script PREMIUM (di kiri tombol minimize/close): hanya tulisan besar tanpa box.
    -- Shimmer: gradient putih menyapu teks dengan rotasi/durasi/jeda yang sama seperti banner menu GUI.
    -- (UIGradient pada TextLabel mewarnai teks; TextLabel tanpa background jadi tidak ada kotak.)
    pcall(function() -- fungsi terpisah: tidak menambah jumlah local fungsi induk (batas 200)
        local premiumLabel = create("TextLabel", {
            Name = "TianHubPremiumBadge",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -18, 0, 8),
            Size = UDim2.fromOffset(150, 38),
            BackgroundTransparency = 1,
            Text = "PREMIUM",
            TextColor3 = Color3.fromRGB(255, 255, 255),
            TextSize = 26,
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, topbar)
        local base = Color3.fromRGB(150, 150, 158)
        local premiumGrad = Instance.new("UIGradient")
        premiumGrad.Name = "TianHubPremiumTextShimmer"
        premiumGrad.Rotation = 18
        premiumGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, base),
            ColorSequenceKeypoint.new(0.36, base),
            ColorSequenceKeypoint.new(0.50, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.64, base),
            ColorSequenceKeypoint.new(1.00, base),
        })
        premiumGrad.Offset = Vector2.new(-1.25, 0)
        premiumGrad.Parent = premiumLabel
        TweenService:Create(
            premiumGrad,
            TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 1.0),
            { Offset = Vector2.new(1.25, 0) }
        ):Play()

        -- beri ruang supaya judul/deskripsi halaman tidak menabrak tulisan
        pageTitle.Size = UDim2.new(1, -230, 0, 22)
        pageDesc.Size = UDim2.new(1, -230, 0, 16)
    end)

    local pageHolder = create("Frame", {
        Position = UDim2.new(0, 0, 0, 55),
        Size = UDim2.new(1, 0, 1, -55),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, content)

    local navButtons = {}
    local pages = {}
    local scrollFrames = {}
    local selectedTab = nil

    local function setScrollLock(locked)
        for _, sf in ipairs(scrollFrames) do
            sf.ScrollingEnabled = not locked
        end
    end

    for index, tab in ipairs(TABS) do
        local b = create("TextButton", {
            Name = tab.Name .. "Nav",
            Size = UDim2.new(1, 0, 0, 38),
            BackgroundColor3 = C.panel,
            -- Clean navigation: tabs stay transparent; only the active indicator changes.
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = index,
        }, navHolder)

        local indicator = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(3, 18),
            BackgroundColor3 = accent,
            BorderSizePixel = 0,
            Visible = false,
            ZIndex = 4,
        }, b)
        round(indicator, 2)
        onAccent(function()
            indicator.BackgroundColor3 = accent
        end)

        local iconBadge = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0, 24, 0.5, 0),
            Size = UDim2.fromOffset(26, 26),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, b)

        local navIcon = makeIcon(iconBadge, tab.Icon, 18, C.muted,
            UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))

        local label = create("TextLabel", {
            Position = UDim2.fromOffset(44, 0),
            Size = UDim2.new(1, -50, 1, 0),
            BackgroundTransparency = 1,
            Text = tab.Name,
            TextColor3 = C.muted,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, b)

        -- Killer tab remains visible; Killer gameplay controls are removed.
        local data = {button = b, active = false}
        onAccent(function()
            if data.active then navIcon.SetColor(accent, false) end
        end)
        function data.setActive(active)
            data.active = active
            -- No per-tab cards or borders: blue-silver text and a slim active marker only.
            b.BackgroundTransparency = 1
            navIcon.SetColor(active and accent or C.muted, true)
            tween(label, 0.12, {TextColor3 = active and C.sub or C.muted})
            label.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium
            indicator.Visible = active
            if active then
                indicator.Size = UDim2.fromOffset(3, 8)
                tween(indicator, 0.16, {Size = UDim2.fromOffset(3, 18)})
            end
        end

        b.MouseEnter:Connect(function()
            if data.active or not canHover() then return end
            -- Gentle electric-blue hover is applied to icon/text, not a boxed background.
            tween(label, 0.12, {TextColor3 = C.sub})
            navIcon.SetColor(C.sub, true)
        end)
        b.MouseLeave:Connect(function()
            if data.active then return end
            tween(label, 0.12, {TextColor3 = C.muted})
            navIcon.SetColor(C.muted, true)
        end)

        navButtons[tab.Name] = data

        local scroll = create("Frame", {
            Name = tab.Name .. "Page",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
        }, pageHolder)

        local function makeColumn(order)
            local sf = create("ScrollingFrame", {
                Name = "Column" .. order,
                Position = UDim2.new((order - 1) * 0.5, order == 1 and 12 or 5, 0, 0),
                Size = UDim2.new(0.5, -17, 1, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = C.muted,
                ScrollBarImageTransparency = 0.25,
                CanvasSize = UDim2.new(),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
            }, scroll)
            table.insert(scrollFrames, sf)
            create("UIPadding", {
                PaddingTop = UDim.new(0, 12),
                PaddingBottom = UDim.new(0, 40),
                PaddingLeft = UDim.new(0, 1),
                PaddingRight = UDim.new(0, 5),
            }, sf)
            create("UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }, sf)
            return sf
        end
        pages[tab.Name] = {scroll = scroll, columns = {makeColumn(1), makeColumn(2)}}
    end

    local tabInfo = {}
    for _, tab in ipairs(TABS) do
        tabInfo[tab.Name] = tab
    end

    local function setPage(name)
        if selectedTab == name then return end
        selectedTab = name
        local info = tabInfo[name]
        pageTitle.Text = name
        pageDesc.Text = info and info.Desc or ""
        if info then
            titleIcon.Set(info.Icon)
            titleIcon.SetColor(accent, false)
        end

        for navName, data in pairs(navButtons) do
            data.setActive(navName == name)
            if navName ~= name then
                -- Navigation remains visually open; no boxed inactive tab fill.
                data.button.BackgroundTransparency = 1
            end
        end

        for pageName, p in pairs(pages) do
            p.scroll.Visible = pageName == name
        end
    end

    for name, data in pairs(navButtons) do
        data.button.Activated:Connect(function()
            setPage(name)
        end)
    end
    setPage(TABS[1].Name)

    local controls = {}
    local compactMode = false
    local compactTargets = {}

    -- TianHub purple-glass GroupBox skin. Visual-only: feature controls and callbacks remain untouched.
    local function registerCardShine(card, stroke)
        if not card or not stroke then return end
        stroke.Color = UI.ShimmerBase(C.line)
        stroke.Thickness = 1.7
        stroke.Transparency = 0.14
    end

    local function makeCard(pageName, title, columnIndex)
        local cleanName = string.gsub(title, "%W", "")
        local card = create("Frame", {
            Name = cleanName .. "Card",
            Size = UDim2.new(1, -4, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.40,
            BorderSizePixel = 0,
        }, pages[pageName].columns[columnIndex or 1])
        round(card, 15)

        local cardStroke = outline(card, 2.2, 0.06)
        registerCardShine(card, cardStroke)
        cardStroke.Thickness = 2.2
        cardStroke.Transparency = 0.04

        -- Two-layer perimeter treatment: a broad soft halo plus a sharp moving
        -- highlight. Both stay on the GroupBox outline; the card surface stays clear.
        local cardGlowStroke = Instance.new("UIStroke")
        cardGlowStroke.Name = "TianHubGroupBoxOuterGlow"
        cardGlowStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        -- Narrower outer shimmer footprint while keeping the glow bright and substantial.
        cardGlowStroke.Thickness = 3.2
        cardGlowStroke.Transparency = 0.56
        cardGlowStroke.Color = UI.ShimmerBase(accent)
        cardGlowStroke.Parent = card

        local glowGradient = Instance.new("UIGradient")
        glowGradient.Name = "TianHubGroupBoxOuterGlowGradient"
        glowGradient.Color = UI.ShimmerGlowColors()
        glowGradient.Parent = cardGlowStroke

        local cardEdgeGradient = Instance.new("UIGradient")
        cardEdgeGradient.Name = "TianHubGroupBoxEdgeGradient"
        cardEdgeGradient.Color = UI.ShimmerEdgeColors()
        cardEdgeGradient.Rotation = 0
        cardEdgeGradient.Parent = cardStroke

        TweenService:Create(
            cardEdgeGradient,
            TweenInfo.new(2.7, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = 360 }
        ):Play()
        TweenService:Create(
            glowGradient,
            TweenInfo.new(3.8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = -360 }
        ):Play()
        TweenService:Create(
            cardGlowStroke,
            TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { Transparency = 0.34, Thickness = 4.0 }
        ):Play()

        local header = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 48),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, card)
        local titleLabel = create("TextLabel", {
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -48, 1, 0),
            BackgroundTransparency = 1,
            Text = title,
            TextColor3 = C.text,
            TextSize = 15,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, header)
        local chevron = makeChevron(header, C.muted, UDim2.new(1, -22, 0.5, 0))

        header.MouseEnter:Connect(function()
            chevron.SetColor(accent)
            tween(cardStroke, 0.14, {Color = UI.ShimmerBase(accent), Transparency = 0.04, Thickness = 1.9})
        end)
        header.MouseLeave:Connect(function()
            chevron.SetColor(C.muted)
            tween(cardStroke, 0.16, {Color = UI.ShimmerBase(C.line), Transparency = 0.14, Thickness = 1.7})
        end)

        local line = create("Frame", {
            Position = UDim2.new(0, 14, 0, 48),
            Size = UDim2.new(1, -28, 0, 1),
            BackgroundColor3 = C.line,
            BackgroundTransparency = 0.58,
            BorderSizePixel = 0,
        }, card)

        local clip = create("Frame", {
            Position = UDim2.fromOffset(0, 49),
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        }, card)
        local body = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
        }, clip)
        local bodyLayout = create("UIListLayout", {
            Padding = UDim.new(0, 7),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, body)
        local bodyPad = create("UIPadding", {
            PaddingTop = UDim.new(0, 12),
            PaddingBottom = UDim.new(0, 12),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
        }, body)

        local opened = true
        local token = 0
        header.Activated:Connect(function()
            opened = not opened
            token += 1
            local myToken = token
            local s = math.max(scale.Scale, 0.05)
            local hh = compactMode and 40 or 48
            local cardH = card.AbsoluteSize.Y / s
            local currentH = clip.AbsoluteSize.Y / s
            local fullH = body.AbsoluteSize.Y / s

            card.AutomaticSize = Enum.AutomaticSize.None
            clip.AutomaticSize = Enum.AutomaticSize.None
            card.Size = UDim2.new(1, -4, 0, cardH)
            clip.Size = UDim2.new(1, 0, 0, currentH)
            local clipTarget = opened and fullH or 0
            local cardTarget = opened and (hh + 1 + fullH) or hh
            tween(chevron.Holder, 0.15, {Rotation = opened and 0 or -90})
            tween(line, 0.15, {BackgroundTransparency = opened and 0.58 or 1})
            tween(cardStroke, 0.15, {Transparency = opened and 0.14 or 0.22})
            tween(clip, 0.18, {Size = UDim2.new(1, 0, 0, clipTarget)})
            local t = tween(card, 0.18, {Size = UDim2.new(1, -4, 0, cardTarget)})
            t.Completed:Connect(function()
                if opened and myToken == token then
                    clip.AutomaticSize = Enum.AutomaticSize.Y
                    clip.Size = UDim2.new(1, 0, 0, 0)
                    card.AutomaticSize = Enum.AutomaticSize.Y
                    card.Size = UDim2.new(1, -4, 0, 0)
                end
            end)
        end)

        table.insert(compactTargets, {applyCompact = function(c)
            local hh = c and 40 or 48
            header.Size = UDim2.new(1, 0, 0, hh)
            titleLabel.TextSize = c and 13 or 15
            line.Position = UDim2.new(0, 14, 0, hh)
            clip.Position = UDim2.fromOffset(0, hh + 1)
            if not opened then card.Size = UDim2.new(1, -4, 0, hh) end
            bodyLayout.Padding = UDim.new(0, c and 5 or 7)
            bodyPad.PaddingTop = UDim.new(0, c and 7 or 10)
            bodyPad.PaddingBottom = UDim.new(0, c and 8 or 12)
        end})

        return body
    end

    local function makeToggle(parent, labelText, defaultValue, onChanged)
        local row = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = C.hover,
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, parent)
        row.BackgroundTransparency = 1
        round(row, 6)

        local label = create("TextLabel", {
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -42, 1, 0),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        table.insert(compactTargets, {applyCompact = function(c)
            row.Size = UDim2.new(1, 0, 0, c and 25 or 32)
            label.TextSize = c and 11 or 12
        end})

        local state = defaultValue == true
        local ON_BOX  = Color3.fromRGB(255, 255, 255) -- putih
        local ON_TEXT = Color3.fromRGB(255, 255, 255)
        local box = create("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BackgroundColor3 = state and ON_BOX or C.bg,
            BorderSizePixel = 0,
        }, row)
        round(box, 4)
        local stroke = outline(box, 1.2, state and 0.15 or 0.55, state and ON_BOX or C.muted)

        local checkIcon = makeIcon(box, "check", 12, C.bg,
            UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
        checkIcon.Holder.Visible = state

        onAccent(function()
            checkIcon.SetColor(C.bg, false)
            if state then
                stroke.Color = ON_BOX
                box.BackgroundColor3 = ON_BOX
                label.TextColor3 = ON_TEXT
            end
        end)

        row.MouseEnter:Connect(function()
            tween(row, 0.1, {BackgroundTransparency = 0.72})
            tween(stroke, 0.1, {Transparency = 0.12})
        end)
        row.MouseLeave:Connect(function()
            tween(row, 0.1, {BackgroundTransparency = 1})
            tween(stroke, 0.1, {Transparency = state and 0.15 or 0.55})
        end)

        local function setState(value, silent)
            state = value == true
            checkIcon.Holder.Visible = state
            -- Toggle state changes are immediate; only the feature callback runs as before.
            box.BackgroundColor3 = state and ON_BOX or C.bg
            stroke.Transparency = state and 0.15 or 0.55
            stroke.Color = state and ON_BOX or C.muted
            label.TextColor3 = state and ON_TEXT or C.sub
            if onChanged and not silent then
                task.defer(pcall, onChanged, state)
            end
        end
        label.TextColor3 = state and ON_TEXT or C.sub
        row.Activated:Connect(function()
            setState(not state)
        end)
        return {
            Row = row,
            Get = function() return state end,
            Set = function(v, fire) setState(v, not fire) end,
            Reset = function() setState(defaultValue == true, false) end,
        }
    end

    local function makeSlider(parent, labelText, minValue, maxValue, defaultValue, onChanged, suffix, precision)
        suffix = suffix or ""
        local valueScale = 10 ^ (precision or 0)
        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, 46),
            BackgroundTransparency = 1,
        }, parent)
        local nameLabel = create("TextLabel", {
            Position = UDim2.fromOffset(6, 1),
            Size = UDim2.new(1, -78, 0, 18),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, holder)
        local valueLabel = create("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -8, 0, 2),
            Size = UDim2.fromOffset(64, 18),
            BackgroundTransparency = 1,
            Text = tostring(defaultValue) .. suffix,
            TextColor3 = accentText(),
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, holder)

        local hit = create("TextButton", {
            Position = UDim2.fromOffset(6, 22),
            Size = UDim2.new(1, -12, 0, 22),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, holder)
        table.insert(compactTargets, {applyCompact = function(c)
            holder.Size = UDim2.new(1, 0, 0, c and 38 or 46)
            nameLabel.Size = UDim2.new(1, -62, 0, c and 16 or 18)
            valueLabel.Size = UDim2.fromOffset(46, c and 16 or 18)
            hit.Position = UDim2.fromOffset(6, c and 17 or 22)
        end})

        local trackBar = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 8, 0.5, 0),
            Size = UDim2.new(1, -16, 0, 4),
            BackgroundColor3 = C.off,
            BorderSizePixel = 0,
        }, hit)
        round(trackBar, 2)
        local isDragging = false
        local pct = math.clamp((defaultValue - minValue) / (maxValue - minValue), 0, 1)
        local fill = create("Frame", {
            Size = UDim2.new(pct, 0, 1, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, trackBar)
        round(fill, 2)
        local fillGrad = Instance.new("UIGradient")
        fillGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        })
        fillGrad.Parent = fill
        local knob = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(12, 12),
            Position = UDim2.new(pct, 0, 0.5, 0),
            BackgroundColor3 = C.text,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, trackBar)
        round(knob, 7)
        outline(knob, 2, 0, Color3.fromRGB(255, 255, 255))
        onAccent(function()
            if not isDragging then valueLabel.TextColor3 = accentText() end
        end)

        local value = defaultValue

        local function apply(v, fire)
            v = math.clamp(math.floor(v * valueScale + 0.5) / valueScale, minValue, maxValue)
            if fire and v == value then return end
            local ratio = (v - minValue) / (maxValue - minValue)
            value = v

            fill.Size = UDim2.new(ratio, 0, 1, 0)
            knob.Position = UDim2.new(ratio, 0, 0.5, 0)
            valueLabel.Text = tostring(v) .. suffix
            if onChanged and fire then
                task.defer(pcall, onChanged, v)
            end
        end
        local function setFromX(x)
            local width = math.max(trackBar.AbsoluteSize.X, 1)
            local ratio = math.clamp((x - trackBar.AbsolutePosition.X) / width, 0, 1)
            apply(minValue + (maxValue - minValue) * ratio, true)
        end

        local function setGrab(on)
            tween(knob, 0.08, {Size = on and UDim2.fromOffset(15, 15) or UDim2.fromOffset(12, 12)})
            tween(valueLabel, 0.08, {TextColor3 = on and C.text or accentText()})
        end

        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                isDragging = true
                setScrollLock(true)
                setGrab(true)
                setFromX(input.Position.X)
            end
        end)
        keep(UserInputService.InputChanged:Connect(function(input)
            if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromX(input.Position.X)
            end
        end))
        keep(UserInputService.InputEnded:Connect(function(input)
            if isDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                isDragging = false
                setScrollLock(false)
                setGrab(false)
            end
        end))

        return {
            Holder = holder,
            Get = function() return value end,
            Set = function(v, fire) apply(v, fire == true) end,
            Reset = function() apply(defaultValue, true) end,
        }
    end

    local function makeDropdown(parent, labelText, options, defaultValue, onChanged, optionImageResolver, enableSearch)
        local ITEM_H = type(optionImageResolver) == "function" and 48 or 34
        local BOX_H = 34
        local listH = math.min(#options * ITEM_H + 6, 250)

        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, BOX_H + 6),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        }, parent)

        local button = create("TextButton", {
            Position = UDim2.fromOffset(4, 3),
            Size = UDim2.new(1, -8, 0, BOX_H),
            BackgroundColor3 = C.bg,
            Text = "",
            AutoButtonColor = false,
        }, holder)
        round(button, 7)
        local btnStroke = outline(button, 1, 0.6)

        create("TextLabel", {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(0.45, -10, 1, 0),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.sub,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, button)

        local selected = table.find(options, defaultValue) and defaultValue or options[1]
        local selectedAvatarImage
        if type(optionImageResolver) == "function" then
            selectedAvatarImage = create("ImageLabel", {
                Position = UDim2.new(0.45, 0, 0.5, -21),
                Size = UDim2.fromOffset(42, 42),
                BackgroundColor3 = C.hover,
                BackgroundTransparency = 0,
                Image = "",
                ScaleType = Enum.ScaleType.Crop,
            }, button)
            round(selectedAvatarImage, 6)
        end
        local valueText = create("TextLabel", {
            Position = UDim2.new(0.45, selectedAvatarImage and 38 or 0, 0, 0),
            Size = UDim2.new(0.55, selectedAvatarImage and -68 or -30, 1, 0),
            BackgroundTransparency = 1,
            Text = selected,
            TextColor3 = accentText(),
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, button)
        onAccent(function()
            valueText.TextColor3 = accentText()
        end)
        local chevron = makeChevron(button, C.muted, UDim2.new(1, -16, 0.5, 0))

        local list = create("ScrollingFrame", {
            Position = UDim2.fromOffset(4, BOX_H + 8),
            Size = UDim2.new(1, -8, 0, listH),
            BackgroundColor3 = C.bg,
            BorderSizePixel = 0,
            Visible = false,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = C.muted,
            ClipsDescendants = true,
        }, holder)
        round(list, 7)
        outline(list, 1, 0.6)
        create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, list)
        create("UIPadding", {
            PaddingTop = UDim.new(0, 3),
            PaddingBottom = UDim.new(0, 3),
            PaddingLeft = UDim.new(0, 3),
            PaddingRight = UDim.new(0, 3),
        }, list)

        -- Optional lightweight search field for long dropdown libraries.
        local searchBox
        if enableSearch then
            searchBox = create("TextBox", {
                Name = "DropdownSearch",
                Size = UDim2.new(1, 0, 0, 30),
                BackgroundColor3 = C.panel2,
                BackgroundTransparency = 0.08,
                BorderSizePixel = 0,
                ClearTextOnFocus = false,
                PlaceholderText = "Cari lagu berdasarkan judul...",
                PlaceholderColor3 = C.muted,
                Text = "",
                TextColor3 = C.text,
                TextSize = 11,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 0,
            }, list)
            round(searchBox, 6)
            create("UIPadding", {
                PaddingLeft = UDim.new(0, 9),
                PaddingRight = UDim.new(0, 6),
            }, searchBox)
        end

        local open = false
        local optionButtons = {}
        local optionImageCache = {}
        local optionImageLabels = {}
        local optionImageLoading = {}
        local optionImageQueue = {}
        local optionImageWorkerCount = 0
        local MAX_OPTION_IMAGE_WORKERS = 3
        local currentBoxH = BOX_H

        local function refreshSize()
            local closedH = currentBoxH + 6
            holder.Size = UDim2.new(1, 0, 0, open and (closedH + listH + 4) or closedH)
            button.Size = UDim2.new(1, -8, 0, currentBoxH)
            list.Position = UDim2.fromOffset(4, closedH + 2)
            list.Visible = open
        end

        local function loadOptionImage(opt)
            if type(optionImageResolver) ~= "function" then return end
            if optionImageCache[opt] ~= nil or optionImageLoading[opt] then return end
            if not optionImageLabels[opt] then return end
            optionImageLoading[opt] = true
            table.insert(optionImageQueue, opt)
            if optionImageWorkerCount >= MAX_OPTION_IMAGE_WORKERS then return end
            optionImageWorkerCount = optionImageWorkerCount + 1
            task.spawn(function()
                while #optionImageQueue > 0 do
                    local current = table.remove(optionImageQueue, 1)
                    if current then
                        local ok, userId = pcall(optionImageResolver, current)
                        if ok and tonumber(userId) then
                            local imageUrl = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(userId) .. "&w=100&h=100"
                            optionImageCache[current] = imageUrl
                            local imageLabel = optionImageLabels[current]
                            if imageLabel and imageLabel.Parent then imageLabel.Image = imageUrl end
                            if current == selected and selectedAvatarImage then selectedAvatarImage.Image = imageUrl end
                        else
                            optionImageCache[current] = false
                        end
                        optionImageLoading[current] = nil
                    end
                    task.wait(0.02)
                end
                optionImageWorkerCount = math.max(0, optionImageWorkerCount - 1)
            end)
        end

        local function loadVisibleOptionImages()
            if not open or type(optionImageResolver) ~= "function" then return end
            local top = list.AbsolutePosition.Y
            local bottom = top + list.AbsoluteSize.Y
            for opt, imageLabel in pairs(optionImageLabels) do
                local row = optionButtons[opt] and optionButtons[opt].row
                if row and row.AbsolutePosition.Y + row.AbsoluteSize.Y >= top
                        and row.AbsolutePosition.Y <= bottom then
                    loadOptionImage(opt)
                end
            end
        end

        local function setOpen(v)
            open = v
            refreshSize()
            if open then task.defer(loadVisibleOptionImages) end
            tween(chevron.Holder, 0.15, {Rotation = open and 180 or 0})
            tween(btnStroke, 0.12, {Transparency = open and 0.2 or 0.6})
        end

        local function refreshChecks()
            for value, o in pairs(optionButtons) do
                local isSel = value == selected
                o.row.BackgroundTransparency = isSel and 0.85 or 1
                o.dot.Visible = isSel
                o.label.TextColor3 = isSel and C.text or C.sub
            end
        end

        local function select(v, silent)
            if not table.find(options, v) then return end
            selected = v
            valueText.Text = v
            if selectedAvatarImage then
                selectedAvatarImage.Image = (type(optionImageCache[v]) == "string" and optionImageCache[v]) or ""
                if optionImageCache[v] == nil then loadOptionImage(v) end
            end
            refreshChecks()
            if onChanged and not silent then
                task.defer(pcall, onChanged, v)
            end
        end

        for i, opt in ipairs(options) do
            local ob = create("TextButton", {
                Size = UDim2.new(1, 0, 0, ITEM_H),
                BackgroundColor3 = C.hover,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
            }, list)
            ob.BackgroundTransparency = 1
            round(ob, 5)
            local dot = create("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 2, 0.5, 0),
                Size = UDim2.fromOffset(4, 4),
                BackgroundColor3 = accent,
                BorderSizePixel = 0,
                Visible = false,
            }, ob)
            round(dot, 3)
            onAccent(function()
                dot.BackgroundColor3 = accent
            end)
            local optionAvatarImage
            if type(optionImageResolver) == "function" then
                optionAvatarImage = create("ImageLabel", {
                    Position = UDim2.new(0, 8, 0.5, -19),
                    Size = UDim2.fromOffset(38, 38),
                    BackgroundColor3 = C.hover,
                    BackgroundTransparency = 0,
                    Image = "",
                    ScaleType = Enum.ScaleType.Crop,
                }, ob)
                round(optionAvatarImage, 5)
                optionImageLabels[opt] = optionAvatarImage
            end
            local l = create("TextLabel", {
                Position = UDim2.fromOffset(optionAvatarImage and 54 or 22, 0),
                Size = UDim2.new(1, optionAvatarImage and -60 or -28, 1, 0),
                BackgroundTransparency = 1,
                Text = opt,
                TextColor3 = C.sub,
                TextSize = 12,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
            }, ob)
            ob.MouseEnter:Connect(function()
                if not canHover() then return end
                tween(ob, 0.1, {BackgroundTransparency = (selected == opt) and 0.75 or 0.6})
            end)
            ob.MouseLeave:Connect(function()
                tween(ob, 0.1, {BackgroundTransparency = (selected == opt) and 0.85 or 1})
            end)
            ob.Activated:Connect(function()
                select(opt)
                setOpen(false)
            end)
            optionButtons[opt] = {label = l, dot = dot, row = ob}
        end

        if searchBox then
            searchBox:GetPropertyChangedSignal("Text"):Connect(function()
                local query = string.lower((searchBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
                local visibleCount = 0
                for _, opt in ipairs(options) do
                    local entry = optionButtons[opt]
                    local show = query == "" or string.find(string.lower(opt), query, 1, true) ~= nil
                    entry.row.Visible = show
                    if show then
                        visibleCount = visibleCount + 1
                        entry.row.LayoutOrder = visibleCount
                    end
                end
                -- Keep the search field at the top of the scrolling list.
                searchBox.LayoutOrder = -1
                if visibleCount == 0 then
                    -- The empty state is conveyed by the empty filtered list; no extra
                    -- per-keystroke GUI objects are created.
                end
                list.CanvasPosition = Vector2.new(0, 0)
            end)
        end
        refreshChecks()
        if type(optionImageResolver) == "function" then
            list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
                task.defer(loadVisibleOptionImages)
            end)
            -- Warm the selected preview and first screen of preset thumbnails while the menu is idle.
            task.defer(function()
                loadOptionImage(selected)
                for i, opt in ipairs(options) do
                    if i > 7 then break end
                    loadOptionImage(opt)
                end
            end)
        end

        button.Activated:Connect(function()
            setOpen(not open)
        end)

        table.insert(compactTargets, {
            applyCompact = function(isCompact)
                currentBoxH = isCompact and 28 or BOX_H
                refreshSize()
            end,
        })

        return {
            Holder = holder,
            Get = function() return selected end,
            Set = function(v, fire) select(v, not fire) end,
            Reset = function() select(defaultValue, false) end,
        }
    end

    local function makeButton(parent, text, onClick)
        local b = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundColor3 = C.bg,
            Text = text,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            AutoButtonColor = false,
        }, parent)
        round(b, 8)
        local st = outline(b, 1, 0.4)
        b.MouseEnter:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
            tween(st, 0.1, {Transparency = 0.05})
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.bg})
            tween(st, 0.1, {Transparency = 0.4})
        end)
        b.MouseButton1Down:Connect(function()
            tween(b, 0.06, {BackgroundColor3 = C.hover})
        end)
        b.Activated:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
            if onClick then onClick() end
        end)
        return b
    end

    local function makeNote(parent, text, height)
        return create("TextLabel", {
            Size = UDim2.new(1, 0, 0, height or 40),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = C.muted,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
        }, parent)
    end

    local function makeInfoRow(parent, key, val)
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 26),
            BackgroundTransparency = 1,
        }, parent)
        create("TextLabel", {
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(0.5, -8, 1, 0),
            BackgroundTransparency = 1,
            Text = key,
            TextColor3 = C.sub,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        local valueLabel = create("TextLabel", {
            Position = UDim2.fromScale(0.5, 0),
            Size = UDim2.new(0.5, -8, 1, 0),
            BackgroundTransparency = 1,
            Text = tostring(val),
            TextColor3 = C.text,
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        return {
            Row = row,
            Value = valueLabel,
            SetValue = function(v) valueLabel.Text = tostring(v) end,
        }
    end

    local ACCENTS = {
        {"TianHub White",  Color3.fromRGB(255, 255, 255)},
        {"TianHub Pink",   Color3.fromRGB(255, 65, 190)},
        {"TianHub Purple", Color3.fromRGB(170, 91, 255)},
        {"Platinum",       Color3.fromRGB(240, 242, 246)},
        {"Lavender",       Color3.fromRGB(220, 160, 255)},
    }

    local function makeAccentPicker(parent, labelText)
        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, 58),
            BackgroundTransparency = 1,
        }, parent)
        create("TextLabel", {
            Position = UDim2.fromOffset(8, 3),
            Size = UDim2.new(1, -16, 0, 20),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, holder)
        local row = create("Frame", {
            Position = UDim2.fromOffset(10, 28),
            Size = UDim2.new(1, -20, 0, 26),
            BackgroundTransparency = 1,
        }, holder)
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 9),
            SortOrder = Enum.SortOrder.LayoutOrder,
            VerticalAlignment = Enum.VerticalAlignment.Center,
        }, row)

        local selected = ACCENTS[1][1]
        local swatches = {}

        local function refresh()
            for name, s in pairs(swatches) do
                s.Transparency = (name == selected) and 0 or 1
            end
        end
        local function select(name)
            for _, a in ipairs(ACCENTS) do
                if a[1] == name then
                    selected = name
                    refresh()
                    setAccent(a[2])
                    return
                end
            end
        end

        for i, a in ipairs(ACCENTS) do
            local sw = create("TextButton", {
                Size = UDim2.fromOffset(20, 20),
                BackgroundColor3 = a[2],
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
            }, row)
            round(sw, 10)
            swatches[a[1]] = outline(sw, 2, 1, C.text)
            sw.Activated:Connect(function()
                select(a[1])
            end)
        end
        refresh()

        return {
            Holder = holder,
            Get = function() return selected end,
            Set = function(v) select(v) end,
            Reset = function() select(ACCENTS[1][1]) end,
        }
    end

    local currentToast = nil
    local function toast(text)
        local n = controls["Notifications"]
        if n and not n.Get() then return end
        if currentToast and currentToast.Parent then currentToast:Destroy() end
        local t = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, -60),
            Size = UDim2.fromOffset(300, 42),
            BackgroundColor3 = C.panel2,
            BorderSizePixel = 0,
            ZIndex = 400,
        }, UI.gui)
        round(t, 12)
        outline(t, 1, 0.2)
        create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = C.text,
            BorderSizePixel = 0,
            ZIndex = 401,
        }, t)
        local dot = t:FindFirstChildOfClass("Frame")
        if dot then round(dot, 8) end
        create("TextLabel", {
            Position = UDim2.fromOffset(30, 0),
            Size = UDim2.new(1, -40, 1, 0),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = C.text,
            TextSize = 14,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 401,
        }, t)
        currentToast = t
        tween(t, 0.22, {Position = UDim2.new(0.5, 0, 0, 14)})
        task.delay(2.2, function()
            if t.Parent then
                local tw = tween(t, 0.2, {Position = UDim2.new(0.5, 0, 0, -60)})
                tw.Completed:Once(function()
                    if t.Parent then t:Destroy() end
                end)
            end
        end)
    end

    local hideToken = 0

    -- Animasi buka/tutup dikembalikan (sama dengan versi yang garis GroupBox-nya normal):
    -- tween GroupTransparency/popValue memaksa CanvasGroup "Main" ter-render ulang,
    -- sehingga stroke gradient GroupBox langsung tergambar (tanpa perlu pencet/scroll).
    local function openUI()
        isOpen = true
        hideToken += 1
        shell.Visible = true
        tween(openStroke, 0.12, {Transparency = 0})
        popValue.Value = 0.95
        main.GroupTransparency = 1
        tween(popValue, 0.15, {Value = 1})
        tween(main, 0.15, {GroupTransparency = baseTransparency})
    end

    local function hideUI(callback)
        isOpen = false
        hideToken += 1
        local myToken = hideToken
        tween(openStroke, 0.12, {Transparency = 0.45})
        tween(popValue, 0.12, {Value = 0.95})
        local t = tween(main, 0.12, {GroupTransparency = 1})
        t.Completed:Once(function()
            if not isOpen and myToken == hideToken then
                shell.Visible = false
                if callback then callback() end
            end
        end)
    end

    do
        local a = makeCard("Settings", "General", 1)
        controls["Show Status"] = makeToggle(a, "Show Status", true, function(v)
            statusPill.Visible = v
        end)
        controls["UI Animations"] = makeToggle(a, "UI Animations", true, function(v)
            animationsEnabled = v
        end)
        controls["Interface Scale"] = makeSlider(a, "Interface Scale", 50, 120, 95, function(v)
            userScale = v / 100
            updateScale()
        end, "%")
        controls["UI Opacity"] = makeSlider(a, "UI Opacity", 70, 200, 96, function(v)
            baseTransparency = 1 - v / 100
            if isOpen then main.GroupTransparency = baseTransparency end
        end, "%")
        -- Background visibility is controlled from the Custom Background card.
        -- Background Visibility starts at maximum by default.
        local backgroundOpacity = 500
        setTianHubBackgroundVisibility(backgroundOpacity)

        local customBgCard = makeCard("Settings", "Custom Background", 2)
        makeNote(customBgCard, "Pilih preview, atur visibility, lalu tekan Apply untuk menerapkan background dan palet warna.", 34)
        controls["Background Visibility"] = makeSlider(customBgCard, "Background Visibility", 0, 500, 500, function(v)
            backgroundOpacity = math.clamp(v, 0, 500)
            setTianHubBackgroundVisibility(backgroundOpacity)
        end, "/500")

        local BACKGROUND_GALLERY = {
            {name = "TianHub Default", image = BG_ASSET, theme = "default"},
            {name = "Purple Pink", image = "rbxassetid://74361815952925", theme = "purple"},
            {name = "Blue Cyan", image = "rbxassetid://136936930738901", theme = "blue"},
            {name = "Neon Purple", image = "rbxassetid://75851313601135", theme = "neon"},
            {name = "Ice Silver", image = "rbxassetid://92271472916517", theme = "ice"},
            {name = "Lavender Silver", image = "rbxassetid://73241819072406", theme = "lavender"},
            {name = "Blonde Anime", image = "rbxassetid://91260719471257", theme = "purple"},
            {name = "White Hair Red Eyes", image = "rbxassetid://115832840612998", theme = "neon"},
            {name = "Monochrome Anime", image = "rbxassetid://115087767402767", theme = "ice"},
            {name = "White Hair Blue Eyes", image = "rbxassetid://84592355312258", theme = "lavender"},
            {name = "Black White Portrait", image = "rbxassetid://134408377408354", theme = "ice"},
        }

        -- Resolve Decal asset IDs to their underlying image texture IDs.
        -- ImageLabel.Image needs the image content ID when the supplied ID is a Decal.
        local function resolveBackgroundImage(assetId)
            if type(assetId) ~= "string" or assetId == "" then return nil end
            local ok, objects = pcall(function()
                return game:GetObjects(assetId)
            end)
            if not ok or type(objects) ~= "table" or not objects[1] then return nil end

            local root = objects[1]
            local texture
            pcall(function()
                if root:IsA("Decal") or root:IsA("Texture") then
                    texture = root.Texture
                else
                    local decal = root:FindFirstChildWhichIsA("Decal", true)
                        or root:FindFirstChildWhichIsA("Texture", true)
                    if decal then texture = decal.Texture end
                end
            end)
            pcall(function() root:Destroy() end)
            if type(texture) == "string" and texture ~= "" then
                return texture
            end
            return nil
        end

        -- Resolve each gallery entry independently; keep the original ID as a
        -- fallback if Roblox already supplied an Image ID or GetObjects is unavailable.
        for index, item in ipairs(BACKGROUND_GALLERY) do
            if index >= 7 then
                task.spawn(function()
                    local resolved = resolveBackgroundImage(item.image)
                    if not resolved then return end
                    item.image = resolved
                    local preview = galleryButtons[index]
                    if preview and preview.Parent then
                        preview.Image = resolved
                    end
                    if appliedBackgroundIndex == index then
                        applyTianHubBackgroundImage(resolved)
                        if openImage and openImage.Parent then openImage.Image = resolved end
                    end
                end)
            end
        end

        local originalTheme = {
            bg = C.bg, sidebar = C.sidebar, panel = C.panel, panel2 = C.panel2,
            hover = C.hover, line = C.line, text = C.text, muted = C.muted,
            sub = C.sub, off = C.off, red = C.red, accent = DEFAULT_ACCENT,
        }
        local themePalettes = {
            default = originalTheme,
            purple = {
                bg = Color3.fromRGB(15, 7, 24), sidebar = Color3.fromRGB(18, 8, 30),
                panel = Color3.fromRGB(29, 12, 43), panel2 = Color3.fromRGB(48, 17, 64),
                hover = Color3.fromRGB(67, 20, 83), line = Color3.fromRGB(116, 48, 139),
                text = Color3.fromRGB(255, 241, 255), muted = Color3.fromRGB(190, 157, 198),
                sub = Color3.fromRGB(226, 190, 235), off = Color3.fromRGB(55, 28, 65),
                red = Color3.fromRGB(255, 91, 180), accent = Color3.fromRGB(239, 76, 205),
            },
            blue = {
                bg = Color3.fromRGB(4, 10, 20), sidebar = Color3.fromRGB(5, 14, 29),
                panel = Color3.fromRGB(7, 20, 39), panel2 = Color3.fromRGB(10, 34, 60),
                hover = Color3.fromRGB(12, 49, 78), line = Color3.fromRGB(22, 103, 145),
                text = Color3.fromRGB(235, 250, 255), muted = Color3.fromRGB(139, 177, 197),
                sub = Color3.fromRGB(190, 226, 241), off = Color3.fromRGB(17, 39, 55),
                red = Color3.fromRGB(255, 91, 112), accent = Color3.fromRGB(30, 211, 255),
            },
            neon = {
                bg = Color3.fromRGB(8, 5, 18), sidebar = Color3.fromRGB(11, 5, 24),
                panel = Color3.fromRGB(22, 9, 39), panel2 = Color3.fromRGB(37, 12, 61),
                hover = Color3.fromRGB(57, 15, 83), line = Color3.fromRGB(106, 43, 157),
                text = Color3.fromRGB(250, 244, 255), muted = Color3.fromRGB(174, 151, 198),
                sub = Color3.fromRGB(218, 193, 240), off = Color3.fromRGB(42, 24, 60),
                red = Color3.fromRGB(242, 63, 201), accent = Color3.fromRGB(177, 70, 255),
            },
            ice = {
                bg = Color3.fromRGB(19, 25, 34), sidebar = Color3.fromRGB(24, 31, 42),
                panel = Color3.fromRGB(40, 49, 61), panel2 = Color3.fromRGB(57, 69, 82),
                hover = Color3.fromRGB(75, 91, 106), line = Color3.fromRGB(132, 164, 184),
                text = Color3.fromRGB(248, 252, 255), muted = Color3.fromRGB(190, 207, 218),
                sub = Color3.fromRGB(220, 234, 242), off = Color3.fromRGB(74, 88, 100),
                red = Color3.fromRGB(218, 67, 78), accent = Color3.fromRGB(111, 210, 239),
            },
            lavender = {
                bg = Color3.fromRGB(25, 22, 34), sidebar = Color3.fromRGB(31, 27, 42),
                panel = Color3.fromRGB(47, 42, 59), panel2 = Color3.fromRGB(64, 57, 77),
                hover = Color3.fromRGB(82, 73, 98), line = Color3.fromRGB(150, 132, 171),
                text = Color3.fromRGB(255, 250, 255), muted = Color3.fromRGB(205, 194, 216),
                sub = Color3.fromRGB(233, 223, 242), off = Color3.fromRGB(84, 74, 96),
                red = Color3.fromRGB(133, 48, 74), accent = Color3.fromRGB(190, 157, 232),
            },
        }

        local selectedBackgroundIndex = 1
        local appliedBackgroundIndex = 1
        local galleryButtons = {}
        local themeDescendantConnection

        local function colorNear(a, b)
            return typeof(a) == "Color3" and typeof(b) == "Color3"
                and math.abs(a.R - b.R) < 0.002
                and math.abs(a.G - b.G) < 0.002
                and math.abs(a.B - b.B) < 0.002
        end

        local function applyDynamicTheme(themeName)
            local palette = themePalettes[themeName] or originalTheme
            local previous = {
                bg = C.bg, sidebar = C.sidebar, panel = C.panel, panel2 = C.panel2,
                hover = C.hover, line = C.line, text = C.text, muted = C.muted,
                sub = C.sub, off = C.off, red = C.red, accent = accent,
            }
            local keys = {"bg", "sidebar", "panel", "panel2", "hover", "line", "text", "muted", "sub", "off", "red"}
            local guiRoot = gui
            local function remapColor(value)
                for _, key in ipairs(keys) do
                    if colorNear(value, previous[key]) then return palette[key] end
                end
                if colorNear(value, previous.accent) then return palette.accent end
                return value
            end
            for _, key in ipairs(keys) do C[key] = palette[key] end
            -- Shimmer putih untuk tema default; warna tema hanya saat Custom Background dipakai.
            UI.WhiteShimmer = (themeName == nil or themeName == "default")
            setAccent(palette.accent)
            -- Keep the main banner shimmer synchronized with the selected gallery theme.
            if shimmerGradient and shimmerGradient.Parent then
                shimmerGradient.Color = UI.ShimmerBannerColors()
            end

            local function recolorObject(obj)
                if obj:IsA("GuiObject") then
                    for _, property in ipairs({"BackgroundColor3", "BorderColor3"}) do
                        pcall(function()
                            local oldValue = obj[property]
                            local newValue = remapColor(oldValue)
                            if newValue ~= oldValue then obj[property] = newValue end
                        end)
                    end
                    if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                        pcall(function() obj.TextColor3 = remapColor(obj.TextColor3) end)
                    end
                    if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                        pcall(function() obj.ImageColor3 = remapColor(obj.ImageColor3) end)
                    end
                elseif obj:IsA("UIStroke") then
                    -- Stroke shimmer dikelola onAccent di addShimmerRing.
                    if not string.find(obj.Name, "TianHubShimmer", 1, true) then
                        if obj.Name == "TianHubGroupBoxOuterGlow" then
                            obj.Color = UI.ShimmerBase(accent)
                        elseif obj:FindFirstChild("TianHubGroupBoxEdgeGradient") then
                            obj.Color = UI.ShimmerBase(C.line)
                        else
                            pcall(function() obj.Color = remapColor(obj.Color) end)
                        end
                    end
                elseif obj:IsA("UIGradient") then
                    if obj.Name == "TianHubGroupBoxEdgeGradient" or obj.Name == "TianHubShimmerRing" then
                        obj.Color = UI.ShimmerEdgeColors()
                    elseif obj.Name == "TianHubGroupBoxOuterGlowGradient" or obj.Name == "TianHubShimmerGlow" then
                        obj.Color = UI.ShimmerGlowColors()
                    elseif obj.Name == "TianHubGroupBoxEdge" then
                        obj.Color = ColorSequence.new({
                            ColorSequenceKeypoint.new(0, C.line),
                            ColorSequenceKeypoint.new(0.5, accent),
                            ColorSequenceKeypoint.new(1, C.line),
                        })
                    elseif obj.Name == "TianHubGlossSurface" then
                        obj.Color = ColorSequence.new({
                            ColorSequenceKeypoint.new(0, C.panel2),
                            ColorSequenceKeypoint.new(0.5, C.panel),
                            ColorSequenceKeypoint.new(1, C.bg),
                        })
                    else
                        pcall(function()
                            local points = {}
                            for _, point in ipairs(obj.Color.Keypoints) do
                                table.insert(points, ColorSequenceKeypoint.new(point.Time, remapColor(point.Value)))
                            end
                            obj.Color = ColorSequence.new(points)
                        end)
                    end
                end
            end
            for _, descendant in ipairs(guiRoot:GetDescendants()) do
                recolorObject(descendant)
            end
            if themeDescendantConnection then themeDescendantConnection:Disconnect() end
            themeDescendantConnection = guiRoot.DescendantAdded:Connect(function(obj)
                task.defer(function()
                    if obj.Parent then recolorObject(obj) end
                end)
            end)
            pcall(function() mainStroke.Color = C.line end)
            pcall(function() openButton.BackgroundColor3 = C.bg end)
        end

        local galleryGrid = create("Frame", {
            Name = "BackgroundGalleryGrid",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
        }, customBgCard)
        create("UIGridLayout", {
            CellSize = UDim2.new(0.5, -5, 0, 112),
            CellPadding = UDim2.fromOffset(8, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, galleryGrid)

        local selectionLabel = makeNote(customBgCard, "Selected: TianHub Default", 20)
        local function refreshGallerySelection()
            for index, button in ipairs(galleryButtons) do
                local chosen = index == selectedBackgroundIndex
                button.BorderSizePixel = chosen and 2 or 0
                button.BorderColor3 = chosen and accent or C.line
                local status = button:FindFirstChild("SelectionStatus")
                if status then
                    status.Text = chosen and "SELECTED" or BACKGROUND_GALLERY[index].name
                    status.TextColor3 = chosen and accentText() or C.text
                end
            end
            selectionLabel.Text = "Selected: " .. BACKGROUND_GALLERY[selectedBackgroundIndex].name
        end

        for index, item in ipairs(BACKGROUND_GALLERY) do
            local preview = create("ImageButton", {
                Name = "BackgroundPreview" .. index,
                LayoutOrder = index,
                BackgroundColor3 = C.panel2,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Image = item.image,
                ScaleType = Enum.ScaleType.Crop,
            }, galleryGrid)
            round(preview, 8)
            local status = create("TextLabel", {
                Name = "SelectionStatus",
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, 0, 1, 0),
                Size = UDim2.new(1, 0, 0, 25),
                BackgroundColor3 = C.bg,
                BackgroundTransparency = 0.18,
                Text = item.name,
                TextColor3 = C.text,
                TextSize = 10,
                Font = Enum.Font.GothamBold,
                TextWrapped = true,
                ZIndex = 3,
            }, preview)
            round(status, 7)
            galleryButtons[index] = preview
            preview.Activated:Connect(function()
                selectedBackgroundIndex = index
                refreshGallerySelection()
            end)
        end
        refreshGallerySelection()

        makeButton(customBgCard, "Apply Background", function()
            local chosen = BACKGROUND_GALLERY[selectedBackgroundIndex]
            appliedBackgroundIndex = selectedBackgroundIndex
            customBackgroundApplied = selectedBackgroundIndex ~= 1
            if selectedBackgroundIndex == 1 then
                -- Default: background pakai BG_ASSET, banner + tombol menu tetap pakai gambar TianHub sendiri.
                TianHubBackgroundSync.AppliedImage = nil
                if bgImage.Parent then bgImage.Image = TianHubBackgroundSync.MainOriginal end
                if bannerImage.Parent then bannerImage.Image = TianHubBackgroundSync.BannerOriginal end
                if TianHubBackgroundSync.MiniBackground and TianHubBackgroundSync.MiniBackground.Parent then
                    TianHubBackgroundSync.MiniBackground.Image = TianHubBackgroundSync.MiniOriginal
                end
                setTianHubBackgroundVisibility(backgroundOpacity)
                openImage.Image = TianHubBackgroundSync.BannerOriginal or TIANHUB_ASSET
                openImage.ImageTransparency = 0
                applyDynamicTheme("default")
                toast(chosen.name .. " applied")
                return
            end
            applyTianHubBackgroundImage(chosen.image)
            openImage.Image = chosen.image
            openImage.ImageTransparency = 0
            applyDynamicTheme(chosen.theme)
            toast(chosen.name .. " applied")
        end)
        makeButton(customBgCard, "Reset Background", function()
            selectedBackgroundIndex = 1
            appliedBackgroundIndex = 1
            customBackgroundApplied = false
            TianHubBackgroundSync.AppliedImage = nil
            if bgImage.Parent then bgImage.Image = TianHubBackgroundSync.MainOriginal end
            if bannerImage.Parent then bannerImage.Image = TianHubBackgroundSync.BannerOriginal end
            if TianHubBackgroundSync.MiniBackground and TianHubBackgroundSync.MiniBackground.Parent then
                TianHubBackgroundSync.MiniBackground.Image = TianHubBackgroundSync.MiniOriginal
            end
            setTianHubBackgroundVisibility(backgroundOpacity)
            openImage.Image = TIANHUB_ASSET
            openImage.ImageTransparency = 0
            applyDynamicTheme("default")
            refreshGallerySelection()
            toast("Background and TianHub theme restored")
        end)

        local b = makeCard("Settings", "Accent Color", 2)
        controls["Accent Color"] = makeAccentPicker(b, "Accent")

        local w = makeCard("Settings", "Window", 2)
        controls["Lock GUI"] = makeToggle(w, "Lock GUI", true, function(v)
            guiLocked = v == true
            toast(guiLocked and "GUI position locked" or "GUI position unlocked")
        end)
        makeButton(w, "Reset Position", function()
            shell.Position = UDim2.fromScale(0.5, 0.5)
            toast("Window position reset")
        end)

        -- Compact Mode moved into this script's Settings tab.
        local compactCard = makeCard("Settings", "Preferences", 2)
        controls["Compact Mode"] = makeToggle(compactCard, "Compact Mode", true, function(v)
            compactMode = v
            for _, item in ipairs(compactTargets) do
                if item.applyCompact then
                    item.applyCompact(v)
                elseif item.object and item.object.Parent then
                    local h = v and item.compact or item.normal
                    item.object.Size = UDim2.new(1, 0, 0, h)
                    if item.kind == "slider" then
                        local hit = item.object:FindFirstChildWhichIsA("TextButton")
                        if hit then hit.Position = UDim2.fromOffset(16, v and 21 or 26) end
                    end
                end
            end
        end)

        -- Defaults: status pill shown; main TianHub UI remains enabled.
        statusPill.Visible = true
        controls["Show Status"].Set(true, true)
        controls["Lock GUI"].Set(true, true)
        controls["Compact Mode"].Set(true, true)
    end

    do
        local execName = "Unknown"
        pcall(function()
            if identifyexecutor then
                local n, v = identifyexecutor()
                execName = tostring(n) .. (v and (" " .. tostring(v)) or "")
            end
        end)
        local ageDays = player.AccountAge
        local ageText = string.format("%dy %dm %dd", math.floor(ageDays / 365), math.floor((ageDays % 365) / 30), (ageDays % 365) % 30)
        local membership = (tostring(player.MembershipType):gsub("Enum.MembershipType.", ""))

        local a = makeCard("Settings", "Player", 1)
        local rowDN = makeInfoRow(a, "Display Name", player.DisplayName)
        local rowUN = makeInfoRow(a, "Username", "@" .. player.Name)
        local rowID = makeInfoRow(a, "User ID", player.UserId)
        UI.setStreamer = function(on)
            rowDN.SetValue(on and "Hidden" or player.DisplayName)
            rowUN.SetValue(on and "@hidden" or ("@" .. player.Name))
            rowID.SetValue(on and "Hidden" or player.UserId)
        end
        makeInfoRow(a, "Account Age", ageText)
        makeInfoRow(a, "Membership", membership)
        makeInfoRow(a, "Executor", execName)

        local s = makeCard("Settings", "Server", 2)
        makeInfoRow(s, "Place ID", game.PlaceId)
        makeInfoRow(s, "Job ID", string.sub(game.JobId, 1, 8) .. "...")

        local ab = makeCard("Settings", "About", 2)
        makeInfoRow(ab, "Name", HUB_NAME)
        makeInfoRow(ab, "Version", HUB_VERSION)
    end

    -- ===== HOME TAB =====
    do
        local startTime = os.clock()
        local gameName = "..."
        local function hasText(v) return type(v) == "string" and v ~= "" end

        local welcome = makeCard("Home", "Welcome", 1)
        local banner = create("ImageLabel", {
            Size = UDim2.new(1, 0, 0, 84),
            BackgroundColor3 = C.bg,
            Image = (bannerImage.Image ~= "" and bannerImage.Image) or TIANHUB_ASSET,
            ScaleType = Enum.ScaleType.Crop,
        }, welcome)
        round(banner, 8)
        -- Ikuti gambar banner utama: begitu texture hasil resolve Decal siap, banner Welcome ikut terisi.
        bannerImage:GetPropertyChangedSignal("Image"):Connect(function()
            if banner.Parent and bannerImage.Image ~= "" then banner.Image = bannerImage.Image end
        end)
        local function welcomeText(hidden)
            return "Selamat datang, " .. (hidden and "Streamer" or player.DisplayName) .. "!\nTerima kasih sudah memakai " .. HUB_NAME .. "."
        end
        local welcomeNote = makeNote(welcome, welcomeText(false), 40)
        local prevStreamer = UI.setStreamer
        UI.setStreamer = function(on)
            if prevStreamer then prevStreamer(on) end
            welcomeNote.Text = welcomeText(on)
        end

        local about = makeCard("Home", "About", 1)
        makeInfoRow(about, "Pembuat", HOME_CREATOR)
        makeInfoRow(about, "Versi", HUB_VERSION)
        makeInfoRow(about, "Game didukung", HOME_GAME)
        local rowGame = makeInfoRow(about, "Game saat ini", gameName)
        local rowSupport = makeInfoRow(about, "Status game", "...")
        task.spawn(function()
            local ok, info = pcall(function()
                return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
            end)
            if ok and info and info.Name then gameName = tostring(info.Name) end
            rowGame.SetValue(gameName)
            local supported = string.find(string.lower(gameName), string.lower(HOME_GAME), 1, true) ~= nil
            rowSupport.SetValue(supported and "Didukung" or "Tidak dikenal")
        end)

        local changelog = makeCard("Home", "Changelog", 1)
        makeNote(changelog, table.concat(HOME_CHANGELOG, "\n"), 14 * #HOME_CHANGELOG + 6)

        local sesi = makeCard("Home", "Sesi", 2)
        local rowFps = makeInfoRow(sesi, "FPS", "--")
        local rowPing = makeInfoRow(sesi, "Ping", "--")
        local rowPlayers = makeInfoRow(sesi, "Pemain", "--")
        local rowRole = makeInfoRow(sesi, "Role", "-")
        local rowTime = makeInfoRow(sesi, "Waktu main", "00:00")
        task.spawn(function()
            while gui.Parent do
                rowFps.SetValue(currentFps)
                rowPing.SetValue(currentPing .. " ms")
                rowPlayers.SetValue(#Players:GetPlayers() .. " / " .. Players.MaxPlayers)
                rowRole.SetValue(player.Team and player.Team.Name or "-")
                local sec = math.floor(os.clock() - startTime)
                rowTime.SetValue(string.format("%02d:%02d", math.floor(sec / 60), sec % 60))
                task.wait(1)
            end
        end)

        local fitur = makeCard("Home", "Fitur Unggulan", 2)
        makeNote(fitur, "Auto Parry  |  Silent Aim TOF\nSilent Aim Veil  |  Silent Aim Butcher\nAnti Stun  |  Fake Aksesoris", 60)

        local links = makeCard("Home", "Links", 2)
        local setclip = setclipboard or toclipboard or (syn and syn.write_clipboard)
        local function copyLink(label, value)
            if not hasText(value) then toast(label .. " belum diatur"); return end
            if type(setclip) == "function" and pcall(setclip, value) then
                toast(label .. " disalin")
            else
                toast("Executor tidak mendukung salin: " .. value)
            end
        end
        makeButton(links, "Salin Discord", function() copyLink("Discord", HOME_DISCORD) end)
        makeButton(links, "Salin Link", function() copyLink("Link", HOME_LINK) end)
    end

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local query = string.lower(search.Text)
        local counts = {}
        for pageName, p in pairs(pages) do
            local visibleCount = 0
            for _, d in ipairs(p.scroll:GetDescendants()) do
                if d:IsA("Frame") and d.Name:match("Card$") then
                    local match = (query == "")
                    if not match then
                        for _, t in ipairs(d:GetDescendants()) do
                            if (t:IsA("TextLabel") or t:IsA("TextButton") or t:IsA("TextBox"))
                                    and t.Text ~= ""
                                    and string.find(string.lower(t.Text), query, 1, true) then
                                match = true
                                break
                            end
                        end
                    end
                    d.Visible = match
                    if match then visibleCount += 1 end
                end
            end
            counts[pageName] = visibleCount
        end

        if query ~= "" and selectedTab and (counts[selectedTab] or 0) == 0 then
            for _, tab in ipairs(TABS) do
                if (counts[tab.Name] or 0) > 0 then
                    setPage(tab.Name)
                    break
                end
            end
        end
    end)

    minimize.Activated:Connect(function()
        hideUI()
    end)
    local confirmOverlay = nil

    local function askClose()
        if confirmOverlay and confirmOverlay.Parent then return end

        local overlay = create("TextButton", {
            Name = "CloseConfirm",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50,
        }, main)
        round(overlay, 14)
        confirmOverlay = overlay
        tween(overlay, 0.15, {BackgroundTransparency = 0.4})

        local dialog = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(290, 138),
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            ZIndex = 51,
        }, overlay)
        round(dialog, 12)
        outline(dialog, 1, 0.2)
        local dialogScale = create("UIScale", {Scale = 0.92}, dialog)
        tween(dialogScale, 0.15, {Scale = 1})

        create("TextLabel", {
            Position = UDim2.fromOffset(18, 14),
            Size = UDim2.new(1, -36, 0, 22),
            BackgroundTransparency = 1,
            Text = "Close TianHub?",
            TextColor3 = C.text,
            TextSize = 15,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 52,
        }, dialog)
        create("TextLabel", {
            Position = UDim2.fromOffset(18, 40),
            Size = UDim2.new(1, -36, 0, 34),
            BackgroundTransparency = 1,
            Text = "The window will be hidden. Tap the floating button to open it again.",
            TextColor3 = C.muted,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 52,
        }, dialog)

        local function dialogButton(text, anchorX, posX, bgColor, hoverColor, onClick)
            local b = create("TextButton", {
                AnchorPoint = Vector2.new(anchorX, 0),
                Position = UDim2.new(anchorX, posX, 0, 92),
                Size = UDim2.new(0.5, -23, 0, 32),
                BackgroundColor3 = bgColor,
                Text = text,
                TextColor3 = C.text,
                TextSize = 13,
                Font = Enum.Font.GothamMedium,
                AutoButtonColor = false,
                ZIndex = 52,
            }, dialog)
            round(b, 8)
            b.MouseEnter:Connect(function()
                if canHover() then tween(b, 0.1, {BackgroundColor3 = hoverColor}) end
            end)
            b.MouseLeave:Connect(function()
                tween(b, 0.1, {BackgroundColor3 = bgColor})
            end)
            b.Activated:Connect(onClick)
            return b
        end

        local function dismiss()
            if confirmOverlay == overlay then confirmOverlay = nil end
            if overlay.Parent then overlay:Destroy() end
        end

        dialogButton("Cancel", 0, 18, C.panel2, C.hover, dismiss)
        dialogButton("Yes, close", 1, -18, C.red, Color3.fromRGB(240, 96, 108), function()
            dismiss()
            hideUI()
        end)
    end

    close.Activated:Connect(askClose)

    local btnDragging, btnMoved = false, false
    local btnStart, btnStartPos
    openButton.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            btnDragging = true
            btnMoved = false
            btnStart = input.Position
            btnStartPos = openButton.AbsolutePosition - gui.AbsolutePosition
        end
    end)
    keep(UserInputService.InputChanged:Connect(function(input)
        if btnDragging and btnStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - btnStart
            if not btnMoved and delta.Magnitude > 8 then
                btnMoved = true
            end
            if btnMoved then
                local g = gui.AbsoluteSize
                local sz = openButton.AbsoluteSize
                local x = math.clamp(btnStartPos.X + delta.X, 0, math.max(g.X - sz.X, 0))
                local y = math.clamp(btnStartPos.Y + delta.Y, 0, math.max(g.Y - sz.Y, 0))
                openButton.Position = UDim2.fromOffset(x, y)
            end
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            btnDragging = false
        end
    end))
    openButton.Activated:Connect(function()
        if btnMoved or dragging then return end
        if isOpen then
            hideUI()
        else
            openUI()
        end
    end)

    local grip = create("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -8, 1, -8),
        Size = UDim2.fromOffset(24, 24),
        BackgroundColor3 = C.panel2,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 5,
    }, main)
    round(grip, 7)
    outline(grip, 1, 0.5)
    local gripBars = {
        bar(grip, 13, 1.6, 12, 12, -45, C.muted),
        bar(grip, 6, 1.6, 16, 16, -45, C.muted),
    }
    for _, g in ipairs(gripBars) do g.ZIndex = 6 end
    grip.MouseEnter:Connect(function()
        if not canHover() then return end
        for _, g in ipairs(gripBars) do tween(g, 0.1, {BackgroundColor3 = C.text}) end
    end)
    grip.MouseLeave:Connect(function()
        for _, g in ipairs(gripBars) do tween(g, 0.1, {BackgroundColor3 = C.muted}) end
    end)

    local resizing = false
    local rStart, rW, rH, rPos
    local lastGripTap = 0

    grip.InputBegan:Connect(function(input)
        if guiLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if os.clock() - lastGripTap < 0.35 then
                lastGripTap = 0
                setSize(DESIGN_W, DESIGN_H)
                shell.Position = UDim2.fromScale(0.5, 0.5)
                return
            end
            lastGripTap = os.clock()
            resizing = true
            rStart = input.Position
            rW, rH = curW, curH
            rPos = shell.Position
            setScrollLock(true)
        end
    end)

    keep(UserInputService.InputChanged:Connect(function(input)
        if resizing and rStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local k = math.max(scale.Scale, 0.01)
            local delta = (input.Position - rStart) / k
            setSize(rW + delta.X, rH + delta.Y)

            shell.Position = UDim2.new(
                rPos.X.Scale, rPos.X.Offset + (curW - rW) / 2,
                rPos.Y.Scale, rPos.Y.Offset + (curH - rH) / 2
            )
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            resizing = false
            rStart = nil
            setScrollLock(false)
        end
    end))

    local dragStart, startPos
    local function bindDrag(handle)
        handle.InputBegan:Connect(function(input)
            if guiLocked then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = shell.Position
            end
        end)
    end
    bindDrag(topbar)
    bindDrag(sidebar)

    keep(UserInputService.InputChanged:Connect(function(input)
        if dragging and dragStart and startPos and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = (input.Position - dragStart) / math.max(scale.Scale, 0.01)
            shell.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
            local gp, gs = gui.AbsolutePosition, gui.AbsoluteSize
            local sp, ss = shell.AbsolutePosition, shell.AbsoluteSize
            local kk = math.max(scale.Scale, 0.01)
            local minX, maxX = gp.X - ss.X + 120, gp.X + gs.X - 120

            local minY, maxY = gp.Y - 34 * kk, gp.Y + gs.Y - 60
            local cx = math.clamp(sp.X, minX, maxX) - sp.X
            local cy = math.clamp(sp.Y, minY, maxY) - sp.Y
            if cx ~= 0 or cy ~= 0 then
                local k = math.max(scale.Scale, 0.01)
                shell.Position = shell.Position + UDim2.fromOffset(cx / k, cy / k)
            end
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            dragStart = nil
            startPos = nil
        end
    end))

    UI.gui, UI.main, UI.shell, UI.C, UI.controls, UI.pages = gui, main, shell, C, controls, pages
    UI.makeCard, UI.makeToggle, UI.makeSlider, UI.makeDropdown = makeCard, makeToggle, makeSlider, makeDropdown
    UI.resolveIcon = resolveIcon
    UI.logoAsset = LOGO_ASSETS[1]
    UI.onAccent, UI.getAccent = onAccent, function() return accent end
    UI.makeButton, UI.makeNote, UI.makeInfoRow = makeButton, makeNote, makeInfoRow
    UI.toast, UI.openUI, UI.hideUI, UI.startLogoResolver, UI.setPage = toast, openUI, hideUI, startLogoResolver, setPage
end

local ScreenGui = UI.gui
local MainFrame = UI.main
local C = UI.C
C.Bg, C.Panel, C.Card, C.CardHover, C.Line = C.bg, C.panel, C.panel2, C.hover, C.line
C.Text, C.TextDim, C.TextSub = C.text, C.muted, Color3.fromRGB(115, 115, 125)
C.Active, C.ActiveTxt, C.Overlay, C.IconOff = Color3.fromRGB(255, 255, 255), Color3.fromRGB(0, 0, 0), C.bg, C.off

local RADIUS = 2

local function corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or RADIUS)
    c.Parent = parent
    return c
end

-- Feature status toasts are intentionally muted; this does not alter feature callbacks.
local function ShowToast(title, message)
    return
end

local BodyInfo = setmetatable({}, { __mode = "k" })
local CardList = {}
local function ctlKey(parent, name)
    local bi = BodyInfo[parent]
    local title = bi and bi.title
    local k = (bi and (bi.tab .. "/" .. title .. "/") or "") .. name
    while UI.controls[k] do k = k .. "'" end
    return k
end

local function P(tab, card, list)
    local t = {}
    for _, n in ipairs(list) do t[n] = { tab, card } end
    return t
end
local PLACE = {}
local function addPlace(t) for k, v in pairs(t) do PLACE[k] = v end end

-- MAIN: feature sections are grouped by their existing tab, without moving controls.
addPlace(P("Main", "MOVEMENT", { "MOONWALK" }))
addPlace(P("Main", "CAMERA SETTINGS", { "FIELD OF VIEW", "CAMERA STRETCH", "CAMERA STIFFNESS" }))
addPlace(P("Main", "WEATHER & SKY", { "WEATHER & SKY", "DBD SKY" }))
addPlace(P("Main", "STREAMER MODE", { "STREAMER MODE" }))
addPlace(P("Main", "FAKE AVATAR", { "FAKE AVATAR" }))
addPlace(P("Main", "LIGHTING", { "LIGHTING" }))
addPlace(P("Main", "EMOTE WHEEL", { "EMOTE WHEEL", "SHOW EMOTE BUTTON" }))

-- SURVIVOR: separate the generator, movement and aim panels as requested.
addPlace(P("Survivor", "AUTO PARRY", { "AUTO PARRY", "PARRY RANGE", "SHOW PARRY CIRCLE", "WALL CHECK", "PARRY SIGIL STYLE" }))
addPlace(P("Survivor", "TWIST OF FATE", { "TWIST OF FATE" }))
addPlace(P("Survivor", "SURVIVAL", { "GOD MODE", "ANTI FALL DAMAGE", "AUTO DODGE CROUCH" }))
addPlace(P("Survivor", "AUTO SKILL CHECK", { "AUTO SKILL CHECK" }))
addPlace(P("Survivor", "AUTO SKILL CHECK TRAP", { "AUTO SKILL CHECK TRAP" }))
addPlace(P("Survivor", "ANTI SLOW VAULT", { "VAULT", "ANTI SLOW VAULT" }))
addPlace(P("Survivor", "FAKE PERKS", { "FLOWSTATE", "PERK COOLDOWN" }))
addPlace(P("Survivor", "FLOWSTATE", { "FLOWSTATE" }))
addPlace(P("Survivor", "FLASHLIGHT", { "SILENT FLASHLIGHT" }))
addPlace(P("Survivor", "SILENT FLASHLIGHT", { "SILENT FLASHLIGHT" }))

-- Killer controls are split between combat utilities and attack controls.
addPlace(P("Killer", "KILLER COMBAT", {
    "KILLER COMBAT", "COUNTER AUTO PARRY", "ANTI BLIND", "ANTI STUN", "AUTO HOOK",
    "UNLOCK SKILL WHILE CARRYING", "DESTROY PALLET", "AUTO PICKUP"
}))
addPlace(P("Killer", "KILLER ATTACK", {
    "KILLER ATTACK", "AIMLOCK ATTACK", "BREAK SPEED", "INFINITE LUNGE"
}))
-- Silent Aim TOF remains in Survivor.
addPlace(P("Survivor", "INSTANT CHARGE 50/50", { "INSTANT CHARGE 50/50" }))
addPlace(P("Survivor", "SILENT AIM TOF", { "SILENT AIM TOF" }))

-- KILLER TAB: gameplay feature placements intentionally removed; tab remains visible.

-- ESP.
addPlace(P("ESP", "PLAYER ESP", { "PLAYER ESP" }))
addPlace(P("ESP", "KILLER ESP", { "KILLER ESP" }))
addPlace(P("ESP", "OBJECT ESP", { "GENERATOR ESP" }))
addPlace(P("ESP", "OBJECT ESP", { "OBJECT ESP" }))
addPlace(P("ESP", "INFORMATION", { "KILLER CD HUD", "NEXT MAP", "NEXT KILLER", "KILLER PERKS", "SPECTATOR COUNTER" }))
addPlace(P("ESP", "INFORMATION", { "STUN INDICATOR" }))
addPlace(P("ESP", "HIT AREA", { "HIT AREA" }))

local MergedBodies = {}
local GroupCount = {}
local PendingLabel = setmetatable({}, { __mode = "k" })

local function flushLabel(parent, controlName)
    -- Hide generated sub-group labels in every card; keep all controls and sections intact.
    PendingLabel[parent] = nil
end

local function newCard(tab, title)
    CardList[tab] = CardList[tab] or {}
    local idx = #CardList[tab] + 1
    local column = (idx % 2 == 1) and 1 or 2
    local body = UI.makeCard(tab, title, column)
    if title == "FAKE PERKS" then body.Parent.Parent.LayoutOrder = -100 end
    BodyInfo[body] = { tab = tab, title = title }
    CardList[tab][idx] = { title = title, card = body.Parent.Parent, idx = idx }
    return body
end

local function CreateSection(tab, title, open)
    local p = PLACE[title]
    local tabName = p and p[1] or tab
    local cardName = p and p[2] or title
    if not UI.pages[tabName] then tabName = "Main" end
    local key = tabName .. "/" .. cardName
    local body = MergedBodies[key]
    if not body then
        body = newCard(tabName, cardName)
        MergedBodies[key] = body
    end
    GroupCount[key] = (GroupCount[key] or 0) + 1
    if GroupCount[key] > 1 or title ~= cardName then
        PendingLabel[body] = title
    end
    return body
end

local ToggleRegistry = {}

local function CreateToggle(parent, name, defaultState, callback)
    flushLabel(parent, name)
    local toggled = defaultState or false
    local ctl
    local function run(state)
        toggled = state
        if callback then
            local ok, err = pcall(callback, state)
            if not ok then logQuiet("TianHub: " .. name .. " - " .. tostring(err)) end
        end
    end
    ctl = UI.makeToggle(parent, name, toggled, function(state)
        run(state)
    end)
    local id = name:gsub("%s+", "_"):lower()
    local reg = {
        name = name,
        getState = function() return toggled end,
        setState = function(v, silent)
            v = v and true or false
            ctl.Set(v, false)
            run(v)
        end,
    }
    ToggleRegistry[id] = reg
    UI.controls[ctlKey(parent, name)] = {
        Get = function() return toggled end,
        Set = function(v, fire)
            if fire then reg.setState(v, true) else ctl.Set(v, false); toggled = v and true or false end
        end,
        Reset = function() reg.setState(defaultState or false, true) end,
    }
    return ctl.Row
end

local function CreateSlider(parent, name, minVal, maxVal, defaultVal, suffix, callback, precision)
    flushLabel(parent, name)
    local value = defaultVal
    local ctl
    ctl = UI.makeSlider(parent, name, minVal, maxVal, defaultVal, function(v)
        value = v
        if callback then
            local ok, err = pcall(callback, v)
            if not ok then logQuiet("TianHub: " .. name .. " - " .. tostring(err)) end
        end
    end, suffix, precision)
    UI.controls[ctlKey(parent, name)] = {
        Get = function() return value end,
        Set = function(v, fire) ctl.Set(v, fire); if not fire then value = v end end,
        Reset = function() ctl.Set(defaultVal, true) end,
    }
    return ctl.Holder
end

local function CreateButton(parent, name, callback, silent)
    flushLabel(parent, name)
    local btn = UI.makeButton(parent, name, function()
        if callback then
            local ok, err = pcall(callback)
            if not ok then ShowToast(name, "Error: " .. tostring(err)); return end
        end
    end)
    return btn
end

-- VIP LOCK: toggle tampilan saja (fitur VIP). Tidak bisa dinyalakan; kalau ditekan muncul notif VIP.
do
    local function vipColor() return (UI.getAccent and UI.getAccent()) or Color3.fromRGB(255, 255, 255) end
    local VIP_TEXT = C.bg
    local vipToast = nil
    local function vipNotify(featureName)
        if vipToast and vipToast.Parent then vipToast:Destroy() end
        local t = Instance.new("Frame")
        t.Name = "TianVipNotice"
        t.AnchorPoint = Vector2.new(0.5, 0)
        t.Position = UDim2.new(0.5, 0, 0, -60)
        t.Size = UDim2.fromOffset(300, 42)
        t.BackgroundColor3 = C.panel2
        t.BorderSizePixel = 0
        t.ZIndex = 500
        t.Parent = UI.gui
        corner(t, 12)
        local st = Instance.new("UIStroke")
        st.Color = vipColor()
        st.Thickness = 1.2
        st.Transparency = 0.15
        st.Parent = t
        local pill = Instance.new("Frame")
        pill.AnchorPoint = Vector2.new(0, 0.5)
        pill.Position = UDim2.new(0, 10, 0.5, 0)
        pill.Size = UDim2.fromOffset(34, 18)
        pill.BackgroundColor3 = vipColor()
        pill.BorderSizePixel = 0
        pill.ZIndex = 501
        pill.Parent = t
        corner(pill, 9)
        local pt = Instance.new("TextLabel")
        pt.BackgroundTransparency = 1
        pt.Size = UDim2.fromScale(1, 1)
        pt.Text = "VIP"
        pt.Font = Enum.Font.GothamBold
        pt.TextSize = 11
        pt.TextColor3 = VIP_TEXT
        pt.ZIndex = 502
        pt.Parent = pill
        local msg = Instance.new("TextLabel")
        msg.BackgroundTransparency = 1
        msg.Position = UDim2.fromOffset(52, 0)
        msg.Size = UDim2.new(1, -60, 1, 0)
        msg.Text = "Fitur ini VIP: " .. tostring(featureName)
        msg.Font = Enum.Font.GothamBold
        msg.TextSize = 13
        msg.TextColor3 = C.text
        msg.TextXAlignment = Enum.TextXAlignment.Left
        msg.TextTruncate = Enum.TextTruncate.AtEnd
        msg.ZIndex = 501
        msg.Parent = t
        vipToast = t
        pcall(function()
            TweenService:Create(t, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                { Position = UDim2.new(0.5, 0, 0, 14) }):Play()
        end)
        task.delay(2.2, function()
            if t.Parent then
                pcall(function()
                    local tw = TweenService:Create(t, TweenInfo.new(0.2), { Position = UDim2.new(0.5, 0, 0, -60) })
                    tw.Completed:Once(function() if t.Parent then t:Destroy() end end)
                    tw:Play()
                end)
                task.delay(0.4, function() if t.Parent then t:Destroy() end end)
            end
        end)
    end

    UI.CreateVipToggle = function(parent, name)
        flushLabel(parent, name)
        local row = Instance.new("TextButton")
        row.Name = "VipToggle"
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundColor3 = C.hover
        row.BackgroundTransparency = 1
        row.Text = ""
        row.AutoButtonColor = false
        row.Parent = parent
        corner(row, 6)
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Position = UDim2.fromOffset(8, 0)
        label.Size = UDim2.new(1, -56, 1, 0)
        label.Text = name
        label.TextColor3 = C.sub
        label.TextSize = 13
        label.Font = Enum.Font.GothamMedium
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Parent = row
        local badge = Instance.new("Frame")
        badge.AnchorPoint = Vector2.new(1, 0.5)
        badge.Position = UDim2.new(1, -8, 0.5, 0)
        badge.Size = UDim2.fromOffset(34, 16)
        badge.BackgroundColor3 = vipColor()
        badge.BorderSizePixel = 0
        badge.Parent = row
        corner(badge, 8)
        local bt = Instance.new("TextLabel")
        bt.BackgroundTransparency = 1
        bt.Size = UDim2.fromScale(1, 1)
        bt.Text = "VIP"
        bt.Font = Enum.Font.GothamBold
        bt.TextSize = 10
        bt.TextColor3 = VIP_TEXT
        bt.Parent = badge
        if UI.onAccent then UI.onAccent(function() if badge.Parent then badge.BackgroundColor3 = vipColor() end end) end
        row.MouseEnter:Connect(function()
            pcall(function() TweenService:Create(row, TweenInfo.new(0.1), { BackgroundTransparency = 0.72 }):Play() end)
        end)
        row.MouseLeave:Connect(function()
            pcall(function() TweenService:Create(row, TweenInfo.new(0.1), { BackgroundTransparency = 1 }):Play() end)
        end)
        row.Activated:Connect(function() vipNotify(name) end)
        return row
    end
end

local function CreateColorPicker(parent, name, defaultColor, callback)
    flushLabel(parent, name)
    local color = defaultColor
    local h, sat, val = color:ToHSV()
    local row = Instance.new("Frame")
    row.Name = "ColorRow"
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundColor3 = C.panel2
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 8)
    local rs = Instance.new("UIStroke", row)
    rs.Color = C.line
    rs.Thickness = 1
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.fromOffset(12, 0)
    lbl.Size = UDim2.new(1, -70, 1, 0)
    lbl.Font = Enum.Font.GothamMedium
    lbl.Text = name
    lbl.TextSize = 12
    lbl.TextColor3 = C.text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local sw = Instance.new("TextButton")
    sw.AnchorPoint = Vector2.new(1, 0.5)
    sw.Position = UDim2.new(1, -10, 0.5, 0)
    sw.Size = UDim2.fromOffset(30, 16)
    sw.Text = ""
    sw.AutoButtonColor = false
    sw.BackgroundColor3 = color
    sw.BorderSizePixel = 0
    sw.Parent = row
    corner(sw, 6)
    local ss = Instance.new("UIStroke", sw)
    ss.Color = Color3.fromRGB(255, 255, 255)
    ss.Transparency = 0.55
    ss.Thickness = 1

    local popup
    local conns = {}
    local function apply(fire)
        color = Color3.fromHSV(h, sat, val)
        sw.BackgroundColor3 = color
        if fire and callback then pcall(callback, color) end
    end
    local function closePopup()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        if popup then pcall(function() popup:Destroy() end) popup = nil end
    end
    local function openPopup()
        if popup then closePopup(); return end
        local W, H = 150, 112
        popup = Instance.new("Frame")
        popup.Name = "TianColorPopup"
        popup.Size = UDim2.fromOffset(W, H)
        popup.BackgroundColor3 = C.panel
        popup.BorderSizePixel = 0
        popup.ZIndex = 300
        popup.Active = true
        popup.Parent = ScreenGui
        corner(popup, 10)
        local ps = Instance.new("UIStroke", popup)
        ps.Color = C.line
        ps.Thickness = 1
        local scr = ScreenGui.AbsoluteSize
        local ap = sw.AbsolutePosition
        popup.Position = UDim2.fromOffset(math.clamp(ap.X - W + 40, 6, math.max(scr.X - W - 6, 6)), math.clamp(ap.Y + 26, 6, math.max(scr.Y - H - 6, 6)))

        local sv = Instance.new("Frame")
        sv.Position = UDim2.fromOffset(8, 8)
        sv.Size = UDim2.fromOffset(112, 72)
        sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        sv.BorderSizePixel = 0
        sv.ZIndex = 301
        sv.Parent = popup
        corner(sv, 6)
        local white = Instance.new("Frame")
        white.Size = UDim2.fromScale(1, 1)
        white.BackgroundColor3 = Color3.new(1, 1, 1)
        white.BorderSizePixel = 0
        white.ZIndex = 302
        white.Parent = sv
        corner(white, 6)
        local wg = Instance.new("UIGradient", white)
        wg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
        local black = Instance.new("Frame")
        black.Size = UDim2.fromScale(1, 1)
        black.BackgroundColor3 = Color3.new(0, 0, 0)
        black.BorderSizePixel = 0
        black.ZIndex = 303
        black.Parent = sv
        corner(black, 6)
        local bg = Instance.new("UIGradient", black)
        bg.Rotation = 90
        bg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
        local svKnob = Instance.new("Frame")
        svKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        svKnob.Size = UDim2.fromOffset(10, 10)
        svKnob.BackgroundTransparency = 1
        svKnob.ZIndex = 305
        svKnob.Parent = sv
        corner(svKnob, 5)
        local sk = Instance.new("UIStroke", svKnob)
        sk.Color = Color3.new(1, 1, 1)
        sk.Thickness = 2

        local hue = Instance.new("Frame")
        hue.Position = UDim2.fromOffset(128, 8)
        hue.Size = UDim2.fromOffset(14, 72)
        hue.BackgroundColor3 = Color3.new(1, 1, 1)
        hue.BorderSizePixel = 0
        hue.ZIndex = 301
        hue.Parent = popup
        corner(hue, 6)
        local hg = Instance.new("UIGradient", hue)
        hg.Rotation = 90
        local kp = {}
        for i = 0, 6 do kp[#kp + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)) end
        hg.Color = ColorSequence.new(kp)
        local hKnob = Instance.new("Frame")
        hKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        hKnob.Size = UDim2.new(1, 4, 0, 6)
        hKnob.BackgroundTransparency = 1
        hKnob.ZIndex = 305
        hKnob.Parent = hue
        corner(hKnob, 3)
        local hk = Instance.new("UIStroke", hKnob)
        hk.Color = Color3.new(1, 1, 1)
        hk.Thickness = 2

        local prev = Instance.new("Frame")
        prev.Position = UDim2.fromOffset(8, 88)
        prev.Size = UDim2.fromOffset(22, 16)
        prev.BorderSizePixel = 0
        prev.ZIndex = 301
        prev.Parent = popup
        corner(prev, 5)
        local hex = Instance.new("TextLabel")
        hex.BackgroundTransparency = 1
        hex.Position = UDim2.fromOffset(36, 88)
        hex.Size = UDim2.fromOffset(108, 16)
        hex.Font = Enum.Font.GothamMedium
        hex.TextSize = 10
        hex.TextColor3 = C.muted
        hex.TextXAlignment = Enum.TextXAlignment.Left
        hex.ZIndex = 301
        hex.Parent = popup

        local function refresh()
            sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svKnob.Position = UDim2.fromScale(sat, 1 - val)
            hKnob.Position = UDim2.fromScale(0.5, h)
            local c = Color3.fromHSV(h, sat, val)
            prev.BackgroundColor3 = c
            hex.Text = string.format("RGB  %d, %d, %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
        end
        refresh()

        local drag, dragInput
        local function update(pos)
            if drag == "sv" then
                sat = math.clamp((pos.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
                val = 1 - math.clamp((pos.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
            elseif drag == "hue" then
                h = math.clamp((pos.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 0.999)
            end
            refresh()
            apply(true)
        end
        local function begin(kind, input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            drag, dragInput = kind, input
            update(input.Position)
        end
        conns[#conns + 1] = sv.InputBegan:Connect(function(i) begin("sv", i) end)
        conns[#conns + 1] = hue.InputBegan:Connect(function(i) begin("hue", i) end)
        conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
            if not drag then return end
            local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
            if input == dragInput or (isMouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
                update(input.Position)
            end
        end)
        conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
            if drag and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
                drag, dragInput = nil, nil
            end
        end)

        conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local p = input.Position
            local function inside(g)
                local a, z = g.AbsolutePosition, g.AbsoluteSize
                return p.X >= a.X and p.X <= a.X + z.X and p.Y >= a.Y and p.Y <= a.Y + z.Y
            end
            if popup and not inside(popup) and not inside(sw) then closePopup() end
        end)
    end
    sw.Activated:Connect(openPopup)

    UI.controls[ctlKey(parent, name)] = {
        Get = function() return { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) } end,
        Set = function(v, fire)
            if type(v) ~= "table" or #v < 3 then return end
            h, sat, val = Color3.fromRGB(v[1], v[2], v[3]):ToHSV()
            apply(fire)
        end,
        Reset = function()
            h, sat, val = defaultColor:ToHSV()
            apply(true)
        end,
    }
    return row
end

local function CreateTextBox(parent, name, placeholder, callback)
    flushLabel(parent, name)
    local row = Instance.new("Frame")
    row.Name = "TextRow"
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = C.panel2
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 8)
    local rs = Instance.new("UIStroke", row)
    rs.Color = C.line
    rs.Thickness = 1
    local box = Instance.new("TextBox")
    box.BackgroundTransparency = 1
    box.Position = UDim2.fromOffset(12, 0)
    box.Size = UDim2.new(1, -24, 1, 0)
    box.Font = Enum.Font.GothamMedium
    box.PlaceholderText = placeholder or name
    box.PlaceholderColor3 = C.muted
    box.Text = ""
    box.TextSize = 12
    box.TextColor3 = C.text
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.ClearTextOnFocus = false
    box.Parent = row
    box.FocusLost:Connect(function() if callback then pcall(callback, box.Text) end end)
    box:GetPropertyChangedSignal("Text"):Connect(function() if callback then pcall(callback, box.Text) end end)
    return box
end

UI.disableAll = function()
    for _, t in pairs(ToggleRegistry) do
        if t.getState() then t.setState(false, true) end
    end
    for _, conn in pairs(_G.TianConns) do pcall(function() conn:Disconnect() end) end
    _G.TianConns = {}
    ShowToast("Reset Complete", "All features disabled")
end

_G.TianConns = _G.TianConns or {}
local function disconnect(name)
    if _G.TianConns[name] then
        pcall(function() _G.TianConns[name]:Disconnect() end)
        _G.TianConns[name] = nil
    end
end
local function setConn(name, conn)
    disconnect(name)
    _G.TianConns[name] = conn
end

local InfoTab, SurvTab, KillerTab, VisualTab, ConfigTab = "Settings", "Survivor", "Killer", "Visuals", "Settings"
-- TianHub initializes directly; no legacy TianHub splash screen.
task.wait()

local function TianHub_Notify(title, content, duration)
    -- Feature activation notifications are disabled.
end

for k, v in pairs({
    AutoParry = false,
    ShowFloatingButton = false,
}) do TianHubState[k] = v end

local function TianHub_IsKiller(plr)
    return plr and plr.Team and plr.Team.Name == "Killer"
end

TianHubState.LastVault = 0
pcall(function()
    local function watch(char)
        if not char then return end
        char:GetAttributeChangedSignal("__VaultFireCount"):Connect(function() TianHubState.LastVault = os.clock() end)
    end
    watch(LocalPlayer.Character)
    LocalPlayer.CharacterAdded:Connect(watch)
    local r = ReplicatedStorage:FindFirstChild("Remotes")
    local w = r and r:FindFirstChild("Window")
    local vb = w and w:FindFirstChild("Vaultbindable")
    if vb and vb:IsA("BindableEvent") then vb.Event:Connect(function() TianHubState.LastVault = os.clock() end) end
end)

TianHubState.CreateDropdown = function(parent, name, options, default, callback, optionImageResolver)
    flushLabel(parent, name)
    local ctl = UI.makeDropdown(parent, name, options, default, function(v)
        if callback then pcall(callback, v) end
    end, optionImageResolver)
    UI.controls[ctlKey(parent, name)] = ctl
    return {
        Button = ctl.Holder,
        Set = function(v) ctl.Set(v, false) end,
        Get = ctl.Get,
    }
end

-- Pasang aset ikon ke ImageLabel (dipakai billboard). Gunakan fallback jika provider ikon belum termuat.
TianHubState.ApplyIconAssets = function(img, name, fallbackAsset)
    local info = UI.resolveIcon and UI.resolveIcon(name)
    if info then
        img.Image = info.Url
        img.ImageRectSize = info.ImageRectSize or Vector2.new(0, 0)
        img.ImageRectOffset = info.ImageRectOffset or Vector2.new(0, 0)
        return true
    end
    if fallbackAsset then
        img.Image = fallbackAsset
        img.ImageRectSize = Vector2.new(0, 0)
        img.ImageRectOffset = Vector2.new(0, 0)
        return true
    end
    return false
end

-- ===== Dock floating button bersama (gaya Tian QuickMenu, versi TianHub) =====
-- Semua tombol floating (Parry, Moonwalk, AimLock) masuk 1 panel kecil di kanan atas:
-- tersusun ke bawah (maks 5 per kolom, lalu kolom baru ke kiri), 1 grip untuk geser/sembunyikan semua, 1 kunci posisi.
local FLOAT_W, FLOAT_H, FLOAT_GAP, FLOAT_ROWS = 116, 28, 5, 5
local function TianHub_GetFloatDock()
    local dock = TianHubState.FloatDock
    if dock and dock.Root and dock.Root.Parent then return dock end
    dock = { Collapsed = false, Locked = false, Order = 0 }

    local root = Instance.new("Frame")
    root.Name = "TianFloatDock"
    root.Parent = ScreenGui
    root.AnchorPoint = Vector2.new(1, 0)
    root.Position = UDim2.new(1, -10, 0.14, 0)
    root.Size = UDim2.fromOffset(22, 48)
    root.BackgroundTransparency = 1
    root.ZIndex = 150
    root.Visible = false

    local btns = Instance.new("Frame")
    btns.Name = "Buttons"
    btns.Parent = root
    btns.AnchorPoint = Vector2.new(1, 0)
    btns.Position = UDim2.new(1, -28, 0, 0)
    btns.Size = UDim2.fromOffset(FLOAT_W, FLOAT_H)
    btns.BackgroundTransparency = 1
    btns.ZIndex = 150
    local grid = Instance.new("UIGridLayout")
    grid.CellSize = UDim2.fromOffset(FLOAT_W, FLOAT_H)
    grid.CellPadding = UDim2.fromOffset(FLOAT_GAP, FLOAT_GAP)
    grid.FillDirection = Enum.FillDirection.Vertical
    grid.FillDirectionMaxCells = FLOAT_ROWS
    grid.HorizontalAlignment = Enum.HorizontalAlignment.Right
    grid.VerticalAlignment = Enum.VerticalAlignment.Top
    grid.StartCorner = Enum.StartCorner.TopRight
    grid.SortOrder = Enum.SortOrder.LayoutOrder
    grid.Parent = btns

    local function sideButton(y)
        local b = Instance.new("TextButton")
        b.Parent = root
        b.AnchorPoint = Vector2.new(1, 0)
        b.Position = UDim2.new(1, 0, 0, y)
        b.Size = UDim2.fromOffset(22, 22)
        b.BackgroundColor3 = Color3.fromRGB(8, 14, 26)
        b.BackgroundTransparency = 0.1
        b.BorderSizePixel = 0
        b.AutoButtonColor = false
        b.Text = ""
        b.ZIndex = 155
        corner(b, 8)
        local stroke = Instance.new("UIStroke", b)
        stroke.Color = Color3.fromRGB(125, 155, 200)
        stroke.Thickness = 1
        stroke.Transparency = 0.2
        return b, stroke
    end

    local grip = sideButton(0)
    for i = 0, 2 do -- 3 garis kecil sebagai ikon grip
        local bar = Instance.new("Frame")
        bar.Parent = grip
        bar.AnchorPoint = Vector2.new(0.5, 0.5)
        bar.Position = UDim2.new(0.5, 0, 0.5, (i - 1) * 4)
        bar.Size = UDim2.fromOffset(10, 2)
        bar.BackgroundColor3 = Color3.fromRGB(235, 240, 250)
        bar.BorderSizePixel = 0
        bar.ZIndex = 156
        corner(bar, 2)
    end
    local lock, lockStroke = sideButton(26)
    local lockIcon = Instance.new("ImageLabel")
    lockIcon.Parent = lock
    lockIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    lockIcon.Position = UDim2.fromScale(0.5, 0.5)
    lockIcon.Size = UDim2.fromOffset(13, 13)
    lockIcon.BackgroundTransparency = 1
    lockIcon.ImageColor3 = Color3.fromRGB(165, 175, 195)
    lockIcon.ZIndex = 156
    local lockText = Instance.new("TextLabel")
    lockText.Parent = lock
    lockText.BackgroundTransparency = 1
    lockText.Size = UDim2.fromScale(1, 1)
    lockText.Font = Enum.Font.GothamBold
    lockText.TextSize = 10
    lockText.TextColor3 = Color3.fromRGB(165, 175, 195)
    lockText.ZIndex = 156
    lockText.Visible = false

    local function paintLock()
        local name = dock.Locked and "lock" or "lock-open"
        local ok = TianHubState.ApplyIconAssets and TianHubState.ApplyIconAssets(lockIcon, name, nil)
        lockIcon.Visible = ok and true or false
        lockText.Visible = not ok
        lockText.Text = dock.Locked and "LK" or "UL"
        local col = dock.Locked and Color3.fromRGB(235, 65, 65) or Color3.fromRGB(165, 175, 195)
        lockIcon.ImageColor3 = col
        lockText.TextColor3 = col
        lockStroke.Color = dock.Locked and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(125, 155, 200)
    end
    paintLock()
    lock.MouseButton1Click:Connect(function()
        dock.Locked = not dock.Locked
        paintLock()
    end)

    function dock.Relayout()
        local n = 0
        for _, c in ipairs(btns:GetChildren()) do
            if c:IsA("Frame") then n = n + 1 end
        end
        root.Visible = n > 0
        local cols = math.max(1, math.ceil(n / FLOAT_ROWS))
        local rows = math.max(1, math.min(n, FLOAT_ROWS))
        local w = cols * FLOAT_W + (cols - 1) * FLOAT_GAP
        local h = rows * FLOAT_H + (rows - 1) * FLOAT_GAP
        btns.Size = UDim2.fromOffset(w, h)
        btns.Visible = not dock.Collapsed
        root.Size = UDim2.fromOffset(dock.Collapsed and 22 or (w + 28), math.max(h, 48))
    end

    -- grip: geser = pindah panel (kalau tidak terkunci), tap = sembunyikan / tampilkan semua tombol
    local active, moved, startPos, startMouse
    grip.InputBegan:Connect(function(input)
        if active then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            active, moved = input, false
            startPos, startMouse = root.Position, input.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not active then return end
        local mine = (input == active) or (active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not mine then return end
        local d = input.Position - startMouse
        if d.Magnitude > 8 then moved = true end
        if moved and not dock.Locked then
            root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            -- jaga panel tetap di dalam layar
            local gp, gs = ScreenGui.AbsolutePosition, ScreenGui.AbsoluteSize
            local ap, as = root.AbsolutePosition, root.AbsoluteSize
            local cx = math.clamp(ap.X - gp.X, 0, math.max(0, gs.X - as.X))
            local cy = math.clamp(ap.Y - gp.Y, 0, math.max(0, gs.Y - as.Y))
            local px, py = root.Position.X, root.Position.Y
            root.Position = UDim2.new(px.Scale, px.Offset + (cx - (ap.X - gp.X)), py.Scale, py.Offset + (cy - (ap.Y - gp.Y)))
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not active then return end
        if input == active or (active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1) then
            local wasTap = not moved
            active = nil
            if wasTap then
                dock.Collapsed = not dock.Collapsed
                dock.Relayout()
            end
        end
    end)

    dock.Root, dock.Buttons = root, btns
    TianHubState.FloatDock = dock
    return dock
end

TianHubState.MakeFloat = function(name, label, pos, onTap, round, customSize, hubStyle)
    local dock = hubStyle and TianHub_GetFloatDock() or nil
    local old = (dock and dock.Buttons or ScreenGui):FindFirstChild(name)
    if old then pcall(function() old:Destroy() end) end
    local f = Instance.new("Frame")
    f.Name = name
    f.Parent = dock and dock.Buttons or ScreenGui
    if dock then dock.Order = dock.Order + 1; f.LayoutOrder = dock.Order end
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.Position = pos
    f.Size = dock and UDim2.fromOffset(FLOAT_W, FLOAT_H) or customSize or (hubStyle and UDim2.fromOffset(140, 34) or (round and UDim2.fromOffset(46, 46) or UDim2.fromOffset(104, 32)))
    f.BackgroundColor3 = hubStyle and Color3.fromRGB(8, 14, 26) or (round and Color3.fromRGB(24, 24, 27) or Color3.fromRGB(20, 20, 23))
    f.BackgroundTransparency = hubStyle and 0 or (round and 0.06 or 0.04)
    f.BorderSizePixel = 0
    f.ZIndex = 150
    f.Active = true
    if hubStyle then f.ClipsDescendants = true end
    corner(f, hubStyle and 999 or (round and 32 or 8))
    local st = Instance.new("UIStroke", f)
    st.Color = hubStyle and Color3.fromRGB(255, 255, 255) or (round and Color3.fromRGB(225, 225, 235) or Color3.fromRGB(105, 105, 115))
    st.Thickness = hubStyle and 1.3 or (round and 1.3 or 1.0)
    st.Transparency = hubStyle and 0 or (round and 0.18 or 0.12)

    -- HUB STYLE (gaya floating Moonwalk TianHub): pill + artwork TianHub ASLI (bukan custom background),
    -- tint tipis agar teks terbaca, outline gradient berputar.
    local hubBg, hubTint, hubGrad
    local HUB_ON  = ColorSequence.new({
        ColorSequenceKeypoint.new(0.0, Color3.fromRGB(205, 210, 220)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 243, 250)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(240, 243, 250)),
        ColorSequenceKeypoint.new(1.0, Color3.fromRGB(205, 210, 220)),
    })
    local HUB_OFF = ColorSequence.new({
        ColorSequenceKeypoint.new(0.0, Color3.fromRGB(80, 84, 94)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 154, 164)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(225, 228, 235)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(150, 154, 164)),
        ColorSequenceKeypoint.new(1.0, Color3.fromRGB(80, 84, 94)),
    })
    if hubStyle then
        local sync = rawget(_G, "TianHubBackgroundSync")
        hubBg = Instance.new("ImageLabel")
        hubBg.Name = "TianHubArtwork"
        hubBg.Parent = f
        hubBg.Size = UDim2.fromScale(1, 1)
        hubBg.BackgroundTransparency = 1
        hubBg.ScaleType = Enum.ScaleType.Crop
        hubBg.ZIndex = 151
        hubBg.Image = (sync and sync.BannerOriginal) or "rbxassetid://87780910057088"
        corner(hubBg, 999)
        -- Texture asli hasil resolve Decal bisa belum siap saat tombol dibuat -> tunggu lalu pasang.
        if not (sync and sync.BannerOriginal) then
            task.spawn(function()
                for _ = 1, 40 do
                    local sy = rawget(_G, "TianHubBackgroundSync")
                    if sy and sy.BannerOriginal then
                        if hubBg.Parent then hubBg.Image = sy.BannerOriginal end
                        return
                    end
                    task.wait(0.25)
                end
            end)
        end
        hubTint = Instance.new("Frame")
        hubTint.Name = "ReadabilityTint"
        hubTint.Parent = f
        hubTint.Size = UDim2.fromScale(1, 1)
        hubTint.BackgroundColor3 = Color3.fromRGB(8, 14, 26)
        hubTint.BackgroundTransparency = 0.45
        hubTint.BorderSizePixel = 0
        hubTint.ZIndex = 152
        corner(hubTint, 999)
        hubGrad = Instance.new("UIGradient")
        hubGrad.Color = HUB_OFF
        hubGrad.Parent = st
    end

    local text = Instance.new("TextLabel")
    text.Parent = f
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamBold
    text.TextColor3 = Color3.fromRGB(255, 255, 255)
    text.TextScaled = true
    text.TextWrapped = false
    text.ZIndex = hubStyle and 153 or 151
    local tc = Instance.new("UITextSizeConstraint", text)
    tc.MaxTextSize = hubStyle and (dock and 11 or 12) or (round and 15 or 13)
    tc.MinTextSize = 8
    if hubStyle then
        text.Position = UDim2.fromOffset(6, 0)
        text.Size = UDim2.new(1, -12, 1, 0)
        text.TextXAlignment = Enum.TextXAlignment.Center
        text.TextYAlignment = Enum.TextYAlignment.Center
        local ts = Instance.new("UIStroke", text)
        ts.Thickness = 1
        ts.Color = Color3.fromRGB(6, 10, 18)
    elseif round then
        text.Position = UDim2.fromOffset(4, 4)
        text.Size = UDim2.new(1, -8, 1, -8)
    else
        text.TextXAlignment = Enum.TextXAlignment.Left
        text.TextYAlignment = Enum.TextYAlignment.Center
    end

    local badge
    if not round and not hubStyle then
        badge = Instance.new("TextLabel")
        badge.Parent = f
        badge.BackgroundTransparency = 1
        badge.Font = Enum.Font.GothamBold
        badge.TextSize = 11
        badge.ZIndex = 151
        badge.AnchorPoint = Vector2.new(1, 0.5)
        badge.Position = UDim2.new(1, -9, 0.5, 0)
        badge.Size = UDim2.fromOffset(40, 20)
        badge.TextXAlignment = Enum.TextXAlignment.Right
    end

    local function titleCase(t)
        return (t:lower():gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end))
    end
    local function apply(t)
        local base, stt = t:match("^(.-)%s+(ON)$")
        if not base then base, stt = t:match("^(.-)%s+(OFF)$") end
        if hubStyle then
            -- Status ditampilkan dengan spasi sebelum tanda kurung siku: MOONWALK [OFF].
            text.Text = string.upper(base or t) .. (stt and (" [" .. stt .. "]") or "")
            text.TextColor3 = Color3.fromRGB(255, 255, 255)
            if stt then
                local on = stt == "ON"
                hubBg.ImageTransparency = on and 0.02 or 0.14
                hubTint.BackgroundColor3 = on and Color3.fromRGB(14, 62, 140) or Color3.fromRGB(8, 14, 26)
                hubTint.BackgroundTransparency = on and 0.5 or 0.45
                hubGrad.Color = on and HUB_ON or HUB_OFF
            end
        elseif round then
            text.Text = string.upper(base or t)
            if stt then
                local on = stt == "ON"
                st.Transparency = on and 0 or 0.6
                st.Thickness = on and 2.2 or 1.5
                text.TextColor3 = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(165, 165, 165)
            end
        else
            text.Text = titleCase(base or t)
            if stt then
                badge.Visible = true
                badge.Text = "[" .. stt .. "]"
                badge.TextColor3 = (stt == "ON") and Color3.fromRGB(245, 245, 245) or Color3.fromRGB(105, 105, 112)
                text.Position = UDim2.fromOffset(11, 0)
                text.Size = UDim2.new(1, -56, 1, 0)
            else
                badge.Visible = false
                text.Position = UDim2.fromOffset(11, 0)
                text.Size = UDim2.new(1, -22, 1, 0)
            end
        end
    end
    apply(label)

    local conns, active, moved, startPos, startMouse = {}, nil, false, nil, nil
    if hubGrad then
        conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
            if hubGrad.Parent then hubGrad.Rotation = (hubGrad.Rotation + (dt or 0.016) * 70) % 360 end
        end)
    end
    local function isMouse(i) return i.UserInputType == Enum.UserInputType.MouseButton1 end
    if dock then
        -- di dalam dock: tombol hanya tap (posisi diatur dock), tidak digeser sendiri-sendiri
        local hit = Instance.new("TextButton")
        hit.Name = "Hit"
        hit.Parent = f
        hit.BackgroundTransparency = 1
        hit.Text = ""
        hit.Size = UDim2.fromScale(1, 1)
        hit.ZIndex = 160
        conns[#conns + 1] = hit.Activated:Connect(function()
            if onTap then pcall(onTap) end
        end)
    else
    conns[#conns + 1] = f.InputBegan:Connect(function(input)
        if active then return end
        if isMouse(input) or input.UserInputType == Enum.UserInputType.Touch then
            active, moved = input, false
            startPos, startMouse = f.Position, input.Position
        end
    end)
    conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
        if not active then return end
        local mine = (input == active) or (isMouse(active) and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not mine then return end
        local d = input.Position - startMouse
        if d.Magnitude > 8 then moved = true end
        if moved then
            f.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
        if not active then return end
        if input == active or (isMouse(active) and isMouse(input)) then
            active = nil
            if not moved and onTap then pcall(onTap) end
        end
    end)
    end

    if dock then dock.Relayout() end
    return {
        Destroy = function()
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            pcall(function() f:Destroy() end)
            if dock then pcall(dock.Relayout) end
        end,
        SetText = function(t) apply(t) end,
    }
end

-- ============================================================
--  AUTO PARRY
-- ============================================================
local ToggleRegistry = ToggleRegistry or {}
local TianHubState = getgenv().TianHubState or {}
getgenv().TianHubState = TianHubState
TianHubState.AutoParry = false

-- ============================================================
--  AUTO PARRY (engine TianHub)
--  Dipindah dari TianHub: cached getgc ParryController + AnimationPlayed
--  + Heartbeat tap-hit scanner + ring visual. Engine lama sudah dihapus total.
-- ============================================================
do
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local LP = Players.LocalPlayer

    local genv = getgenv()
    -- kalau script dijalankan ulang, matikan instance lama dulu
    if genv.TianHub_AutoParry and type(genv.TianHub_AutoParry.Destroy) == "function" then
        pcall(genv.TianHub_AutoParry.Destroy)
    end

    local RING_ON_COLOR = Color3.fromRGB(0, 255, 0)
    local RING_OFF_COLOR = Color3.fromHex("ff0000")

    local API = { Enabled = false, Range = 10, ShowCircle = false, Alive = true, WallCheck = false }
    local conns = {}
    local function track(c) conns[#conns + 1] = c; return c end

    -- ID animasi serangan killer (sama persis dengan TianHub)
    local KILLER_ATTACK_ANIMS = {
        SLASHER = { ["129626174716003"] = true, ["113691709436161"] = true },
        ABYS = { ["125430111937587"] = true, ["101636125032002"] = true },
        MYERS = { ["117042998468241"] = true, ["133963973694098"] = true },
        VEIL = { ["84926129581106"] = true, ["81963230963908"] = true },
        JEFF = {
            ["93902163029544"] = true, ["75618342544502"] = true,
            ["104540716539347"] = true, ["79310600168078"] = true,
        },
        BUTCHER = { ["127417297154354"] = true, ["83333467665074"] = true },
        MASKED = {
            ["105374834496520"] = true, ["111920872708571"] = true,
            ["106871536134254"] = true, ["138720291317243"] = true,
            ["115244153053858"] = true, ["130593238885843"] = true,
        },
        CURE = { ["135002183282873"] = true, ["121216847022485"] = true },
        HIDDEN = {
            ["113255068724446"] = true, ["74968262036854"] = true,
            ["98163597193511"] = true,
        },
    }
    local ALL_ATTACK_ANIMS = {}
    for _, pool in pairs(KILLER_ATTACK_ANIMS) do
        for id in pairs(pool) do ALL_ATTACK_ANIMS[id] = true end
    end

    -- ===== ENGINE TIANHUB =====
    -- Controller parry dicari lewat getgc (tabel dengan cooldownToken + isParryOnCooldown + Parry()).
    local cachedParryControllers = {}
    local function refreshParryControllers()
        if not getgc then return end
        local found = {}
        for _, obj in pairs(getgc(true)) do
            if type(obj) == "table" and rawget(obj, "cooldownToken") ~= nil
                and rawget(obj, "isParryOnCooldown") ~= nil and type(obj.Parry) == "function" then
                table.insert(found, obj)
            end
        end
        if #found > 0 then cachedParryControllers = found end
    end

    task.spawn(function()
        while API.Alive do
            if API.Enabled then pcall(refreshParryControllers) end
            task.wait(2)
        end
    end)

    -- ===== WALL CHECK (tanpa visual / tanpa laser) =====
    -- Sensor tak terlihat dari badan killer lurus ke arah kamu. Kalau ada tembok / jendela / pallet yang kena
    -- LEBIH DULU daripada posisi kamu, serangan dianggap terhalang -> auto parry tidak jalan.
    -- Lantai/tanjakan dan dinding transparan dilewati. Pallet yang Destroyed/Broken tidak dihitung.
    local WS = workspace
    local W_WallEx, W_WallExT = {}, 0
    local function W_WallExclude()
        local now = os.clock()
        if now - W_WallExT > 0.5 then
            W_WallExT = now
            local ex = {}
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl.Character then ex[#ex + 1] = pl.Character end
            end
            W_WallEx = ex
        end
        return W_WallEx
    end

    -- jendela (Map.Vaults) + pallet (Map.Pallets): selalu dihitung tembok walau rendah / transparan / tidak collide
    local W_WinSet = setmetatable({}, { __mode = "k" })
    local W_WinModels = setmetatable({}, { __mode = "k" })
    local W_WinList, W_WinListT = {}, 0
    local function W_AddWinPart(d, model)
        if d:IsA("BasePart") and d.Name ~= "VaultTrigger" and d.Name:sub(1, 11) ~= "PalletPoint" then
            W_WinSet[d] = model
            W_WinListT = 0
        end
    end
    local function W_RegisterBarrier(model)
        if not model or W_WinModels[model] then return end
        if not (model:IsA("Model") or model:IsA("Folder") or model:IsA("BasePart")) then return end
        W_WinModels[model] = true
        W_AddWinPart(model, model)
        for _, d in ipairs(model:GetDescendants()) do W_AddWinPart(d, model) end
        track(model.DescendantAdded:Connect(function(d) W_AddWinPart(d, model) end))
    end
    local function W_WinParts()
        local now = os.clock()
        if now - W_WinListT > 1 then
            W_WinListT = now
            local list = {}
            for part, model in pairs(W_WinSet) do
                if not part.Parent then
                    W_WinSet[part] = nil
                elseif model.Parent and model:GetAttribute("Destroyed") ~= true and model:GetAttribute("Broken") ~= true then
                    list[#list + 1] = part
                end
            end
            W_WinList = list
        end
        return W_WinList
    end
    local function W_InBarrierFolder(d)
        local par = d.Parent
        return par ~= nil and (par.Name == "Pallets" or par.Name == "Vaults")
            and par.Parent ~= nil and par.Parent.Name == "Map" and par.Parent.Parent == WS
    end
    local function W_ScanBarrier(d, inMapOnly)
        if W_InBarrierFolder(d) then
            W_RegisterBarrier(d)
        elseif d.Name == "VaultTrigger" then
            W_RegisterBarrier(d.Parent)
        elseif d.Name == "Pallet" or d.Name == "Palletwrong" then
            local map = WS:FindFirstChild("Map")
            if not inMapOnly or (map and d:IsDescendantOf(map)) then W_RegisterBarrier(d) end
        end
    end
    task.spawn(function()
        local map = WS:WaitForChild("Map", 30)
        if not map or not API.Alive then return end
        for _, d in ipairs(map:GetDescendants()) do W_ScanBarrier(d, false) end
    end)
    track(WS.DescendantAdded:Connect(function(d)
        if W_InBarrierFolder(d) or d.Name == "VaultTrigger" or d.Name == "Pallet" or d.Name == "Palletwrong" then
            task.defer(W_ScanBarrier, d, true)
        end
    end))

    local function W_FeetDrop(kHRP)
        local hum = kHRP.Parent and kHRP.Parent:FindFirstChildOfClass("Humanoid")
        return math.max(kHRP.Size.Y / 2 + (hum and hum.HipHeight or 0), 2.5)
    end

    -- sensor kolom: kotak tipis dari badan killer sampai hampir tanah, digeser ke arah kamu (tidak ada celah ketinggian)
    local W_GROUND_GAP, W_BOX = 0.4, 0.4
    local W_BlockOK = true
    local function W_WallColumn(kHRP, dir, len, drop)
        local top = 0.3
        local bottom = -(drop - W_GROUND_GAP)
        local center = kHRP.Position + Vector3.new(0, (top + bottom) / 2, 0)
        local cf = CFrame.lookAt(center, center + dir)
        local size = Vector3.new(W_BOX, math.max(top - bottom, 0.5), W_BOX)
        local bestD

        local ex = table.clone(W_WallExclude())
        local cam = WS.CurrentCamera
        if cam then ex[#ex + 1] = cam end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.RespectCanCollide = true
        rp.IgnoreWater = true
        for _ = 1, 5 do
            rp.FilterDescendantsInstances = ex
            local res = WS:Blockcast(cf, size, dir * len, rp)
            if not res then break end
            local inst = res.Instance
            if inst.Transparency < 0.9 and res.Normal.Y <= 0.55 then
                bestD = res.Distance + W_BOX / 2
                break
            end
            if inst:IsA("Terrain") then break end
            ex[#ex + 1] = inst
        end

        local winList = W_WinParts()
        if #winList > 0 then
            local rpW = RaycastParams.new()
            rpW.FilterType = Enum.RaycastFilterType.Include
            rpW.FilterDescendantsInstances = winList
            rpW.RespectCanCollide = false
            local wr = WS:Blockcast(cf, size, dir * len, rpW)
            if wr then
                local wd = wr.Distance + W_BOX / 2
                if not bestD or wd < bestD then bestD = wd end
            end
        end
        return bestD
    end

    -- cadangan kalau Blockcast tidak ada di executor: beberapa sinar dari berbagai ketinggian
    local function W_WallRay(kHRP, dir, len, heights)
        local ex0 = W_WallExclude()
        local cam = WS.CurrentCamera
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.RespectCanCollide = true
        rp.IgnoreWater = true
        local bestD
        local winList = W_WinParts()
        local rpWin
        if #winList > 0 then
            rpWin = RaycastParams.new()
            rpWin.FilterType = Enum.RaycastFilterType.Include
            rpWin.FilterDescendantsInstances = winList
            rpWin.RespectCanCollide = false
        end
        for _, dy in ipairs(heights) do
            local origin = kHRP.Position + Vector3.new(0, dy, 0)
            if rpWin then
                local wr = WS:Raycast(origin, dir * len, rpWin)
                if wr then
                    local wd = (wr.Position - origin).Magnitude
                    if not bestD or wd < bestD then bestD = wd end
                end
            end
            local ex = table.clone(ex0)
            if cam then ex[#ex + 1] = cam end
            for _ = 1, 4 do
                rp.FilterDescendantsInstances = ex
                local res = WS:Raycast(origin, dir * len, rp)
                if not res then break end
                local inst = res.Instance
                if inst.Transparency < 0.9 and res.Normal.Y <= 0.55 then
                    local d = (res.Position - origin).Magnitude
                    if not bestD or d < bestD then bestD = d end
                    break
                end
                if inst:IsA("Terrain") then break end
                ex[#ex + 1] = inst
            end
        end
        return bestD
    end

    -- true = ada tembok / jendela / pallet di antara killer dan kamu
    local function W_IsBlocked(kChar)
        if not API.WallCheck then return false end
        local kHRP = kChar and kChar:FindFirstChild("HumanoidRootPart")
        local myRoot = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if not (kHRP and myRoot) then return false end
        local flat = Vector3.new(myRoot.Position.X - kHRP.Position.X, 0, myRoot.Position.Z - kHRP.Position.Z)
        local dist = flat.Magnitude
        if dist < 0.75 then return false end
        local dir = flat.Unit
        local drop = W_FeetDrop(kHRP)
        local wallD
        local ok = false
        if W_BlockOK then
            local ok1, d = pcall(W_WallColumn, kHRP, dir, dist, drop)
            if ok1 then ok, wallD = true, d else W_BlockOK = false end
        end
        if not ok then
            local ok2, d = pcall(W_WallRay, kHRP, dir, dist, { 0, -drop * 0.45, -drop * 0.7, -(drop - W_GROUND_GAP) })
            if not ok2 then return false end
            wallD = d
        end
        return wallD ~= nil and wallD < dist - 0.5
    end

    local lastParryAttempt = 0
    local function ExecuteLegitParry(killerChar)
        if not API.Enabled or not LP.Character then return end
        if API.WallCheck and killerChar and W_IsBlocked(killerChar) then return end
        local now = os.clock()
        if (now - lastParryAttempt) < 0.18 then return end
        lastParryAttempt = now

        local dagger = LP.Character:FindFirstChild("Parrying Dagger") or LP.Backpack:FindFirstChild("Parrying Dagger")
        if not dagger then return end

        if dagger.Parent == LP.Backpack then
            local hum = LP.Character:FindFirstChildOfClass("Humanoid")
            if hum then
                hum:EquipTool(dagger)
                RunService.Heartbeat:Wait()
            end
        end

        if #cachedParryControllers == 0 then pcall(refreshParryControllers) end

        for _, ctrl in ipairs(cachedParryControllers) do
            pcall(function()
                if not ctrl.isParryOnCooldown and (type(ctrl.CanUse) ~= "function" or ctrl:CanUse()) then
                    ctrl:Parry()
                end
            end)
        end
    end

    -- jarak ke killer (dipakai engine + visual ring/sigil)
    local function killerDistance(myRoot, killerChar)
        local kr = killerChar and killerChar:FindFirstChild("HumanoidRootPart")
        if not (myRoot and kr) then return math.huge end
        return (myRoot.Position - kr.Position).Magnitude
    end
    local function effectiveRange() return API.Range end

    local trackedAnimators = setmetatable({}, { __mode = "k" })

    local function evaluateKillerTrack(track_, char)
        if not API.Enabled or not LP.Character or not track_ or not track_.Animation then return end
        local numericId = string.match(tostring(track_.Animation.AnimationId or ""), "%d+")
        if not numericId or not ALL_ATTACK_ANIMS[numericId] then return end
        local myRoot = LP.Character:FindFirstChild("HumanoidRootPart")
        if killerDistance(myRoot, char) <= API.Range then
            ExecuteLegitParry(char)
        end
    end

    local function WatchCharacter(char, player)
        local hum = char:WaitForChild("Humanoid", 5)
        local anim = hum and hum:WaitForChild("Animator", 5)
        if not anim then return end
        trackedAnimators[player] = { animator = anim, char = char }
        track(anim.AnimationPlayed:Connect(function(t)
            if not player.Team or player.Team.Name ~= "Killer" then return end
            evaluateKillerTrack(t, char)
        end))
    end

    -- Heartbeat scanner untuk serangan yang lolos dari event AnimationPlayed
    track(RunService.Heartbeat:Connect(function()
        if not API.Enabled or not LP.Character then return end
        local myRoot = LP.Character:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        for player, info in pairs(trackedAnimators) do
            if player and player.Parent and player.Team and player.Team.Name == "Killer" then
                local char, anim = info.char, info.animator
                if char and char.Parent and anim and anim.Parent
                    and killerDistance(myRoot, char) <= API.Range then
                    for _, t in ipairs(anim:GetPlayingAnimationTracks()) do
                        if t.IsPlaying then
                            local numericId = string.match(tostring((t.Animation and t.Animation.AnimationId) or ""), "%d+")
                            if numericId and ALL_ATTACK_ANIMS[numericId] then
                                ExecuteLegitParry(char)
                                break
                            end
                        end
                    end
                end
            end
        end
    end))

    local function CheckPlayerParry(p)
        if p == LP then return end
        if p.Character then task.spawn(WatchCharacter, p.Character, p) end
        track(p.CharacterAdded:Connect(function(char) WatchCharacter(char, p) end))
    end
    for _, p in ipairs(Players:GetPlayers()) do CheckPlayerParry(p) end
    track(Players.PlayerAdded:Connect(CheckPlayerParry))

    -- ring visual (lingkaran jarak parry)
    local RING_SEGMENTS = 64
    local cam0 = workspace.CurrentCamera
    for _, holder in ipairs({ workspace, cam0 }) do
        if holder then
            local old = holder:FindFirstChild("TianParryRing")
            if old then old:Destroy() end
        end
    end
    local ringFolder, ringParts
    local function buildRing()
        if ringFolder then pcall(function() ringFolder:Destroy() end) end
        ringFolder = Instance.new("Folder")
        ringFolder.Name = "TianParryRing"
        ringParts = {}
        for i = 1, RING_SEGMENTS do
            local seg = Instance.new("Part")
            seg.Name = "RingSeg_" .. i
            seg.Anchored = true
            seg.CanCollide = false
            seg.CanQuery = false
            seg.CanTouch = false
            seg.CastShadow = false
            seg.Material = Enum.Material.Neon
            seg.Transparency = 1
            seg.Color = RING_OFF_COLOR
            seg.Size = Vector3.new(0.18, 0.08, 1.4)
            seg.Parent = ringFolder
            ringParts[i] = seg
        end
        ringFolder.Parent = workspace.CurrentCamera or workspace
    end
    buildRing()

    local ringHidden = false
    track(RunService.RenderStepped:Connect(function()
        -- Kamera sering diganti game (awal match / ganti map). Kalau kamera lama
        -- di-Destroy, ring ikut terkunci dan error tiap frame -> ring hilang.
        -- Jadi cek validitas dan bangun ulang kalau perlu.
        if not API.Alive then return end
        local cam = workspace.CurrentCamera
        local broken = (not ringFolder) or (not ringFolder:IsDescendantOf(game))
            or (not ringParts[1].Parent) or (not ringParts[RING_SEGMENTS].Parent)
        if not broken and cam and ringFolder.Parent ~= cam then
            if not pcall(function() ringFolder.Parent = cam end) then broken = true end
        end
        if broken then
            ringHidden = false
            buildRing()
        end
        local char = LP.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (API.ShowCircle and API.SigilStyle == "Classic Ring") or not root or not hum or hum.Health <= 0 then
            if not ringHidden then
                for i = 1, RING_SEGMENTS do ringParts[i].Transparency = 1 end
                ringHidden = true
            end
            return
        end
        ringHidden = false
        local radius = API.Range -- ukuran ring tetap (tidak ikut ping), sama kayak sigil
        local detectRange = effectiveRange() -- warna hijau/merah tetap pakai range asli parry
        -- hijau kalau ada killer di dalam range, merah kalau tidak
        local killerInside = false
        pcall(function()
            for player, info in pairs(trackedAnimators) do
                if player and player.Parent and player.Team and player.Team.Name == "Killer"
                    and info.char and info.char.Parent then
                    if killerDistance(root, info.char) <= detectRange then
                        killerInside = true
                        break
                    end
                end
            end
        end)
        local color = killerInside and RING_ON_COLOR or RING_OFF_COLOR
        local hipOffset = (hum.HipHeight > 0) and (hum.HipHeight + (root.Size.Y * 0.5)) or 2.8
        local centerPos = root.Position - Vector3.new(0, hipOffset - 0.08, 0)
        local stepAngle = (math.pi * 2) / RING_SEGMENTS
        local segLength = (2 * radius * math.sin(stepAngle * 0.5)) + 0.06
        for i = 1, RING_SEGMENTS do
            local a1 = (i - 1) * stepAngle
            local a2 = i * stepAngle
            local p1 = centerPos + Vector3.new(math.cos(a1) * radius, 0, math.sin(a1) * radius)
            local p2 = centerPos + Vector3.new(math.cos(a2) * radius, 0, math.sin(a2) * radius)
            local mid = (p1 + p2) * 0.5
            local seg = ringParts[i]
            seg.Color = color
            seg.Transparency = 0.22
            seg.Size = Vector3.new(0.16, 0.06, segLength)
            seg.CFrame = CFrame.lookAt(mid, p2)
        end
    end))

    -- ===== UNDERFOOT SIGIL (visual "Show Parry Circle") =====
    -- Diambil dari TianHub. Radius sigil = Parry Range, warna hijau kalau ada killer di dalam range, merah kalau tidak.
    local SIGIL_STYLES = { "Classic Ring", "Hexagram Sigil", "Pentagram", "Arcane Clock", "Celestial Zodiac" }
    API.SigilStyles = SIGIL_STYLES
    API.SigilStyle = "Classic Ring"

    local V3 = Vector3.new
    local sigilFolder, sigilAnchor, sigilAnim
    local sigilBright = {}
    local sigilParts = {}
    local sigilKey, sigilCol
    local wantKey, wantSince = nil, 0

    local function sigilDestroy()
        sigilAnim = nil
        sigilBright = {}
        sigilParts = {}
        sigilKey, sigilCol = nil, nil
        if sigilFolder then pcall(function() sigilFolder:Destroy() end) end
        sigilFolder, sigilAnchor = nil, nil
    end

    local function sFxPart(props)
        local x = Instance.new("Part")
        x.Anchored = false; x.CanCollide = false; x.CanQuery = false; x.CanTouch = false
        x.Massless = true; x.CastShadow = false
        x.Material = Enum.Material.Neon
        x.TopSurface = Enum.SurfaceType.Smooth; x.BottomSurface = Enum.SurfaceType.Smooth
        x.Size = V3(0.2, 0.2, 0.2)
        for k, v in pairs(props) do x[k] = v end
        return x
    end

    local function sRig(parent, c0)
        local r = sFxPart({ Name = "r", Transparency = 1, Material = Enum.Material.SmoothPlastic })
        r.CFrame = parent.CFrame * c0
        r.Parent = sigilFolder
        local w = Instance.new("Weld")
        w.Part0 = parent; w.Part1 = r; w.C0 = c0; w.Parent = r
        return r, w
    end

    local function sLine(root, a, b, color, th, tr)
        local len = (b - a).Magnitude
        if len < 1e-3 then return end
        local p = sFxPart({ Size = V3(th, th, len), Color = color, Transparency = tr or 0.12 })
        p.CFrame = root.CFrame * CFrame.lookAt((a + b) / 2, b)
        p.Parent = root
        local wc = Instance.new("WeldConstraint")
        wc.Part0 = root; wc.Part1 = p; wc.Parent = p
        sigilParts[#sigilParts + 1] = p
    end
    local function sPoly(root, pts, color, th, tr)
        for i = 1, #pts - 1 do sLine(root, pts[i], pts[i + 1], color, th, tr) end
    end
    local function sRingPts(r, n, y)
        local t = {}
        for i = 0, n do
            local a = (i / n) * 2 * math.pi
            t[#t + 1] = V3(math.cos(a) * r, y or 0, math.sin(a) * r)
        end
        return t
    end
    local function sStarPts(r, n, k, y, phase)
        local t = {}
        for i = 0, n do
            local a = (((i * k) % n) / n) * 2 * math.pi + (phase or 0)
            t[#t + 1] = V3(math.cos(a) * r, y or 0, math.sin(a) * r)
        end
        return t
    end

    -- garis ring / bentuk dalam
    local function sGlow(root, pts, color, th)
        sPoly(root, pts, color, th)   -- garis tipis saja, tanpa halo
    end

    -- ring penuh 360 derajat; tiap segmen dicatat sudutnya supaya kilau bisa jalan mengelilingi lingkaran
    local function sShimmerRing(root, R, n, color, th, list)
        for i = 0, n - 1 do
            local a1 = i / n * 2 * math.pi
            local a2 = (i + 1) / n * 2 * math.pi
            local before = #sigilParts
            sLine(root, V3(math.cos(a1) * R, 0, math.sin(a1) * R), V3(math.cos(a2) * R, 0, math.sin(a2) * R), color, th)
            local part = sigilParts[before + 1]
            if part then list[#list + 1] = { p = part, a = (a1 + a2) * 0.5 } end
        end
    end

    local function sigilBuild(centerCF, key)
        sigilDestroy()
        local cam = workspace.CurrentCamera
        sigilFolder = Instance.new("Folder")
        sigilFolder.Name = "TianParryRing"
        sigilFolder.Parent = cam or workspace
        sigilAnchor = sFxPart({ Name = "Anchor", Anchored = true, Transparency = 1,
            Material = Enum.Material.SmoothPlastic, CFrame = centerCF })
        sigilAnchor.Parent = sigilFolder

        local R = math.clamp(API.Range, 1, 30)
        local k = math.clamp(R / 8, 1, 2)          -- tebal garis ikut membesar kalau range besar
        local nseg = math.clamp(math.floor(R * 5), 44, 96)
        local c = RING_OFF_COLOR
        local root, w = sRig(sigilAnchor, CFrame.new())
        local shimmer = {}
        sShimmerRing(root, R, nseg, c, 0.1 * k, shimmer)
        sShimmerRing(root, R * 0.9, nseg, c, 0.05 * k, shimmer)
        for i = 0, 35 do
            local a = i / 36 * 2 * math.pi
            local r1, r2 = R * 0.9, R * ((i % 3 == 0) and 0.99 or 0.95)
            sLine(root, V3(math.cos(a) * r1, 0, math.sin(a) * r1), V3(math.cos(a) * r2, 0, math.sin(a) * r2), c, 0.05 * k)
        end
        local inner, iw = sRig(root, CFrame.new())
        local hands = {}
        local style = API.SigilStyle
        if style == "Hexagram Sigil" then
            sGlow(inner, sStarPts(R * 0.86, 3, 1, 0, 0), c, 0.07 * k)
            sGlow(inner, sStarPts(R * 0.86, 3, 1, 0, math.pi / 3), c, 0.07 * k)
            sGlow(inner, sRingPts(R * 0.45, 30, 0), c, 0.05 * k)
            sGlow(inner, sStarPts(R * 0.45, 6, 1, 0, 0), c, 0.04 * k)
        elseif style == "Pentagram" then
            sGlow(inner, sStarPts(R * 0.88, 5, 2, 0, -math.pi / 2), c, 0.08 * k)
            sGlow(inner, sRingPts(R * 0.7, 36, 0), c, 0.05 * k)
            sGlow(inner, sStarPts(R * 0.34, 5, 1, 0, -math.pi / 2), c, 0.05 * k)
        elseif style == "Arcane Clock" then
            for i = 0, 59 do
                local a = i / 60 * 2 * math.pi
                local r1 = (i % 5 == 0) and R * 0.72 or R * 0.8
                local r2 = R * 0.86
                sLine(inner, V3(math.cos(a) * r1, 0, math.sin(a) * r1), V3(math.cos(a) * r2, 0, math.sin(a) * r2), c,
                    ((i % 5 == 0) and 0.08 or 0.04) * k)
            end
            sGlow(inner, sRingPts(R * 0.3, 24, 0), c, 0.05 * k)
            for idx, len in ipairs({ R * 0.5, R * 0.72 }) do
                local hr, hw = sRig(inner, CFrame.new())
                sLine(hr, V3(0, 0, 0), V3(0, 0, -len), c, 0.09 * k)
                hands[idx] = hw
            end
        else -- Celestial Zodiac
            sGlow(inner, sRingPts(R * 0.78, 40, 0), c, 0.04 * k)
            for i = 0, 11 do
                local a = i / 12 * 2 * math.pi
                local cx, cz = math.cos(a) * R * 0.78, math.sin(a) * R * 0.78
                local pts = sRingPts(R * 0.086, 12, 0)
                for j = 1, #pts do pts[j] = pts[j] + V3(cx, 0, cz) end
                sGlow(inner, pts, c, 0.05 * k)
            end
            sGlow(inner, sStarPts(R * 0.62, 12, 5, 0, 0), c, 0.04 * k)
            sGlow(inner, sStarPts(R * 0.3, 6, 1, 0, 0), c, 0.05 * k)
        end
        local lastShimmer = 0
        sigilAnim = function(t)
            -- sapuan cahaya halus mengelilingi ring penuh 360 derajat (dua sisi berlawanan)
            if t - lastShimmer >= 0.033 then
                lastShimmer = t
                local TAU = 2 * math.pi
                local h1 = (t * 1.0) % TAU
                local h2 = (h1 + math.pi) % TAU
                for i = 1, #shimmer do
                    local it = shimmer[i]
                    local d1 = (h1 - it.a) % TAU
                    local d2 = (h2 - it.a) % TAU
                    local f = math.min(d1, d2) / math.pi      -- 0 di kepala, 1 di titik terjauh
                    local x = math.clamp((f - 0.1) / 0.9, 0, 1)
                    it.p.Transparency = 0.02 + 0.8 * (x ^ 0.8)  -- sapuan halus, kontras jelas, tidak berkedip
                end
            end
            w.C0 = CFrame.Angles(0, t * 0.2, 0)
            iw.C0 = CFrame.Angles(0, -t * 0.55, 0)
            if hands[1] then hands[1].C0 = CFrame.Angles(0, -t * 0.5, 0) end
            if hands[2] then hands[2].C0 = CFrame.Angles(0, -t * 2.2, 0) end
        end
        sigilKey = key
        sigilCol = c
        for i = 1, #sigilBright do sigilBright[i].Color = c end
    end

    local function sigilSetColor(col)
        sigilCol = col
        for i = 1, #sigilParts do
            local p = sigilParts[i]
            if p.Parent then p.Color = col end
        end
        local bright = col
        for i = 1, #sigilBright do
            local p = sigilBright[i]
            if p.Parent then p.Color = bright end
        end
    end

    track(RunService.RenderStepped:Connect(function()
        if not API.Alive then return end
        local char = LP.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (API.Enabled and API.ShowCircle) or API.SigilStyle == "Classic Ring" or not root or not hum or hum.Health <= 0 then
            if sigilFolder then sigilDestroy() end
            wantKey = nil
            return
        end
        local hipOffset = (hum.HipHeight > 0) and (hum.HipHeight + (root.Size.Y * 0.5)) or 2.8
        local centerCF = CFrame.new(root.Position - Vector3.new(0, hipOffset - 0.4, 0))
        local now = os.clock()

        -- Kamera sering diganti game (awal match / ganti map). Kalau folder ikut ke-Destroy,
        -- bangun ulang. Ganti style / range di-debounce biar slider tidak rebuild tiap frame.
        local cam = workspace.CurrentCamera
        local broken = (not sigilFolder) or (not sigilAnchor) or (not sigilAnchor.Parent)
            or (not sigilFolder:IsDescendantOf(game))
        if not broken and cam and sigilFolder.Parent ~= cam then
            if not pcall(function() sigilFolder.Parent = cam end) then broken = true end
        end
        local key = tostring(API.SigilStyle) .. "|" .. tostring(API.Range)
        if key ~= wantKey then wantKey = key; wantSince = now end
        if broken or (key ~= sigilKey and (now - wantSince) >= 0.2) then
            local ok = pcall(sigilBuild, centerCF, key)
            if not ok then sigilDestroy(); return end
        end
        if not sigilAnchor then return end

        sigilAnchor.CFrame = centerCF
        if sigilAnim then sigilAnim(now) end

        -- hijau kalau ada killer di dalam range, merah kalau tidak
        local killerInside = false
        pcall(function()
            for player, info in pairs(trackedAnimators) do
                if player and player.Parent and player.Team and player.Team.Name == "Killer"
                        and info.char and info.char.Parent then
                    if killerDistance(root, info.char) <= effectiveRange() then
                        killerInside = true
                        break
                    end
                end
            end
        end)
        local color = killerInside and RING_ON_COLOR or RING_OFF_COLOR
        if color ~= sigilCol then sigilSetColor(color) end
    end))

    -- ===== API untuk UI TianHub =====
    function API.SetEnabled(v)
        v = (v == true)
        API.Enabled = v
        TianHubState.AutoParry = v
        if v then task.spawn(refreshParryControllers, true) end
    end
    function API.SetRange(v)
        API.Range = math.clamp(tonumber(v) or API.Range, 1, 30)
    end
    function API.SetCircle(v)
        v = (v == true)
        API.ShowCircle = v
    end
    function API.SetWallCheck(v)
        API.WallCheck = (v == true)
    end
    function API.SetSigilStyle(v)
        for _, name in ipairs(SIGIL_STYLES) do
            if name == v then API.SigilStyle = v; return end
        end
    end
    function API.GetClientCount()
        return #cachedParryControllers
    end
    function API.Destroy()
        API.Alive = false
        API.Enabled = false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        pcall(function() ringFolder:Destroy() end)
        pcall(sigilDestroy)
    end

    TianHubState.TianAutoParryAPI = API
    genv.TianHub_AutoParry = API
end


local FloatingParryButton

local function TianHub_ParryLabel() return TianHubState.AutoParry and "AUTO PARRY ON" or "AUTO PARRY OFF" end

local function TianHub_SetFloatingButtonVisible(state)
    TianHubState.ShowFloatingButton = state
    if FloatingParryButton then
        FloatingParryButton.Destroy()
        FloatingParryButton = nil
    end
    if not state then return end
    FloatingParryButton = TianHubState.MakeFloat("TianFloatingAutoParry", TianHub_ParryLabel(), UDim2.new(0.5, 0, 0.82, 0), function()
        local reg = ToggleRegistry["enable_auto_parry"]
        if reg and reg.setState then
            reg.setState(not TianHubState.AutoParry, true)
        else
            TianHubState.TianAutoParryAPI.SetEnabled(not TianHubState.TianAutoParryAPI.Enabled)
        end
        if FloatingParryButton then FloatingParryButton.SetText(TianHub_ParryLabel()) end
    end, false, nil, true)
end

TianHubState.RefreshParryButton = function()
    if FloatingParryButton then FloatingParryButton.SetText(TianHub_ParryLabel()) end
end

local Plrs = game:GetService("Players")
local Rns  = game:GetService("RunService")
local VIM2 = game:GetService("VirtualInputManager")
local GS2  = game:GetService("GuiService")
local UIS2 = game:GetService("UserInputService")
local LP2  = Plrs.LocalPlayer
local PGui2 = LP2:WaitForChild("PlayerGui")
local isMob2 = UIS2.TouchEnabled and not UIS2.KeyboardEnabled

local AutoSkill = {
    Mode = "Normal", Active = false, HideUI = false, Speed = 1,
    SpeedCharacter = nil, SpeedOriginal = nil,
    LastGR = nil, HasClicked = false, LastLR = nil, LastTick = nil, WasActive = false,
    PerfLastGR = nil, PerfHasClicked = false, PerfLastLR = nil, PerfLastTick = nil, PerfWasActive = false,
}

local function AS_PressSkill()
    if isMob2 then
        local btn = PGui2:FindFirstChild("check", true)
        if btn and btn:IsA("GuiObject") and btn.Visible then
            local pos, size = btn.AbsolutePosition, btn.AbsoluteSize
            local ins = GS2:GetGuiInset()
            local x = pos.X + size.X/2 + ins.X
            local y = pos.Y + size.Y/2 + ins.Y
            pcall(function()
                VIM2:SendTouchEvent(8822, Enum.UserInputState.Begin.Value, x, y)
                task.wait(0.01)
                VIM2:SendTouchEvent(8822, Enum.UserInputState.End.Value, x, y)
            end)
            if firesignal and btn:IsA("GuiButton") then
                pcall(function() firesignal(btn.MouseButton1Click) end)
            end
            return true
        end
    end
    return pcall(function()
        VIM2:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
        task.wait(0.01)
        VIM2:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
    end)
end

local function AS_Delta(a, b)
    local d = b - a
    if d > 180 then d = d - 360 end
    if d < -180 then d = d + 360 end
    return d
end

local function AS_Crossed(prev, now, sp, ep)
    local function inside(r)
        if sp > ep then return r >= sp or r <= ep end
        return r >= sp and r <= ep
    end
    if inside(now) then return true end
    if prev == nil then return false end
    local d = AS_Delta(prev, now)
    local steps = math.abs(math.floor(d))
    if steps < 2 then return false end
    local step = d / steps
    for i = 1, steps do
        if inside((prev + step*i) % 360) then return true end
    end
    return false
end

local function AS_ApplySpeed(enabled)
    local char = LocalPlayer.Character
    if enabled and char then
        if AutoSkill.SpeedCharacter ~= char then
            -- Restore the previous character before caching a respawned character.
            if AutoSkill.SpeedCharacter and AutoSkill.SpeedOriginal then
                pcall(function()
                    AutoSkill.SpeedCharacter:SetAttribute("skillcheckspeed", AutoSkill.SpeedOriginal.lower)
                    AutoSkill.SpeedCharacter:SetAttribute("SkillCheckSpeed", AutoSkill.SpeedOriginal.upper)
                end)
            end
            AutoSkill.SpeedCharacter = char
            AutoSkill.SpeedOriginal = {
                lower = char:GetAttribute("skillcheckspeed"),
                upper = char:GetAttribute("SkillCheckSpeed"),
            }
        end
        local speed = math.clamp(tonumber(AutoSkill.Speed) or 1, 0.1, 3)
        if char:GetAttribute("skillcheckspeed") ~= speed then
            pcall(function() char:SetAttribute("skillcheckspeed", speed) end)
        end
        if char:GetAttribute("SkillCheckSpeed") ~= speed then
            pcall(function() char:SetAttribute("SkillCheckSpeed", speed) end)
        end
    elseif AutoSkill.SpeedCharacter then
        local oldChar, oldValues = AutoSkill.SpeedCharacter, AutoSkill.SpeedOriginal
        pcall(function()
            oldChar:SetAttribute("skillcheckspeed", oldValues and oldValues.lower)
            oldChar:SetAttribute("SkillCheckSpeed", oldValues and oldValues.upper)
        end)
        AutoSkill.SpeedCharacter, AutoSkill.SpeedOriginal = nil, nil
    end
end

local function AS_HideUI()
    local hidden = AutoSkill.HideUI
    for _, gn in ipairs({"SkillCheckPromptGui","SkillCheckPromptGui-con"}) do
        local root=PGui2:FindFirstChild(gn,true)
        if root then
            if root:IsA("ScreenGui") then
                root.Enabled = not hidden
            else
                for _, o in ipairs(root:GetDescendants()) do
                    if o:IsA("GuiObject") then o.Visible = not hidden end
                end
            end
        end
    end
end

setConn("TianHub_AutoSkill", Rns.RenderStepped:Connect(function()
    AS_ApplySpeed(AutoSkill.Active)
    AS_HideUI()
end))

-- language: Luau
-- Killer CD HUD: kartu kecil draggable (thumbnail killer, nama, ping) + baris skill dengan bar progress CD.
-- Tracker CD: dari animasi skill (Kentut/Slash/Leap/Mark/Rantai) dan atribut karakter (LakeMist/Kretek/Spear Pasif).
-- API tetap sama: State.KillerCD.SetEnabled / StopMonitoring / Destroy.

local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local UserInputService   = game:GetService("UserInputService")
local CollectionService  = game:GetService("CollectionService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local LP                 = Players.LocalPlayer

local State = _G.TianHub_KillerCDState or {}
_G.TianHub_KillerCDState = State

State.KillerCD = (function()
    local K = { Enabled = false }
    local StatsService = game:GetService("Stats")

    -- Animasi skill killer -> {key, durasi CD}
    local SKILL_ANIMS = {
        -- Abysswalker (ID dari TianVIP): Abyssal Wave 30s, Shadow Leap 6s
        ["86213737463907"]  = { "AbyssWave", 30 },
        ["100395868673407"] = { "ShadowLeap", 6 },
        -- Stalker (ID dari TianVIP): Hunt Mode 30s, Evil Surge 40s
        ["85894094209457"]  = { "HuntMode", 30 },
        ["110045688062234"] = { "EvilSurge", 40 },
        -- The Cure (ID dari TianVIP): Elucidation 15s, Gas Cloud 15s
        ["119792658841268"] = { "Elucidation", 15 },
        ["81019828986691"]  = { "GasCloud", 15 },
        -- Hidden (ID dari TianVIP): Phantom Dash 20s, Leap Vault 20s
        ["129570234771869"] = { "PhantomDash", 20 },
        ["130915693370693"] = { "LeapVault", 20 },
        -- Butcher (ID dari TianVIP): Chain Throw 15s
        ["121475438777829"] = { "Rantai", 15 },
        -- Jeff (ID dari TianVIP): Frenzy Sprint 30s
        ["110441838520158"] = { "Frenzy", 30 },
        -- Nina (ID dari TianVIP): Shadow Step 30s
        ["108114231850675"] = { "ShadowStep", 30 },
    }

    local H = {
        Gui = nil, Frame = nil, Label = nil,
        UIConns = {}, Conns = {}, KillerConns = {},
        Token = 0,
        KillerName = "-", KillerType = "-",
        TrackedUserId = nil, TrackedChar = nil,
        CooldownEnds = {}, ActiveStates = {},
    }

    local function clear(list)
        for _, conn in ipairs(list) do pcall(function() conn:Disconnect() end) end
        table.clear(list)
    end

    local function guiParent()
        local ok, hui = pcall(function() return gethui and gethui() end)
        if ok and typeof(hui) == "Instance" then return hui end
        local core = game:GetService("CoreGui")
        local okCore = pcall(function() local f = Instance.new("Folder"); f.Parent = core; f:Destroy() end)
        if okCore then return core end
        return LP:WaitForChild("PlayerGui")
    end

    -- ===== Deteksi tipe killer =====
    local validKillers = {}
    local function refreshValidKillers()
        local rsKillers = ReplicatedStorage:FindFirstChild("Killers")
        if not rsKillers then return end
        for _, v in pairs(rsKillers:GetChildren()) do
            if v:IsA("Folder") and not string.match(v.Name, "!") and v.Name ~= "Killer" then
                validKillers[v.Name] = true
            end
        end
    end

    local function detectKillerType(player)
        if not player then return "Unknown" end
        if next(validKillers) == nil then refreshValidKillers() end
        for _, val in pairs(player:GetAttributes()) do
            if type(val) == "string" and validKillers[val] then return val end
        end
        local char = player.Character or workspace:FindFirstChild(player.Name)
        if char then
            for _, val in pairs(char:GetAttributes()) do
                if type(val) == "string" and validKillers[val] then return val end
            end
            for _, child in ipairs(char:GetChildren()) do
                if child:IsA("StringValue") and validKillers[child.Value] then
                    return child.Value
                elseif child:IsA("ObjectValue") and child.Value and validKillers[child.Value.Name] then
                    return child.Value.Name
                end
            end
        end
        for _, child in ipairs(player:GetChildren()) do
            if child:IsA("StringValue") and validKillers[child.Value] then
                return child.Value
            elseif child:IsA("ObjectValue") and child.Value and validKillers[child.Value.Name] then
                return child.Value.Name
            end
        end
        return "Unknown"
    end

    -- ===== Tracker CD skill =====
    local function triggerSkillCD(skillKey, duration)
        H.ActiveStates[skillKey] = false
        H.CooldownEnds[skillKey] = os.clock() + duration
    end

    local function resetSkillTracker()
        clear(H.KillerConns)
        H.CooldownEnds = {}
        H.ActiveStates = {}
        H.TrackedChar = nil
        H.Forced = nil
    end

    local function normalizedKey(kType)
        local lower = string.lower(tostring(kType or ""))
        if string.find(lower, "abys") then return "ABYS"
        elseif string.find(lower, "hidden") then return "HIDDEN"
        elseif string.find(lower, "slasher") then return "SLASHER"
        elseif string.find(lower, "veil") then return "VEIL"
        elseif string.find(lower, "butcher") or string.find(lower, "bucther") then return "BUTCHER"
        elseif string.find(lower, "stalker") then return "STALKER"
        elseif string.find(lower, "cure") then return "CURE"
        elseif string.find(lower, "jeff") or string.find(lower, "masked") then return "JEFF"
        elseif string.find(lower, "nina") then return "NINA" end
        return nil
    end

    local RED, GREEN, AMBER = Color3.fromRGB(244, 63, 94), Color3.fromRGB(52, 230, 150), Color3.fromRGB(251, 191, 36)
    -- baris skill per killer: { key tracker, nama tampil, total CD detik }
    local SKILL_LAYOUT = {
        ABYS    = { title = "Abysswalker", color = Color3.fromRGB(168, 85, 247),
            { "AbyssWave", "Abyssal Wave", 30 }, { "ShadowLeap", "Shadow Leap", 6 } },
        STALKER = { title = "Stalker", color = Color3.fromRGB(148, 163, 184),
            { "HuntMode", "Hunt Mode", 30 }, { "EvilSurge", "Evil Surge", 40 } },
        CURE    = { title = "The Cure", color = Color3.fromRGB(34, 197, 94),
            { "Elucidation", "Elucidation", 15 }, { "GasCloud", "Gas Cloud", 15 } },
        HIDDEN  = { title = "Hidden", color = Color3.fromRGB(99, 102, 241),
            { "PhantomDash", "Phantom Dash", 20 }, { "LeapVault", "Leap Vault", 20 } },
        SLASHER = { title = "Slasher", color = Color3.fromRGB(249, 115, 22),
            { "LakeMist", "Lake of Mist", 30 }, { "Kretek", "Pursuit", 80 } },
        VEIL    = { title = "Veil", color = Color3.fromRGB(0, 150, 255),
            { "SpearPasif", "Spear Pasif", 45 } },
        JEFF    = { title = "Jeff", color = Color3.fromRGB(244, 63, 94),
            { "Frenzy", "Frenzy Sprint", 30 } },
        NINA    = { title = "Nina", color = Color3.fromRGB(217, 119, 6),
            { "ShadowStep", "Shadow Step", 30 } },
        BUTCHER = { title = "Butcher", color = Color3.fromRGB(239, 68, 68),
            { "Rantai", "Chain Throw", 15 } },
    }
    local DEFAULT_THUMB = "rbxassetid://10709798433"
    local DEFAULT_COLOR = Color3.fromRGB(120, 135, 165)

    local function serverPing()
        local ping = 0
        pcall(function()
            local net = StatsService:FindFirstChild("Network")
            local serverStats = net and net:FindFirstChild("ServerStatsItem")
            local dataPing = serverStats and serverStats:FindFirstChild("Data Ping")
            if dataPing then ping = math.floor(dataPing:GetValue()) end
        end)
        if ping <= 0 then
            pcall(function() ping = math.floor(LP:GetNetworkPing() * 1000) end)
        end
        return math.max(0, ping)
    end

    -- Pasang listener atribut + animasi pada karakter killer.
    local function bindKillerCharacter(char)
        if not char or H.TrackedChar == char then return end
        clear(H.KillerConns)
        H.TrackedChar = char
        local token = H.Token

        local lastLakeMist = char:GetAttribute("LakeMist")
        local lastPursuit = char:GetAttribute("PursuitStartup")
        local lastSpecial = char:GetAttribute("special")

        table.insert(H.KillerConns, char.AttributeChanged:Connect(function(attr)
            if attr == "LakeMist" then
                local val = char:GetAttribute("LakeMist")
                if val == true then
                    H.ActiveStates["LakeMist"] = true
                    H.CooldownEnds["LakeMist"] = 0
                elseif val == false and (lastLakeMist == true or H.ActiveStates["LakeMist"]) then
                    triggerSkillCD("LakeMist", 30)
                end
                lastLakeMist = val
            elseif attr == "PursuitStartup" then
                local val = char:GetAttribute("PursuitStartup")
                if val == true and lastPursuit ~= true then triggerSkillCD("Kretek", 80) end
                lastPursuit = val
            elseif attr == "special" then
                local val = char:GetAttribute("special")
                if val == false and lastSpecial ~= false then triggerSkillCD("SpearPasif", 45) end
                lastSpecial = val
            end
        end))

        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            local animator = hum and hum:WaitForChild("Animator", 5)
            if not animator or token ~= H.Token or H.TrackedChar ~= char then return end
            table.insert(H.KillerConns, animator.AnimationPlayed:Connect(function(track)
                local animId = tostring(track.Animation and track.Animation.AnimationId or "")
                local numericId = string.match(animId, "%d+")
                local skill = numericId and SKILL_ANIMS[numericId]
                if skill then
                    local who = (skill[1] == "Frenzy" and "Jeff") or (skill[1] == "ShadowStep" and "Nina")
                    if who then H.Forced, H.KillerType = who, who end
                    triggerSkillCD(skill[1], skill[2])
                end
            end))
        end)
    end

    local function findKillerPlayer()
        for _, player in ipairs(Players:GetPlayers()) do
            if (player.Team and player.Team.Name == "Killer") or player:FindFirstChild("IsKiller") then
                return player
            end
        end
        return nil
    end

    local function pollKiller()
        local killer = findKillerPlayer()
        if killer then
            if H.TrackedUserId ~= killer.UserId then
                resetSkillTracker()
                H.TrackedUserId = killer.UserId
            end
            H.KillerName = killer.Name or "-"
            H.KillerType = H.Forced or detectKillerType(killer)
            local kChar = killer.Character or workspace:FindFirstChild(killer.Name)
            if kChar then bindKillerCharacter(kChar) end
        else
            if H.TrackedUserId ~= nil then
                resetSkillTracker()
                H.TrackedUserId = nil
            end
            H.KillerName, H.KillerType = "-", "-"
        end
    end

    -- ===== UI =====
    local function makeDraggable(frame)
        frame.Active = true
        local activeInput, dragStart, startPos
        table.insert(H.UIConns, frame.InputBegan:Connect(function(input)
            if activeInput then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                activeInput, dragStart, startPos = input, input.Position, frame.Position
            end
        end))
        table.insert(H.UIConns, UserInputService.InputChanged:Connect(function(input)
            if not activeInput or input ~= activeInput then return end
            if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = input.Position - dragStart
            local x, y = startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y
            local cam = workspace.CurrentCamera
            if cam then
                local vp, size, anchor = cam.ViewportSize, frame.AbsoluteSize, frame.AnchorPoint
                local left = math.clamp(startPos.X.Scale * vp.X + x - anchor.X * size.X, 0, math.max(0, vp.X - size.X))
                local top = math.clamp(startPos.Y.Scale * vp.Y + y - anchor.Y * size.Y, 0, math.max(0, vp.Y - size.Y))
                x = left + anchor.X * size.X - startPos.X.Scale * vp.X
                y = top + anchor.Y * size.Y - startPos.Y.Scale * vp.Y
            end
            frame.Position = UDim2.new(startPos.X.Scale, x, startPos.Y.Scale, y)
        end))
        table.insert(H.UIConns, UserInputService.InputEnded:Connect(function(input)
            if activeInput and input == activeInput then
                activeInput, dragStart, startPos = nil, nil, nil
            end
        end))
    end

    local function mkLabel(parent, props)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Font = Enum.Font.GothamBold
        l.TextColor3 = Color3.fromRGB(235, 235, 245)
        l.TextSize = 10
        l.TextXAlignment = Enum.TextXAlignment.Left
        for k, v in pairs(props) do l[k] = v end
        l.Parent = parent
        return l
    end

    local function makeSkillRow(parent, order, label)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 20)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        row.Parent = parent
        local name = mkLabel(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -56, 1, -3),
            Text = label, TextTruncate = Enum.TextTruncate.AtEnd })
        local tm = mkLabel(row, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 0),
            Size = UDim2.fromOffset(42, 17), Text = "Ready", TextColor3 = GREEN,
            TextXAlignment = Enum.TextXAlignment.Right })
        local bg = Instance.new("Frame")
        bg.Position = UDim2.new(0, 10, 1, -3)
        bg.Size = UDim2.new(1, -20, 0, 2)
        bg.BackgroundColor3 = Color3.fromRGB(45, 47, 60)
        bg.BorderSizePixel = 0
        bg.Parent = row
        local bar = Instance.new("Frame")
        bar.Size = UDim2.fromScale(1, 1)
        bar.BackgroundColor3 = GREEN
        bar.BorderSizePixel = 0
        bar.Parent = bg
        return { Row = row, Name = name, Time = tm, Bar = bar }
    end

    local function buildUI()
        if H.Gui and H.Gui.Parent then return end
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianHubKillerCD"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 997
        gui.Parent = guiParent()
        H.Gui = gui

        -- kartu kecil (lebar 150): thumbnail killer + nama + ping, lalu baris skill dengan bar progress
        local frame = Instance.new("Frame")
        frame.Name = "InfoFrame"
        frame.Position = UDim2.new(0, 4, 0, 4)
        frame.Size = UDim2.fromOffset(150, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.BackgroundColor3 = Color3.fromRGB(22, 23, 31)
        frame.BackgroundTransparency = 0.2
        frame.BorderSizePixel = 0
        frame.Parent = gui
        H.Frame = frame
        local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 10); fc.Parent = frame
        local fs = Instance.new("UIStroke"); fs.Color = DEFAULT_COLOR; fs.Thickness = 1.2; fs.Transparency = 0.35; fs.Parent = frame
        H.Stroke = fs
        local list = Instance.new("UIListLayout"); list.SortOrder = Enum.SortOrder.LayoutOrder; list.Padding = UDim.new(0, 1); list.Parent = frame
        local pad = Instance.new("UIPadding"); pad.PaddingTop = UDim.new(0, 4); pad.PaddingBottom = UDim.new(0, 6); pad.Parent = frame

        local head = Instance.new("Frame")
        head.Size = UDim2.new(1, 0, 0, 30)
        head.BackgroundTransparency = 1
        head.LayoutOrder = 1
        head.Parent = frame
        local thumb = Instance.new("ImageLabel")
        thumb.Position = UDim2.fromOffset(8, 4)
        thumb.Size = UDim2.fromOffset(22, 22)
        thumb.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
        thumb.BorderSizePixel = 0
        thumb.Image = DEFAULT_THUMB
        thumb.ScaleType = Enum.ScaleType.Crop
        thumb.Parent = head
        local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 6); tc.Parent = thumb
        local ts = Instance.new("UIStroke"); ts.Color = DEFAULT_COLOR; ts.Thickness = 1.3; ts.Parent = thumb
        H.Thumb, H.ThumbStroke = thumb, ts
        H.TitleLbl = mkLabel(head, { Position = UDim2.fromOffset(36, 3), Size = UDim2.new(1, -86, 0, 14),
            Text = "Killer CD", TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd })
        H.NameLbl = mkLabel(head, { Position = UDim2.fromOffset(36, 16), Size = UDim2.new(1, -86, 0, 11),
            Text = "-", TextSize = 9, Font = Enum.Font.GothamMedium,
            TextColor3 = Color3.fromRGB(150, 154, 172), TextTruncate = Enum.TextTruncate.AtEnd })
        H.PingLbl = mkLabel(head, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 4),
            Size = UDim2.fromOffset(46, 14), Text = "0 ms", TextSize = 9, Font = Enum.Font.GothamMedium,
            TextColor3 = Color3.fromRGB(150, 154, 172), TextXAlignment = Enum.TextXAlignment.Right })

        local sep = Instance.new("Frame")
        sep.Size = UDim2.new(1, -16, 0, 1)
        sep.BackgroundColor3 = Color3.new(1, 1, 1)
        sep.BackgroundTransparency = 0.88
        sep.BorderSizePixel = 0
        sep.LayoutOrder = 2
        sep.Parent = frame

        H.Rows, H.RowKey, H.ThumbUid, H.PingT = {}, nil, nil, 0
        makeDraggable(frame)
    end

    -- Thumbnail killer: GetUserThumbnailAsync (menunggu sampai siap) + retry; fallback ke rbxthumb.
    local thumbCache = {}
    local function loadThumb(uid)
        if thumbCache[uid] then
            if H.Thumb then H.Thumb.Image = thumbCache[uid] end
            return
        end
        task.spawn(function()
            for _ = 1, 6 do
                if H.ThumbUid ~= uid or not H.Thumb or not H.Thumb.Parent then return end
                local ok, url, ready = pcall(function()
                    return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                end)
                if ok and url and url ~= "" and ready ~= false then
                    thumbCache[uid] = url
                    if H.ThumbUid == uid and H.Thumb and H.Thumb.Parent then H.Thumb.Image = url end
                    return
                end
                task.wait(1.5)
            end
            if H.ThumbUid == uid and H.Thumb and H.Thumb.Parent then
                H.Thumb.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", uid)
            end
        end)
    end

    local function updateCard()
        if not H.Gui or not H.Frame or not H.Frame.Parent then return end
        local kKey = normalizedKey(H.KillerType)
        local layout = kKey and SKILL_LAYOUT[kKey] or nil
        local rowKey = kKey or "-"
        if H.RowKey ~= rowKey then
            H.RowKey = rowKey
            for _, r in ipairs(H.Rows) do pcall(function() r.Row:Destroy() end) end
            H.Rows = {}
            if layout then
                for i, def in ipairs(layout) do
                    local r = makeSkillRow(H.Frame, 10 + i, def[2])
                    r.Key, r.Total = def[1], def[3]
                    H.Rows[i] = r
                end
            end
            local col = layout and layout.color or DEFAULT_COLOR
            H.Stroke.Color = col
            H.ThumbStroke.Color = col
        end
        H.TitleLbl.Text = layout and layout.title or ((H.KillerType ~= "-" and H.KillerType ~= "Unknown") and H.KillerType or "Killer CD")
        H.NameLbl.Text = H.KillerName

        -- thumbnail = headshot pemain killer (sama seperti TianVIP)
        local uid = H.TrackedUserId
        if uid and H.ThumbUid ~= uid then
            H.ThumbUid = uid
            loadThumb(uid)
        elseif not uid and H.ThumbUid then
            H.ThumbUid = nil
            H.Thumb.Image = DEFAULT_THUMB
        end

        local now = os.clock()
        if now - H.PingT > 0.5 then
            H.PingT = now
            H.PingLbl.Text = string.format("%d ms", serverPing())
        end

        for _, r in ipairs(H.Rows) do
            if H.ActiveStates[r.Key] then
                r.Time.Text, r.Time.TextColor3 = "AKTIF", AMBER
                r.Bar.Size, r.Bar.BackgroundColor3 = UDim2.fromScale(1, 1), AMBER
            else
                local rem = (H.CooldownEnds[r.Key] or 0) - now
                if rem > 0 then
                    r.Time.Text, r.Time.TextColor3 = string.format("%ds", math.ceil(rem)), RED
                    r.Bar.Size = UDim2.fromScale(math.clamp(rem / r.Total, 0, 1), 1)
                    r.Bar.BackgroundColor3 = RED
                else
                    r.Time.Text, r.Time.TextColor3 = "Ready", GREEN
                    r.Bar.Size, r.Bar.BackgroundColor3 = UDim2.fromScale(1, 1), GREEN
                end
            end
        end
    end

    -- ===== API =====
    local function startLoop()
        H.Token = H.Token + 1
        local token = H.Token
        task.spawn(function()
            local n = 0
            while K.Enabled and H.Token == token do
                n += 1
                if n % 3 == 1 then pcall(pollKiller) end
                pcall(updateCard)
                task.wait(0.1)
            end
        end)
    end

    function K.SetEnabled(value, legacyValue)
        local on = (type(value) == "table" and value == K) and legacyValue or value
        K.Enabled = (on == true)
        if K.Enabled then
            buildUI()
            startLoop()
        else
            K.Destroy()
        end
    end

    function K.StopMonitoring()
        K.Enabled = false
        H.Token = H.Token + 1
        clear(H.Conns)
        resetSkillTracker()
        H.TrackedUserId = nil
    end

    function K.Destroy()
        K.StopMonitoring()
        clear(H.UIConns)
        if H.Gui then pcall(function() H.Gui:Destroy() end) end
        H.Gui, H.Frame, H.Label, H.Rows, H.RowKey, H.ThumbUid = nil, nil, nil, {}, nil, nil
    end

    return K
end)()

local K=State.KillerCD
-- HUD default OFF saat execute; nyalakan lewat toggle Survivor.
K.SetEnabled(false)

local KillerCDSection = CreateSection(SurvTab, "KILLER CD HUD", false)
CreateToggle(KillerCDSection, "Show CD Killer [Beta]", false, function(enabled)
    local stateStore = _G.TianHub_KillerCDState
    local api = stateStore and stateStore.KillerCD
    if api and api.SetEnabled then
        api.SetEnabled(enabled)
    end
end)

local AutoParrySection = CreateSection(SurvTab, "AUTO PARRY", false)
-- Auto Parry engine TianHub.
CreateToggle(AutoParrySection, "Enable Auto Parry", false, function(state)
    TianHubState.TianAutoParryAPI.SetEnabled(state)
    if TianHubState.RefreshParryButton then TianHubState.RefreshParryButton() end
    ShowToast("Auto Parry", state and "Enabled" or "Disabled")
    if state then
        task.delay(1.5, function()
            local api = TianHubState.TianAutoParryAPI
            if api and api.Enabled and api.GetClientCount() == 0 then
                ShowToast("Auto Parry", "Controller belum ketemu, pakai fallback tombol")
            end
        end)
    end
end)
CreateToggle(AutoParrySection, "Show Parry Button", false, function(v)
    TianHub_SetFloatingButtonVisible(v)
end)
CreateSlider(AutoParrySection, "Parry Range", 1, 30, 10, " studs", function(v)
    TianHubState.TianAutoParryAPI.SetRange(math.floor(v + 0.5))
end)
CreateToggle(AutoParrySection, "Show Parry Circle", false, function(v)
    TianHubState.TianAutoParryAPI.SetCircle(v)
end)
CreateToggle(AutoParrySection, "Wall Check", false, function(v)
    TianHubState.TianAutoParryAPI.SetWallCheck(v)
    ShowToast("Wall Check", v and "Enabled" or "Disabled")
end)
TianHubState.CreateDropdown(AutoParrySection, "Parry Sigil Style", TianHubState.TianAutoParryAPI.SigilStyles, "Classic Ring", function(v)
    TianHubState.TianAutoParryAPI.SetSigilStyle(v)
end)

-- Killer FOV ditempatkan tepat di bawah pengaturan Auto Parry utama.
local KillerFOVSection = AutoParrySection

-- Create these panels here so their order is directly below Auto Parry.
local AutomationSection = CreateSection(SurvTab, "AUTO SKILL CHECK", false)
local TrapSkillSection = CreateSection(SurvTab, "AUTO SKILL CHECK TRAP", false)

-- FARM SHIELD (VIP): fitur dihapus, tampilan toggle VIP saja.
do
    local LockShieldSection = CreateSection(SurvTab, "FARM SHIELD", false)
    UI.CreateVipToggle(LockShieldSection, "Farm Shield")
end

-- AUTO SKILL CHECK (generator)
-- Legit = engine Tian. Instant = engine TianHub (needle lock + action button + hook remote skill check).
-- Mode Instant TETAP instant walau killer pakai King's Scourge (nggak ada auto pindah mode / "Legit on KS" lagi).
do
    local GuiService = game:GetService("GuiService")
    local VIM = game:GetService("VirtualInputManager")
    local UIS = game:GetService("UserInputService")
    local RS = game:GetService("RunService")
    local genv = getgenv()
    local SC = { Enabled = false, Mode = "Legit", Busy = false, Connection = nil, PrevRot = nil, Locked = nil, LastTrigger = 0 }
    genv.TianSC_Active = SC
    local SC_TouchID = 8822
    local SC_ActionPath = "Survivor-mob.Controls.action.check"
    local SC_CENTER = 113.00
    local SC_HALF = 7
    local SC_LEAD = 0
    local SC_INSTANT_OFFSET = 109   -- titik complete (dari TianHub)
    local SC_TRIGGER_DELAY = 0.035  -- jeda minimal antar trigger (dari TianHub)

    local function SC_PressSpace()
        pcall(function()
            VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
            task.wait()
            VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
        end)
    end
    local function SC_GetActionTarget()
        local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pGui then return nil end
        local current = pGui
        for seg in string.gmatch(SC_ActionPath, "[^%.]+") do
            current = current and current:FindFirstChild(seg)
        end
        return current
    end
    local function SC_TriggerMobileButton()
        local b = SC_GetActionTarget()
        if b and b:IsA("GuiObject") then
            local p, sz = b.AbsolutePosition, b.AbsoluteSize
            local i = GuiService:GetGuiInset()
            local cx, cy = p.X + (sz.X / 2) + i.X, p.Y + (sz.Y / 2) + i.Y
            pcall(function()
                VIM:SendTouchEvent(SC_TouchID, 0, cx, cy)
                task.wait(0.01)
                VIM:SendTouchEvent(SC_TouchID, 2, cx, cy)
            end)
        end
    end
    local function SC_Click()
        if UIS.TouchEnabled then SC_TriggerMobileButton() else SC_PressSpace() end
    end

    -- ===== ENGINE INSTANT (TianHub) =====
    local function SC_GetAction()
        local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local sm = pGui and pGui:FindFirstChild("Survivor-mob")
        local ctrl = sm and sm:FindFirstChild("Controls")
        return ctrl and ctrl:FindFirstChild("action")
    end
    local function SC_TriggerAction(line, snapRot)
        local now = os.clock()
        if (now - SC.LastTrigger) < SC_TRIGGER_DELAY then return false end
        SC.LastTrigger = now
        if snapRot and line and line.Parent then line.Rotation = snapRot end
        local action = SC_GetAction()
        if action and action.Parent then
            if typeof(firesignal) == "function" then
                pcall(function() firesignal(action.MouseButton1Down) end)
            elseif action:IsA("GuiButton") then
                pcall(function() action:Activate() end)
            end
        end
        task.spawn(function()
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                task.wait(0.01)
                VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
            end)
        end)
        return true
    end

    -- Hook remote skill check (hanya aktif saat Auto Skill Check ON + mode Instant)
    if not genv.TianSC_Hooked and hookmetamethod and getnamecallmethod then
        genv.TianSC_Hooked = true
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            if getnamecallmethod() == "FireServer" and not checkcaller() then
                local sc = genv.TianSC_Active
                if sc and sc.Enabled and sc.Mode == "Instant" then
                    local rName = self.Name
                    if rName == "SkillCheckFailEvent" then
                        local valid = self.Parent and (self.Parent:FindFirstChild("Skillcheckvalidated") or self.Parent:FindFirstChild("SkillCheckResultEvent"))
                        if valid then return oldNamecall(valid, true) end
                        return
                    elseif rName == "SkillCheckResultEvent" or rName == "Skillcheckvalidated" then
                        local args = { ... }
                        args[1] = true
                        return oldNamecall(self, unpack(args))
                    elseif rName == "KingScourgeHit" then
                        local args = { ... }
                        for i, v in ipairs(args) do
                            if type(v) == "boolean" then args[i] = true end
                        end
                        return oldNamecall(self, unpack(args))
                    end
                end
            end
            return oldNamecall(self, ...)
        end)
    end

    local function SC_Start()
        if SC.Connection then SC.Connection:Disconnect(); SC.Connection = nil end
        SC.Connection = RS.RenderStepped:Connect(function(dt)
            if not SC.Enabled then return end
            local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            local prompt = pGui and pGui:FindFirstChild("SkillCheckPromptGui")
            local check = prompt and prompt:FindFirstChild("Check")
            if not check or not check.Visible then
                SC.PrevRot = nil
                SC.Locked = nil
                return
            end
            local tp0, tg0 = check:FindFirstChild("TrapPerfect"), check:FindFirstChild("TrapGoal")
            if (tp0 and tp0.Visible) or (tg0 and tg0.Visible) then return end -- skill check trap ditangani card TRAP
            local line = check:FindFirstChild("Line")
            local goal = check:FindFirstChild("Goal")
            if not line or not goal then return end
            if SC.Mode == "Instant" then
                -- jarum dikunci di titik complete selama proses hit
                if SC.Locked ~= nil then line.Rotation = SC.Locked end
                if SC.Busy then return end
                SC.Busy = true
                local completeRot = ((tonumber(goal.Rotation) or 0) + SC_INSTANT_OFFSET) % 360
                SC.Locked = completeRot
                SC_TriggerAction(line, completeRot)
                task.delay(0.08, function()
                    SC.Locked = nil
                    SC.Busy = false
                end)
            else
                local lr = line.Rotation % 360
                local gr = goal.Rotation % 360
                local prev = SC.PrevRot
                SC.PrevRot = lr
                if SC.Busy then return end
                local sR = (gr + SC_CENTER - SC_HALF) % 360
                local eR = (gr + SC_CENTER + SC_HALF) % 360
                local success = (sR > eR and (lr >= sR or lr <= eR)) or (lr >= sR and lr <= eR)
                if not success and prev and dt and dt > 0 then
                    local step = ((lr - prev + 180) % 360) - 180
                    if math.abs(step) < 120 then
                        local win = (gr + SC_CENTER) % 360
                        if SC_LEAD > 0 then
                            local ahead = lr + (step / dt) * SC_LEAD
                            success = math.abs(((ahead - win + 180) % 360) - 180) <= SC_HALF
                        end
                        if not success then
                            local d = ((win - prev + 180) % 360) - 180
                            if step >= 0 then success = d >= 0 and d <= step
                            else success = d <= 0 and d >= step end
                        end
                    end
                end
                if success then
                    SC.Busy = true
                    task.spawn(function()
                        SC_Click()
                        task.wait(0.05); SC.Busy = false
                    end)
                end
            end
        end)
        setConn("Tian_SkillCheck", SC.Connection)
    end
    local function SC_Stop()
        if SC.Connection then SC.Connection:Disconnect(); SC.Connection = nil end
        SC.Busy = false; SC.Locked = nil; SC.PrevRot = nil
    end

    CreateToggle(AutomationSection, "Auto Skill Check", false, function(state)
        AutoSkill.Active = state
        SC.Enabled = state and true or false
        if SC.Enabled then SC_Start() else SC_Stop(); AS_ApplySpeed(false) end
    end)
    TianHubState.CreateDropdown(AutomationSection, "Skillcheck Method", {"Legit", "Instant"}, "Legit", function(v)
        local m = type(v) == "table" and v[1] or v
        SC.Mode = (m == "Instant") and "Instant" or "Legit"
        SC.Busy = false; SC.Locked = nil
    end)

    -- ===== DETEKTOR KING'S SCOURGE (otomatis, hanya saat di dalam match) =====
    local KS = { Enabled = true, EventSeen = false }
    genv.TianKS_Gen = (genv.TianKS_Gen or 0) + 1
    local myGen = genv.TianKS_Gen
    local Players_ = game:GetService("Players")
    local TweenService_ = game:GetService("TweenService")

    local function ksParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        return game:GetService("CoreGui")
    end
    pcall(function()
        for _, root in ipairs({ ksParent(), game:GetService("CoreGui") }) do
            local old = root:FindFirstChild("TianKSNotice")
            if old then old:Destroy() end
        end
    end)

    local ksGui = Instance.new("ScreenGui")
    ksGui.Name = "TianKSNotice"
    ksGui.ResetOnSpawn = false
    ksGui.IgnoreGuiInset = true
    ksGui.DisplayOrder = 60
    ksGui.Parent = ksParent()

    local ksFrame = Instance.new("Frame")
    ksFrame.AnchorPoint = Vector2.new(0.5, 0)
    ksFrame.Position = UDim2.new(0.5, 0, 0, 40)
    ksFrame.Size = UDim2.new(0, 0, 0, 28)
    ksFrame.AutomaticSize = Enum.AutomaticSize.X
    ksFrame.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
    ksFrame.BackgroundTransparency = 1
    ksFrame.BorderSizePixel = 0
    ksFrame.Visible = false
    ksFrame.Parent = ksGui
    Instance.new("UICorner", ksFrame).CornerRadius = UDim.new(0, 8)
    local ksStroke = Instance.new("UIStroke", ksFrame)
    ksStroke.Thickness = 1.2
    ksStroke.Transparency = 1
    local ksPad = Instance.new("UIPadding", ksFrame)
    ksPad.PaddingLeft = UDim.new(0, 12); ksPad.PaddingRight = UDim.new(0, 12)
    local ksLabel = Instance.new("TextLabel")
    ksLabel.BackgroundTransparency = 1
    ksLabel.Size = UDim2.new(0, 0, 1, 0)
    ksLabel.AutomaticSize = Enum.AutomaticSize.X
    ksLabel.Font = Enum.Font.GothamBold
    ksLabel.TextSize = 12
    ksLabel.TextTransparency = 1
    ksLabel.Text = ""
    ksLabel.Parent = ksFrame

    local ksToken = 0
    local function ksHide()
        ksToken = ksToken + 1
        local mine = ksToken
        if not ksFrame.Visible then return end
        TweenService_:Create(ksFrame, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
        TweenService_:Create(ksStroke, TweenInfo.new(0.25), { Transparency = 1 }):Play()
        TweenService_:Create(ksLabel, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
        task.delay(0.28, function()
            if ksToken == mine then ksFrame.Visible = false end
        end)
    end
    -- autoHide = detik sebelum hilang; nil = tetap tampil
    local function ksShow(text, color, autoHide)
        ksToken = ksToken + 1
        local mine = ksToken
        ksLabel.Text = text
        ksLabel.TextColor3 = color
        ksStroke.Color = color
        ksFrame.Visible = true
        TweenService_:Create(ksFrame, TweenInfo.new(0.25), { BackgroundTransparency = 0.15 }):Play()
        TweenService_:Create(ksStroke, TweenInfo.new(0.25), { Transparency = 0.2 }):Play()
        TweenService_:Create(ksLabel, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
        if autoHide then
            task.delay(autoHide, function()
                if ksToken == mine then ksHide() end
            end)
        end
    end

    local function ksNorm(n)
        local s = tostring(n or ""):lower()
        s = s:gsub("%d+", ""):gsub("[^a-z]", "")
        return s
    end
    local function ksIsName(n)
        local k = ksNorm(n)
        return k:find("kingscourge", 1, true) ~= nil or k:find("kingsscourge", 1, true) ~= nil
    end
    local function ksScan(inst)
        if not inst then return false end
        for _, c in ipairs(inst:GetChildren()) do
            if ksIsName(c.Name) then return true end
        end
        for k, v in pairs(inst:GetAttributes()) do
            if ksIsName(k) or (type(v) == "string" and ksIsName(v)) then return true end
        end
        return false
    end
    -- sumber utama: pembaca perk yang sama dengan "Killer Perks Display" (ESP > Information)
    local function ksHasPerk(killer)
        local reader = TianHubState and TianHubState.ReadKillerPerks
        if reader then
            local okR, perks = pcall(reader, killer)
            if okR and type(perks) == "table" then
                for _, p in ipairs(perks) do
                    if ksIsName(p.Name) then return true end
                end
            end
        end
        local char = killer.Character or workspace:FindFirstChild(killer.Name)
        return ksScan(char) or ksScan(killer)
    end
    local function ksGetKiller()
        for _, p in ipairs(Players_:GetPlayers()) do
            local tn = p.Team and p.Team.Name
            if tn and tn:lower():find("killer") then return p end
        end
        return nil
    end

    -- sinyal tambahan: event KingScourgeStart dari server berarti perk-nya jelas aktif
    task.spawn(function()
        pcall(function()
            local rem = game:GetService("ReplicatedStorage"):WaitForChild("Remotes", 5):WaitForChild("KillerPerks", 5)
            local ks = rem:WaitForChild("kingscourge", 5)
            local ev = ks:WaitForChild("KingScourgeStart", 5)
            ev.OnClientEvent:Connect(function() KS.EventSeen = true end)
        end)
    end)

    CreateToggle(AutomationSection, "King's Scourge Detector", true, function(v)
        KS.Enabled = v and true or false
        if not KS.Enabled then ksHide() end
    end)
    task.delay(3, function()
        local reg = ToggleRegistry and ToggleRegistry["king's_scourge_detector"]
        if reg and reg.setState and not reg.getState() then reg.setState(true, true) end
        KS.Enabled = true
    end)
    local function ksIsEnabled()
        -- ikut status toggle di UI (default ON), jadi langsung aktif tanpa harus on/off dulu
        local reg = ToggleRegistry and ToggleRegistry["king's_scourge_detector"]
        if reg and reg.getState then
            local okS, v = pcall(reg.getState)
            if okS then return v and true or false end
        end
        return KS.Enabled
    end

    task.spawn(function()
        local st = { killer = nil, map = nil, since = 0, shown = nil, scanning = false }
        local function reset()
            st.killer, st.map, st.shown, st.scanning = nil, nil, nil, false
            KS.EventSeen = false
            ksHide()
        end
        while genv.TianKS_Gen == myGen do
            task.wait(0.5)
            local ok = pcall(function()
                local myTeamName = (LocalPlayer.Team and LocalPlayer.Team.Name or ""):lower()
                local killer = ksGetKiller()
                -- mati / spectator / lobby (belum ada killer) / kita sendiri killer -> bersihkan
                if not ksIsEnabled() or myTeamName:find("spect") or not killer or killer == LocalPlayer then
                    if st.killer or st.shown then reset() end
                    return
                end
                -- match baru: killer beda atau Map baru dibuat
                local map = workspace:FindFirstChild("Map")
                if st.killer ~= killer or (map and st.map and map ~= st.map) then
                    reset()
                    st.killer, st.since = killer, os.clock()
                end
                if map then st.map = map end

                local has = ksHasPerk(killer) or KS.EventSeen
                if has then
                    if st.shown ~= "yes" then
                        st.shown = "yes"
                        ksShow("Killer pakai King's Scourge", Color3.fromRGB(235, 80, 120), 6) -- hilang 6 detik
                    end
                elseif st.shown == nil then
                    if (os.clock() - st.since) < 2.5 then
                        if not st.scanning then
                            st.scanning = true
                            ksShow("Memindai perk killer...", Color3.fromRGB(160, 163, 170), nil)
                        end
                    else
                        local char = killer.Character
                        if char and char:FindFirstChildOfClass("Humanoid") then
                            st.shown = "no"
                            ksShow("Killer tidak pakai King's Scourge", Color3.fromRGB(245, 243, 255), 6) -- hilang 6 detik
                        end
                    end
                end
            end)
            if not ok then task.wait(1) end
        end
        pcall(function() ksGui:Destroy() end)
    end)
end

-- Trap skill checks are handled separately from generator skill checks.
local TrapSkill = { Enabled = false, Mode = "Legit", Busy = false, LastLine = nil, LastPress = 0 }
setConn("Tian_AutoTrapSkill", RunService.RenderStepped:Connect(function()
    if not TrapSkill.Enabled or TrapSkill.Busy then return end
    for _, guiName in ipairs({"SkillCheckPromptGui", "SkillCheckPromptGui-con"}) do
        local prompt = PGui2:FindFirstChild(guiName, true)
        if prompt and prompt.Enabled ~= false then
            local check = prompt:FindFirstChild("Check", true)
            if check and check.Visible then
                local line = check:FindFirstChild("Line", true)
                local target = check:FindFirstChild("TrapPerfect", true)
                if not (target and target.Visible) then target = check:FindFirstChild("TrapGoal", true) end
                if line and target and target.Visible then
                    local lr, tr = line.Rotation % 360, target.Rotation % 360
                    local shouldPress = false
                    if TrapSkill.Mode == "Instant" then
                        pcall(function() line.Rotation = target.Rotation + 109 end)
                        shouldPress = true
                    else
                        local startAngle, endAngle = (tr + 102) % 360, (tr + 116) % 360
                        shouldPress = AS_Crossed(TrapSkill.LastLine, lr, startAngle, endAngle)
                    end
                    TrapSkill.LastLine = lr
                    if shouldPress and os.clock() - TrapSkill.LastPress > 0.25 then
                        TrapSkill.Busy = true
                        TrapSkill.LastPress = os.clock()
                        task.spawn(function()
                            pcall(AS_PressSkill)
                            task.wait(TrapSkill.Mode == "Instant" and 0.35 or 0.08)
                            TrapSkill.Busy = false
                            TrapSkill.LastLine = nil
                        end)
                    end
                    return
                end
            end
        end
    end
    TrapSkill.LastLine = nil
end))
CreateToggle(TrapSkillSection, "Auto Skill Check Trap", false, function(v)
    TrapSkill.Enabled = v
    TrapSkill.LastLine = nil
    TrapSkill.Busy = false
end)
TianHubState.CreateDropdown(TrapSkillSection, "Trap Skillcheck Method", {"Legit", "Instant"}, TrapSkill.Mode, function(mode)
    TrapSkill.Mode = mode
    TrapSkill.LastLine = nil
end)

CreateSlider(AutomationSection, "Skill Check Speed", 0.1, 3, 1, "x", function(v)
    AutoSkill.Speed = v
end, 1)

CreateToggle(AutomationSection, "Hide Skill UI", false, function(state)
    AutoSkill.HideUI = state
    AS_HideUI()
end)

-- GOD MODE (dari TianHub)
do
    local GodSection = CreateSection(SurvTab, "GOD MODE", false)
    local GodModeEnabled = false
    local GodModeThread = nil
    local function StopGodMode()
        GodModeEnabled = false
        if GodModeThread then pcall(task.cancel, GodModeThread); GodModeThread = nil end
    end
    local function StartGodMode()
        if GodModeThread then pcall(task.cancel, GodModeThread) end
        GodModeThread = task.spawn(function()
            while GodModeEnabled do
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum then
                    pcall(function()
                        if hum.Health < hum.MaxHealth and hum.Health > 0 then hum.Health = hum.MaxHealth end
                    end)
                end
                task.wait(0.1)
            end
            GodModeThread = nil
        end)
    end
    CreateToggle(GodSection, "God Mode", false, function(state)
        GodModeEnabled = state
        if state then StartGodMode() else StopGodMode() end
    end)
end

-- ANTI FALL DAMAGE / NO FALL DAMAGE (dari TianHub, hook remote Mechanics.Fall)
do
    local genv = getgenv()
    genv.TianNoFall = genv.TianNoFall or { On = false }
    local NF = genv.TianNoFall
    NF.On = false
    if not genv.TianNoFallHooked then
        genv.TianNoFallHooked = true
        task.spawn(function()
            pcall(function()
                local mt = getrawmetatable and getrawmetatable(game)
                if not mt then genv.TianNoFallHooked = false; return end
                local oldNamecall = mt.__namecall
                if setreadonly then setreadonly(mt, false) end
                mt.__namecall = newcclosure(function(self, ...)
                    if not checkcaller() and genv.TianNoFall and genv.TianNoFall.On then
                        if getnamecallmethod() == "FireServer" then
                            local ok, name = pcall(function() return self.Name end)
                            if ok and name == "Fall" then
                                local par = self.Parent
                                if par and par.Name == "Mechanics" then
                                    return nil
                                end
                            end
                        end
                    end
                    return oldNamecall(self, ...)
                end)
                if setreadonly then setreadonly(mt, true) end
            end)
        end)
    end
    local FallSection = CreateSection(SurvTab, "ANTI FALL DAMAGE", false)
    CreateToggle(FallSection, "Anti Fall Damage", false, function(v)
        NF.On = v and true or false
    end)
end

-- Aim Lock Gun: isolated module with real FOV filtering, capped range and hold-to-aim.
do
    local GunAim = {
        Enabled = false, Holding = false, TargetMode = "Killer",
        Strength = 10, Predict = true, PredictStrength = 0.18,
        FOV = 100, LockDistance = 500, VisibilityCheck = false,
        AimPart = "HumanoidRootPart", Target = nil,
    }

    local GunAimConnection
    local CurrentGunButton
    local FOVGui, FOVCircle, FOVStroke

    local function GA_IsVisible(part)
        local cam = workspace.CurrentCamera
        if not cam or not part or not part.Parent then return true end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { LocalPlayer.Character }
        local origin = cam.CFrame.Position
        local result = workspace:Raycast(origin, part.Position - origin, rp)
        if not result then return true end
        return result.Instance:IsDescendantOf(part.Parent)
    end

    local function GA_GetButton()
        local current = LocalPlayer:FindFirstChild("PlayerGui")
        for segment in string.gmatch("Survivor-mob.Controls.Gui-mob", "[^%.]+") do
            current = current and current:FindFirstChild(segment)
        end
        return current
    end

    local function GA_IsValidPlayer(player)
        if player == LocalPlayer or not player.Character or not player.Team then return false end
        local teamName = string.lower(player.Team.Name or "")
        return string.find(teamName, "killer", 1, true) ~= nil
    end

    -- Returns the nearest valid target on screen and its screen-space distance.
    -- FOV is applied separately so the circle can show red/ purple accurately.
    local function GA_GetNearestCandidate()
        local cam = workspace.CurrentCamera
        if not cam then return nil, math.huge end
        local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
        local closest, shortest = nil, math.huge
        for _, player in ipairs(Players:GetPlayers()) do
            if GA_IsValidPlayer(player) then
                local character = player.Character
                local part = character:FindFirstChild(GunAim.AimPart)
                local humanoid = character:FindFirstChildOfClass("Humanoid")
                if part and humanoid and humanoid.Health > 0 then
                    local worldDistance = (part.Position - cam.CFrame.Position).Magnitude
                    if worldDistance <= GunAim.LockDistance then
                        local screenPosition, onScreen = cam:WorldToViewportPoint(part.Position)
                        if onScreen then
                            local screenDistance = (Vector2.new(screenPosition.X, screenPosition.Y) - center).Magnitude
                            if screenDistance < shortest then
                                if GunAim.VisibilityCheck and not GA_IsVisible(part) then continue end
                                shortest, closest = screenDistance, part
                            end
                        end
                    end
                end
            end
        end
        return closest, shortest
    end

    local function GA_CreateFOV()
        if FOVGui and FOVGui.Parent then return end
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not playerGui then return end
        FOVGui = Instance.new("ScreenGui")
        FOVGui.Name = "TianHub_AimlockGun_FOV"
        FOVGui.ResetOnSpawn = false
        FOVGui.IgnoreGuiInset = true
        FOVGui.DisplayOrder = 999
        FOVGui.Enabled = false
        FOVGui.Parent = playerGui

        FOVCircle = Instance.new("Frame")
        FOVCircle.Name = "FOVCircle"
        FOVCircle.AnchorPoint = Vector2.new(0.5, 0.5)
        FOVCircle.Position = UDim2.fromScale(0.5, 0.5)
        FOVCircle.Size = UDim2.fromOffset(GunAim.FOV * 2, GunAim.FOV * 2)
        FOVCircle.BackgroundTransparency = 1
        FOVCircle.BorderSizePixel = 0
        FOVCircle.Parent = FOVGui
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(1, 0)
        corner.Parent = FOVCircle
        FOVStroke = Instance.new("UIStroke")
        FOVStroke.Thickness = 2
        FOVStroke.Transparency = 0
        FOVStroke.Color = Color3.fromRGB(255, 65, 65)
        FOVStroke.Parent = FOVCircle
    end

    local function GA_UpdateFOV(candidateDistance)
        GA_CreateFOV()
        if not FOVGui or not FOVCircle then return end
        local cam = workspace.CurrentCamera
        if not cam then FOVGui.Enabled = false; return end
        FOVCircle.Size = UDim2.fromOffset(GunAim.FOV * 2, GunAim.FOV * 2)
        FOVGui.Enabled = GunAim.Enabled
        if FOVStroke then
            FOVStroke.Color = Color3.fromRGB(255, 65, 65) -- always red
        end
    end

    local function GA_Start()
        if GunAimConnection then return end
        GunAimConnection = RunService.RenderStepped:Connect(function()
            if not GunAim.Enabled then
                GunAim.Target = nil
                if FOVGui then FOVGui.Enabled = false end
                return
            end
            local candidate, screenDistance = GA_GetNearestCandidate()
            GA_UpdateFOV(screenDistance)
            if not GunAim.Holding then
                GunAim.Target = nil
                return
            end
            if not candidate or screenDistance > GunAim.FOV then
                GunAim.Target = nil
                return
            end
            GunAim.Target = candidate
            local aimPosition = candidate.Position
            if GunAim.Predict then
                aimPosition = aimPosition + candidate.AssemblyLinearVelocity * GunAim.PredictStrength
            end
            local cam = workspace.CurrentCamera
            if cam then
                local strength = math.clamp(tonumber(GunAim.Strength) or 10, 1, 20)
                local alpha

                -- 1-10: gradual tracking; 11-15: strong lock; 16-20: near-instant to instant.
                if strength <= 10 then
                    alpha = strength * 0.055
                elseif strength <= 15 then
                    alpha = 0.55 + (strength - 10) * 0.07
                else
                    alpha = 0.90 + (strength - 15) * 0.02
                end

                cam.CFrame = cam.CFrame:Lerp(
                    CFrame.new(cam.CFrame.Position, aimPosition),
                    math.clamp(alpha, 0, 1)
                )
            end
        end)
    end

    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        if input.UserInputType == Enum.UserInputType.MouseButton2 and GunAim.Enabled then
            GunAim.Holding = true
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton2 then
            GunAim.Holding = false
            GunAim.Target = nil
        end
    end)

    task.spawn(function()
        while true do
            task.wait(1)
            local button = GA_GetButton()
            if button and button ~= CurrentGunButton then
                CurrentGunButton = button
                button.InputBegan:Connect(function(input)
                    if (input.UserInputType == Enum.UserInputType.Touch
                            or input.UserInputType == Enum.UserInputType.MouseButton2) and GunAim.Enabled then
                        GunAim.Holding = true
                    end
                end)
                button.InputEnded:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Touch
                            or input.UserInputType == Enum.UserInputType.MouseButton2 then
                        GunAim.Holding = false
                        GunAim.Target = nil
                    end
                end)
            end
        end
    end)

    TianHubState.GunAimGun = GunAim
    TianHubState.GunAimGunStart = GA_Start
end

do
    local InstantSection = CreateSection(SurvTab, "INSTANT CHARGE 50/50", false)
    UI.CreateVipToggle(InstantSection, "Instant Charge 50/50")
end

local ToFSection = CreateSection(SurvTab, "SILENT AIM TOF", false)
UI.CreateVipToggle(ToFSection, "Enable Silent Aim TOF")
UI.CreateVipToggle(ToFSection, "Predict (Ping + Speed)")
UI.CreateVipToggle(ToFSection, "Show Aim Laser")
UI.CreateVipToggle(ToFSection, "DBD Stun Pistol")

local AimlockGunSection = CreateSection(SurvTab, "AIMBOT SURVIVOR", false)
local AimlockGunConfig = TianHubState.GunAimGun

CreateToggle(AimlockGunSection, "Enable Aimbot Survivor", false, function(v)
    AimlockGunConfig.Enabled = v
    if v and TianHubState.GunAimGunStart then
        TianHubState.GunAimGunStart()
    end
    if not v then
        AimlockGunConfig.Holding = false
        AimlockGunConfig.Target = nil
    end
    ShowToast("Aimbot Survivor", v and "Enabled — hold M2 / mobile attack" or "Disabled")
end)
-- Target mode is fixed to Killer; no target-mode selector is shown.
AimlockGunConfig.TargetMode = "Killer"
CreateSlider(AimlockGunSection, "FOV Radius", 50, 1000, 100, "px", function(v)
    AimlockGunConfig.FOV = v
end, 0)
CreateSlider(AimlockGunSection, "Lock Distance", 25, 1000, 500, " studs", function(v)
    AimlockGunConfig.LockDistance = math.clamp(tonumber(v) or 500, 25, 1000)
end, 0)
CreateSlider(AimlockGunSection, "Aim Smoothness", 1, 20, 10, "x", function(v)
    AimlockGunConfig.Strength = math.clamp(math.floor(tonumber(v) or 10), 1, 20)
end, 0)
CreateSlider(AimlockGunSection, "Prediction Strength", 0, 1, 0.18, "x", function(v)
    AimlockGunConfig.PredictStrength = v
end, 2)
-- Visibility check remains available internally but is hidden and defaults OFF.
AimlockGunConfig.VisibilityCheck = false

do
    local FlowstateSection = CreateSection(SurvTab, "FAKE PERKS", false)
    UI.CreateVipToggle(FlowstateSection, "Flowstate No CD")
    UI.CreateVipToggle(FlowstateSection, "Flowstate")
end

xpcall(function()
    local CollectionService = game:GetService("CollectionService")
    local genv = (getgenv and getgenv()) or _G
    local SV = { UnlimitedVault = false, AutoDodge = false }
    genv.TianSV = SV

    local function remote(...)
        local node = ReplicatedStorage
        for _, name in ipairs({ ... }) do node = node and node:FindFirstChild(name) end
        return node
    end
    local function myRoot()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    local function triggerCrouch()
        task.spawn(function()
            local c = LocalPlayer.Character
            if not c then return end
            local hum = c:FindFirstChildOfClass("Humanoid")
            local changeAttr = remote("Remotes", "Mechanics", "ChangeAttribute")
            local function pressCrouchBtn()
                pcall(function()
                    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                    local mob = pg and pg:FindFirstChild("Survivor-mob")
                    local ctrl = mob and mob:FindFirstChild("Controls")
                    local btn = ctrl and ctrl:FindFirstChild("crouch")
                    if btn and firesignal then firesignal(btn.MouseButton1Click) end
                end)
            end
            pcall(function() c:SetAttribute("Crouching", true) end)
            if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", true) end) end
            local run = remote("Remotes", "Chase", "Runevent")
            if run then pcall(function() run:FireServer(c, false) end) end
            if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end) end
            pressCrouchBtn()
            local t0 = tick()
            while tick() - t0 < 1.2 do
                if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", true) end) end
                task.wait(0.1)
            end
            pcall(function() c:SetAttribute("Crouching", false) end)
            if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", false) end) end
            if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end) end
            pressCrouchBtn()
        end)
    end

    -- TianHub Auto Crouch Dodge: listens for the trigger animation instead of polling tracks.
    local CROUCH_DODGE_ANIMATION_ID = "100014992013740"
    local watchedCharacters = setmetatable({}, { __mode = "k" })
    local watchedAnimators = setmetatable({}, { __mode = "k" })

    local function attachCrouchDodgeAnimator(killerCharacter, animator)
        if not animator or watchedAnimators[animator] then return end
        watchedAnimators[animator] = true
        animator.AnimationPlayed:Connect(function(track)
            if not TianHubState.AutoCrouch then return end
            local animation = track and track.Animation
            local animationId = animation and animation.AnimationId or ""
            if animationId:match("%d+") ~= CROUCH_DODGE_ANIMATION_ID then return end
            local myCharacter = LocalPlayer.Character
            if not myCharacter then return end
            local state = myCharacter:GetAttribute("State")
            if myCharacter:GetAttribute("Knocked") == true
                    or myCharacter:GetAttribute("IsHooked") == true
                    or state == "Downed" or state == "Dead" then return end
            local myRoot = myCharacter:FindFirstChild("HumanoidRootPart")
            local killerRoot = killerCharacter and killerCharacter:FindFirstChild("HumanoidRootPart")
            if myRoot and killerRoot and (myRoot.Position - killerRoot.Position).Magnitude <= 40 then
                triggerCrouch()
            end
        end)
    end

    local function attachCrouchDodgeCharacter(killerCharacter)
        if not killerCharacter or watchedCharacters[killerCharacter] then return end
        watchedCharacters[killerCharacter] = true
        local humanoid = killerCharacter:FindFirstChildOfClass("Humanoid")
            or killerCharacter:WaitForChild("Humanoid", 5)
        if not humanoid then return end
        local animator = humanoid:FindFirstChildOfClass("Animator")
            or humanoid:WaitForChild("Animator", 5)
        if animator then attachCrouchDodgeAnimator(killerCharacter, animator) end
        humanoid.ChildAdded:Connect(function(child)
            if child:IsA("Animator") then attachCrouchDodgeAnimator(killerCharacter, child) end
        end)
    end

    local function watchCrouchDodgePlayer(player)
        if player == LocalPlayer then return end
        local function tryAttach()
            if player.Team and player.Team.Name == "Killer" and player.Character then
                attachCrouchDodgeCharacter(player.Character)
            end
        end
        player.CharacterAdded:Connect(function()
            task.wait(0.2)
            tryAttach()
        end)
        player:GetPropertyChangedSignal("Team"):Connect(tryAttach)
        tryAttach()
    end

    for _, player in ipairs(Players:GetPlayers()) do watchCrouchDodgePlayer(player) end
    setConn("Tian_AutoCrouch_PlayerAdded", Players.PlayerAdded:Connect(watchCrouchDodgePlayer))

    local AntiSlowVaultSection = CreateSection(SurvTab, "ANTI SLOW VAULT", false)
    UI.CreateVipToggle(AntiSlowVaultSection, "Unlimited Vault")
    UI.CreateVipToggle(AntiSlowVaultSection, "Always Fast Vault")
    UI.CreateVipToggle(AntiSlowVaultSection, "Anti Fall Slow")

    local DodgeSection = CreateSection(SurvTab, "AUTO DODGE CROUCH", false)
    CreateToggle(DodgeSection, "Auto Dodge Crouch", false, function(v)
        SV.AutoDodge = v
        TianHubState.AutoCrouch = v
    end)

end, function(e) logQuiet("[TianHub] survivor block error: " .. tostring(e)) end)

-- ============================================================
--  SPEED BOOST (+2% / +3% / +4%) — logika dari TianHub
--  Base WalkSpeed dilacak, jadi tetap benar kalau game mengubah speed
--  (sprint, slow, dll). Hanya satu varian aktif dalam satu waktu.
-- ============================================================
xpcall(function()
    local SpeedSection = CreateSection("Main", "SPEED BOOST", false)
    local SB = { Pct = 0 }
    local lastApplied, trackedBase = nil, nil

    setConn("Tian_SpeedBoost", RunService.Heartbeat:Connect(function()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then
            lastApplied, trackedBase = nil, nil
            return
        end
        if SB.Pct > 0 then
            local cur = hum.WalkSpeed
            if lastApplied == nil or math.abs(cur - lastApplied) > 0.05 then
                trackedBase = cur
            end
            if trackedBase and trackedBase > 0 then
                local boosted = trackedBase * (1 + SB.Pct / 100)
                lastApplied = boosted
                hum.WalkSpeed = boosted
            end
        else
            if lastApplied ~= nil and trackedBase ~= nil then
                if math.abs(hum.WalkSpeed - lastApplied) <= 0.05 then
                    hum.WalkSpeed = trackedBase
                end
            end
            lastApplied, trackedBase = nil, nil
        end
    end))

    local variants = { 2, 3, 4 }
    local function idOf(pct)
        return (("Speed Boost +" .. pct .. "%"):gsub("%s+", "_")):lower()
    end
    for _, pct in ipairs(variants) do
        CreateToggle(SpeedSection, "Speed Boost +" .. pct .. "%", false, function(v)
            if v then
                SB.Pct = pct
                -- matikan varian lain supaya tidak bertumpuk
                for _, other in ipairs(variants) do
                    if other ~= pct then
                        local reg = ToggleRegistry[idOf(other)]
                        if reg and reg.getState() then reg.setState(false, true) end
                    end
                end
            elseif SB.Pct == pct then
                SB.Pct = 0
            end
        end)
    end
end, function(e) logQuiet("[TianHub] speed boost error: " .. tostring(e)) end)

xpcall(function()
    local MoonwalkSection = CreateSection("Main", "MOONWALK", false)

    local MW = { On = false, Spam = 35, Intensity = 30, Float = nil }

    setConn("Tian_Moonwalk", RunService.RenderStepped:Connect(function()
        if not MW.On then return end
        local c = LocalPlayer.Character
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        local cam = workspace.CurrentCamera
        if not hum or not hrp or not cam or hum.Health <= 0 then return end
        local st = c:GetAttribute("State")
        if st == "Downed" or st == "Dead" then return end

        if hum.AutoRotate ~= false then hum.AutoRotate = false end
        local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
        local unit = Vector3.new(look.X, 0, look.Z)
        if unit.Magnitude > 0.001 then unit = unit.Unit end
        local unit2 = Vector3.new(right.X, 0, right.Z)
        if unit2.Magnitude > 0.001 then unit2 = unit2.Unit end
        local sw = math.sin(tick() * MW.Spam)
        local face = CFrame.Angles(0, math.rad(MW.Intensity * sw), 0) * unit
        hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + face)
        hum:Move(-unit * 1.2 + unit2 * (sw * 1.05), false)
    end))

    local function label() return MW.On and "MOONWALK ON" or "MOONWALK OFF" end
    local function setMoonwalk(v)
        MW.On = v
        if not v then
            local c = LocalPlayer.Character
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            if hum then hum.AutoRotate = true end
        end
        if MW.Float then MW.Float.SetText(label()) end
    end
    local function toggleViaRegistry()
        local reg = ToggleRegistry["moonwalk_v1"] or ToggleRegistry["moonwalk"]
        if reg and reg.setState then reg.setState(not MW.On, true)
        else setMoonwalk(not MW.On) end
        if MW.Float then MW.Float.SetText(label()) end
    end
    local function setFloat(on)
        if MW.Float then MW.Float.Destroy(); MW.Float = nil end
        if on then
            MW.Float = TianHubState.MakeFloat("TianMoonwalkButton", label(), UDim2.new(0.85, 0, 0.45, 0), toggleViaRegistry, false, nil, true)
        end
    end

    setConn("Tian_MoonwalkKey", UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.B then toggleViaRegistry() end
    end))

    CreateToggle(MoonwalkSection, "Moonwalk", false, setMoonwalk)
    CreateToggle(MoonwalkSection, "Show Floating Button", false, setFloat)
    CreateSlider(MoonwalkSection, "Spam Speed", 1, 50, 35, "", function(v) MW.Spam = tonumber(v) or 35 end)
    CreateSlider(MoonwalkSection, "Intensity", 1, 60, 30, "", function(v) MW.Intensity = tonumber(v) or 30 end)
end, function(e) logQuiet("[TianHub] moonwalk error: " .. tostring(e)) end)

-- ============================================================
--  EMOTE WHEEL (tampilan roda Tian, daftar + playback emote diport dari TianHub: scan ReplicatedStorage.Emotes)
--  Buka/tutup: tombol ikon di layar atau tombol G. Saat roda terbuka: angka 1-8 pilih emote, M/N ganti halaman.
-- ============================================================
xpcall(function()
    local EmoteSection = CreateSection("Main", "EMOTE WHEEL", false)

    local EMOTE_BTN_IMAGE = "rbxassetid://128855373783913"
    local PER_PAGE = 8
    local GUI_NAME = "TianEmoteWheelGUI"
    local CONN_NAME = "Tian_EmoteWheelInput"

    local EW = { ShowButton = true, Destroy = nil, SetButton = nil }

    local function guiParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        local ok2 = pcall(function()
            local t = Instance.new("Folder"); t.Parent = CoreGui; t:Destroy()
        end)
        if ok2 then return CoreGui end
        return LocalPlayer:WaitForChild("PlayerGui")
    end

    local function destroyWheel()
        local fn = EW.Destroy
        EW.Destroy = nil
        EW.SetButton = nil
        if fn then pcall(fn) end
    end

    local function buildWheel()
        destroyWheel()
        local parent = guiParent()
        pcall(function()
            local old = parent:FindFirstChild(GUI_NAME)
            if old then old:Destroy() end
        end)

        local gui = Instance.new("ScreenGui")
        gui.Name = GUI_NAME
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 20
        gui.Parent = parent

        local function new(class, par, props)
            local o = Instance.new(class)
            for k, v in pairs(props or {}) do o[k] = v end
            o.Parent = par
            return o
        end

        -- ===== tampilan roda =====
        local wheel = new("Frame", gui, {
            Name = "WheelFrame", Size = UDim2.new(0, 300, 0, 300), Position = UDim2.new(0.5, 0, 0.5, 0),
            AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false,
        })
        new("UIAspectRatioConstraint", wheel, { AspectRatio = 1 })

        local ring = new("Frame", wheel, {
            Name = "OuterRing", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(20, 20, 24),
            BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 1,
        })
        new("UICorner", ring, { CornerRadius = UDim.new(1, 0) })
        new("UIStroke", ring, { Color = Color3.fromRGB(100, 100, 120), Thickness = 1.5, Transparency = 0.4 })

        for i = 1, 8 do
            local lc = new("Frame", wheel, {
                Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Rotation = (i - 1) * 45 + 22.5, ZIndex = 2,
            })
            new("Frame", lc, {
                Size = UDim2.new(0, 1.5, 0.29, 0), Position = UDim2.new(0.5, 0, 0, 0), AnchorPoint = Vector2.new(0.5, 0),
                BackgroundColor3 = Color3.fromRGB(120, 120, 140), BackgroundTransparency = 0.6, BorderSizePixel = 0,
            })
        end

        local hole = new("Frame", wheel, {
            Name = "CenterHole", Size = UDim2.new(0.42, 0, 0.42, 0), Position = UDim2.new(0.5, 0, 0.5, 0),
            AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(15, 15, 20),
            BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 3,
        })
        new("UICorner", hole, { CornerRadius = UDim.new(1, 0) })
        new("UIStroke", hole, { Color = Color3.fromRGB(100, 100, 120), Thickness = 1.5, Transparency = 0.4 })

        local pageText = new("TextLabel", hole, {
            Size = UDim2.new(1, 0, 0.3, 0), Position = UDim2.new(0, 0, 0.2, 0), BackgroundTransparency = 1,
            Text = "1 / 1", TextColor3 = Color3.fromRGB(230, 230, 240), Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 4,
        })
        local function navBtn(txt, xScale)
            local b = new("TextButton", hole, {
                Size = UDim2.new(0, 26, 0, 22), Position = UDim2.new(xScale, 0, 0.65, 0), AnchorPoint = Vector2.new(0.5, 0.5),
                BackgroundColor3 = Color3.fromRGB(35, 35, 45), Text = txt, TextColor3 = Color3.new(1, 1, 1),
                Font = Enum.Font.GothamBold, TextSize = 12, ZIndex = 4,
            })
            new("UICorner", b, { CornerRadius = UDim.new(0, 6) })
            return b
        end
        local prevBtn = navBtn("<", 0.25)
        local nextBtn = navBtn(">", 0.75)

        local container = new("Frame", wheel, {
            Name = "WheelContainer", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, ZIndex = 4,
        })

        -- ===== logika emote (diport dari TianHub: scan ReplicatedStorage.Emotes + playback ala game) =====
        local alive = true
        local conns = {}
        local function track(c) conns[#conns + 1] = c; return c end
        local RS = game:GetService("ReplicatedStorage")
        local CollectionService = game:GetService("CollectionService")
        local SoundService = game:GetService("SoundService")

        local EMOTES, ORDER = {}, {}
        local emoteList, shown = {}, {}
        local page = 1
        local active, curTrack
        local playToken = 0

        local function notify(msg) ShowToast("Emote Wheel", msg) end
        local function normId(v)
            if v == nil then return nil end
            if typeof(v) == "number" then return "rbxassetid://" .. v end
            v = tostring(v)
            if v == "" then return nil end
            if tonumber(v) then return "rbxassetid://" .. v end
            return v
        end
        local function idNum(x) return x and tostring(x):match("%d+") end

        -- SCAN: semua emote yang ada di folder Emotes milik game (daftar lengkap, bukan dari internet)
        local function scanEmotes()
            local folder = RS:WaitForChild("Emotes", 15)
            if not folder then return false end
            for _, inst in ipairs(folder:GetDescendants()) do
                local hasAttr = inst:GetAttribute("animationid") ~= nil
                if hasAttr or inst:IsA("Folder") then
                    local id = normId(inst:GetAttribute("animationid"))
                    if id and not EMOTES[inst.Name] then
                        local props = 0
                        for _, ch in ipairs(inst:GetChildren()) do
                            if ch:IsA("Model") then props = props + 1 end
                        end
                        EMOTES[inst.Name] = {
                            id = id, folder = inst, song = normId(inst:GetAttribute("Song")),
                            songStart = inst:GetAttribute("SongStart"), props = props,
                        }
                        ORDER[#ORDER + 1] = inst.Name
                    end
                end
            end
            table.sort(ORDER, function(x, y) return x:lower() < y:lower() end)
            return #ORDER > 0
        end

        -- remote game + emote yang dimiliki (kalau dimiliki, dimainkan lewat server supaya pemain lain ikut lihat)
        local Remotes = RS:FindFirstChild("Remotes")
        local EmoteHandler = Remotes and Remotes:FindFirstChild("EmoteHandler")
        local shopRemotes = Remotes and Remotes:FindFirstChild("Shop")
        local owned, ownedKnown = {}, false
        local function refreshOwned()
            local r = shopRemotes and shopRemotes:FindFirstChild("GetOwnedEmotes")
            if not r then return end
            local ok, res = pcall(function() return r:InvokeServer() end)
            if not ok or typeof(res) ~= "table" then return end
            local set, cnt = {}, 0
            for k, v in pairs(res) do
                local nm
                if typeof(k) == "string" and v then nm = k elseif typeof(v) == "string" then nm = v end
                if nm and not set[nm] then set[nm] = true; cnt = cnt + 1 end
            end
            if cnt > 0 then owned, ownedKnown = set, true end
        end
        task.spawn(refreshOwned)
        do
            local ev = shopRemotes and shopRemotes:FindFirstChild("EmoteEquipped")
            if ev then track(ev.OnClientEvent:Connect(function() task.spawn(refreshOwned) end)) end
        end

        -- karakter
        local function getChar() return LocalPlayer.Character end
        local function getHum() local c = getChar(); return c and c:FindFirstChildOfClass("Humanoid") end
        local function getHRP() local c = getChar(); return c and c:FindFirstChild("HumanoidRootPart") end
        local function getAnimator()
            local h = getHum()
            if not h then return nil end
            return h:FindFirstChildOfClass("Animator") or Instance.new("Animator", h)
        end
        local function isMine(d)
            local par, c = d, getChar()
            while par and par ~= c do
                if par:GetAttribute("EW_local") then return true end
                par = par.Parent
            end
            return false
        end

        local function canEmote()
            local c = getChar()
            if not (c and getHum()) then return false, "karakter belum siap" end
            if c:GetAttribute("IsHooked") then return false, "sedang digantung" end
            local hrp = getHRP()
            if hrp and CollectionService:HasTag(hrp, "doing action") then return false, "sedang melakukan aksi" end
            local ci = c:FindFirstChild("CheckInterractable")
            if ci then
                for _, at in ipairs({ "isDroppingPallet", "isExiting", "isHealing", "isRepairing", "isSliding", "isUnhooking", "isVaulting" }) do
                    if ci:GetAttribute(at) then return false, "aksi: " .. at end
                end
            end
            return true, "ok"
        end

        local function isPlaying(name)
            local animator, e = getAnimator(), EMOTES[name]
            if not (animator and e) then return false end
            local want = idNum(e.id)
            for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                if t.Animation and idNum(t.Animation.AnimationId) == want then return true end
            end
            return false
        end

        local function stopAll(reason, sendServer)
            local a = active
            if curTrack then pcall(function() curTrack:Stop(0.15) end); curTrack = nil end
            if a then
                if a.sound then pcall(function() a.sound:Stop(); a.sound:Destroy() end) end
                for _, pr in ipairs(a.props) do pcall(function() pr:Destroy() end) end
            end
            active = nil
            playToken = playToken + 1
            local needServer = sendServer or (a and a.path == "server") or false
            if needServer and a and EmoteHandler and reason ~= "respawn" then
                pcall(function() EmoteHandler:FireServer("StopEmote") end)
            end
        end

        local function playLocalTrack(name)
            local e, animator = EMOTES[name], getAnimator()
            if not (e and animator) then return end
            if curTrack then pcall(function() curTrack:Stop(0.1) end); curTrack = nil end
            local anim = Instance.new("Animation")
            anim.AnimationId = e.id
            local ok, tr = pcall(function() return animator:LoadAnimation(anim) end)
            if not ok or not tr then notify(name .. ": gagal dimuat"); return end
            tr.Priority = Enum.AnimationPriority.Action4
            tr.Looped = true
            tr:Play(0.15)
            curTrack = tr
            task.delay(1.5, function()
                if not alive or curTrack ~= tr then return end
                if tr.Length <= 0 then notify(name .. ": animasi tidak bisa dimainkan") end
            end)
        end

        -- musik emote (lokal) + prop emote (model di folder emote ditempel ke karakter)
        local function findForeignSound(sid)
            local roots = { getChar(), SoundService, LocalPlayer:FindFirstChild("PlayerGui") }
            for _, r in ipairs(roots) do
                if r then
                    for _, d in ipairs(r:GetDescendants()) do
                        if d:IsA("Sound") and idNum(d.SoundId) == sid and not isMine(d) then return d end
                    end
                end
            end
            return nil
        end

        local function startMusic(a)
            local e = EMOTES[a.name]
            if not e.song then return end
            local hrp = getHRP()
            if not hrp then return end
            local snd = Instance.new("Sound")
            snd.Name = "EW_EmoteSound"
            snd.SoundId = e.song
            snd.Volume = 0.45
            snd.Looped = true
            snd.RollOffMinDistance = 8
            snd.RollOffMaxDistance = 40
            snd.RollOffMode = Enum.RollOffMode.InverseTapered
            snd:SetAttribute("EW_local", true)
            if e.songStart then snd.TimePosition = e.songStart end
            snd.Parent = hrp
            snd:Play()
            a.sound = snd
        end

        local function addProps(a)
            local e = EMOTES[a.name]
            local c = getChar()
            if not c then return end
            for _, m in ipairs(e.folder:GetChildren()) do
                if m:IsA("Model") and m.PrimaryPart then
                    local part0name = m:GetAttribute("Part0")
                    local part0 = part0name and c:FindFirstChild(part0name)
                    if part0 then
                        local cl = m:Clone()
                        cl:SetAttribute("EW_local", true)
                        for _, d in ipairs(cl:GetDescendants()) do
                            if d:IsA("BasePart") then d.CanCollide = false; d.CanTouch = false; d.Massless = true end
                        end
                        cl.Parent = c
                        local mot = Instance.new("Motor6D")
                        mot.Name = "EmoteMotor_" .. m.Name
                        mot.Part0 = part0
                        mot.Part1 = cl.PrimaryPart
                        local pos, ori = m:GetAttribute("position"), m:GetAttribute("orientation")
                        if pos and ori then
                            mot.C0 = CFrame.new(pos) * CFrame.Angles(math.rad(ori.X), math.rad(ori.Y), math.rad(ori.Z))
                        end
                        mot:SetAttribute("EW_local", true)
                        mot.Parent = part0
                        a.props[#a.props + 1] = cl
                        a.props[#a.props + 1] = mot
                    end
                end
            end
        end

        local function startExtras(a, forceAll)
            if a.extrasDone then return end
            a.extrasDone = true
            local e = EMOTES[a.name]
            if forceAll then
                startMusic(a)
                if e.props > 0 then addProps(a) end
                return
            end
            -- jalur server: tambah hanya kalau game sendiri tidak membuatnya
            if e.song then
                local d = findForeignSound(idNum(e.song))
                if not d then startMusic(a) end
            end
            if e.props > 0 then
                local c, have = getChar(), false
                for _, m in ipairs(e.folder:GetChildren()) do
                    if m:IsA("Model") and c then
                        for _, d in ipairs(c:GetDescendants()) do
                            if d.Name == m.Name and d:IsA("Model") and not isMine(d) then have = true; break end
                        end
                    end
                end
                if not have then addProps(a) end
            end
        end

        local function playEmote(name)
            local e = EMOTES[name]
            if not e then return end
            local ok, why = canEmote()
            if not ok then notify("tidak bisa emote: " .. why); return end
            playToken = playToken + 1
            local tok = playToken
            local viaServer = (EmoteHandler ~= nil) and ownedKnown and owned[name] == true
            active = { name = name, path = viaServer and "server" or "lokal", t = os.clock(), props = {}, token = tok }
            local a = active
            if viaServer then
                pcall(function() EmoteHandler:FireServer(name) end)
                task.delay(0.8, function()
                    if not alive or playToken ~= tok then return end
                    if not isPlaying(name) then
                        a.path = "lokal(fallback)"
                        playLocalTrack(name)
                        startExtras(a, true)
                    end
                end)
                task.delay(1.3, function()
                    if alive and playToken == tok then startExtras(a, false) end
                end)
            else
                playLocalTrack(name)
                startExtras(a, true)
            end
        end

        -- hentikan emote saat karakter lari / jongkok / melakukan aksi
        local function bindChar(c)
            if not c then return end
            for _, at in ipairs({ "IsRunning", "Crouching" }) do
                track(c:GetAttributeChangedSignal(at):Connect(function()
                    if active and c:GetAttribute(at) then stopAll("atribut " .. at, true) end
                end))
            end
            local hrp = c:WaitForChild("HumanoidRootPart", 10)
            if hrp then
                track(CollectionService:GetInstanceAddedSignal("doing action"):Connect(function(inst)
                    if active and inst == hrp then stopAll("tag doing action", true) end
                end))
            end
        end
        track(LocalPlayer.CharacterAdded:Connect(function(c)
            if active then stopAll("respawn", false) end
            curTrack = nil
            task.spawn(bindChar, c)
        end))
        if LocalPlayer.Character then task.spawn(bindChar, LocalPlayer.Character) end

        -- ===== roda (tampilan Tian) =====
        local function toggleWheel()
            wheel.Visible = not wheel.Visible
            if wheel.Visible and active then stopAll("buka roda", false) end
        end

        local function choose(data)
            if not data then return end
            playEmote(data.name)
            wheel.Visible = false
        end

        local function renderPage(pg)
            for _, c in ipairs(container:GetChildren()) do
                if c.Name == "EmoteSlice" then c:Destroy() end
            end
            shown = {}
            local total = #emoteList
            if total == 0 then return end
            local pages = math.max(1, math.ceil(total / PER_PAGE))
            page = math.clamp(pg, 1, pages)
            pageText.Text = page .. " / " .. pages
            local startIdx = (page - 1) * PER_PAGE + 1
            local endIdx = math.min(page * PER_PAGE, total)
            for i = 1, endIdx - startIdx + 1 do
                local data = emoteList[startIdx + i - 1]
                shown[i] = data
                local rad = math.rad(i * 45 - 135)
                local b = new("TextButton", container, {
                    Name = "EmoteSlice", Size = UDim2.new(0.28, 0, 0.28, 0),
                    Position = UDim2.new(0.5 + math.cos(rad) * 0.35, 0, 0.5 + math.sin(rad) * 0.35, 0),
                    AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(25, 25, 32),
                    BackgroundTransparency = 1, ZIndex = 5, Text = tostring(data.name or "?") .. "\n" .. tostring(i),
                    TextColor3 = Color3.fromRGB(240, 240, 250), Font = Enum.Font.GothamMedium, TextSize = 10,
                    TextWrapped = true, AutoButtonColor = false,
                })
                new("UICorner", b, { CornerRadius = UDim.new(0.2, 0) })
                b.MouseEnter:Connect(function() b.BackgroundTransparency = 0.6 end)
                b.MouseLeave:Connect(function() b.BackgroundTransparency = 1 end)
                b.Activated:Connect(function() choose(data) end)
            end
        end

        prevBtn.Activated:Connect(function() renderPage(page - 1) end)
        nextBtn.Activated:Connect(function() renderPage(page + 1) end)

        local numberKeys = {
            [Enum.KeyCode.One] = 1, [Enum.KeyCode.KeypadOne] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.KeypadTwo] = 2,
            [Enum.KeyCode.Three] = 3, [Enum.KeyCode.KeypadThree] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.KeypadFour] = 4,
            [Enum.KeyCode.Five] = 5, [Enum.KeyCode.KeypadFive] = 5, [Enum.KeyCode.Six] = 6, [Enum.KeyCode.KeypadSix] = 6,
            [Enum.KeyCode.Seven] = 7, [Enum.KeyCode.KeypadSeven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.KeypadEight] = 8,
        }
        setConn(CONN_NAME, UserInputService.InputBegan:Connect(function(input, gp)
            if gp or not alive then return end
            if input.KeyCode == Enum.KeyCode.G then toggleWheel(); return end
            if not wheel.Visible then return end
            if input.KeyCode == Enum.KeyCode.M then renderPage(page + 1); return end
            if input.KeyCode == Enum.KeyCode.N then renderPage(page - 1); return end
            local slot = numberKeys[input.KeyCode]
            if slot then choose(shown[slot]) end
        end))

        -- tombol ikon di layar
        local btn = new("ImageButton", gui, {
            Name = "EmoteButton", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.784, 0, 0.077, 0),
            Size = UDim2.new(0.0402, 0, 0.08, 0), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.8,
            Image = EMOTE_BTN_IMAGE, ScaleType = Enum.ScaleType.Fit, Visible = EW.ShowButton,
        })
        new("UIAspectRatioConstraint", btn, { AspectRatio = 1 })
        new("UICorner", btn, { CornerRadius = UDim.new(1, 0) })
        new("UIStroke", btn, { Color = Color3.new(1, 1, 1), Thickness = 1.2, Transparency = 0.3 })
        btn.Activated:Connect(toggleWheel)
        EW.SetButton = function(v) btn.Visible = (v == true) end

        EW.Destroy = function()
            alive = false
            disconnect(CONN_NAME)
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            if active then pcall(stopAll, "destroy", true) end
            pcall(function() gui:Destroy() end)
        end

        -- scan daftar emote dari game
        task.spawn(function()
            local okScan, found = pcall(scanEmotes)
            if not alive then return end
            if not okScan or not found then
                notify("Folder Emotes game tidak ketemu")
                return
            end
            for _, nm in ipairs(ORDER) do emoteList[#emoteList + 1] = { name = nm } end
            renderPage(1)
            notify(#emoteList .. " emote ditemukan (tombol G / ikon di layar)")
        end)
    end

    CreateToggle(EmoteSection, "Emote Wheel", false, function(v)
        if v then buildWheel() else destroyWheel() end
    end)
    CreateToggle(EmoteSection, "Show Emote Button", true, function(v)
        EW.ShowButton = (v == true)
        if EW.SetButton then EW.SetButton(EW.ShowButton) end
    end)
end, function(e) logQuiet("[TianHub] emote wheel error: " .. tostring(e)) end)

do
    local FlashSection = CreateSection(SurvTab, "SILENT FLASHLIGHT", false)
    UI.CreateVipToggle(FlashSection, "Enable Silent Flashlight")
    UI.CreateVipToggle(FlashSection, "Show Laser")
end

-- Killer tab intentionally retained as an empty placeholder; all Killer-tab gameplay modules removed.

-- TianHub ESP UI: player/killer controls first, followed by the ordered object ESP panel.
local VisualESP = CreateSection(VisualTab, "PLAYER ESP", false)

xpcall(function()
    local TianHub_ESP = { Player = false, KillerEnabled = false, PlayerName = false, ShowName = true, ShowDistance = true, ShowHealth = true, Radius = 500,
        KillerColor = Color3.fromRGB(255, 0, 0), SurvivorColor = Color3.fromRGB(0, 255, 255),
        KillerOutline = nil, SurvivorOutline = nil,
        KillerName = false, SurvivorName = false, PlayerShowDistance = true,
        KillerOutlineOn = true, SurvivorOutlineOn = true,
        OutlineOnly = false, OutlineAll = false, SurvivorDistance = 500, FillTransparency = 0.7,
        Status = false, ItemIcon = false, KillerWarn = false, HookCount = false }

    local function TianHub_AllESPTargets()
        return Players:GetPlayers()
    end

    local function TianHub_ClearPlayerESP()
        for _, plr in ipairs(TianHub_AllESPTargets(true)) do
            local char = plr.Character
            if char then
                for _, objectName in ipairs({"TianHub_PlayerESP", "TianHub_PlayerTag", "TianHub_ItemESP", "PEH", "KEH", "PE_Text", "KE_Text", "KillerWarn"}) do
                    local object = char:FindFirstChild(objectName)
                    if object then object:Destroy() end
                end
            end
        end
    end

    local TianHub_ImageCache = {}
    local function TianHub_GetItemImage(itemName)
        if TianHub_ImageCache[itemName] ~= nil then return TianHub_ImageCache[itemName] or nil end
        local result = nil
        local items = ReplicatedStorage:FindFirstChild("Items")
        local item = items and (items:FindFirstChild(itemName) or items:FindFirstChild(itemName, true))
        if item then
            local rawImage
            pcall(function()
                if item:IsA("Decal") or item:IsA("Texture") then
                    rawImage = item.Texture
                else
                    rawImage = item.Texture or item.Image
                    if not rawImage or rawImage == "" then
                        local texture = item:FindFirstChildWhichIsA("Decal", true) or item:FindFirstChildWhichIsA("Texture", true)
                        if texture then rawImage = texture.Texture end
                    end
                end
            end)
            if rawImage and rawImage ~= "" then
                local assetId = tostring(rawImage):match("(%d+)")
                result = assetId and string.format("rbxthumb://type=Asset&id=%s&w=420&h=420", assetId) or tostring(rawImage)
            end
        end
        TianHub_ImageCache[itemName] = result or false
        return result
    end

    -- TianHub ESP implementation: modern player labels, survivor status, item icon, killer warning and hook count.
    -- TianHub's existing menu framework and unrelated features remain unchanged.

    -- ===== Billboard ESP gaya Tian (fn43): nama putih, [jarak m] / [progres %] berwarna, status, icon item, garis diagonal =====
    local function TianHub_Billboard(parent, name, arg)
        local lineScale = arg.lineScale or 1
        local gui = parent:FindFirstChild(name)
        if not gui then
            gui = Instance.new("BillboardGui")
            gui.Name = name
            gui.Parent = parent
            gui.AlwaysOnTop = true
            gui.Size = UDim2.new(0, 250, 0, 100)
            gui.StudsOffset = Vector3.new(0, arg.offsetY or 0, 0)

            local wrapper = Instance.new("Frame")
            wrapper.Name = "Wrapper"
            wrapper.AutomaticSize = Enum.AutomaticSize.XY
            wrapper.Size = UDim2.new(0, 0, 0, 0)
            wrapper.Position = UDim2.new(0.5, 25 * lineScale, 0.5, -25 * lineScale)
            wrapper.AnchorPoint = Vector2.new(0, 1)
            wrapper.BackgroundTransparency = 1
            wrapper.ZIndex = 2
            wrapper.Parent = gui
            local list = Instance.new("UIListLayout")
            list.FillDirection = Enum.FillDirection.Vertical
            list.VerticalAlignment = Enum.VerticalAlignment.Bottom
            list.HorizontalAlignment = Enum.HorizontalAlignment.Center
            list.Padding = UDim.new(0, 0)
            list.SortOrder = Enum.SortOrder.LayoutOrder
            list.Parent = wrapper

            local st = Instance.new("TextLabel")
            st.Name = "StatusText"
            st.AutomaticSize = Enum.AutomaticSize.X
            st.Size = UDim2.new(0, 0, 0, 10)
            st.BackgroundTransparency = 1
            st.Font = Enum.Font.GothamBold
            st.TextSize = 10
            st.TextColor3 = Color3.fromRGB(255, 255, 255)
            st.TextXAlignment = Enum.TextXAlignment.Center
            st.TextYAlignment = Enum.TextYAlignment.Bottom
            st.ZIndex = 3
            st.LayoutOrder = 1
            st.Parent = wrapper

            local box = Instance.new("Frame")
            box.Name = "Box"
            box.AutomaticSize = Enum.AutomaticSize.X
            box.Size = UDim2.new(0, 0, 0, 16)
            box.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
            box.BackgroundTransparency = 0
            box.BorderSizePixel = 0
            box.ZIndex = 2
            box.LayoutOrder = 2
            box.Parent = wrapper
            Instance.new("UICorner", box).CornerRadius = UDim.new(0, 3)
            local grad = Instance.new("UIGradient")
            grad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.3),
                NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(0.85, 0.3),
                NumberSequenceKeypoint.new(1, 1),
            })
            grad.Parent = box
            local pad = Instance.new("UIPadding", box)
            pad.PaddingLeft = UDim.new(0, 8)
            pad.PaddingRight = UDim.new(0, 8)
            local row = Instance.new("UIListLayout", box)
            row.FillDirection = Enum.FillDirection.Horizontal
            row.VerticalAlignment = Enum.VerticalAlignment.Center
            row.HorizontalAlignment = Enum.HorizontalAlignment.Center
            row.Padding = UDim.new(0, 4)
            row.SortOrder = Enum.SortOrder.LayoutOrder

            local icon = Instance.new("ImageLabel", box)
            icon.Name = "Icon"
            icon.Size = UDim2.new(0, 12, 0, 12)
            icon.BackgroundTransparency = 1
            icon.ZIndex = 3
            icon.LayoutOrder = 1
            icon.Visible = false
            local txt = Instance.new("TextLabel", box)
            txt.Name = "Text"
            txt.AutomaticSize = Enum.AutomaticSize.X
            txt.Size = UDim2.new(0, 0, 1, 0)
            txt.BackgroundTransparency = 1
            txt.Font = Enum.Font.GothamMedium
            txt.TextSize = 11
            txt.ZIndex = 3
            txt.LayoutOrder = 2
            txt.RichText = true
            txt.TextXAlignment = Enum.TextXAlignment.Center
            txt.TextYAlignment = Enum.TextYAlignment.Center

            local line = Instance.new("Frame")
            line.Name = "Line"
            line.Size = UDim2.new(0, 1, 0, 36 * lineScale)
            line.Position = UDim2.new(0.5, 12 * lineScale, 0.5, -12 * lineScale)
            line.AnchorPoint = Vector2.new(0.5, 0.5)
            line.Rotation = 45
            line.BorderSizePixel = 0
            line.ZIndex = 1
            line.Parent = gui
            local lg = Instance.new("UIGradient")
            lg.Rotation = 90
            lg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
            lg.Parent = line
        end

        if arg.adornee then
            gui.Adornee = arg.adornee
        elseif not gui.Adornee then
            if parent:IsA("Model") then
                gui.Adornee = parent:FindFirstChild("Head") or parent:FindFirstChild("HumanoidRootPart") or parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")
            else
                gui.Adornee = parent
            end
        end

        local wrapper = gui:FindFirstChild("Wrapper")
        if wrapper then wrapper.Position = UDim2.new(0.5, 25 * lineScale, 0.5, -25 * lineScale) end
        local line = gui:FindFirstChild("Line")
        if line then
            line.Size = UDim2.new(0, 1, 0, 36 * lineScale)
            line.Position = UDim2.new(0.5, 12 * lineScale, 0.5, -12 * lineScale)
            line.BackgroundColor3 = arg.color
        end

        local colorHex = string.format("#%02X%02X%02X", math.floor(arg.color.R * 255 + 0.5), math.floor(arg.color.G * 255 + 0.5), math.floor(arg.color.B * 255 + 0.5))
        local hookTxt = (arg.hookCount and arg.hookCount ~= "") and string.format(" <font color='#FF4444'>[%s]</font>", arg.hookCount) or ""
        local nameTxt = (arg.name and arg.name ~= "") and string.format("<font color='#FFFFFF'>%s</font>", arg.name) or ""
        local tail = ""
        if arg.distance then
            tail = string.format("<font color='%s'>[%dm]</font>", colorHex, arg.distance)
        elseif arg.subtext then
            tail = string.format("<font color='%s'>%s</font>", colorHex, arg.subtext)
        end
        local box = wrapper and wrapper:FindFirstChild("Box")
        if box then
            local text = nameTxt .. hookTxt
            if tail ~= "" then text = text .. ((text ~= "") and " " or "") .. tail end
            box.Text.Text = text
            if arg.icon and arg.icon ~= "" then
                box.Icon.Image = arg.icon
                box.Icon.Visible = true
            else
                box.Icon.Visible = false
            end
        end
        local st = wrapper and wrapper:FindFirstChild("StatusText")
        if st then
            if arg.status and arg.status ~= "" then
                st.Text = arg.status
                st.Visible = true
                if arg.status == "Hook" then st.TextColor3 = Color3.fromRGB(255, 50, 50)
                elseif arg.status == "Knock" then st.TextColor3 = Color3.fromRGB(255, 150, 50)
                elseif arg.status == "Injured" then st.TextColor3 = Color3.fromRGB(255, 255, 50) end
            else
                st.Visible = false
            end
        end
        return gui
    end
    _G.TianHub_Billboard = TianHub_Billboard

    -- Status survivor: sama dengan Tian (Hook / Knock / Injured <= 60 HP)
    local function TianHub_ESPStatus(character)
        if not character then return nil end
        if character:GetAttribute("IsHooked") or character:GetAttribute("isHooked") or character:GetAttribute("Hooked") then return "Hook" end
        if character:GetAttribute("Knocked") or character:GetAttribute("isKnocked") then return "Knock" end
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.Health <= 60 and humanoid.Health > 0 then return "Injured" end
        return nil
    end

    local function TianHub_ESPApplyESP(plr, camPos)
        if not plr or plr == LocalPlayer or not plr.Parent then return end
        local char = plr.Character
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
        if not char or not root then return end
        local killer = TianHub_IsKiller(plr)
        local enabled = killer and TianHub_ESP.KillerEnabled or (not killer and (TianHub_ESP.Player or TianHub_ESP.HookCount))
        local tagName = killer and "KE_Text" or "PE_Text"
        local highlightName = killer and "KEH" or "PEH"
        -- Pisahkan ESP survivor & killer: buang sisa tag/highlight role lawan (mis. pemain ganti team)
        -- supaya nama tidak tampil dobel.
        for _, staleName in ipairs(killer and {"PE_Text", "PEH"} or {"KE_Text", "KEH"}) do
            local stale = char:FindFirstChild(staleName)
            if stale then stale:Destroy() end
        end
        local color = killer and TianHub_ESP.KillerColor or TianHub_ESP.SurvivorColor
        local distance = (camPos - root.Position).Magnitude
        local maxDistance = TianHub_ESP.SurvivorDistance
        if not enabled or distance > (tonumber(maxDistance) or 500) then
            for _, name in ipairs({tagName, highlightName}) do
                local old = char:FindFirstChild(name)
                if old then old:Destroy() end
            end
            return
        end

        local highlight = char:FindFirstChild(highlightName)
        if not highlight then
            highlight = Instance.new("Highlight")
            highlight.Name = highlightName
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.Parent = char
        end
        highlight.Adornee = char
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.FillTransparency = TianHub_ESP.OutlineAll and 1 or (_G.TianHubESPTransparency or TianHub_ESP.FillTransparency)
        highlight.OutlineTransparency = 0.2

        distance = math.floor(distance)
        local status = (not killer and TianHub_ESP.Status) and TianHub_ESPStatus(char) or nil
        local hookCountValue = (not killer and TianHub_ESP.HookCount) and (tonumber(plr:GetAttribute("HookCount")) or 0) or nil
        local hookCount = hookCountValue and (hookCountValue == 1 and "I" or hookCountValue == 2 and "II" or hookCountValue >= 3 and "III" or nil) or nil
        local name = (killer and TianHub_ESP.KillerName or (not killer and TianHub_ESP.PlayerName)) and plr.Name or nil
        if killer and name then
            local selected = plr:GetAttribute("SelectedKiller")
            if not selected then
                local selectedValue = plr:FindFirstChild("SelectedKiller")
                if selectedValue then pcall(function() selected = selectedValue.Value end) end
            end
            if selected and tostring(selected) ~= "" then name = tostring(selected) end
        end
        local itemIcon
        if not killer and TianHub_ESP.ItemIcon then
            local item = plr:GetAttribute("EquippedItem")
            if item and item ~= "" then itemIcon = TianHub_GetItemImage(tostring(item)) end
        end
        local showDistance = TianHub_ESP.PlayerShowDistance and distance or nil
        if name or showDistance or hookCount or itemIcon or status then
            TianHub_Billboard(char, tagName, {name=name, distance=showDistance, hookCount=hookCount, status=status, color=color, icon=itemIcon, lineScale = killer and 0.6 or 1})
        else
            local old = char:FindFirstChild(tagName)
            if old then old:Destroy() end
        end
    end

    local function TianHub_ESPKillerWarn()
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not TianHub_ESP.KillerWarn or TianHub_IsKiller(LocalPlayer) then
            local old = root and root:FindFirstChild("KillerWarn")
            if old then old:Destroy() end
            return
        end
        local nearest = math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and TianHub_IsKiller(plr) and plr.Character then
                local killerRoot = plr.Character:FindFirstChild("HumanoidRootPart")
                if killerRoot then nearest = math.min(nearest, (killerRoot.Position - root.Position).Magnitude) end
            end
        end
        local warn = root:FindFirstChild("KillerWarn")
        if nearest <= 80 then
            if not warn then
                warn = Instance.new("BillboardGui")
                warn.Name = "KillerWarn"
                warn.Size = UDim2.fromOffset(30, 30)
                warn.AlwaysOnTop = true
                warn.StudsOffset = Vector3.new(0, 4, 0)
                warn.Parent = root
                local label = Instance.new("TextLabel")
                label.Name = "WarnText"
                label.Size = UDim2.fromScale(1, 1)
                label.BackgroundTransparency = 1
                label.TextScaled = true
                label.TextStrokeTransparency = 0
                label.Font = Enum.Font.GothamBlack
                label.Parent = warn
            end
            local label = warn:FindFirstChild("WarnText")
            if label then
                label.Text = nearest <= 40 and "!!" or "!"
                label.TextColor3 = nearest <= 40 and Color3.fromRGB(255, 0, 0) or Color3.fromRGB(255, 255, 0)
            end
        elseif warn then warn:Destroy() end
    end

    local function TianHub_RefreshPlayerESPConnection()
        if TianHub_ESP.Player or TianHub_ESP.KillerEnabled or TianHub_ESP.KillerWarn or TianHub_ESP.HookCount then
            if not _G.TianHub_PlayerESP_Running then
                _G.TianHub_PlayerESP_Running = true
                local last = 0
                setConn("TianHub_PlayerESP", RunService.Heartbeat:Connect(function()
                    local now = os.clock()
                    if now - last < 1.0 then return end
                    last = now
                    local camera = workspace.CurrentCamera
                    if not camera then return end
                    local pos = camera.CFrame.Position
                    for _, plr in ipairs(TianHub_AllESPTargets()) do pcall(TianHub_ESPApplyESP, plr, pos) end
                    pcall(TianHub_ESPKillerWarn)
                end))
            end
            -- Color-only FOV pass: update existing labels every rendered frame,
            -- independently of the slower 1-second ESP creation/refresh worker.
            if not _G.TianHub_PlayerESP_FOVColorRunning then
                _G.TianHub_PlayerESP_FOVColorRunning = true
                setConn("TianHub_PlayerESP_FOVColor", RunService.RenderStepped:Connect(function()
                    local target = rawget(_G, "TianHub_SilentVeilFOVTarget")
                    for _, plr in ipairs(TianHub_AllESPTargets()) do
                        if plr ~= LocalPlayer then
                            local char = plr.Character
                            if char then
                                local isKillerPlr = TianHub_IsKiller(plr)
                                local tagName = isKillerPlr and "KE_Text" or "PE_Text"
                                local gui = char:FindFirstChild(tagName)
                                local wrapper = gui and gui:FindFirstChild("Wrapper")
                                local box = wrapper and wrapper:FindFirstChild("Box")
                                local nameLabel = box and box:FindFirstChild("Name")
                                local infoLabel = box and box:FindFirstChild("Info")
                                local inside = target == char
                                if nameLabel then
                                    nameLabel.TextColor3 = inside and Color3.fromRGB(255, 48, 48) or Color3.fromRGB(255, 255, 255)
                                end
                                if infoLabel and infoLabel.RichText then
                                    local distanceColor = (inside or isKillerPlr) and "#FF3030" or "#00FF00"
                                    infoLabel.Text = infoLabel.Text:gsub('(<font color=")[^"]+("%>%[%d+s%]</font>)', '%1' .. distanceColor .. '%2')
                                end
                            end
                        end
                    end
                end))
            end
        else
            disconnect("TianHub_PlayerESP")
            disconnect("TianHub_PlayerESP_FOVColor")
            _G.TianHub_PlayerESP_Running = false
            _G.TianHub_PlayerESP_FOVColorRunning = false
            TianHub_ClearPlayerESP()
        end
    end

    CreateToggle(VisualESP, "Player ESP", true, function(state)
        TianHub_ESP.Player = state
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateToggle(VisualESP, "ESP Name", false, function(v) TianHub_ESP.PlayerName = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Distance", false, function(v) TianHub_ESP.PlayerShowDistance = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Status Survivor", false, function(v) TianHub_ESP.Status = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Item Icon", false, function(v) TianHub_ESP.ItemIcon = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Hook Count", false, function(v) TianHub_ESP.HookCount = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Killer Warn", false, function(v)
        TianHub_ESP.KillerWarn = v
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateColorPicker(VisualESP, "Player ESP Color", TianHub_ESP.SurvivorColor, function(c) TianHub_ESP.SurvivorColor = c end)
    CreateSlider(VisualESP, "ESP Max Distance", 25, 600, 500, " studs", function(v) TianHub_ESP.SurvivorDistance = tonumber(v) or 500; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "Killer ESP", true, function(v)
        TianHub_ESP.KillerEnabled = v
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateToggle(VisualESP, "Killer ESP Name", false, function(v) TianHub_ESP.KillerName = v; TianHub_RefreshPlayerESPConnection() end)
    CreateColorPicker(VisualESP, "Killer ESP Color", TianHub_ESP.KillerColor, function(c) TianHub_ESP.KillerColor = c end)
    -- Apply the requested default-on player and killer ESP immediately at execution.
    if ToggleRegistry["player_esp"] then ToggleRegistry["player_esp"].setState(true, true) end
    if ToggleRegistry["killer_esp"] then ToggleRegistry["killer_esp"].setState(true, true) end
    if ToggleRegistry["esp_distance"] then ToggleRegistry["esp_distance"].setState(false, true) end
    CreateToggle(VisualESP, "Mode Outline ESP", false, function(v)
        TianHub_ESP.OutlineAll = v
        _G.TianHubOutlineAll = v == true   -- berlaku juga untuk generator, hook, gate, pallet, window, SCP, trap
        pcall(function() if _G.TianHubApplyOutlineAll then _G.TianHubApplyOutlineAll() end end)
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateButton(VisualESP, "Refresh All Player ESP", function()
        TianHub_ClearPlayerESP()
        for _, p in ipairs(TianHub_AllESPTargets()) do
            if p ~= LocalPlayer and p.Character then pcall(TianHub_ESPApplyESP, p, workspace.CurrentCamera.CFrame.Position) end
        end
    end)

end, function(e) logQuiet("[TianHub] ESP block error: " .. tostring(e)) end)

local TianHubObjectESPSection = CreateSection(VisualTab, "OBJECT ESP", false)
_G.TianHubESPTransparency = 0.7

-- TianHub Dynamic Map ESP: Generator and Hook scanner/renderer.
-- Only Generator and Hook are replaced here; Gate and all other TianHub ESP remain intact.
xpcall(function()
    local GeneratorESP = { Enabled = false }
    local MapObjectESP = {
        Hook = false, Gate = false, ShowProgress = false, Distance = math.huge,
        GeneratorColor = Color3.fromRGB(255, 255, 0),
        HookColor = Color3.fromRGB(255, 105, 180),
        GateColor = Color3.fromRGB(255, 255, 255),
    }

    local generators, hooks, gates = {}, {}, {}
    local objectHighlights = setmetatable({}, { __mode = "k" })
    local generatorLabels = setmetatable({}, { __mode = "k" })
    local scanLast, scanBusy, updateLast = 0, false, 0
    local Bridge
    local SCAN_INTERVAL, UPDATE_INTERVAL = 6, 1.0 -- Lightweight cadence: map scan every 6s; ESP refresh every 1s

    local function valid(obj)
        return obj ~= nil and obj.Parent ~= nil
    end

    local function targetPart(obj)
        if not valid(obj) then return nil end
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") or obj:IsA("Folder") then
            return obj:FindFirstChild("HookPoint", true)
                or (obj:IsA("Model") and obj.PrimaryPart)
                or obj:FindFirstChild("Handle", true)
                or obj:FindFirstChildWhichIsA("BasePart", true)
        end
        return nil
    end

    local function clearHighlight(obj)
        local h = objectHighlights[obj]
        if h then pcall(function() h:Destroy() end) end
        objectHighlights[obj] = nil
        if valid(obj) then
            local old = obj:FindFirstChild("__TianHubObjectOutline")
            if old then pcall(function() old:Destroy() end) end
        end
    end

    -- TianHub highlight behavior, adapted to Outline-only and isolated ownership.
    local function applyOutline(obj, color, fillT, outlineT)
        if not valid(obj) then return end
        local adornee = obj:IsA("Model") and obj or targetPart(obj)
        if not adornee then return end
        local h = objectHighlights[obj]
        if not h or not h.Parent then
            h = Instance.new("Highlight")
            h.Name = "__TianHubObjectOutline"
            h.Adornee = adornee
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.Parent = obj
            objectHighlights[obj] = h
        end
        h.Enabled = true
        h.FillColor = color
        h.OutlineColor = color
        h.FillTransparency = (_G.TianHubOutlineAll or MapObjectESP.ShowOutline) and 1 or (fillT or _G.TianHubESPTransparency or 0.7)
        h.OutlineTransparency = outlineT or 0.2
    end

    local function clearGeneratorLabel(obj)
        local gui = generatorLabels[obj]
        if gui then pcall(function() gui:Destroy() end) end
        generatorLabels[obj] = nil
    end

    local function generatorProgress(model)
        -- Prefer authoritative game attributes/values; otherwise count completed
        -- GeneratorPoint parts without inventing a percentage.
        local candidates = {"RepairProgress", "ProgressRepair", "Progress", "Repair"}
        for _, key in ipairs(candidates) do
            local value = model:GetAttribute(key)
            if typeof(value) == "number" then
                return math.clamp(math.floor(value), 0, 100)
            end
        end
        for _, key in ipairs(candidates) do
            local valueObj = model:FindFirstChild(key, true)
            if valueObj and (valueObj:IsA("NumberValue") or valueObj:IsA("IntValue")) then
                return math.clamp(math.floor(valueObj.Value), 0, 100)
            end
        end
        local points, completed = {}, 0
        for _, child in ipairs(model:GetDescendants()) do
            if child:IsA("BasePart") and child.Name:find("GeneratorPoint", 1, true) then
                points[#points + 1] = child
                local done = child:GetAttribute("Completed") == true
                    or child:GetAttribute("Repaired") == true
                local status = child:FindFirstChild("Completed")
                    or child:FindFirstChild("Repaired")
                if status and status:IsA("BoolValue") and status.Value then done = true end
                if done then completed = completed + 1 end
            end
        end
        if #points > 0 then return math.floor((completed / #points) * 100) end
        return 0
    end

    local function updateGeneratorLabel(model, index, progressColor)
        if not valid(model) then return end
        local part = targetPart(model)
        if not part then return end
        local progress = generatorProgress(model)
        local repairing = tonumber(model:GetAttribute("PlayersRepairingCount")) or 0
        local builder = rawget(_G, "TianHub_Billboard")
        if not builder then return end
        local ok, gui = pcall(builder, model, "__TianHubGeneratorProgress", {
            name = "G " .. index,
            subtext = repairing > 0 and string.format("[%d%%] (%d plyr)", progress, repairing) or string.format("[%d%%]", progress),
            color = progressColor or MapObjectESP.GeneratorColor,
            lineScale = 0.2,
            adornee = part,
        })
        if ok and gui then generatorLabels[model] = gui end
    end

    local function removeMissing(oldList, newList, clearLabel)
        local seen = {}
        for _, obj in ipairs(newList) do seen[obj] = true end
        for _, obj in ipairs(oldList) do
            if not seen[obj] then
                clearHighlight(obj)
                if clearLabel then clearGeneratorLabel(obj) end
            end
        end
    end

    local function scanMapObjects()
        if scanBusy then return end
        scanBusy = true
        task.spawn(function()
            local ok, err = pcall(function()
                local map = workspace:FindFirstChild("Map")
                local root = map or workspace
                local descendants = root:GetDescendants()
                local genList, hookList, gateList = {}, {}, {}
                local seenGen, seenHook, seenGate, characters = {}, {}, {}, {}
                for _, player in ipairs(Players:GetPlayers()) do
                    if player.Character then characters[player.Character] = true end
                end

                -- TianHub object-scanner-style batched scan; refreshes on map changes.
                for i, inst in ipairs(descendants) do
                    if i % 1200 == 0 then task.wait() end
                    local name = inst.Name
                    if name == "Generator" or name == "GeneratorPoint" then
                        -- Match Hook ESP detection: resolve GeneratorPoint parts
                        -- to their owning Generator model, with loose-object fallback.
                        local generatorObject = inst
                        if name == "GeneratorPoint" then
                            local parentModel = inst:FindFirstAncestorWhichIsA("Model")
                            if parentModel and parentModel.Name == "Generator" then
                                generatorObject = parentModel
                            end
                        end

                        local generatorPart = nil
                        if generatorObject:IsA("BasePart") then
                            generatorPart = generatorObject
                        elseif generatorObject:IsA("Model") or generatorObject:IsA("Folder") then
                            generatorPart = generatorObject:FindFirstChild("GeneratorPoint", true)
                                or (generatorObject:IsA("Model") and generatorObject.PrimaryPart)
                                or generatorObject:FindFirstChild("Handle", true)
                                or generatorObject:FindFirstChildWhichIsA("BasePart", true)
                        end

                        if generatorPart and not seenGen[generatorObject] then
                            seenGen[generatorObject] = true
                            genList[#genList + 1] = generatorObject
                        end
                    elseif name == "Hook" or name == "HookPoint" then
                        -- TianHub hook detection, adapted only to
                        -- TianHub's existing hook list and outline renderer.
                        local isCharacterPart = false
                        local ancestor = inst
                        while ancestor and ancestor ~= workspace and ancestor ~= map do
                            if characters[ancestor] then
                                isCharacterPart = true
                                break
                            end
                            ancestor = ancestor.Parent
                        end

                        if not isCharacterPart then
                            local hookPart = nil
                            if inst:IsA("BasePart") then
                                hookPart = inst
                            elseif inst:IsA("Model") or inst:IsA("Folder") then
                                hookPart = inst:FindFirstChild("HookPoint")
                                    or (inst:IsA("Model") and inst.PrimaryPart)
                                    or inst:FindFirstChild("Handle")
                                    or inst:FindFirstChildWhichIsA("BasePart")
                            end

                            if hookPart then
                                -- Prefer the full Hook model for a clean outline; fall back to
                                -- the detected Hook/HookPoint part when the map uses loose parts.
                                local hookObject = inst
                                if inst.Name == "HookPoint" then
                                    local parentModel = inst:FindFirstAncestorWhichIsA("Model")
                                    if parentModel and parentModel.Name == "Hook" then hookObject = parentModel end
                                elseif inst:IsA("BasePart") then
                                    local parentModel = inst:FindFirstAncestorWhichIsA("Model")
                                    if parentModel and parentModel.Name == "Hook" then hookObject = parentModel end
                                end
                                if not seenHook[hookObject] then
                                    seenHook[hookObject] = true
                                    hookList[#hookList + 1] = hookObject
                                end
                            end
                        end
                    end
                    if map then
                        local lower = name:lower()
                        if not (lower:find("spot", 1, true) or lower:find("spawn", 1, true)
                                or lower:find("marker", 1, true) or lower:find("point", 1, true)) then
                            local lever = name == "ExitLever" and inst or inst:FindFirstChild("ExitLever", true)
                            if lever and not seenGate[lever] then
                                seenGate[lever] = true
                                gateList[#gateList + 1] = lever
                            end
                        end
                    end
                end

                removeMissing(generators, genList, true)
                removeMissing(hooks, hookList, false)
                removeMissing(gates, gateList, false)
                generators, hooks, gates = genList, hookList, gateList
                if Bridge then
                    Bridge.Generators, Bridge.Hooks, Bridge.Gates = generators, hooks, gates
                end
            end)
            if not ok then logQuiet("[TianHub] ESP scan: " .. tostring(err)) end
            scanBusy = false
        end)
    end

    local function clearList(list, clearLabel)
        for _, obj in ipairs(list) do
            clearHighlight(obj)
            if clearLabel then clearGeneratorLabel(obj) end
        end
    end

    Bridge = {
        Generator = GeneratorESP, Map = MapObjectESP,
        ClearObject = function(obj) clearHighlight(obj); clearGeneratorLabel(obj) end,
        ClearHookObject = clearHighlight,
        ClearLabel = clearGeneratorLabel,
        Generators = generators, Hooks = hooks, Gates = gates,
    }
    _G.TianHubObjectESPBridge = Bridge

    setConn("TianHub_GeneratorESP", RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if now - updateLast < UPDATE_INTERVAL then return end
        updateLast = now

        local genOn, hookOn, gateOn = GeneratorESP.Enabled, MapObjectESP.Hook, MapObjectESP.Gate
        local progOn = MapObjectESP.ShowProgress == true -- progress label works even when ESP Generator is off
        if not (genOn or progOn or hookOn or gateOn) then
            clearList(generators, true)
            clearList(hooks, false)
            clearList(gates, false)
            return
        end

        if now - scanLast >= SCAN_INTERVAL then
            scanLast = now
            scanMapObjects()
        end

        -- TianHub global ESP pass: every discovered object is rendered,
        -- independent of the local player's position or camera distance.
        local function inRange(obj)
            return valid(obj) and targetPart(obj) ~= nil
        end

        local genIndex = 0
        for _, obj in ipairs(generators) do
            if (genOn or progOn) and valid(obj) and inRange(obj) then
                genIndex = genIndex + 1
                local progress = generatorProgress(obj)
                local genColor = progress >= 100 and Color3.fromRGB(0, 255, 0) or MapObjectESP.GeneratorColor
                if genOn then
                    applyOutline(obj, genColor)
                else
                    clearHighlight(obj)
                end
                if progOn then
                    updateGeneratorLabel(obj, genIndex, genColor)
                else
                    clearGeneratorLabel(obj)
                end
            else
                clearHighlight(obj)
                clearGeneratorLabel(obj)
            end
        end

        for _, obj in ipairs(hooks) do
            if hookOn and valid(obj) and inRange(obj) then
                applyOutline(obj, MapObjectESP.HookColor)
            else
                clearHighlight(obj)
            end
        end

        -- ESP Gate sekarang dirender oleh blok "ESP GATE (Nux)" di bawah; outline gate lama dimatikan.
        for _, obj in ipairs(gates) do clearHighlight(obj) end
    end))

    setConn("TianHub_ESP_MapAdded", workspace.DescendantAdded:Connect(function(inst)
        local n = inst.Name:lower()
        if n == "generator" or n == "generatorpoint" or n == "hook" or n == "hookpoint" or n == "exitlever" then
            scanLast = 0
        end
    end))
    setConn("TianHub_ESP_MapRemoved", workspace.DescendantRemoving:Connect(function(inst)
        if objectHighlights[inst] then clearHighlight(inst) end
        if generatorLabels[inst] then clearGeneratorLabel(inst) end
        scanLast = 0
    end))
end, function(e) logQuiet("[TianHub] object ESP error: " .. tostring(e)) end)

-- ESP GATE (Hypnosis): hanya Highlight pada ExitLever (tanpa nama, tanpa jarak).
-- Dikendalikan toggle "ESP Gate" + "Gate ESP Color" yang sudah ada (Bridge.Map.Gate / GateColor).
xpcall(function()
    local Bridge = _G.TianHubObjectESPBridge
    if not (Bridge and Bridge.Map) then return end

    local CachedLever = {}   -- [ExitLever] = true
    local MutedGameHl = {}   -- [Highlight bawaan game yang kita matikan] = true

    local function cacheLever(obj)
        if obj.Name == "ExitLever" then CachedLever[obj] = true end
    end
    local function clearLever(lever)
        local hl = lever:FindFirstChild("GateHL")
        if hl then hl:Destroy() end
    end
    local function muteGameHighlights(container)
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("Highlight") and c.Name ~= "GateHL" and c.Enabled then
                MutedGameHl[c] = true
                c.Enabled = false
            end
        end
    end
    local function restoreGameHighlights()
        for hl in pairs(MutedGameHl) do
            if hl and hl.Parent then pcall(function() hl.Enabled = true end) end
            MutedGameHl[hl] = nil
        end
    end
    local function ensureHighlight(lever, color)
        local hl = lever:FindFirstChild("GateHL")
        if not hl then
            hl = Instance.new("Highlight")
            hl.Name = "GateHL"
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.FillTransparency = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
            hl.OutlineTransparency = 0.2
            hl.Adornee = lever
            hl.Parent = lever
        end
        hl.FillColor = color
        hl.OutlineColor = color
        hl.Enabled = true
    end

    for _, obj in ipairs(workspace:GetDescendants()) do cacheLever(obj) end
    setConn("TianHub_GateESP_Added", workspace.DescendantAdded:Connect(cacheLever))
    setConn("TianHub_GateESP_Removed", workspace.DescendantRemoving:Connect(function(obj)
        if CachedLever[obj] then
            pcall(clearLever, obj)
            CachedLever[obj] = nil
        end
    end))

    local last, wasOn = 0, false
    setConn("TianHub_GateESP_Loop", RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if now - last < 0.1 then return end
        last = now
        if Bridge.Map.Gate ~= true then
            if wasOn then
                wasOn = false
                for lever in pairs(CachedLever) do pcall(clearLever, lever) end
                restoreGameHighlights()
            end
            return
        end
        wasOn = true
        local color = Bridge.Map.GateColor or Color3.fromRGB(255, 255, 0)
        for lever in pairs(CachedLever) do
            if lever.Parent then
                pcall(function()
                    muteGameHighlights(lever)
                    local mainPart = lever:FindFirstChild("Main")
                    if mainPart then muteGameHighlights(mainPart) end
                    ensureHighlight(lever, color)
                end)
            else
                CachedLever[lever] = nil
            end
        end
    end))
end, function(e) logQuiet("[TianHub] gate esp (hypnosis) error: " .. tostring(e)) end)

-- TianHub Map Object ESP: Pallet, Window and SCP. Generator ESP remains separate.
xpcall(function()
    local OESP = { Pallet = false, Vault = false, Window = false, SCP = false, Distance = math.huge }
    local COLORS = {
        Pallet = Color3.fromRGB(255, 128, 0),  -- oranye (beda dari generator kuning / killer merah)
        Window = Color3.fromRGB(0, 150, 255),  -- Tian
        SCP = Color3.fromRGB(150, 0, 255),
    }
    local ESPObjects, CachedSCP, CachedPallet, WindowObjects = {}, {}, {}, {}
    local ESPAnc = setmetatable({}, { __mode = "k" })
    local Workspace = workspace

    local function espFill() return _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7) end
    local function destroySafe(inst)
        if inst and inst.Parent then pcall(function() inst:Destroy() end) end
    end

    -- ===== ESP PALLET + WINDOW (kode TianHub) =====
    -- Pallet : objek bernama "Pallet" / "Palletwrong" di-cache, Highlight AlwaysOnTop dipasang di objek itu
    --          selama masih dalam Object ESP Radius (dicek tiap 0.75 dtk).
    -- Window : model yang punya "VaultTrigger" -> BoxHandleAdornment di part "Bottom" + Highlight di modelnya.
    local function CacheObject(obj)
        if not obj then return end
        local ln = string.lower(obj.Name)
        if string.find(ln, "scp", 1, true) then CachedSCP[obj] = true end
        if obj.Name == "Pallet" or obj.Name == "Palletwrong" then CachedPallet[obj] = true end
    end

    local function RemoveESP(obj)
        if not obj then return end
        local h = ESPObjects[obj]
        if h then
            destroySafe(h)
            ESPObjects[obj] = nil
        end
    end

    local function CreateESP(obj, color)
        if not obj or not obj.Parent then return end
        local h = ESPObjects[obj]
        if h and h.Parent then
            h.FillColor = color
            h.OutlineColor = color
            h.FillTransparency = espFill()
            return
        end
        local hl = Instance.new("Highlight")
        hl.Name = "__TianHubObjectESP__"
        hl.FillColor = color
        hl.OutlineColor = color
        hl.FillTransparency = espFill()
        hl.OutlineTransparency = 0.2
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = obj
        ESPObjects[obj] = hl
        if not ESPAnc[obj] then   -- satu koneksi per objek (bukan tiap kali ESP dibuat ulang)
            ESPAnc[obj] = obj.AncestryChanged:Connect(function(_, parent)
                if not parent then RemoveESP(obj) end
            end)
        end
    end

    local function GetObjectPosition(obj)
        if not obj then return nil end
        if obj:IsA("BasePart") then return obj.Position end
        if obj:IsA("Model") then
            local ok, pivot = pcall(function() return obj:GetPivot().Position end)
            if ok then return pivot end
            local part = obj:FindFirstChildWhichIsA("BasePart", true)
            return part and part.Position or nil
        end
        local part = obj:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position or nil
    end

    local function RemoveWindowESP(model)
        if not model then return end
        local data = WindowObjects[model]
        if data then
            destroySafe(data.highlight)
            destroySafe(data.box)
            if data.bottomPart and data.bottomPart.Parent then
                pcall(function()
                    local original = data.bottomPart:GetAttribute("ESP_OrigTrans")
                    if original ~= nil then
                        data.bottomPart.Transparency = original
                        data.bottomPart:SetAttribute("ESP_OrigTrans", nil)
                    end
                end)
            end
            WindowObjects[model] = nil
        end
    end

    local function HandleWindowObject(child)
        if not OESP.Vault or not child or child.Name ~= "VaultTrigger" then return end
        local model = child.Parent
        if not model or not model:IsA("Model") or WindowObjects[model] then return end

        local bottomPart = model:FindFirstChild("Bottom")
        if not bottomPart or not bottomPart:IsA("BasePart") then
            bottomPart = nil
            local bestSize = 0
            for _, part in ipairs(model:GetChildren()) do
                if part:IsA("BasePart") and part.Name ~= "VaultTrigger" and part.Name ~= "inviswall" and part.Size.Magnitude > bestSize then
                    bestSize = part.Size.Magnitude
                    bottomPart = part
                end
            end
        end
        if not bottomPart then return end

        if bottomPart:GetAttribute("ESP_OrigTrans") == nil then
            bottomPart:SetAttribute("ESP_OrigTrans", bottomPart.Transparency)
        end
        if bottomPart.Transparency > 0.5 then
            bottomPart.Transparency = 0.5
        end

        local box = Instance.new("BoxHandleAdornment")
        box.Name = "TianWindowBox"
        box.Adornee = bottomPart
        box.Size = bottomPart.Size
        box.Color3 = COLORS.Window
        box.Transparency = 0.7
        box.AlwaysOnTop = true
        box.ZIndex = 5
        box.Parent = bottomPart

        local hl = Instance.new("Highlight")
        hl.Name = "TianWindowHighlight"
        hl.Adornee = model
        hl.FillColor = COLORS.Window
        hl.FillTransparency = espFill()
        hl.OutlineColor = COLORS.Window
        hl.OutlineTransparency = 0.2
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = model

        WindowObjects[model] = { highlight = hl, box = box, bottomPart = bottomPart }
    end

    local windowScanBusy = false
    local function ScanAllWindows()
        if not OESP.Vault or windowScanBusy then return end
        local map = Workspace:FindFirstChild("Map")
        if not map then return end
        windowScanBusy = true
        local n = 0
        for _, obj in ipairs(map:GetDescendants()) do
            if not OESP.Vault then break end
            if obj.Name == "VaultTrigger" then pcall(HandleWindowObject, obj) end
            n = n + 1
            if n % 400 == 0 then task.wait() end   -- jangan bikin frame freeze di map besar
        end
        windowScanBusy = false
    end

    local function UpdateSCPEsp(root)
        if not OESP.SCP then return end
        for obj in pairs(CachedSCP) do
            if obj and obj.Parent then
                local pos = GetObjectPosition(obj)
                if pos and (pos - root.Position).Magnitude <= OESP.Distance then
                    CreateESP(obj, COLORS.SCP)
                else
                    RemoveESP(obj)
                end
            else
                CachedSCP[obj] = nil
                RemoveESP(obj)
            end
        end
    end

    local function UpdatePalletEsp(root)
        if not OESP.Pallet then return end
        for obj in pairs(CachedPallet) do
            if obj and obj.Parent then
                local pos = GetObjectPosition(obj)
                if pos and (pos - root.Position).Magnitude <= OESP.Distance then
                    CreateESP(obj, COLORS.Pallet)
                else
                    RemoveESP(obj)
                end
            else
                CachedPallet[obj] = nil
                RemoveESP(obj)
            end
        end
    end

    local objectCacheReady = false
    local function EnsureObjectCache()
        if objectCacheReady then return end
        objectCacheReady = true
        local descendants = Workspace:GetDescendants()
        for i = 1, #descendants do CacheObject(descendants[i]) end
    end
    Workspace.DescendantAdded:Connect(function(obj)
        if objectCacheReady or OESP.SCP or OESP.Pallet then CacheObject(obj) end
        if obj.Name == "VaultTrigger" and OESP.Vault then
            task.defer(function() HandleWindowObject(obj) end)
        end
    end)
    Workspace.DescendantRemoving:Connect(function(obj)
        CachedSCP[obj] = nil
        CachedPallet[obj] = nil
        RemoveESP(obj)
        if WindowObjects[obj] then RemoveWindowESP(obj) end
    end)

    local elapsed, lastScan = 0, 0
    setConn("TianHub_ObjectESP", RunService.Heartbeat:Connect(function(dt)
        elapsed = elapsed + dt
        if elapsed < 0.75 then return end
        elapsed = 0
        if not (OESP.SCP or OESP.Pallet or OESP.Vault) then return end
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local now = os.clock()
        if OESP.SCP or OESP.Pallet then EnsureObjectCache() end
        if OESP.Vault and (now - lastScan) >= 10 then   -- window baru / map ganti: scan ulang tiap 10 dtk
            lastScan = now
            task.spawn(ScanAllWindows)
        end
        UpdateSCPEsp(root)
        UpdatePalletEsp(root)
    end))

    local ObjectESPSection = TianHubObjectESPSection
    local Bridge = _G.TianHubObjectESPBridge
    CreateToggle(ObjectESPSection, "ESP Generator", false, function(v)
        Bridge.Generator.Enabled = v
        if not v then
            -- Only the outline is removed; the progress label is controlled by "Show Progress Gen".
            for _, obj in ipairs(Bridge.Generators or {}) do Bridge.ClearHookObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "Show Progress Gen", false, function(v)
        Bridge.Map.ShowProgress = v
        if not v then
            -- Existing generator labels are refreshed by the renderer on its next heartbeat.
            for _, obj in ipairs(Bridge.Generators or {}) do Bridge.ClearLabel(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Pallet", false, function(v)
        OESP.Pallet = v
        if v then
            EnsureObjectCache()
        else
            for obj in pairs(CachedPallet) do RemoveESP(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Vault", false, function(v)
        -- Window ESP (kode TianHub).
        OESP.Vault = v
        if v then
            task.spawn(ScanAllWindows)
        else
            for model in pairs(WindowObjects) do RemoveWindowESP(model) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Hook", false, function(v)
        Bridge.Map.Hook = v
        if not v then
            for _, obj in ipairs(Bridge.Hooks or {}) do Bridge.ClearHookObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Gate", false, function(v)
        Bridge.Map.Gate = v
        if not v then
            for _, obj in ipairs(Bridge.Gates or {}) do Bridge.ClearObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP SCP", false, function(v)
        OESP.SCP = v
        if v then EnsureObjectCache() else for obj in pairs(CachedSCP) do RemoveESP(obj) end end
    end)

    -- Bear Trap ESP: independent lightweight scanner, rendered inside the Visual > Object ESP section.
    local BearTrapESP = {
        Enabled = false,
        Color = Color3.fromRGB(180, 120, 255),
        MaxDistance = 500,
        Highlights = setmetatable({}, { __mode = "k" }),
        Generation = 0,
    }

    local function IsBearTrapObject(obj)
        if not obj or not obj.Parent then return false end
        local name = string.lower(obj.Name or "")
        name = name:gsub("[%s_%-]", "")
        return name == "beartrap" or name == "beartrapmodel"
            or name:find("beartrap", 1, true) ~= nil
    end

    local function GetBearTrapAdornee(obj)
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") then
            return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        end
        return obj:FindFirstChildWhichIsA("BasePart", true)
    end

    local function ClearBearTrapESP()
        for obj, highlight in pairs(BearTrapESP.Highlights) do
            if highlight then pcall(function() highlight:Destroy() end) end
            if obj then
                local label = obj:FindFirstChild("__TianHubBearTrapLabel")
                if label then pcall(function() label:Destroy() end) end
            end
            BearTrapESP.Highlights[obj] = nil
        end
    end

    local function ApplyBearTrapESP(obj, root)
        if not IsBearTrapObject(obj) then return end
        local adornee = GetBearTrapAdornee(obj)
        if not adornee or not root then return end
        if (adornee.Position - root.Position).Magnitude > BearTrapESP.MaxDistance then return end
        local h = BearTrapESP.Highlights[obj]
        if not h or not h.Parent then
            h = Instance.new("Highlight")
            h.Name = "TianHub_BearTrap_ESP"
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.FillTransparency = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
            h.OutlineTransparency = 0.2
            h.Parent = obj
            BearTrapESP.Highlights[obj] = h
        end
        h.Adornee = obj
        h.FillColor = BearTrapESP.Color
        h.OutlineColor = BearTrapESP.Color
        h.Enabled = true

        -- Name label removed by request; keep the Bear Trap Highlight ESP only.
        local label = obj:FindFirstChild("__TianHubBearTrapLabel")
        if label then pcall(function() label:Destroy() end) end
    end

    local function StartBearTrapESP()
        BearTrapESP.Generation += 1
        local generation = BearTrapESP.Generation
        task.spawn(function()
            while BearTrapESP.Enabled and generation == BearTrapESP.Generation do
                local char = LocalPlayer.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                if root then
                    for _, obj in ipairs(workspace:GetDescendants()) do
                        if not BearTrapESP.Enabled or generation ~= BearTrapESP.Generation then break end
                        if IsBearTrapObject(obj) then
                            pcall(ApplyBearTrapESP, obj, root)
                        end
                    end
                end
                for obj, h in pairs(BearTrapESP.Highlights) do
                    if not obj or not obj.Parent or not h or not h.Parent then
                        if h then pcall(function() h:Destroy() end) end
                        if obj then
                            local label = obj:FindFirstChild("__TianHubBearTrapLabel")
                            if label then pcall(function() label:Destroy() end) end
                        end
                        BearTrapESP.Highlights[obj] = nil
                    end
                end
                task.wait(2.5)
            end
        end)
    end

    CreateToggle(ObjectESPSection, "ESP Bear Trap", true, function(v)
        BearTrapESP.Enabled = v == true
        if BearTrapESP.Enabled then
            StartBearTrapESP()
        else
            BearTrapESP.Generation += 1
            ClearBearTrapESP()
        end
    end)
    if ToggleRegistry["esp_bear_trap"] then ToggleRegistry["esp_bear_trap"].setState(true, true) end

    -- All object ESP color controls are placed together after the toggles.
    CreateColorPicker(ObjectESPSection, "Generator ESP Color", Bridge.Map.GeneratorColor, function(c)
        Bridge.Map.GeneratorColor = c
    end)
    CreateColorPicker(ObjectESPSection, "Pallet ESP Color", COLORS.Pallet, function(c)
        COLORS.Pallet = c
        for obj in pairs(CachedPallet) do
            local h = ESPObjects[obj]
            if h then h.FillColor = c; h.OutlineColor = c end
        end
    end)
    CreateColorPicker(ObjectESPSection, "Vault ESP Color", COLORS.Window, function(c)
        COLORS.Window = c
        for _, data in pairs(WindowObjects) do
            if data.highlight then data.highlight.FillColor = c; data.highlight.OutlineColor = c end
            if data.box then data.box.Color3 = c end
        end
    end)
    CreateColorPicker(ObjectESPSection, "Hook ESP Color", Bridge.Map.HookColor, function(c) Bridge.Map.HookColor = c end)
    CreateColorPicker(ObjectESPSection, "Gate ESP Color", Bridge.Map.GateColor, function(c) Bridge.Map.GateColor = c end)
    CreateColorPicker(ObjectESPSection, "SCP ESP Color", COLORS.SCP, function(c) COLORS.SCP = c end)
    CreateColorPicker(ObjectESPSection, "Bear Trap ESP Color", Color3.fromRGB(180, 120, 255), function(c)
        BearTrapESP.Color = c
        for _, h in pairs(BearTrapESP.Highlights) do
            if h then h.FillColor = c; h.OutlineColor = c end
        end
    end)
    CreateSlider(ObjectESPSection, "Object ESP Radius", 10, 1000, 500, " studs", function(v) OESP.Distance = tonumber(v) or 500; Bridge.Map.Distance = OESP.Distance end)
    CreateSlider(ObjectESPSection, "ESP Transparency", 0, 10, 7, " / 10", function(v)
        _G.TianHubESPTransparency = math.clamp((tonumber(v) or 7) / 10, 0, 1)
        Bridge.Map.ShowOutline = false
        local fillT = _G.TianHubOutlineAll and 1 or _G.TianHubESPTransparency
        for _, data in pairs(WindowObjects) do
            if data.highlight then data.highlight.FillTransparency = fillT end
        end
        for _, h in pairs(BearTrapESP.Highlights) do
            if h then h.FillTransparency = fillT end
        end
        for _, h in pairs(ESPObjects) do
            if h then h.FillTransparency = fillT end
        end
        -- Apply the same Tian opacity to every active TianHub ESP highlight,
        -- including player, generator, gate, pallet, window, hook and traps.
        local ownedEspNames = {
            PEH = true, KEH = true, GEH = true, PalletEH = true,
            HookEH = true, GateHL = true, SCPEH = true,
            TianWindowHighlight = true, __TianHubObjectOutline = true,
            TianHub_BearTrap_ESP = true,
        }
        for _, descendant in ipairs(workspace:GetDescendants()) do
            if descendant:IsA("Highlight") and ownedEspNames[descendant.Name] then
                descendant.FillTransparency = fillT
            end
        end
        -- Player, generator, hook, and map ESP renderers reuse this shared opacity.
    end)

    -- Mode Outline ESP: terapkan ke SEMUA highlight ESP yang sudah ada (player, killer, generator, hook,
    -- gate, pallet, window, SCP, bear trap). Highlight baru otomatis ikut lewat _G.TianHubOutlineAll.
    _G.TianHubApplyOutlineAll = function()
        task.spawn(function()
            local fillT = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
            local names = {
                PEH = true, KEH = true, GEH = true, PalletEH = true, HookEH = true, GateHL = true,
                SCPEH = true, TianWindowHighlight = true, __TianHubObjectOutline = true,
                TianHub_BearTrap_ESP = true, __TianHubObjectESP__ = true,
            }
            local i = 0
            for _, d in ipairs(workspace:GetDescendants()) do
                i += 1
                if i % 4000 == 0 then task.wait() end
                if d:IsA("Highlight") and names[d.Name] then
                    pcall(function() d.FillTransparency = fillT end)
                end
            end
        end)
    end
end, function(e) logQuiet("[TianHub] object ESP error: " .. tostring(e)) end)

xpcall(function()
    -- TianHub Killer FOV: Line Always, Sensor Range, Always Length.
    -- Kept isolated from the other TianHub systems.
    local KillerFOV = {
        LineEnabled = false,
        SensorEnabled = false,
        AlwaysLength = 50,
        LineObjects = setmetatable({}, { __mode = "k" }),
        SensorObjects = setmetatable({}, { __mode = "k" }),
        Connection = nil,
    }

    local LINE_COLOR = Color3.fromRGB(248, 248, 255)
    local ATTACK_COLOR = Color3.fromRGB(199, 21, 133)
    local ATTACK_ANIMATIONS = {
        [75258958842388] = true,
        [96744338559260] = true,
        [137846825408335] = true,
        [139928639611415] = true,
        [92098503722633] = true,
        [84093948968516] = true,
        [138045669415653] = true,
        [137688077908355] = true,
        [117886494230451] = true,
    }

    local function isKillerCharacter(char)
        local plr = char and Players:GetPlayerFromCharacter(char)
        return plr ~= nil and plr ~= LocalPlayer and TianHub_IsKiller(plr)
    end

    local function getLineColor(char)
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if not animator then return LINE_COLOR end

        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            if track and track.IsPlaying then
                local animationId
                pcall(function()
                    local raw = track.Animation and track.Animation.AnimationId
                    animationId = tonumber(tostring(raw or ""):match("%d+"))
                end)
                if animationId and ATTACK_ANIMATIONS[animationId] then
                    return ATTACK_COLOR
                end
            end
        end
        return LINE_COLOR
    end

    local function destroyLine(char)
        local data = KillerFOV.LineObjects[char]
        if not data then return end
        for _, object in ipairs({
            data.Beam, data.Endpoint, data.EndpointAttachment, data.StartAttachment
        }) do
            if object then pcall(function() object:Destroy() end) end
        end
        KillerFOV.LineObjects[char] = nil
    end

    local function destroySensor(char)
        local parts = KillerFOV.SensorObjects[char]
        if parts then
            for _, part in ipairs(parts) do
                if part then pcall(function() part:Destroy() end) end
            end
        end
        KillerFOV.SensorObjects[char] = nil
    end

    local function cleanupCharacter(char)
        destroyLine(char)
        destroySensor(char)
    end

    local function createLine(char)
        if not char or not char.Parent then return nil end
        local head = char:FindFirstChild("Head")
        if not head then return nil end

        destroyLine(char)

        local endpoint = Instance.new("Part")
        endpoint.Name = "TianHub_KillerFOV_Endpoint"
        endpoint.Anchored = true
        endpoint.CanCollide = false
        endpoint.CanTouch = false
        endpoint.CanQuery = false
        endpoint.CastShadow = false
        endpoint.Shape = Enum.PartType.Ball
        endpoint.Material = Enum.Material.Neon
        endpoint.Color = LINE_COLOR
        endpoint.Transparency = 0.04
        endpoint.Size = Vector3.new(0.26, 0.26, 0.26)
        endpoint.CFrame = CFrame.new(head.Position)
        endpoint.Parent = workspace

        local startAttachment = Instance.new("Attachment")
        startAttachment.Name = "TianHub_KillerFOV_Start"
        startAttachment.Position = Vector3.zero
        startAttachment.Parent = head

        local endpointAttachment = Instance.new("Attachment")
        endpointAttachment.Name = "TianHub_KillerFOV_End"
        endpointAttachment.Position = Vector3.zero
        endpointAttachment.Parent = endpoint

        local beam = Instance.new("Beam")
        beam.Name = "TianHub_KillerFOV_LineAlways"
        beam.Attachment0 = startAttachment
        beam.Attachment1 = endpointAttachment
        beam.FaceCamera = true
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.Segments = 1
        beam.Width0 = 0.12
        beam.Width1 = 0.12
        beam.Transparency = NumberSequence.new(0.45)
        beam.Color = ColorSequence.new(LINE_COLOR)
        beam.Parent = endpoint

        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.IgnoreWater = true
        local ignore = { char }
        if LocalPlayer.Character and LocalPlayer.Character ~= char then
            table.insert(ignore, LocalPlayer.Character)
        end
        rayParams.FilterDescendantsInstances = ignore

        local data = {
            Beam = beam,
            Endpoint = endpoint,
            StartAttachment = startAttachment,
            EndpointAttachment = endpointAttachment,
            RayParams = rayParams,
            LocalCharacter = LocalPlayer.Character,
            LastRaycast = 0,
            LastLength = nil,
            CurrentLength = KillerFOV.AlwaysLength,
            TargetLength = KillerFOV.AlwaysLength,
        }
        KillerFOV.LineObjects[char] = data
        return data
    end

    local function updateLine(char, dt)
        if not char or not char.Parent then
            destroyLine(char)
            return
        end

        local head = char:FindFirstChild("Head")
        local root = char:FindFirstChild("HumanoidRootPart")
        if not head or not root then
            destroyLine(char)
            return
        end

        local data = KillerFOV.LineObjects[char]
        if not data or not data.Endpoint or not data.Endpoint.Parent
                or not data.Beam or not data.Beam.Parent
                or not data.StartAttachment or not data.StartAttachment.Parent
                or not data.EndpointAttachment or not data.EndpointAttachment.Parent then
            data = createLine(char)
            if not data then return end
        end

        local look = root.CFrame.LookVector
        if look.Magnitude <= 0.001 then return end
        look = look.Unit

        local localCharacter = LocalPlayer.Character
        if data.LocalCharacter ~= localCharacter then
            data.LocalCharacter = localCharacter
            local ignore = { char }
            if localCharacter and localCharacter ~= char then
                table.insert(ignore, localCharacter)
            end
            data.RayParams.FilterDescendantsInstances = ignore
            data.LastRaycast = 0
        end

        local length = math.clamp(tonumber(KillerFOV.AlwaysLength) or 50, 10, 100)
        local targetLength = length
        local now = tick()
        if data.LastRaycast == 0 or now - data.LastRaycast >= 0.055
                or not data.LastLength or math.abs(data.LastLength - length) >= 0.05 then
            local hit = workspace:Raycast(head.Position, look * length, data.RayParams)
            if hit then
                targetLength = math.clamp(hit.Distance - data.Endpoint.Size.X * 0.5, 0.12, length)
            end
            data.LastRaycast = now
            data.LastLength = length
            data.TargetLength = targetLength
        else
            targetLength = data.TargetLength or length
        end

        local currentLength = tonumber(data.CurrentLength) or length
        if typeof(dt) == "number" and dt > 0 then
            local alpha = 1 - math.exp(-18 * math.clamp(dt, 0, 0.1))
            currentLength = currentLength + (targetLength - currentLength) * alpha
            if math.abs(targetLength - currentLength) < 0.015 then
                currentLength = targetLength
            end
        else
            currentLength = targetLength
        end
        data.CurrentLength = currentLength
        data.TargetLength = targetLength

        local color = getLineColor(char)
        data.Beam.Color = ColorSequence.new(color)
        data.Endpoint.Color = color
        data.Endpoint.CFrame = CFrame.new(head.Position + look * currentLength)
        data.StartAttachment.Position = Vector3.zero
        data.EndpointAttachment.Position = Vector3.zero
        data.Beam.Enabled = true
    end

    local function createSensorPart()
        local part = Instance.new("Part")
        part.Name = "TianHub_KillerFOV_SensorRange"
        part.Anchored = true
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.CastShadow = false
        part.Material = Enum.Material.Neon
        part.Color = LINE_COLOR
        part.Transparency = 0.02
        part.Size = Vector3.new(0.0825, 0.0825, 0.1)
        part.Parent = workspace
        return part
    end

    local function drawSensorSegment(part, fromPosition, toPosition)
        local delta = toPosition - fromPosition
        local length = delta.Magnitude
        if length <= 0.001 then
            part.Transparency = 1
            return
        end
        part.Transparency = 0.05
        part.Size = Vector3.new(0.0825, 0.0825, length)
        part.CFrame = CFrame.lookAt((fromPosition + toPosition) * 0.5, toPosition)
    end

    local function updateSensor(char)
        if not KillerFOV.SensorEnabled or not char or not char.Parent then
            destroySensor(char)
            return
        end

        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then return end

        local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
        if look.Magnitude <= 0.01 then return end
        look = look.Unit
        local right = Vector3.new(-look.Z, 0, look.X)

        local y = root.Position.Y - 3
        local halfWidth, forwardLength, curveDepth = 7.85, 11.5, 3
        local startPoint = Vector3.new(
            root.Position.X + look.X * 0.8, y,
            root.Position.Z + look.Z * 0.8
        )
        local leftEnd = Vector3.new(
            root.Position.X + look.X * forwardLength - right.X * halfWidth, y,
            root.Position.Z + look.Z * forwardLength - right.Z * halfWidth
        )
        local rightEnd = Vector3.new(
            root.Position.X + look.X * forwardLength + right.X * halfWidth, y,
            root.Position.Z + look.Z * forwardLength + right.Z * halfWidth
        )

        local parts = KillerFOV.SensorObjects[char]
        if not parts or #parts ~= 9 then
            destroySensor(char)
            parts = {}
            for i = 1, 9 do parts[i] = createSensorPart() end
            KillerFOV.SensorObjects[char] = parts
        end

        drawSensorSegment(parts[1], startPoint, leftEnd)
        drawSensorSegment(parts[2], startPoint, rightEnd)

        local curvePoints = {}
        for i = 0, 7 do
            local t = i / 7
            local sideOffset = -halfWidth + 2 * halfWidth * t
            local forwardOffset = math.sin(math.pi * t) * curveDepth
            local point = root.Position + look * (forwardLength + forwardOffset) + right * sideOffset
            curvePoints[i + 1] = Vector3.new(point.X, y, point.Z)
        end
        for i = 1, 7 do
            drawSensorSegment(parts[i + 2], curvePoints[i], curvePoints[i + 1])
        end

        for _, part in ipairs(parts) do
            part.Color = LINE_COLOR
            part.Material = Enum.Material.Neon
            part.Transparency = 0.02
        end
    end

    local function refreshKillerObjects()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                local char = plr.Character
                if TianHub_IsKiller(plr) then
                    if KillerFOV.LineEnabled then updateLine(char) end
                    if KillerFOV.SensorEnabled then updateSensor(char) end
                else
                    cleanupCharacter(char)
                end
            end
        end
        for char in pairs(KillerFOV.LineObjects) do
            if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.LineEnabled then
                destroyLine(char)
            end
        end
        for char in pairs(KillerFOV.SensorObjects) do
            if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.SensorEnabled then
                destroySensor(char)
            end
        end
    end

    local function ensureLoop()
        if KillerFOV.Connection then return end
        KillerFOV.Connection = RunService.RenderStepped:Connect(function(dt)
            if not KillerFOV.LineEnabled and not KillerFOV.SensorEnabled then
                return
            end
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local char = plr.Character
                    if TianHub_IsKiller(plr) then
                        if KillerFOV.LineEnabled then
                            pcall(updateLine, char, dt)
                        else
                            destroyLine(char)
                        end
                        if KillerFOV.SensorEnabled then
                            pcall(updateSensor, char)
                        else
                            destroySensor(char)
                        end
                    else
                        cleanupCharacter(char)
                    end
                end
            end
            for char in pairs(KillerFOV.LineObjects) do
                if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.LineEnabled then
                    destroyLine(char)
                end
            end
            for char in pairs(KillerFOV.SensorObjects) do
                if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.SensorEnabled then
                    destroySensor(char)
                end
            end
        end)
    end

    local function stopLoopIfIdle()
        if not KillerFOV.LineEnabled and not KillerFOV.SensorEnabled then
            if KillerFOV.Connection then
                KillerFOV.Connection:Disconnect()
                KillerFOV.Connection = nil
            end
            for char in pairs(KillerFOV.LineObjects) do destroyLine(char) end
            for char in pairs(KillerFOV.SensorObjects) do destroySensor(char) end
        end
    end

    local function setLineAlways(enabled)
        KillerFOV.LineEnabled = enabled == true
        if KillerFOV.LineEnabled then
            ensureLoop()
            refreshKillerObjects()
        else
            for char in pairs(KillerFOV.LineObjects) do destroyLine(char) end
            stopLoopIfIdle()
        end
    end

    local function setSensorRange(enabled)
        KillerFOV.SensorEnabled = enabled == true
        if KillerFOV.SensorEnabled then
            ensureLoop()
            refreshKillerObjects()
        else
            for char in pairs(KillerFOV.SensorObjects) do destroySensor(char) end
            stopLoopIfIdle()
        end
    end

    local function setAlwaysLength(value)
        KillerFOV.AlwaysLength = math.clamp(tonumber(value) or 50, 10, 100)
        for char, data in pairs(KillerFOV.LineObjects) do
            if data then
                data.LastRaycast = 0
                data.LastLength = nil
                data.TargetLength = KillerFOV.AlwaysLength
            end
            if char and char.Parent and KillerFOV.LineEnabled then
                pcall(updateLine, char)
            end
        end
    end

    setConn("Tian_KillerFOV_PlayerRemoving", Players.PlayerRemoving:Connect(function(plr)
        if plr.Character then cleanupCharacter(plr.Character) end
        disconnect("Tian_KillerFOV_Char_" .. tostring(plr.UserId))
    end))
    setConn("Tian_KillerFOV_PlayerAdded", Players.PlayerAdded:Connect(function(plr)
        if plr ~= LocalPlayer then
            setConn("Tian_KillerFOV_Char_" .. tostring(plr.UserId), plr.CharacterRemoving:Connect(function(char)
                cleanupCharacter(char)
            end))
        end
    end))
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            setConn("Tian_KillerFOV_Char_" .. tostring(plr.UserId), plr.CharacterRemoving:Connect(function(char)
                cleanupCharacter(char)
            end))
        end
    end

    -- Kontrol Killer FOV mengisi section yang sudah dibuat tepat di bawah Auto Parry.
    CreateToggle(KillerFOVSection, "Killer Tracking", false, setLineAlways)
    CreateToggle(KillerFOVSection, "Threat Detection", false, setSensorRange)
    CreateSlider(KillerFOVSection, "Tracking Distance", 10, 100, 50, " studs", setAlwaysLength)
end, function(e) logQuiet("[TianHub] Killer FOV error: " .. tostring(e)) end)


-- Dua modul visual trajectory yang diminta telah dihapus.

xpcall(function()
    -- Camera Stretch: layar tampak melebar (efek stretched resolution) dengan menskalakan sumbu Y kamera.
    local ST = { On = false, Amount = 0.67 }
    pcall(function() RunService:UnbindFromRenderStep("Tian_CameraStretch") end)
    RunService:BindToRenderStep("Tian_CameraStretch", Enum.RenderPriority.Last.Value + 1, function()
        if not ST.On then return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, ST.Amount, 0, 0, 0, 1)
    end)
    local StretchSection = CreateSection(VisualTab, "CAMERA STRETCH", false)
    CreateToggle(StretchSection, "Camera Stretch", false, function(v) ST.On = v end)
    CreateSlider(StretchSection, "Stretch", 40, 100, 67, " %", function(v) ST.Amount = (tonumber(v) or 67) / 100 end)
end, function(e) logQuiet("[TianHub] camera stretch error: " .. tostring(e)) end)

xpcall(function()
    -- Streamer Mode: sembunyikan nama pemain (nama di atas kepala, leaderboard, chat, ESP, dan info akun di hub).
    local StarterGui = game:GetService("StarterGui")
    TianHubState.Streamer = false
    TianHubState.PlrName = function(p)
        if TianHubState.Streamer then return TianHub_IsKiller(p) and "Killer" or "TIANHUB" end
        return (p.DisplayName ~= "" and p.DisplayName) or p.Name
    end

    local SM = { Hum = {}, Conns = {}, Core = {}, HudConns = {}, Gen = 0 }
    local LOGO = UI.logoAsset or "rbxassetid://134541569123256"

    local function escapePat(str) return (string.gsub(str, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

    -- Teks yang memuat nama / display name pemain diganti "TIANHUB"; gambar yang memuat UserId pemain
    -- (foto profil) diganti logo Tian. Berjalan lewat event sehingga langsung ikut saat game memperbaruinya.
    local function hookInst(inst)
        if UI.gui and inst:IsDescendantOf(UI.gui) then return end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
            local function apply()
                if not TianHubState.Streamer then return end
                local text = inst.Text
                if text == "" then return end
                local new = text
                for _, pl in ipairs(Players:GetPlayers()) do
                    for _, nm in ipairs({ pl.Name, pl.DisplayName }) do
                        if #nm >= 3 and string.find(new, nm, 1, true) then
                            if inst:GetAttribute("TianOrigText") == nil then inst:SetAttribute("TianOrigText", text) end
                            new = string.gsub(new, escapePat(nm), "TIANHUB")
                        end
                    end
                end
                if new ~= text then inst.Text = new end
            end
            apply()
            SM.HudConns[#SM.HudConns + 1] = inst:GetPropertyChangedSignal("Text"):Connect(apply)
        elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
            local function apply()
                if not TianHubState.Streamer then return end
                local img = inst.Image
                if img == "" or img == LOGO then return end
                local low = string.lower(img)
                local hit = string.find(low, "headshot", 1, true) or string.find(low, "type=avatar", 1, true)
                if not hit then
                    for _, pl in ipairs(Players:GetPlayers()) do
                        if string.find(img, tostring(pl.UserId), 1, true) then hit = true; break end
                    end
                end
                if hit then
                    if inst:GetAttribute("TianOrigImage") == nil then
                        inst:SetAttribute("TianOrigImage", img)
                    end
                    inst.Image = LOGO
                    inst.ImageRectSize = Vector2.new(0, 0)
                    inst.ImageRectOffset = Vector2.new(0, 0)
                end
            end
            apply()
            SM.HudConns[#SM.HudConns + 1] = inst:GetPropertyChangedSignal("Image"):Connect(apply)
        end
    end

    local function startHud(myGen)
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        SM.HudConns[#SM.HudConns + 1] = pg.DescendantAdded:Connect(function(inst)
            task.defer(function() if TianHubState.Streamer then pcall(hookInst, inst) end end)
        end)
        local list = pg:GetDescendants()
        for i, inst in ipairs(list) do
            if not TianHubState.Streamer or SM.Gen ~= myGen then return end
            pcall(hookInst, inst)
            if i % 200 == 0 then task.wait() end
        end
    end

    local function stopHud()
        for _, c in ipairs(SM.HudConns) do pcall(function() c:Disconnect() end) end
        SM.HudConns = {}
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        for _, inst in ipairs(pg:GetDescendants()) do
            pcall(function()
                local ot = inst:GetAttribute("TianOrigText")
                if ot ~= nil then inst.Text = ot; inst:SetAttribute("TianOrigText", nil) end
                local oi = inst:GetAttribute("TianOrigImage")
                if oi ~= nil then inst.Image = oi; inst:SetAttribute("TianOrigImage", nil) end
            end)
        end
    end

    local CORE = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat }

    local function hideOverhead(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        if SM.Hum[hum] == nil then SM.Hum[hum] = hum.DisplayDistanceType end
        hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
    local function hookPlayer(plr)
        if plr.Character then pcall(hideOverhead, plr.Character) end
        SM.Conns[#SM.Conns + 1] = plr.CharacterAdded:Connect(function(c)
            task.wait(0.3)
            if TianHubState.Streamer then pcall(hideOverhead, c) end
        end)
    end

    local function setOn(v)
        TianHubState.Streamer = v
        SM.Gen = SM.Gen + 1
        if v then
            task.spawn(startHud, SM.Gen)
            for _, t in ipairs(CORE) do
                local ok, cur = pcall(function() return StarterGui:GetCoreGuiEnabled(t) end)
                if ok and SM.Core[t] == nil then SM.Core[t] = cur end
                pcall(function() StarterGui:SetCoreGuiEnabled(t, false) end)
            end
            for _, plr in ipairs(Players:GetPlayers()) do hookPlayer(plr) end
            SM.Conns[#SM.Conns + 1] = Players.PlayerAdded:Connect(hookPlayer)
        else
            for _, c in ipairs(SM.Conns) do pcall(function() c:Disconnect() end) end
            SM.Conns = {}
            for hum, orig in pairs(SM.Hum) do pcall(function() hum.DisplayDistanceType = orig end) end
            SM.Hum = {}
            for t, orig in pairs(SM.Core) do pcall(function() StarterGui:SetCoreGuiEnabled(t, orig) end) end
            SM.Core = {}
            stopHud()
        end
        if UI.setStreamer then pcall(UI.setStreamer, v) end
    end

    local StreamSection = CreateSection(VisualTab, "STREAMER MODE", false)
    CreateToggle(StreamSection, "Streamer Mode", false, function(v) setOn(v) end)
end, function(e) logQuiet("[TianHub] streamer mode error: " .. tostring(e)) end)

-- ===== GRAPHICS (dari Tian: Smooth HDR Graphics) =====
xpcall(function()
    local GraphicsSection = CreateSection(VisualTab, "GRAPHICS", false)
    local WorkspaceSvc = game:GetService("Workspace")
    local saved = nil
    local LIGHT_PROPS = {
        "GlobalShadows", "ClockTime", "Brightness", "ExposureCompensation", "OutdoorAmbient", "Ambient",
        "ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale", "EnvironmentSpecularScale",
        "FogStart", "FogEnd", "FogColor",
    }
    local function clearHDR()
        for _, n in ipairs({ "HDR_Color", "Estetik_Bloom", "Estetik_SunRays", "Estetik_Atmosphere" }) do
            local o = Lighting:FindFirstChild(n)
            if o then pcall(function() o:Destroy() end) end
        end
    end
    local function setSmoothHDR(on)
        if on then
            if not saved then
                saved = { props = {}, effects = {} }
                for _, p in ipairs(LIGHT_PROPS) do saved.props[p] = Lighting[p] end
                for _, child in ipairs(Lighting:GetChildren()) do
                    if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") then
                        table.insert(saved.effects, child:Clone())
                    end
                end
            end
            Lighting.GlobalShadows = true
            Lighting.ClockTime = 12
            Lighting.Brightness = 3.2
            Lighting.ExposureCompensation = 0.1
            Lighting.OutdoorAmbient = Color3.fromRGB(230, 230, 230)
            Lighting.Ambient = Color3.fromRGB(210, 210, 210)
            Lighting.ColorShift_Top = Color3.fromRGB(255, 255, 255)
            Lighting.ColorShift_Bottom = Color3.fromRGB(255, 255, 255)
            Lighting.EnvironmentDiffuseScale = 1
            Lighting.EnvironmentSpecularScale = 1
            Lighting.FogStart = 50
            Lighting.FogEnd = 500
            Lighting.FogColor = Color3.fromRGB(210, 210, 210)

            for _, child in ipairs(Lighting:GetChildren()) do
                if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") then
                    child:Destroy()
                end
            end
            clearHDR()

            local bloom = Instance.new("BloomEffect")
            bloom.Name = "Estetik_Bloom"
            bloom.Intensity = 0.05
            bloom.Size = 24
            bloom.Threshold = 2
            bloom.Parent = Lighting
            local rays = Instance.new("SunRaysEffect")
            rays.Name = "Estetik_SunRays"
            rays.Intensity = 0.04
            rays.Spread = 0.1
            rays.Parent = Lighting
            local atmo = Instance.new("Atmosphere")
            atmo.Name = "Estetik_Atmosphere"
            atmo.Density = 0.45
            atmo.Offset = 0.25
            atmo.Color = Color3.fromRGB(210, 210, 210)
            atmo.Decay = Color3.fromRGB(150, 150, 150)
            atmo.Glare = 0.2
            atmo.Haze = 2.5
            atmo.Parent = Lighting

            for _, d in ipairs(WorkspaceSvc:GetDescendants()) do
                if d:IsA("BasePart") then
                    d.Material = Enum.Material.SmoothPlastic
                    d.Reflectance = 0
                end
            end

            local cc = Instance.new("ColorCorrectionEffect")
            cc.Name = "HDR_Color"
            cc.Saturation = 0.45
            cc.Contrast = 0.15
            cc.Brightness = 0.03
            cc.TintColor = Color3.fromRGB(255, 255, 255)
            cc.Parent = Lighting
        else
            clearHDR()
            if saved then
                for p, v in pairs(saved.props) do pcall(function() Lighting[p] = v end) end
                for _, e in ipairs(saved.effects) do pcall(function() e.Parent = Lighting end) end
                saved = nil
            else
                Lighting.FogEnd = 100000
            end
        end
    end
    CreateToggle(GraphicsSection, "Smooth HDR Graphics", false, function(state)
        pcall(setSmoothHDR, state)
    end)

    -- Unlock FPS (dari Tian)
    local fpsUnlocked = false
    local fpsTarget = "120"
    local function applyFpsCap()
        if not setfpscap then
            ShowToast("Graphics", "Executor kamu tidak mensupport setfpscap!")
            return
        end
        if fpsUnlocked then
            setfpscap(fpsTarget == "Max" and 9999 or (tonumber(fpsTarget) or 120))
        else
            setfpscap(60)
        end
    end
    CreateToggle(GraphicsSection, "Unlock FPS", false, function(state)
        fpsUnlocked = state
        pcall(applyFpsCap)
    end)
    TianHubState.CreateDropdown(GraphicsSection, "Target FPS", { "60", "90", "120", "Max" }, "120", function(v)
        fpsTarget = tostring(type(v) == "table" and v[1] or v)
        if fpsUnlocked then pcall(applyFpsCap) end
    end)
end, function(e) logQuiet("[TianHub] smooth hdr error: " .. tostring(e)) end)

local VisualLighting = CreateSection(VisualTab, "LIGHTING", false)
-- Remove stale post-processing instances left by older TianHub RTX/Graphics builds.
for _, oldEffectName in ipairs({
    "TianHub_RTX_Color", "TianHub_RTX_Bloom", "TianHub_RTX_SunRays", "TianHub_RTX_Atmosphere",
    "TianHub_GraphicsColor", "TianHub_GraphicsBloom", "TianHub_GraphicsSunRays", "TianHub_GraphicsSoftFocus",
}) do
    local oldEffect = Lighting:FindFirstChild(oldEffectName)
    if oldEffect then pcall(function() oldEffect:Destroy() end) end
end
local TianHub_Visual = { Fullbright = false,
    WhiteAmbient = false, AmbientColor = Color3.fromRGB(255, 255, 255), Brightness = 2, Exposure = 0 }
CreateSlider(VisualLighting, "Fullbright Brightness", 0, 10, 2, "", function(value)
    TianHub_Visual.Brightness = math.clamp(tonumber(value) or 2, 0, 10)
end, 1)
local originalLighting = {
    Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
    FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    OutdoorAmbient = Lighting.OutdoorAmbient, Ambient = Lighting.Ambient,
    ExposureCompensation = Lighting.ExposureCompensation,
    ColorShift_Top = Lighting.ColorShift_Top, ColorShift_Bottom = Lighting.ColorShift_Bottom,
    FogColor = Lighting.FogColor,
    EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
}

CreateToggle(VisualLighting, "Fullbright", false, function(state) TianHub_Visual.Fullbright = state end)

-- NO FOG (pola Potato_LowLighting): hanya mengatur Density dan Haze Atmosphere.
do
    local noFogEnabled = false
    local noFogOriginals = setmetatable({}, { __mode = "k" })
    local noFogConnection

    local function noFogSet(instance, property, value)
        local saved = noFogOriginals[instance]
        if not saved then
            saved = {}
            noFogOriginals[instance] = saved
        end
        if saved[property] == nil then
            local ok, original = pcall(function() return instance[property] end)
            if not ok then return end
            saved[property] = original
        end
        pcall(function() instance[property] = value end)
    end

    local function noFogApply(instance)
        if noFogEnabled and instance and instance:IsA("Atmosphere") then
            noFogSet(instance, "Density", 0)
            noFogSet(instance, "Haze", 0)
        end
    end

    local function noFogRestore()
        for instance, properties in pairs(noFogOriginals) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            noFogOriginals[instance] = nil
        end
    end

    local function setNoFog(enabled)
        noFogEnabled = enabled == true
        if noFogConnection then
            noFogConnection:Disconnect()
            noFogConnection = nil
        end
        if not noFogEnabled then
            noFogRestore()
            return
        end
        for _, instance in ipairs(Lighting:GetChildren()) do noFogApply(instance) end
        noFogConnection = Lighting.DescendantAdded:Connect(function(instance)
            if noFogEnabled then task.defer(noFogApply, instance) end
        end)
    end

    CreateToggle(VisualLighting, "No Fog", false, setNoFog)
end


-- POTATO MODE: client-side map optimization with reversible property snapshots.
do
    local potatoEnabled = false
    local potatoOriginals = setmetatable({}, { __mode = "k" })
    local potatoConnections = {}
    local potatoGeneration = 0
    local terrainOriginals = nil

    local function potatoSaveAndSet(instance, property, value)
        local saved = potatoOriginals[instance]
        if not saved then
            saved = {}
            potatoOriginals[instance] = saved
        end
        if saved[property] == nil then
            local ok, original = pcall(function() return instance[property] end)
            if not ok then return end
            saved[property] = original
        end
        pcall(function() instance[property] = value end)
    end

    local function potatoIsCharacterPart(instance)
        local ancestor = instance
        while ancestor and ancestor ~= workspace do
            if ancestor:IsA("Model") and ancestor:FindFirstChildOfClass("Humanoid") then
                return true
            end
            ancestor = ancestor.Parent
        end
        return false
    end

    local function potatoApply(instance)
        if not potatoEnabled or not instance then return end
        if potatoIsCharacterPart(instance) then return end

        -- Reduce expensive map materials, reflections, shadows and texture rendering.
        if instance:IsA("BasePart") then
            potatoSaveAndSet(instance, "Material", Enum.Material.Plastic)
            potatoSaveAndSet(instance, "Reflectance", 0)
            potatoSaveAndSet(instance, "CastShadow", false)
            if instance:IsA("MeshPart") then
                potatoSaveAndSet(instance, "TextureID", "")
            end
        elseif instance:IsA("Decal") or instance:IsA("Texture") then
            potatoSaveAndSet(instance, "Transparency", 1)
        elseif instance:IsA("SpecialMesh") then
            potatoSaveAndSet(instance, "TextureId", "")
        elseif instance:IsA("SurfaceAppearance") then
            potatoSaveAndSet(instance, "ColorMap", "")
            potatoSaveAndSet(instance, "MetalnessMap", "")
            potatoSaveAndSet(instance, "NormalMap", "")
            potatoSaveAndSet(instance, "RoughnessMap", "")
        elseif instance:IsA("ParticleEmitter") or instance:IsA("Trail") or instance:IsA("Beam")
            or instance:IsA("Fire") or instance:IsA("Smoke") or instance:IsA("Sparkles")
            or instance:IsA("Highlight") then
            potatoSaveAndSet(instance, "Enabled", false)
        elseif instance:IsA("PointLight") or instance:IsA("SpotLight") or instance:IsA("SurfaceLight") then
            potatoSaveAndSet(instance, "Shadows", false)
        elseif instance:IsA("PostEffect") then
            potatoSaveAndSet(instance, "Enabled", false)
        elseif instance:IsA("Atmosphere") then
            potatoSaveAndSet(instance, "Density", 0)
            potatoSaveAndSet(instance, "Haze", 0)
            potatoSaveAndSet(instance, "Glare", 0)
        elseif instance:IsA("Clouds") then
            potatoSaveAndSet(instance, "Cover", 0)
            potatoSaveAndSet(instance, "Density", 0)
        end
    end

    local function potatoDisconnectListeners()
        for _, connection in ipairs(potatoConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(potatoConnections)
    end

    local function potatoRestore()
        potatoDisconnectListeners()
        -- Restore even if an instance is temporarily unparented; property writes are protected.
        for instance, properties in pairs(potatoOriginals) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            potatoOriginals[instance] = nil
        end
        if terrainOriginals then
            local terrain = terrainOriginals.Instance
            if terrain then
                pcall(function() terrain.Decoration = terrainOriginals.Decoration end)
                pcall(function() terrain.WaterWaveSize = terrainOriginals.WaterWaveSize end)
                pcall(function() terrain.WaterWaveSpeed = terrainOriginals.WaterWaveSpeed end)
            end
            terrainOriginals = nil
        end
    end

    local function potatoScan(container, generation)
        task.spawn(function()
            local descendants = container:GetDescendants()
            for index, instance in ipairs(descendants) do
                if not potatoEnabled or generation ~= potatoGeneration then return end
                potatoApply(instance)
                -- Spread work over frames to avoid a large one-frame hitch on big maps.
                if index % 220 == 0 then task.wait() end
            end
        end)
    end

    local function setPotatoMode(enabled)
        enabled = enabled == true
        if potatoEnabled == enabled then return end
        potatoEnabled = enabled
        potatoGeneration = potatoGeneration + 1
        local generation = potatoGeneration

        -- Always clear old listeners before starting another pass (including repeated ON).
        potatoDisconnectListeners()
        if not potatoEnabled then
            potatoRestore()
            return
        end

        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            local okDecoration, decoration = pcall(function() return terrain.Decoration end)
            local okWaveSize, waveSize = pcall(function() return terrain.WaterWaveSize end)
            local okWaveSpeed, waveSpeed = pcall(function() return terrain.WaterWaveSpeed end)
            terrainOriginals = {
                Instance = terrain,
                Decoration = okDecoration and decoration or nil,
                WaterWaveSize = okWaveSize and waveSize or nil,
                WaterWaveSpeed = okWaveSpeed and waveSpeed or nil,
            }
            pcall(function() terrain.Decoration = false end)
            pcall(function() terrain.WaterWaveSize = 0 end)
            pcall(function() terrain.WaterWaveSpeed = 0 end)
        end

        -- Watch both world and Lighting so streamed-in/newly-created map content is optimized too.
        table.insert(potatoConnections, workspace.DescendantAdded:Connect(function(instance)
            if potatoEnabled then task.defer(potatoApply, instance) end
        end))
        table.insert(potatoConnections, Lighting.DescendantAdded:Connect(function(instance)
            if potatoEnabled then task.defer(potatoApply, instance) end
        end))

        potatoScan(workspace, generation)
        potatoScan(Lighting, generation)
    end

    CreateToggle(VisualLighting, "Potato Mode", false, setPotatoMode)
end

-- HD MODE: karakter dan map lebih tajam (tidak buram). Ringan: tidak menambah efek post-processing,
-- tidak mengubah Lighting / material / tekstur map, dan tidak men-scan seluruh map.
--  * Detail mesh dan kualitas tekstur diset ke tingkat tertinggi (setting render client, bukan per-part)
--  * Blur dan Depth of Field dimatikan (sumber utama gambar buram, malah menghemat render)
--  * Karakter (semua pemain) memakai RenderFidelity Precise, hanya beberapa part sehingga murah
-- Semua nilai asli disimpan dan dipulihkan saat dimatikan.
do
    local hdEnabled = false
    local hdSaved = setmetatable({}, { __mode = "k" })
    local hdConns = {}
    local hdRenderOriginal = nil

    local function hdSet(instance, property, value)
        local saved = hdSaved[instance]
        if not saved then saved = {}; hdSaved[instance] = saved end
        if saved[property] == nil then
            local ok, original = pcall(function() return instance[property] end)
            if not ok then return end
            saved[property] = original
        end
        pcall(function() instance[property] = value end)
    end

    local function hdApplyEffect(instance)
        if not hdEnabled then return end
        if instance:IsA("BlurEffect") then
            hdSet(instance, "Size", 0)
            table.insert(hdConns, instance:GetPropertyChangedSignal("Size"):Connect(function()
                if hdEnabled and instance.Size ~= 0 then pcall(function() instance.Size = 0 end) end
            end))
        elseif instance:IsA("DepthOfFieldEffect") then
            hdSet(instance, "Enabled", false)
            table.insert(hdConns, instance:GetPropertyChangedSignal("Enabled"):Connect(function()
                if hdEnabled and instance.Enabled then pcall(function() instance.Enabled = false end) end
            end))
        end
    end

    local function hdApplyPart(instance)
        if hdEnabled and instance:IsA("MeshPart") then
            hdSet(instance, "RenderFidelity", Enum.RenderFidelity.Precise)
        end
    end

    local function hdHookCharacter(character)
        if not character then return end
        for _, descendant in ipairs(character:GetDescendants()) do hdApplyPart(descendant) end
        table.insert(hdConns, character.DescendantAdded:Connect(function(descendant)
            if hdEnabled then task.defer(hdApplyPart, descendant) end
        end))
    end

    local function hdHookPlayer(player)
        if player.Character then hdHookCharacter(player.Character) end
        table.insert(hdConns, player.CharacterAdded:Connect(function(character)
            if hdEnabled then task.defer(hdHookCharacter, character) end
        end))
    end

    local function hdRestore()
        for _, connection in ipairs(hdConns) do pcall(function() connection:Disconnect() end) end
        hdConns = {}
        for instance, properties in pairs(hdSaved) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            hdSaved[instance] = nil
        end
        if hdRenderOriginal then
            local ok, rendering = pcall(function() return settings().Rendering end)
            if ok and rendering then
                if hdRenderOriginal.Mesh ~= nil then pcall(function() rendering.MeshPartDetailLevel = hdRenderOriginal.Mesh end) end
                if hdRenderOriginal.Texture ~= nil then pcall(function() rendering.TextureQuality = hdRenderOriginal.Texture end) end
            end
            hdRenderOriginal = nil
        end
    end

    local function setHDMode(enabled)
        enabled = enabled == true
        if hdEnabled == enabled then return end
        hdEnabled = enabled
        if not enabled then
            hdRestore()
            return
        end

        local okRendering, rendering = pcall(function() return settings().Rendering end)
        if okRendering and rendering then
            hdRenderOriginal = {}
            pcall(function() hdRenderOriginal.Mesh = rendering.MeshPartDetailLevel end)
            pcall(function() hdRenderOriginal.Texture = rendering.TextureQuality end)
            pcall(function() rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04 end)
            pcall(function() rendering.TextureQuality = Enum.TextureQuality.High end)
        end

        for _, root in ipairs({ Lighting, workspace.CurrentCamera }) do
            if root then
                for _, instance in ipairs(root:GetDescendants()) do hdApplyEffect(instance) end
                table.insert(hdConns, root.DescendantAdded:Connect(function(instance)
                    if hdEnabled then task.defer(hdApplyEffect, instance) end
                end))
            end
        end

        local playersService = game:GetService("Players")
        for _, player in ipairs(playersService:GetPlayers()) do hdHookPlayer(player) end
        table.insert(hdConns, playersService.PlayerAdded:Connect(hdHookPlayer))
    end

    CreateToggle(VisualLighting, "HD Mode", false, setHDMode)
end

local cleanSkyPrevious = nil
CreateToggle(VisualLighting, "Clean Sky", false, function(state)
    if state then
        cleanSkyPrevious = {
            Fullbright = TianHub_Visual.Fullbright,
        }
        TianHub_Visual.Fullbright = true
    else
        if cleanSkyPrevious then
            TianHub_Visual.Fullbright = cleanSkyPrevious.Fullbright
            cleanSkyPrevious = nil
        else
            TianHub_Visual.Fullbright = false
        end
    end
end)

-- DESTROY KILLER SKIN (kode dari Nux): hilangkan baju / aksesoris / senjata / efek karakter killer (hanya di layar kamu).
-- Paling bawah grup LIGHTING / Fullbright. Mematikan toggle mengembalikan semuanya.
do
    local env = (getgenv and getgenv()) or _G
    if env.TianKillerSkinStop then pcall(env.TianKillerSkinStop) end

    local saved, conns = {}, {}
    local procChars = setmetatable({}, { __mode = "k" })
    local enabled, gen = false, 0

    local function isWeaponModel(ch)
        return ch:IsA("Model") and not ch:FindFirstChildOfClass("Humanoid")
    end

    local function strip(o)
        if saved[o] then return end
        if o:IsA("Accessory") or o:IsA("Tool") or o:IsA("Shirt") or o:IsA("Pants")
                or o:IsA("ShirtGraphic") or o:IsA("CharacterMesh") or o:IsA("SurfaceAppearance") then
            saved[o] = { par = o.Parent }
            o.Parent = nil
        elseif o:IsA("ParticleEmitter") then
            saved[o] = { en = o.Enabled, lt = o.Lifetime }
            o.Enabled = false
            o.Lifetime = NumberRange.new(0)
        elseif o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire") or o:IsA("Smoke")
                or o:IsA("Sparkles") or o:IsA("PointLight") or o:IsA("SpotLight") or o:IsA("SurfaceLight") then
            saved[o] = { en = o.Enabled }
            o.Enabled = false
        elseif o:IsA("Decal") or o:IsA("Texture") then
            saved[o] = { tr = o.Transparency }
            o.Transparency = 1
        elseif o:IsA("BasePart") then
            local rec = { cs = o.CastShadow }
            o.CastShadow = false
            if o:IsA("MeshPart") then
                rec.rf = o.RenderFidelity
                rec.tid = o.TextureID
                pcall(function() o.RenderFidelity = Enum.RenderFidelity.Performance end)
                pcall(function() o.TextureID = "" end)
            end
            saved[o] = rec
        end
    end

    local function stripChild(char, ch)
        if isWeaponModel(ch) and not saved[ch] then
            saved[ch] = { par = char }
            ch.Parent = nil
        end
    end

    local function processChar(char)
        if not enabled or procChars[char] then return end
        procChars[char] = true
        local my = gen
        task.spawn(function()
            for _, ch in ipairs(char:GetChildren()) do pcall(stripChild, char, ch) end
            local n = 0
            for _, d in ipairs(char:GetDescendants()) do
                if my ~= gen or not enabled then return end
                pcall(strip, d)
                n = n + 1
                if n % 150 == 0 then task.wait() end
            end
        end)
        conns[#conns + 1] = char.DescendantAdded:Connect(function(d)
            if enabled and my == gen then task.defer(function() pcall(strip, d) end) end
        end)
        conns[#conns + 1] = char.ChildAdded:Connect(function(ch)
            if enabled and my == gen then task.defer(function() pcall(stripChild, char, ch) end) end
        end)
    end

    local function restoreAll()
        for o, v in pairs(saved) do
            pcall(function()
                if v.par ~= nil then
                    if v.par.Parent then o.Parent = v.par end
                else
                    if v.en ~= nil then o.Enabled = v.en end
                    if v.lt ~= nil then o.Lifetime = v.lt end
                    if v.tr ~= nil then o.Transparency = v.tr end
                    if v.cs ~= nil then o.CastShadow = v.cs end
                    if v.rf ~= nil then o.RenderFidelity = v.rf end
                    if v.tid ~= nil then o.TextureID = v.tid end
                end
            end)
        end
        saved = {}
    end

    local function stop()
        enabled = false
        gen = gen + 1
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        restoreAll()
        procChars = setmetatable({}, { __mode = "k" })
    end

    local function start()
        stop()
        enabled = true
        local my = gen
        task.spawn(function()
            while enabled and my == gen do
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer and p.Character and TianHub_IsKiller(p) then
                        processChar(p.Character)
                    end
                end
                for o, v in pairs(saved) do
                    local gone
                    if v.par ~= nil then gone = not v.par:IsDescendantOf(workspace)
                    else gone = not o:IsDescendantOf(workspace) end
                    if gone then saved[o] = nil end
                end
                task.wait(0.5)
            end
        end)
    end

    env.TianKillerSkinStop = stop

    CreateToggle(VisualLighting, "Destroy Killer Skin", false, function(v)
        if v then start() else stop() end
    end)
end


do
    local G = (getgenv and getgenv()) or _G

    -- Matikan sisa Always Clear Cache dari eksekusi versi lama.
    pcall(function() disconnect("TianHub_ClearCacheLoop") end)
    if type(G.TianCacheCleaner) == "table" then
        G.TianCacheCleaner.On = false
        if G.TianCacheCleaner.CharConn then
            pcall(function() G.TianCacheCleaner.CharConn:Disconnect() end)
            G.TianCacheCleaner.CharConn = nil
        end
    end
end

do
    local TianHub_VisOrig = setmetatable({}, { __mode = "k" })
    local TianHub_VisSig = ""
    local function TianHub_VisSaveEffect(v)
        if TianHub_VisOrig[v] then return end
        local o = {}
        if v:IsA("Atmosphere") then
            o = { Density = v.Density, Offset = v.Offset, Glare = v.Glare, Haze = v.Haze }
        elseif v:IsA("BlurEffect") then
            o = { Size = v.Size, Enabled = v.Enabled }
        elseif v:IsA("ColorCorrectionEffect") or v:IsA("SunRaysEffect") or v:IsA("BloomEffect")
                or v:IsA("DepthOfFieldEffect") then
            o = { Enabled = v.Enabled }
        elseif v:IsA("Clouds") then
            o = { Cover = v.Cover, Density = v.Density, Color = v.Color }
        end
        TianHub_VisOrig[v] = o
    end
    local fbSaved = nil
    local function TianHub_VisRestore()
        for k, v in pairs(fbSaved or originalLighting) do pcall(function() Lighting[k] = v end) end
        fbSaved = nil
        for obj, o in pairs(TianHub_VisOrig) do
            if obj.Parent then
                pcall(function() for k, v in pairs(o) do obj[k] = v end end)
            end
        end
    end
    local visScan = 0

    setConn("TianHub_VisualLoop", RunService.Heartbeat:Connect(function()
        local active = TianHub_Visual.Fullbright
        local sig = TianHub_Visual.Fullbright and "F" or "-"
        if sig ~= TianHub_VisSig then
            TianHub_VisSig = sig
            if active then
                -- Simpan kondisi Lighting MAP YANG SEDANG AKTIF (bukan map lobby saat script dimuat)
                fbSaved = {}
                for k in pairs(originalLighting) do
                    pcall(function() fbSaved[k] = Lighting[k] end)
                end
                visScan = 0
            else
                TianHub_VisRestore()
            end
        end
        if not active then return end

        -- Dipaksa tiap frame supaya script map tidak bisa menggelapkan lagi.
        Lighting.Brightness = math.clamp(tonumber(TianHub_Visual.Brightness) or 2, 0, 10)
        Lighting.ClockTime = 14
        Lighting.GlobalShadows = false
        Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
        Lighting.Ambient = Color3.new(1, 1, 1)
        Lighting.ColorShift_Top = Color3.new(0, 0, 0)
        Lighting.ColorShift_Bottom = Color3.new(0, 0, 0)
        Lighting.ExposureCompensation = 0
        Lighting.FogStart = 1e8
        Lighting.FogEnd = 1e9
        pcall(function()
            Lighting.EnvironmentDiffuseScale = 1
            Lighting.EnvironmentSpecularScale = 1
        end)
        -- Pemindaian efek cukup 4x per detik (hemat FPS).
        local nowV = os.clock()
        if nowV - visScan < 0.25 then return end
        visScan = nowV

        local fxList = Lighting:GetChildren()
        local cam = workspace.CurrentCamera
        if cam then
            for _, c in ipairs(cam:GetChildren()) do fxList[#fxList + 1] = c end
        end
        for _, v in ipairs(fxList) do
            if v:IsA("Atmosphere") or v:IsA("BlurEffect") or v:IsA("ColorCorrectionEffect")
                    or v:IsA("SunRaysEffect") or v:IsA("BloomEffect") or v:IsA("DepthOfFieldEffect") then
                TianHub_VisSaveEffect(v)
                if TianHub_Visual.Fullbright then
                    if v:IsA("Atmosphere") then
                        if not TianHub_Visual.CustomAtmo then
                            v.Density = 0; v.Offset = 0; v.Glare = 0; v.Haze = 0
                        end
                    elseif v:IsA("BlurEffect") then v.Size = 0
                    elseif v:IsA("ColorCorrectionEffect") or v:IsA("SunRaysEffect")
                            or v:IsA("DepthOfFieldEffect") then v.Enabled = false end
                end
            end
        end

        -- Clouds live under Workspace.Terrain, not Lighting.
        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            for _, cloud in ipairs(terrain:GetChildren()) do
                if cloud:IsA("Clouds") then
                    TianHub_VisSaveEffect(cloud)
                    if TianHub_Visual.Fullbright then
                        cloud.Cover = 0
                        cloud.Density = 0
                    end
                end
            end
        end
    end))
end


xpcall(function()
    local function guiParent()
        local parent = CoreGui
        if gethui then
            local ok, hui = pcall(gethui)
            if ok and hui then parent = hui end
        end
        return parent
    end

    for _, name in ipairs({ "TianMapPredict", "TianNextKiller", "TianKillerPerks", "MapPredictUI", "NextKillerIndicator" }) do
        local old = guiParent():FindFirstChild(name)
        if old then pcall(function() old:Destroy() end) end
    end

    -- Tian Next Map Prediction: detect map from Workspace.Map and show draggable status GUI.
    local Workspace = game:GetService("Workspace")
    local MapState = {
        Gui = nil,
        Thread = nil,
        Enabled = false,
        InputConnections = {},
    }

    local function detectTianMapName(map)
        if not map then return nil end
        if map:FindFirstChild("random shakes") or map:FindFirstChild("SCP-173 Room") or map:FindFirstChild("SCP-205 Room") then
            return "Site 68"
        elseif map:FindFirstChild("HooksMeat") then
            return "BLOODBATH! Club"
        elseif map:FindFirstChild("Gate") and map.Gate:FindFirstChild("vfx") then
            return "Firelink Shrine"
        elseif map:FindFirstChild("Bldg_Addon_RooftopUnit_A") or map:FindFirstChild("Rooftop") then
            return "Mercy Hospital Rooftop"
        elseif map:FindFirstChild("White Armored Car") then
            return "Mount Massive Asylum"
        elseif map:FindFirstChild("Dumbster") then
            return "The Bay Harbor"
        elseif map:FindFirstChild("water pump") then
            return "Valdelobos Village"
        elseif map:FindFirstChild("LargeBoulder01") then
            return "Woodview Cabin"
        end
        return nil
    end

    local function clearMapPredict()
        if MapState.Thread then
            pcall(function() task.cancel(MapState.Thread) end)
            MapState.Thread = nil
        end
        for _, connection in ipairs(MapState.InputConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(MapState.InputConnections)
        if MapState.Gui then
            pcall(function() MapState.Gui:Destroy() end)
            MapState.Gui = nil
        end
    end

    local function stopMapPredict()
        MapState.Enabled = false
        clearMapPredict()
    end

    local function buildTianMapGui()
        if MapState.Gui then pcall(function() MapState.Gui:Destroy() end) end

        local parent = guiParent()
        if not parent then return nil end

        local gui = Instance.new("ScreenGui")
        gui.Name = "TianMapPredict"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 50
        gui.Parent = parent

        local frame = Instance.new("Frame")
        frame.Name = "MainFrame"
        frame.AnchorPoint = Vector2.new(0.5, 0)
        frame.Size = UDim2.new(0, 170, 0, 42)
        frame.Position = UDim2.new(0.5, -89, 0, 110)
        frame.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
        frame.BackgroundTransparency = 0.2
        frame.BorderSizePixel = 0
        frame.Active = true
        frame.Parent = gui
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)

        local stroke = Instance.new("UIStroke", frame)
        stroke.Color = Color3.fromRGB(115, 155, 220)
        stroke.Thickness = 1
        stroke.Transparency = 0.35

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -10, 0, 11)
        title.Position = UDim2.new(0, 5, 0, 3)
        title.BackgroundTransparency = 1
        title.Text = "NEXT MAP"
        title.TextColor3 = Color3.fromRGB(175, 195, 225)
        title.Font = Enum.Font.GothamMedium
        title.TextSize = 9
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Parent = frame

        local mapName = Instance.new("TextLabel")
        mapName.Name = "MapName"
        mapName.Size = UDim2.new(1, -10, 0, 14)
        mapName.Position = UDim2.new(0, 5, 0, 14)
        mapName.BackgroundTransparency = 1
        mapName.Text = "Scanning..."
        mapName.TextColor3 = Color3.fromRGB(255, 255, 255)
        mapName.Font = Enum.Font.GothamBold
        mapName.TextSize = 11
        mapName.TextXAlignment = Enum.TextXAlignment.Left
        mapName.TextTruncate = Enum.TextTruncate.AtEnd
        mapName.Parent = frame

        local status = Instance.new("TextLabel")
        status.Name = "StatusLabel"
        status.Size = UDim2.new(1, -10, 0, 10)
        status.Position = UDim2.new(0, 5, 0, 29)
        status.BackgroundTransparency = 1
        status.Text = "Waiting"
        status.TextColor3 = Color3.fromRGB(155, 155, 165)
        status.Font = Enum.Font.Gotham
        status.TextSize = 8
        status.TextXAlignment = Enum.TextXAlignment.Left
        status.Parent = frame

        local dragging, dragStart, startPos = false, nil, nil
        table.insert(MapState.InputConnections, frame.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = frame.Position
            end
        end))
        table.insert(MapState.InputConnections, UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end))
        table.insert(MapState.InputConnections, UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end))

        MapState.Gui = gui
        return gui
    end

    local function startMapPredict()
        if MapState.Enabled then return end
        MapState.Enabled = true
        local gui = buildTianMapGui()
        if not gui then
            MapState.Enabled = false
            logQuiet("[TianHub] Gagal membuat GUI Next Map Prediction")
            return
        end

        MapState.Thread = task.spawn(function()
            local lastDetected, lastExisted = nil, false
            while MapState.Enabled and MapState.Gui == gui do
                local map = Workspace:FindFirstChild("Map")
                local mapExists = map ~= nil
                local detected = mapExists and detectTianMapName(map) or nil
                local frame = gui:FindFirstChild("MainFrame")
                local nameLabel = frame and frame:FindFirstChild("MapName")
                local statusLabel = frame and frame:FindFirstChild("StatusLabel")

                if nameLabel and statusLabel then
                    if lastExisted and not mapExists then
                        nameLabel.Text = lastDetected or "Unknown"
                        statusLabel.Text = "Status: Loading next map..."
                        statusLabel.TextColor3 = Color3.fromRGB(255, 200, 50)
                    elseif mapExists then
                        lastDetected = detected or "Unknown"
                        nameLabel.Text = detected or "Unknown"
                        statusLabel.Text = "Status: In-Game"
                        statusLabel.TextColor3 = Color3.fromRGB(120, 255, 120)
                    else
                        nameLabel.Text = "Waiting..."
                        statusLabel.Text = "Status: Lobby"
                        statusLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
                    end
                end

                lastExisted = mapExists
                task.wait(0.5)
            end
        end)
    end

    local function setMapPredictEnabled(value)
        if value then
            startMapPredict()
        else
            stopMapPredict()
        end
    end

    -- Tian Next Killer Display: prefer eligible players, then highest KillerChance.
    local KillerNextState = { Gui = nil, Thread = nil, Enabled = false, InputConnections = {} }

    local function stopNextKiller()
        KillerNextState.Enabled = false
        if KillerNextState.Thread then
            pcall(function() task.cancel(KillerNextState.Thread) end)
            KillerNextState.Thread = nil
        end
        for _, connection in ipairs(KillerNextState.InputConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(KillerNextState.InputConnections)
        if KillerNextState.Gui then
            pcall(function() KillerNextState.Gui:Destroy() end)
            KillerNextState.Gui = nil
        end
    end

    local function startNextKiller()
        if KillerNextState.Enabled then return end
        KillerNextState.Enabled = true

        local screen = Instance.new("ScreenGui")
        screen.Name = "TianNextKiller"
        screen.ResetOnSpawn = false
        screen.IgnoreGuiInset = true
        screen.DisplayOrder = 50
        screen.Enabled = false
        screen.Parent = guiParent()
        KillerNextState.Gui = screen

        -- Tampilan Tian (pill gradient 1 baris), warna disesuaikan UI Tian (hitam + putih)
        local card = Instance.new("Frame")
        card.Name = "NextKillerBox"
        card.AnchorPoint = Vector2.new(0.5, 0)
        card.Position = UDim2.new(0.5, 0, 0, 50)
        card.Size = UDim2.new(0, 0, 0, 20)
        card.AutomaticSize = Enum.AutomaticSize.X
        card.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
        card.BackgroundTransparency = 0.2
        card.BorderSizePixel = 0
        card.Active = true
        card.Parent = screen
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
        local cardPad = Instance.new("UIPadding", card)
        cardPad.PaddingLeft = UDim.new(0, 16); cardPad.PaddingRight = UDim.new(0, 16)

        local grad = Instance.new("UIGradient")
        grad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.2, 0.3),
            NumberSequenceKeypoint.new(0.8, 0.3),
            NumberSequenceKeypoint.new(1, 1),
        })
        grad.Parent = card

        local label = Instance.new("TextLabel")
        label.Name = "NextKillerDisplay"
        label.BackgroundTransparency = 1
        label.Size = UDim2.new(0, 0, 1, 0)
        label.AutomaticSize = Enum.AutomaticSize.X
        label.Font = Enum.Font.GothamMedium
        label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(245, 243, 255)
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.RichText = false
        label.Text = "Next Killer: ..."
        label.Parent = card

        local dragging, dragStart, startPos = false, nil, nil
        table.insert(KillerNextState.InputConnections, card.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = card.Position
            end
        end))
        table.insert(KillerNextState.InputConnections, UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end))
        table.insert(KillerNextState.InputConnections, UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end))

        KillerNextState.Thread = task.spawn(function()
            while KillerNextState.Enabled and KillerNextState.Gui == screen do
                local isSpectator = LocalPlayer.Team and LocalPlayer.Team.Name == "Spectator"
                screen.Enabled = isSpectator and true or false

                if isSpectator then
                    local bestChance = -1
                    local nextPlayer = nil

                    for _, player in ipairs(Players:GetPlayers()) do
                        local allowKiller = player:GetAttribute("AllowKiller")
                        local killerChance = player:GetAttribute("KillerChance")

                        if allowKiller == true and type(killerChance) == "number"
                                and killerChance > bestChance then
                            bestChance = killerChance
                            nextPlayer = player
                        end
                    end

                    if not nextPlayer then
                        bestChance = -1
                        for _, player in ipairs(Players:GetPlayers()) do
                            local killerChance = player:GetAttribute("KillerChance")
                            if type(killerChance) == "number" and killerChance > bestChance then
                                bestChance = killerChance
                                nextPlayer = player
                            end
                        end
                    end

                    if nextPlayer then
                        local selectedKiller = nextPlayer:FindFirstChild("SelectedKiller")
                        local killerName = selectedKiller and selectedKiller.Value
                            or nextPlayer:GetAttribute("SelectedKiller")
                            or "Unknown"
                        label.Text = string.format(
                            "Killer: %s (%s)",
                            nextPlayer.Name,
                            tostring(killerName)
                        )
                    else
                        label.Text = "Killer: Tidak ada data"
                    end
                end

                task.wait(1)
            end
        end)
    end

    local SpectatorState = { Enabled = false, Gui = nil, Label = nil, Thread = nil }

    local function createSpectatorCounter()
        if SpectatorState.Gui then
            SpectatorState.Gui:Destroy()
            SpectatorState.Gui = nil
        end

        local screen = Instance.new("ScreenGui")
        screen.Name = "SpectatorCounter"
        screen.ResetOnSpawn = false
        screen.Parent = LocalPlayer:WaitForChild("PlayerGui")
        SpectatorState.Gui = screen

        local frame = Instance.new("Frame")
        frame.Name = "MainBox"
        frame.AnchorPoint = Vector2.new(0.5, 0)
        frame.Position = UDim2.new(0.5, 0, 0, 8)
        frame.Size = UDim2.new(0, 68, 0, 22)
        frame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
        frame.BackgroundTransparency = 0.25
        frame.BorderSizePixel = 0
        frame.Parent = screen
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

        local gradient = Instance.new("UIGradient")
        gradient.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.3, 0.4),
            NumberSequenceKeypoint.new(1, 1),
        })
        gradient.Parent = frame

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        layout.VerticalAlignment = Enum.VerticalAlignment.Center
        layout.Padding = UDim.new(0, 6)
        layout.Parent = frame

        local icon = Instance.new("ImageLabel")
        icon.Size = UDim2.new(0, 15, 0, 15)
        icon.BackgroundTransparency = 1
        icon.Image = "rbxassetid://13321848320"
        icon.ImageColor3 = Color3.fromRGB(180, 180, 255)
        icon.Parent = frame

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.Text = "0"
        label.TextColor3 = Color3.fromRGB(240, 240, 240)
        label.TextSize = 13
        label.AutomaticSize = Enum.AutomaticSize.X
        label.Parent = frame
        SpectatorState.Label = label
    end

    local function updateSpectatorCount()
        if not SpectatorState.Enabled or not SpectatorState.Label then return end
        local count = 0
        for _, player in ipairs(Players:GetPlayers()) do
            if player.Team and player.Team.Name == "Spectator" then
                count = count + 1
            end
        end
        SpectatorState.Label.Text = tostring(count)
        local frame = SpectatorState.Gui and SpectatorState.Gui:FindFirstChild("MainBox")
        if frame then
            frame.Size = UDim2.new(0, 55 + (count >= 10 and 8 or 0) + (count >= 100 and 8 or 0), 0, 22)
        end
    end

    local function stopSpectatorCounter()
        SpectatorState.Enabled = false
        if SpectatorState.Thread then
            pcall(function() task.cancel(SpectatorState.Thread) end)
            SpectatorState.Thread = nil
        end
        if SpectatorState.Gui then
            SpectatorState.Gui:Destroy()
            SpectatorState.Gui = nil
        end
        SpectatorState.Label = nil
    end

    local function startSpectatorCounter()
        if SpectatorState.Enabled then return end
        SpectatorState.Enabled = true
        createSpectatorCounter()
        updateSpectatorCount()
        SpectatorState.Thread = task.spawn(function()
            while SpectatorState.Enabled do
                updateSpectatorCount()
                task.wait(1.5)
            end
        end)
    end

    local PerkState = { Gui = nil, Thread = nil, Enabled = false, Minimized = false, Conns = {} }

    local PerkNames = {
        KystInLine = "Kyst in Line", ["Kyst in Line"] = "Kyst in Line",
        EchoLocation = "Echo Location", ["Echo Location"] = "Echo Location",
        KingsScourge = "King's Scourge", KingScourge = "King's Scourge", ["King's Scourge"] = "King's Scourge",
    }

    local function formatPerkName(name)
        name = tostring(name or "")
        if PerkNames[name] then return PerkNames[name] end
        local clean = name:gsub("_", " "):gsub("-", " ")
        clean = clean:gsub("(%l)(%u)", "%1 %2")
        clean = clean:gsub("(%a)(%d)", "%1 %2")
        clean = clean:gsub("(%d)(%a)", "%1 %2")
        clean = clean:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        return clean ~= "" and clean or "Unknown Perk"
    end

    local excludedNames = {
        head = true, torso = true, humanoid = true, humanoidrootpart = true,
        ["left arm"] = true, ["right arm"] = true, ["left leg"] = true, ["right leg"] = true,
    }

    local function parsePerkName(name)
        local perkName, level = tostring(name or ""):match("^(.+)%s+(%d+)$")
        if not perkName then return nil end
        perkName = perkName:gsub("^%s+", ""):gsub("%s+$", "")
        if perkName == "" or excludedNames[perkName:lower()] then return nil end
        return perkName, level
    end

    local function isPerkContainer(inst)
        local n = inst.Name:lower()
        return n == "perks" or n == "killerperks" or n == "equippedperks" or n == "equippedkillerperks"
            or n:find("perkfolder") ~= nil or n:find("perklist") ~= nil
    end

    local function readPerks(plr)
        if not plr then return {} end
        local char = plr.Character or workspace:FindFirstChild(plr.Name) or workspace:FindFirstChild(plr.DisplayName)
        if not char then return {} end
        local result, seen = {}, {}
        local function addPerk(rawName, displayName, level)
            if not rawName then return end
            rawName = tostring(rawName)
            if rawName == "" or rawName == "nil" or rawName:lower():find("template") then return end
            if seen[rawName] then return end
            seen[rawName] = true
            result[#result + 1] = {
                Name = displayName and tostring(displayName) or formatPerkName(rawName),
                Level = level and tostring(level) or nil,
            }
        end
        local function scanAttrs(inst)
            for k, v in pairs(inst:GetAttributes()) do
                local lk = tostring(k):lower()
                if lk:find("perk") then
                    if type(v) == "string" then addPerk(v)
                    elseif v == true then addPerk(k)
                    elseif type(v) == "number" and lk:find("level") then
                        local bn = tostring(k):gsub("[Ll]evel", ""):gsub("[Pp]erk", "")
                        if bn ~= "" then addPerk(bn, nil, v) end
                    end
                end
            end
        end
        local function readValue(inst)
            if inst:IsA("StringValue") then return inst.Value end
            if inst:IsA("IntValue") or inst:IsA("NumberValue") then return inst.Name, inst.Value end
            if inst:IsA("BoolValue") and inst.Value == true then return inst.Name end
            return nil
        end
        scanAttrs(char)
        for _, child in ipairs(char:GetChildren()) do
            local pn, lv = parsePerkName(child.Name)
            if pn then addPerk(child.Name, pn, lv) end
        end
        for _, inst in ipairs(char:GetDescendants()) do
            scanAttrs(inst)
            if isPerkContainer(inst) then
                for _, child in ipairs(inst:GetChildren()) do
                    local value, level = readValue(child)
                    addPerk(value or child.Name, nil, level)
                end
            elseif inst.Name:lower():find("perk") then
                local value, level = readValue(inst)
                addPerk(value or inst.Name, nil, level)
            end
        end
        table.sort(result, function(x, y) return x.Name < y.Name end)
        return result
    end

    local function getKillerPlayer()
        for _, p in ipairs(Players:GetPlayers()) do
            local tn = p.Team and p.Team.Name
            if tn and tn:lower():find("killer") then return p end
        end
        return nil
    end

    -- dipakai juga oleh detektor King's Scourge (Auto Skill Check)
    local function isKSPerkName(n)
        local k = tostring(n or ""):lower():gsub("%d+", ""):gsub("[^a-z]", "")
        return k:find("kingscourge", 1, true) ~= nil or k:find("kingsscourge", 1, true) ~= nil
    end
    TianHubState.IsKSPerkName = isKSPerkName
    TianHubState.ReadKillerPerks = readPerks
    TianHubState.GetKillerPlayer = getKillerPlayer

    local perkCache = { t = 0, v = false, n = "" }
    TianHubState.KillerHasPerk = function(perkName)
        local now = os.clock()
        if perkCache.n == perkName and now - perkCache.t < 2 then return perkCache.v end
        local has = false
        local killer = getKillerPlayer()
        if killer then
            for _, p in ipairs(readPerks(killer)) do
                if p.Name == perkName then has = true; break end
            end
        end
        perkCache.t, perkCache.v, perkCache.n = now, has, perkName
        return has
    end

    local function stopPerks()
        PerkState.Enabled = false
        if PerkState.Thread then pcall(function() task.cancel(PerkState.Thread) end); PerkState.Thread = nil end
        for _, c in ipairs(PerkState.Conns) do pcall(function() c:Disconnect() end) end
        PerkState.Conns = {}
        if PerkState.Gui then pcall(function() PerkState.Gui:Destroy() end); PerkState.Gui = nil end
    end

    local function startPerks()
        if PerkState.Enabled then return end
        PerkState.Enabled = true

        local PW = 200
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianKillerPerks"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 50
        gui.Parent = guiParent()
        PerkState.Gui = gui

        local frame = Instance.new("Frame")
        frame.Name = "MainFrame"
        frame.Size = UDim2.new(0, PW, 0, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.Position = UDim2.new(1, -PW - 16, 0, 130)
        frame.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
        frame.BackgroundTransparency = 0.08
        frame.BorderSizePixel = 0
        frame.Parent = gui
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
        local stroke = Instance.new("UIStroke", frame)
        stroke.Color = Color3.fromRGB(62, 64, 70)
        stroke.Thickness = 1
        local frameList = Instance.new("UIListLayout", frame)
        frameList.SortOrder = Enum.SortOrder.LayoutOrder

        local header = Instance.new("Frame")
        header.Name = "Header"
        header.Size = UDim2.new(1, 0, 0, 28)
        header.BackgroundTransparency = 1
        header.LayoutOrder = 1
        header.Active = true
        header.Parent = frame

        local killerName = Instance.new("TextLabel")
        killerName.BackgroundTransparency = 1
        killerName.Position = UDim2.fromOffset(10, 0)
        killerName.Size = UDim2.new(1, -56, 1, 0)
        killerName.Font = Enum.Font.GothamBold
        killerName.Text = "Searching..."
        killerName.TextColor3 = Color3.fromRGB(245, 243, 255)
        killerName.TextSize = 12
        killerName.TextXAlignment = Enum.TextXAlignment.Left
        killerName.TextTruncate = Enum.TextTruncate.AtEnd
        killerName.Parent = header

        local function makeHeaderBtn(xOff, text)
            local b = Instance.new("TextButton")
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, xOff, 0.5, 0)
            b.Size = UDim2.fromOffset(20, 20)
            b.BackgroundTransparency = 1
            b.AutoButtonColor = false
            b.Font = Enum.Font.GothamBold
            b.Text = text
            b.TextColor3 = Color3.fromRGB(170, 170, 176)
            b.TextSize = 14
            b.Parent = header
            return b
        end
        local closeBtn = makeHeaderBtn(-6, "x")
        local minBtn = makeHeaderBtn(-28, "-")

        local divider = Instance.new("Frame")
        divider.Size = UDim2.new(1, -16, 0, 1)
        divider.BackgroundColor3 = Color3.fromRGB(62, 64, 70)
        divider.BorderSizePixel = 0
        divider.LayoutOrder = 2
        divider.Parent = frame

        local body = Instance.new("Frame")
        body.Name = "Body"
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.BackgroundTransparency = 1
        body.LayoutOrder = 3
        body.Parent = frame
        local bodyPad = Instance.new("UIPadding", body)
        bodyPad.PaddingTop, bodyPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
        bodyPad.PaddingLeft, bodyPad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
        local bodyList = Instance.new("UIListLayout", body)
        bodyList.SortOrder = Enum.SortOrder.LayoutOrder
        bodyList.Padding = UDim.new(0, 4)

        local function applyState()
            body.Visible = not PerkState.Minimized
            divider.Visible = not PerkState.Minimized
            minBtn.Text = PerkState.Minimized and "+" or "-"
        end
        applyState()
        minBtn.MouseButton1Click:Connect(function()
            PerkState.Minimized = not PerkState.Minimized
            applyState()
        end)
        closeBtn.MouseButton1Click:Connect(function()
            local okR, reg = pcall(function() return ToggleRegistry["killer_perks_display"] end)
            if okR and reg and reg.setState then
                reg.setState(false, true)
            else
                stopPerks()
            end
        end)

        local dragging, dragStart, startPos = false, nil, nil
        PerkState.Conns[#PerkState.Conns + 1] = header.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging, dragStart, startPos = true, input.Position, frame.Position
            end
        end)
        PerkState.Conns[#PerkState.Conns + 1] = UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local d = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end)
        PerkState.Conns[#PerkState.Conns + 1] = UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        local function addRow(text, level, order, dim)
            local isKS = (not dim) and TianHubState.IsKSPerkName and TianHubState.IsKSPerkName(text)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, 0, 0, dim and 20 or 26)
            row.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
            row.BackgroundTransparency = dim and 1 or 0.1
            row.BorderSizePixel = 0
            row.LayoutOrder = order
            row.Parent = body
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

            if not dim then
                local bar = Instance.new("Frame")
                bar.Size = UDim2.new(0, 3, 1, -10)
                bar.Position = UDim2.new(0, 5, 0, 5)
                bar.BackgroundColor3 = isKS and Color3.fromRGB(235, 80, 120) or Color3.fromRGB(245, 243, 255)
                bar.BorderSizePixel = 0
                bar.Parent = row
                Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
            end

            local name = Instance.new("TextLabel")
            name.BackgroundTransparency = 1
            name.Position = UDim2.fromOffset(dim and 4 or 16, 0)
            name.Size = UDim2.new(1, (dim and -4 or -16) - (level and 44 or 6), 1, 0)
            name.Font = Enum.Font.GothamMedium
            name.Text = text
            name.TextColor3 = dim and Color3.fromRGB(160, 163, 170)
                or (isKS and Color3.fromRGB(235, 80, 120) or Color3.fromRGB(245, 243, 255))
            name.TextSize = 12
            name.TextXAlignment = Enum.TextXAlignment.Left
            name.TextTruncate = Enum.TextTruncate.AtEnd
            name.Parent = row

            if level then
                local chip = Instance.new("TextLabel")
                chip.AnchorPoint = Vector2.new(1, 0.5)
                chip.Position = UDim2.new(1, -5, 0.5, 0)
                chip.Size = UDim2.fromOffset(34, 16)
                chip.BackgroundColor3 = Color3.fromRGB(38, 40, 46)
                chip.BorderSizePixel = 0
                chip.Font = Enum.Font.GothamBold
                chip.Text = "Lv " .. level
                chip.TextColor3 = Color3.fromRGB(205, 208, 215)
                chip.TextSize = 10
                chip.Parent = row
                Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 5)
            end
        end

        local lastSig
        local function refresh()
            local killer = getKillerPlayer()
            local perks = readPerks(killer)
            if #perks == 0 then
                for _, p in ipairs(Players:GetPlayers()) do
                    local cand = readPerks(p)
                    if #cand > 0 then killer, perks = p, cand; break end
                end
            end

            killerName.Text = killer and (TianHubState.PlrName and TianHubState.PlrName(killer) or (killer.DisplayName ~= "" and killer.DisplayName or killer.Name)) or "No killer found"

            local parts = { killer and (TianHubState.Streamer and "Killer" or killer.Name) or "-" }
            for _, p in ipairs(perks) do parts[#parts + 1] = p.Name .. (p.Level or "") end
            local sig = table.concat(parts, "|")
            if sig == lastSig then return end
            lastSig = sig

            for _, ch in ipairs(body:GetChildren()) do
                if ch:IsA("Frame") then ch:Destroy() end
            end
            if #perks == 0 then
                addRow(killer and "Waiting for perk data..." or "No killer in match", nil, 1, true)
                return
            end
            for i = 1, math.min(#perks, 6) do
                addRow(perks[i].Name, perks[i].Level, i, false)
            end
        end

        PerkState.Thread = task.spawn(function()
            while PerkState.Enabled do
                pcall(refresh)
                task.wait(1)
            end
        end)
    end

    local VisualInfo = CreateSection(VisualTab, "NEXT MAP", false)
    CreateToggle(VisualInfo, "Next Map Prediction", false, function(v)
        setMapPredictEnabled(v)
    end)
    CreateToggle(VisualInfo, "Enable Spectator Counter", false, function(v)
        if v then startSpectatorCounter() else stopSpectatorCounter() end
    end)
    CreateButton(VisualInfo, "Refresh Count", function()
        if SpectatorState.Enabled then updateSpectatorCount() end
    end)
    VisualInfo = CreateSection(VisualTab, "NEXT KILLER", false)
    CreateToggle(VisualInfo, "Next Killer Display", true, function(v)
        if v then startNextKiller() else stopNextKiller() end
    end)
    startNextKiller() -- auto ON (guard di dalam fungsi mencegah dobel)
    VisualInfo = CreateSection(VisualTab, "KILLER PERKS", false)
    CreateToggle(VisualInfo, "Killer Perks Display", false, function(v)
        if v then startPerks() else stopPerks() end
    end)
end, function(e) logQuiet("[TianHub] feature block error: " .. tostring(e)) end)

xpcall(function()
    local CS = { On = false, Level = 3, Focus = nil }
    pcall(function() RunService:UnbindFromRenderStep("Tian_CameraStiffness") end)

    local function step(dt)
        if not CS.On then CS.Focus = nil; return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not hum or not root or hum.Health <= 0 then CS.Focus = nil; return end

        local focus = root.Position
        if not CS.Focus or (CS.Focus - focus).Magnitude > 20 then CS.Focus = focus; return end

        local tau = 0.04 + (CS.Level ^ 1.6) * 0.03
        local alpha = 1 - math.exp(-dt / tau)
        local smooth = CS.Focus:Lerp(focus, alpha)
        local lag = focus - smooth
        if lag.Magnitude > 10 then smooth = focus - lag.Unit * 10 end
        CS.Focus = smooth

        local c = cam.CFrame
        local offset = c.Position - focus
        cam.CFrame = CFrame.new(smooth + offset) * (c - c.Position)
    end
    RunService:BindToRenderStep("Tian_CameraStiffness", Enum.RenderPriority.Last.Value, step)

    local CamStiffSection = CreateSection(VisualTab, "CAMERA STIFFNESS", false)
    CreateToggle(CamStiffSection, "Camera Stiffness", false, function(v)
        CS.On = v
        CS.Focus = nil
    end)
    CreateSlider(CamStiffSection, "Stiffness", 1, 10, 3, "", function(v) CS.Level = tonumber(v) or 3 end)
end, function(e) logQuiet("[TianHub] camera stiffness error: " .. tostring(e)) end)

xpcall(function()
    local Lighting = game:GetService("Lighting")
    local genv = (getgenv and getgenv()) or _G
    local ORIGINAL = {
        Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd,
        FogStart = Lighting.FogStart, FogColor = Lighting.FogColor, OutdoorAmbient = Lighting.OutdoorAmbient,
        Ambient = Lighting.Ambient, ExposureCompensation = Lighting.ExposureCompensation,
        ColorShift_Top = Lighting.ColorShift_Top, ColorShift_Bottom = Lighting.ColorShift_Bottom,
        EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale, EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
        GlobalShadows = Lighting.GlobalShadows,
    }
    local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
    local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

    local PRESETS = {
        ["Default"] = {},
        ["Christmas (Snow)"] = {
            Lighting = { FogColor = Color3.fromRGB(150, 180, 220), FogEnd = 200, ClockTime = 8, OutdoorAmbient = Color3.fromRGB(100, 120, 150) },
            Atmosphere = { Density = 0.5, Color = Color3.fromRGB(180, 200, 220), Decay = Color3.fromRGB(150, 180, 220), Haze = 5, Glare = 0 },
            Particle = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)), Size = NumberSequence.new(1.5), Rate = 150, Speed = NumberRange.new(15, 25), Lifetime = NumberRange.new(4, 6), EmissionDirection = Enum.NormalId.Bottom, RotSpeed = NumberRange.new(-45, 45) },
        },
        ["Heavy Rain (Storm)"] = {
            Lighting = { FogColor = Color3.fromRGB(50, 50, 60), FogEnd = 150, OutdoorAmbient = Color3.fromRGB(40, 40, 50), Brightness = 0.2, ClockTime = 12 },
            CC = { TintColor = Color3.fromRGB(150, 150, 180), Saturation = -0.5 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(260, 1, 260), CameraOffset = Vector3.new(0, 38, -18), Squash = NumberSequence.new(16), Color = ColorSequence.new(Color3.fromRGB(235, 245, 255)), Size = NumberSequence.new(1.25), Rate = 2600, Speed = NumberRange.new(110, 145), Lifetime = NumberRange.new(0.85, 1.25), EmissionDirection = Enum.NormalId.Bottom, Transparency = NumberSequence.new(0), Acceleration = Vector3.new(-18, -75, 0), SpreadAngle = Vector2.new(3, 3), LightEmission = 1 },
        },
        ["Autumn (Musim Gugur)"] = {
            Lighting = { FogColor = Color3.fromRGB(200, 150, 80), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(180, 140, 70), ClockTime = 16.5 },
            CC = { TintColor = Color3.fromRGB(255, 220, 180), Saturation = 0.2 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(210, 1, 210), CameraOffset = Vector3.new(0, 28, -16), Squash = NumberSequence.new(3.2), Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 45)), ColorSequenceKeypoint.new(0.45, Color3.fromRGB(235, 95, 20)), ColorSequenceKeypoint.new(1, Color3.fromRGB(135, 45, 10)) }), Size = NumberSequence.new(2.05), Rate = 360, Speed = NumberRange.new(8, 15), Lifetime = NumberRange.new(6, 10), EmissionDirection = Enum.NormalId.Bottom, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-220, 220), Transparency = NumberSequence.new(0), Acceleration = Vector3.new(18, -8, 6), SpreadAngle = Vector2.new(38, 38), LightEmission = 0.6 },
        },
        ["Cherry Blossom (Sakura)"] = {
            Lighting = { FogColor = Color3.fromRGB(255, 200, 220), FogEnd = 600, OutdoorAmbient = Color3.fromRGB(255, 180, 200), ClockTime = 9 },
            CC = { TintColor = Color3.fromRGB(255, 230, 240), Saturation = 0.3 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(160, 1, 160), CameraOffset = Vector3.new(0, 25, -18), Squash = NumberSequence.new(1.2), Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 235)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 165, 205)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 120, 180)) }), Size = NumberSequence.new(1.25), Rate = 190, Speed = NumberRange.new(5, 10), Lifetime = NumberRange.new(7, 10), EmissionDirection = Enum.NormalId.Bottom, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-170, 170), Transparency = NumberSequence.new(0), Acceleration = Vector3.new(14, -5, 5), SpreadAngle = Vector2.new(32, 32), LightEmission = 0.55 },
        },
        ["Sunset (Golden Hour)"] = {
            Lighting = { FogColor = Color3.fromRGB(255, 120, 50), FogEnd = 1200, OutdoorAmbient = Color3.fromRGB(200, 100, 50), ClockTime = 17.5, Brightness = 1.5 },
            CC = { TintColor = Color3.fromRGB(255, 200, 150), Saturation = 0.4 },
        },
        ["Blood Moon (Spooky)"] = {
            Lighting = { FogColor = Color3.fromRGB(150, 10, 10), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(80, 0, 0), ClockTime = 0, Brightness = 0.3 },
            CC = { TintColor = Color3.fromRGB(255, 50, 50), Saturation = 0.5 },
            Atmosphere = { Density = 0.35, Color = Color3.fromRGB(125, 125, 125), Decay = Color3.fromRGB(100, 0, 0), Haze = 5, Glare = 0 },
        },
        ["Toxic Wasteland"] = {
            Lighting = { FogColor = Color3.fromRGB(80, 150, 50), FogEnd = 250, OutdoorAmbient = Color3.fromRGB(50, 120, 40), ClockTime = 12, Brightness = 1 },
            CC = { TintColor = Color3.fromRGB(150, 255, 150), Saturation = 0.3 },
            Particle = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(100, 255, 50)), Size = NumberSequence.new(0.8), Rate = 200, Speed = NumberRange.new(50, 60), Lifetime = NumberRange.new(2, 3), EmissionDirection = Enum.NormalId.Bottom, Transparency = NumberSequence.new(0.5) },
        },
        ["Vaporwave (Synthwave)"] = {
            Lighting = { FogColor = Color3.fromRGB(200, 50, 255), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(150, 0, 200), ClockTime = 20, Brightness = 1 },
            CC = { TintColor = Color3.fromRGB(255, 100, 255), Saturation = 0.5 },
        },
        ["Midnight (Pitch Black)"] = {
            Lighting = { FogColor = Color3.fromRGB(0, 0, 0), FogEnd = 100, OutdoorAmbient = Color3.fromRGB(0, 0, 0), Brightness = 0, ClockTime = 0 },
            CC = { TintColor = Color3.fromRGB(50, 50, 50), Saturation = -0.8 },
        },

        ["DBD (Misty Night)"] = {
            Lighting = {
                FogColor = Color3.fromRGB(70, 82, 100), FogStart = 5, FogEnd = 190,
                OutdoorAmbient = Color3.fromRGB(80, 92, 112), Ambient = Color3.fromRGB(62, 72, 90),
                Brightness = 0.95, ClockTime = 3.5, ExposureCompensation = 0.05,
                ColorShift_Top = Color3.fromRGB(70, 95, 140), ColorShift_Bottom = Color3.fromRGB(25, 32, 46),
                EnvironmentDiffuseScale = 0.5, EnvironmentSpecularScale = 0.3, GlobalShadows = true,
            },
            Atmosphere = { Density = 0.66, Offset = 0.2, Color = Color3.fromRGB(100, 114, 135), Decay = Color3.fromRGB(50, 60, 80), Haze = 6.5, Glare = 0 },
            CC = { TintColor = Color3.fromRGB(215, 225, 240), Saturation = -0.2, Brightness = 0.03 },
            Bloom = { Intensity = 0.3, Size = 24, Threshold = 1.1 },
            DOF = { FarIntensity = 0.2, FocusDistance = 55, InFocusRadius = 45, NearIntensity = 0 },
            Particle = { Texture = SMOKE, AnchorSize = Vector3.new(260, 1, 260), CameraOffset = Vector3.new(0, 9, -6), Color = ColorSequence.new(Color3.fromRGB(170, 185, 205)), Size = NumberSequence.new(20), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.74), NumberSequenceKeypoint.new(0.75, 0.78), NumberSequenceKeypoint.new(1, 1) }), Rate = 60, Speed = NumberRange.new(2, 5), Lifetime = NumberRange.new(10, 14), EmissionDirection = Enum.NormalId.Front, Acceleration = Vector3.new(3, 0, 1), SpreadAngle = Vector2.new(180, 180), RotSpeed = NumberRange.new(-8, 8), LightEmission = 0 },
            Extra = {
                { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(190, 205, 225)), Size = NumberSequence.new(0.2), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.5), NumberSequenceKeypoint.new(0.8, 0.6), NumberSequenceKeypoint.new(1, 1) }), Rate = 28, Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(6, 10), EmissionDirection = Enum.NormalId.Front, Acceleration = Vector3.new(1.5, 0.6, 1), SpreadAngle = Vector2.new(180, 180), LightEmission = 0.4 },
            },
        },
    }
    local ORDER = {
        "Default", "Christmas (Snow)", "Heavy Rain (Storm)", "Autumn (Musim Gugur)", "Cherry Blossom (Sakura)",
        "Sunset (Golden Hour)", "Blood Moon (Spooky)", "Toxic Wasteland", "Vaporwave (Synthwave)",
        "Midnight (Pitch Black)", "DBD (Misty Night)",
    }

    local function addEmitter(anchor, name, props)
        local pe = Instance.new("ParticleEmitter")
        pe.Name = name
        pe.Enabled = true
        pe.EmissionDirection = Enum.NormalId.Bottom
        pe.LockedToPart = false
        pe.ZOffset = 2
        pe.LightEmission = 0.25
        pe.SpreadAngle = Vector2.new(10, 10)
        pcall(function() pe.Shape = Enum.ParticleEmitterShape.Box end)
        pcall(function() pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume end)
        for k, v in pairs(props) do
            if k ~= "AnchorSize" and k ~= "CameraOffset" then pcall(function() pe[k] = v end) end
        end
        pe.Parent = anchor
        return pe
    end

    local function clearWeather()
        for _, nm in ipairs({ "TianWeatherCC", "TianWeatherAtmosphere", "TianWeatherBloom", "TianWeatherDOF" }) do
            local o = Lighting:FindFirstChild(nm)
            if o then o:Destroy() end
        end
        local a = genv.TianWeatherAnchor
        if a and a.Parent then a:Destroy() end
        genv.TianWeatherAnchor = nil
    end

    local function applyWeather(themeName)
        clearWeather()
        local theme = PRESETS[themeName] or PRESETS["Default"]
        if theme.Atmosphere then
            local atm = Instance.new("Atmosphere")
            atm.Name = "TianWeatherAtmosphere"
            for k, v in pairs(theme.Atmosphere) do pcall(function() atm[k] = v end) end
            atm.Parent = Lighting
        end
        if theme.CC then
            local cc = Instance.new("ColorCorrectionEffect")
            cc.Name = "TianWeatherCC"
            for k, v in pairs(theme.CC) do pcall(function() cc[k] = v end) end
            cc.Parent = Lighting
        end
        if theme.Bloom then
            local bl = Instance.new("BloomEffect")
            bl.Name = "TianWeatherBloom"
            for k, v in pairs(theme.Bloom) do pcall(function() bl[k] = v end) end
            bl.Parent = Lighting
        end
        if theme.DOF then
            local df = Instance.new("DepthOfFieldEffect")
            df.Name = "TianWeatherDOF"
            for k, v in pairs(theme.DOF) do pcall(function() df[k] = v end) end
            df.Parent = Lighting
        end
        if theme.Lighting then
            for k, v in pairs(ORIGINAL) do pcall(function() Lighting[k] = v end) end
            for k, v in pairs(theme.Lighting) do pcall(function() Lighting[k] = v end) end
        else
            for k, v in pairs(ORIGINAL) do pcall(function() Lighting[k] = v end) end
        end
        if theme.Particle then
            local P = theme.Particle
            local anchor = Instance.new("Part")
            anchor.Name = "TianWeatherAnchor"
            anchor.Transparency = 1
            anchor.CanCollide = false
            anchor.CanQuery = false
            anchor.CanTouch = false
            anchor.Anchored = true
            anchor.Size = P.AnchorSize or Vector3.new(120, 1, 120)
            anchor:SetAttribute("OffX", P.CameraOffset and P.CameraOffset.X or 0)
            anchor:SetAttribute("OffY", P.CameraOffset and P.CameraOffset.Y or 30)
            anchor:SetAttribute("OffZ", P.CameraOffset and P.CameraOffset.Z or 0)
            addEmitter(anchor, "TianWeatherEmitter", P)
            if theme.Extra then
                for i, ex in ipairs(theme.Extra) do addEmitter(anchor, "TianExtra" .. i, ex) end
            end
            if themeName == "Heavy Rain (Storm)" then
                addEmitter(anchor, "TianRainNear", { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(230, 240, 255)), Transparency = NumberSequence.new(0), Size = NumberSequence.new(1.65), Squash = NumberSequence.new(20), Rate = 1800, Speed = NumberRange.new(70, 95), Lifetime = NumberRange.new(0.75, 1.05), Acceleration = Vector3.new(-24, -90, 0), SpreadAngle = Vector2.new(2, 2), ZOffset = 6, LightEmission = 1 })
                addEmitter(anchor, "TianRainSheet", { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(170, 195, 225)), Transparency = NumberSequence.new(0.45), Size = NumberSequence.new(3.2), Squash = NumberSequence.new(7), Rate = 650, Speed = NumberRange.new(45, 65), Lifetime = NumberRange.new(1.0, 1.5), Acceleration = Vector3.new(-14, -55, 0), SpreadAngle = Vector2.new(8, 8), ZOffset = 3, LightEmission = 0.35 })
            elseif themeName == "Autumn (Musim Gugur)" then
                addEmitter(anchor, "TianBigLeaves", { Texture = SPARK, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 205, 55)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(230, 95, 25)), ColorSequenceKeypoint.new(0.7, Color3.fromRGB(165, 65, 20)), ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 40, 8)) }), Transparency = NumberSequence.new(0), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(0.5, 3.1), NumberSequenceKeypoint.new(1, 1.8) }), Squash = NumberSequence.new(4.5), Rate = 150, Speed = NumberRange.new(5, 10), Lifetime = NumberRange.new(8, 12), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-280, 280), Acceleration = Vector3.new(24, -5, 10), SpreadAngle = Vector2.new(45, 45), ZOffset = 5, LightEmission = 0.65 })
            end
            anchor.Parent = workspace
            genv.TianWeatherAnchor = anchor
        end
    end

    setConn("Tian_WeatherAnchor", RunService.RenderStepped:Connect(function()
        local anchor = genv.TianWeatherAnchor
        local cam = workspace.CurrentCamera
        if not anchor or not anchor.Parent or not cam then return end
        local off = Vector3.new(anchor:GetAttribute("OffX") or 0, anchor:GetAttribute("OffY") or 30, anchor:GetAttribute("OffZ") or 0)
        anchor.CFrame = CFrame.new(cam.CFrame.Position + cam.CFrame.RightVector * off.X + Vector3.new(0, off.Y, 0) + cam.CFrame.LookVector * math.abs(off.Z))
    end))

    local selected = "Default"
    local WeatherSection = CreateSection(VisualTab, "WEATHER & SKY", false)
    TianHubState.CreateDropdown(WeatherSection, "Theme", ORDER, "Default", function(v)
        selected = v
        applyWeather(v)
    end)

    local DbdSection = CreateSection(VisualTab, "DBD SKY", false)
    CreateToggle(DbdSection, "DBD Sky Effect", false, function(v)
        if v then
            applyWeather("DBD (Misty Night)")
        else
            applyWeather(selected == "DBD (Misty Night)" and "Default" or selected)
        end
    end)
end, function(e) logQuiet("[TianHub] weather error: " .. tostring(e)) end)



xpcall(function()
    -- TIANHUB FAKE AVATAR — includes 15 avatar presets.
    local FakeAvatarSection = CreateSection(VisualTab, "FAKE AVATAR", false)
    local FakeAvatarEnabled = false
    local SelectedFakeAva = LocalPlayer.UserId
    local UsernameInput = ""
    local FakeAvatarPresets = {
        "Self Avatar", "xn1vyu", "nurblomst2013", "kino_yk", "nvratee",
        "Sakaryle", "Grouchy1400", "Kill_xsu", "Jahxure", "IIIlIIllIlIIIlII",
        "LordTherion", "xKami3D", "116vv", "444jamesss", "kiicaine",
        "fluvvvvy", "laikaa116", "d4vourz", "penyihirkoji", "itzSannz",
        "cinhsi", "ausenndipity", "GatoVeZ77", "y0urchocoo", "REZZ_MODEO",
        "Rev_Z6p", "4Dliii", "EDENinabobo", "farrooy", "judann_7",
        "ottawa4321", "kazeewww", "erxzha", "lakotree_Doang", "ybvarrr",
        "ba1mmms", "Anett_oooo",
    }
    local FakeAvatarUserIdCache = { ["Self Avatar"] = LocalPlayer.UserId }
    local function GetFakeAvatarUserId(name)
        if name == "Self Avatar" then return LocalPlayer.UserId end
        local cached = FakeAvatarUserIdCache[name]
        if cached then return cached end
        local userId = Players:GetUserIdFromNameAsync(name)
        FakeAvatarUserIdCache[name] = userId
        return userId
    end

    -- ===== ENGINE MORPH (kode Tian) =====
    local function ApplyMorph(targetId)
        local character = LocalPlayer.Character
        local head = character and character:FindFirstChild("Head")
        if not character then return false, "Karakter tidak ditemukan!" end

        local success, appearance = pcall(function() return Players:GetCharacterAppearanceAsync(targetId) end)
        if not success or not appearance then return false, "Gagal memuat aset dari server!" end

        local successDesc, desc = pcall(function() return Players:GetHumanoidDescriptionFromUserId(targetId) end)

        for _, v in pairs(character:GetChildren()) do
            if v:IsA("Accessory") or v:IsA("CharacterMesh") or v:IsA("ShirtGraphic") then
                v:Destroy()
            end
        end

        if successDesc and desc then
            local bc = character:FindFirstChildOfClass("BodyColors")
            if not bc then
                bc = Instance.new("BodyColors", character)
            end
            bc.HeadColor3 = desc.HeadColor
            bc.LeftArmColor3 = desc.LeftArmColor
            bc.RightArmColor3 = desc.RightArmColor
            bc.LeftLegColor3 = desc.LeftLegColor
            bc.RightLegColor3 = desc.RightLegColor
            bc.TorsoColor3 = desc.TorsoColor
        else
            local targetBc = appearance:FindFirstChildOfClass("BodyColors")
            if targetBc then
                local currentBc = character:FindFirstChildOfClass("BodyColors")
                if currentBc then currentBc:Destroy() end
                targetBc:Clone().Parent = character
            end
        end

        local rightLeg = character:FindFirstChild("Right Leg")
        if rightLeg then
            rightLeg.Transparency = 0
            for _, v in pairs(rightLeg:GetChildren()) do
                if v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh") then v:Destroy() end
            end
        end

        local targetShirt, targetPants, targetGraphic
        for _, v in pairs(appearance:GetDescendants()) do
            if v:IsA("Shirt") then targetShirt = v end
            if v:IsA("Pants") then targetPants = v end
            if v:IsA("ShirtGraphic") then targetGraphic = v end
        end

        local myShirt = character:FindFirstChildOfClass("Shirt")
        if targetShirt then
            if not myShirt then myShirt = Instance.new("Shirt", character) end
            myShirt.ShirtTemplate = targetShirt.ShirtTemplate
        elseif myShirt then myShirt:Destroy() end

        local myPants = character:FindFirstChildOfClass("Pants")
        if targetPants then
            if not myPants then myPants = Instance.new("Pants", character) end
            myPants.PantsTemplate = targetPants.PantsTemplate
        elseif myPants then myPants:Destroy() end

        local myGraphic = character:FindFirstChildOfClass("ShirtGraphic")
        if targetGraphic then
            if not myGraphic then myGraphic = Instance.new("ShirtGraphic", character) end
            myGraphic.Graphic = targetGraphic.Graphic
        elseif myGraphic then myGraphic:Destroy() end

        if head then
            head.Transparency = 0
            for _, v in pairs(head:GetChildren()) do
                if v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh") or v:IsA("Decal") then v:Destroy() end
            end
            local targetFace, targetHeadMesh
            for _, v in pairs(appearance:GetDescendants()) do
                if v:IsA("Decal") and v.Name:lower() == "face" then targetFace = v
                elseif (v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh")) and not v:FindFirstAncestorOfClass("Accessory") then targetHeadMesh = v end
            end

            if targetFace then targetFace:Clone().Parent = head
            else Instance.new("Decal", head).Texture = "rbxasset://textures/face.png" end

            if targetHeadMesh then targetHeadMesh:Clone().Parent = head
            else
                local dm = Instance.new("SpecialMesh", head)
                dm.MeshType = Enum.MeshType.Head; dm.Scale = Vector3.new(1.25, 1.25, 1.25)
            end
        end

        for _, item in pairs(appearance:GetDescendants()) do
            if item:IsA("CharacterMesh") then
                item:Clone().Parent = character
            elseif item:IsA("Accessory") then
                local isLayeredClothing = false
                for _, v in pairs(item:GetDescendants()) do
                    if v:IsA("WrapLayer") or v:IsA("WrapTarget") then
                        isLayeredClothing = true
                        break
                    end
                end

                if not isLayeredClothing then
                    local clone = item:Clone()
                    local handle = clone:FindFirstChild("Handle")
                    if handle then
                        clone.Parent = character

                        for _, part in pairs(clone:GetDescendants()) do
                            if part:IsA("BasePart") then
                                part.CanCollide = false
                            end
                        end

                        local accAtt = handle:FindFirstChildOfClass("Attachment")
                        local charAtt = accAtt and character:FindFirstChild(accAtt.Name, true)

                        local weld = Instance.new("Weld")
                        weld.Name = "AccessoryWeld"
                        if charAtt then
                            weld.Part0 = charAtt.Parent; weld.Part1 = handle; weld.C0 = charAtt.CFrame; weld.C1 = accAtt.CFrame
                        elseif head then
                            weld.Part0 = head; weld.Part1 = handle; weld.C0 = CFrame.new(0, 0.5, 0); weld.C1 = clone.AttachmentPoint or CFrame.new()
                        end
                        weld.Parent = handle
                    end
                end
            end
        end

        return true, "Morph berhasil diterapkan!"
    end

    local function ApplyFakeAvatar()
        if not LocalPlayer.Character or not SelectedFakeAva then return end
        local requestedUserId = SelectedFakeAva
        task.spawn(function()
            local ok, success, msg = pcall(ApplyMorph, requestedUserId)
            if not ok then
                ShowToast("Fake Avatar", "Error: " .. tostring(success))
            elseif not success then
                ShowToast("Fake Avatar", tostring(msg))
            else
                ShowToast("Fake Avatar", "Preset berhasil diterapkan")
            end
        end)
    end


    local function resolveFakeAvatarName(name)
        if name == "Self Avatar" then
            SelectedFakeAva = LocalPlayer.UserId
            if FakeAvatarEnabled then ApplyFakeAvatar() end
            return
        end
        task.spawn(function()
            local ok, userId = pcall(function() return GetFakeAvatarUserId(name) end)
            if not ok or not userId then
                ShowToast("Fake Avatar", "Username tidak ditemukan: " .. tostring(name))
                return
            end
            SelectedFakeAva = userId
            if FakeAvatarEnabled then ApplyFakeAvatar() end
        end)
    end

    TianHubState.CreateDropdown(FakeAvatarSection, "Fake Avatar Preset", FakeAvatarPresets, "Self Avatar", function(option)
        local name = type(option) == "table" and option[1] or option
        if name then resolveFakeAvatarName(name) end
    end, function(name)
            return GetFakeAvatarUserId(name)
    end)
    CreateToggle(FakeAvatarSection, "Enable Fake Avatar", false, function(state)
        FakeAvatarEnabled = state
        if state then
            ApplyFakeAvatar()
        else
            -- matiin fake avatar = balikin avatar asli (sama kayak Restore di Tian)
            task.spawn(function()
                local ok, success = pcall(ApplyMorph, LocalPlayer.UserId)
                ShowToast("Fake Avatar", (ok and success) and "Avatar dikembalikan" or "Gagal mengembalikan avatar")
            end)
        end
    end)
    CreateTextBox(FakeAvatarSection, "Fake Avatar Via Username", "username (tanpa @)", function(value)
        UsernameInput = tostring(value or ""):gsub("^@", "")
    end)
    CreateButton(FakeAvatarSection, "Apply From Username", function()
        if UsernameInput == "" then
            ShowToast("Fake Avatar", "Masukkan username dulu!")
            return
        end
        task.spawn(function()
            local ok, userId = pcall(function() return GetFakeAvatarUserId(UsernameInput) end)
            if not ok or not userId then
                ShowToast("Fake Avatar", "Username tidak ditemukan: " .. UsernameInput)
                return
            end
            SelectedFakeAva = userId
            FakeAvatarEnabled = true
            ApplyFakeAvatar()
            ShowToast("Fake Avatar", "Applied: @" .. UsernameInput)
        end)
    end, true)
    LocalPlayer.CharacterAdded:Connect(function()
        if FakeAvatarEnabled then task.wait(1); ApplyFakeAvatar() end
    end)

end, function(e) logQuiet("[TianHub] avatar copy error: " .. tostring(e)) end)

-- ===== PRESET AKSESORIS & BODY (dari TianHub) =====
xpcall(function()
    local PresetSection = CreateSection(VisualTab, "PRESET AKSESORIS & BODY", false)
    local InsertServiceSvc = game:GetService("InsertService")
    local PRESET_ACCESSORIES = {
        DelinquentDemon = { name = "Delinquent Demon", id = 14228725502 },
        RoyalCrown8Bit  = { name = "Royal Crown 8-Bit", id = 10159600649 },
        BarHP8Bit       = { name = "8-Bit HP Bar", id = 10159610478 },
        Extra8Bit       = { name = "8-Bit Extra", id = 10159606132 },
    }
    local KORBLOX_MESH_ID = "rbxassetid://101851696"
    local KORBLOX_TEXTURE_ID = "rbxassetid://101851254"
    local active = {
        DelinquentDemon = false, RoyalCrown8Bit = false, BarHP8Bit = false,
        Extra8Bit = false, Headless = false, Korblox = false,
    }

    local function findBodyAttachment(char, attName, ignoreAcc)
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("Attachment") and desc.Name == attName and not desc:IsDescendantOf(ignoreAcc) then
                if desc.Parent and desc.Parent:IsA("BasePart") then return desc end
            end
        end
        return nil
    end

    local function attachAccessoryClient(char, accClone)
        local handle = accClone:FindFirstChild("Handle")
        if not handle or not handle:IsA("BasePart") then accClone:Destroy() return end
        handle.Anchored = false
        handle.CanCollide = false
        handle.Massless = true
        for _, child in ipairs(handle:GetChildren()) do
            if child:IsA("Weld") or child:IsA("WeldConstraint") or child:IsA("Motor6D") then child:Destroy() end
        end
        accClone.Parent = char
        for _, child in ipairs(handle:GetChildren()) do
            if child:IsA("Attachment") then
                local bodyAtt = findBodyAttachment(char, child.Name, accClone)
                if bodyAtt then
                    handle.CFrame = bodyAtt.WorldCFrame * child.CFrame:Inverse()
                    local weld = Instance.new("Weld")
                    weld.Name = "AccessoryWeld"
                    weld.Part0 = handle
                    weld.Part1 = bodyAtt.Parent
                    weld.C0 = child.CFrame
                    weld.C1 = bodyAtt.CFrame
                    weld.Parent = handle
                    break
                end
            end
        end
    end

    local function loadAccessoryByAssetId(assetId)
        local ok, objects = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(assetId)) end)
        if ok and objects and objects[1] then
            local obj = objects[1]
            if obj:IsA("Accessory") then return obj end
            local nested = obj:FindFirstChildWhichIsA("Accessory", true)
            if nested then
                local cloned = nested:Clone()
                obj:Destroy()
                return cloned
            end
            obj:Destroy()
        end
        local okInsert, model = pcall(function() return InsertServiceSvc:LoadAsset(assetId) end)
        if okInsert and model then
            local acc = model:FindFirstChildWhichIsA("Accessory", true)
            if acc then
                local cloned = acc:Clone()
                model:Destroy()
                return cloned
            end
            model:Destroy()
        end
        return nil
    end

    local function applyPresetAccessory(key, enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local info = PRESET_ACCESSORIES[key]
        if not info then return false, "Preset tidak valid" end
        for _, child in ipairs(char:GetChildren()) do
            if child:IsA("Accessory") and child:GetAttribute("PresetTag") == key then child:Destroy() end
        end
        if not enabled then return true, info.name .. " dilepas" end
        local acc = loadAccessoryByAssetId(info.id)
        if not acc then return false, "Gagal memuat " .. info.name end
        acc:SetAttribute("PresetTag", key)
        attachAccessoryClient(char, acc)
        return true, info.name .. " dipasang!"
    end

    local function applyHeadless(enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local head = char:FindFirstChild("Head")
        if not head or not head:IsA("BasePart") then return false, "Head tidak ditemukan" end
        if enabled then
            if head:GetAttribute("OrigTransparency") == nil then
                head:SetAttribute("OrigTransparency", head.Transparency)
            end
            head.Transparency = 1
            for _, child in ipairs(head:GetChildren()) do
                if child:IsA("Decal") then
                    if child:GetAttribute("OrigTransparency") == nil then
                        child:SetAttribute("OrigTransparency", child.Transparency)
                    end
                    child.Transparency = 1
                elseif child:IsA("SurfaceAppearance") then
                    child:Destroy()
                end
            end
            if not head:IsA("MeshPart") then
                local sm = head:FindFirstChildOfClass("SpecialMesh")
                if sm then
                    if sm:GetAttribute("OrigScale") == nil then sm:SetAttribute("OrigScale", tostring(sm.Scale)) end
                    sm.Scale = Vector3.new(0.001, 0.001, 0.001)
                end
            end
            return true, "Headless aktif!"
        end
        local origTrans = head:GetAttribute("OrigTransparency")
        head.Transparency = (origTrans ~= nil) and origTrans or 0
        head:SetAttribute("OrigTransparency", nil)
        for _, child in ipairs(head:GetChildren()) do
            if child:IsA("Decal") then
                local d = child:GetAttribute("OrigTransparency")
                child.Transparency = (d ~= nil) and d or 0
                child:SetAttribute("OrigTransparency", nil)
            end
        end
        if not head:IsA("MeshPart") then
            local sm = head:FindFirstChildOfClass("SpecialMesh")
            if sm then
                local s = sm:GetAttribute("OrigScale")
                if s then
                    local x, y, z = s:match("([^,]+),%s*([^,]+),%s*([^,]+)")
                    if x and y and z then sm.Scale = Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
                    sm:SetAttribute("OrigScale", nil)
                end
            end
        end
        return true, "Headless dimatikan"
    end

    local function applyKorblox(enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local old = char:FindFirstChild("KorbloxRightLegPart")
        if old then old:Destroy() end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local r15Parts = { "RightUpperLeg", "RightLowerLeg", "RightFoot" }
        local rUpper = char:FindFirstChild("RightUpperLeg")
        local r6Leg = char:FindFirstChild("Right Leg")
        if enabled then
            if rUpper and rUpper:IsA("BasePart") then
                for _, partName in ipairs(r15Parts) do
                    local part = char:FindFirstChild(partName)
                    if part and part:IsA("BasePart") then
                        if part:GetAttribute("OrigTransparency") == nil then
                            part:SetAttribute("OrigTransparency", part.Transparency)
                        end
                        part.Transparency = 1
                        for _, child in ipairs(part:GetChildren()) do
                            if child:IsA("SurfaceAppearance") or child:IsA("Decal") then child:Destroy() end
                        end
                    end
                end
                local hs = (hum and hum:FindFirstChild("BodyHeightScale")) and hum.BodyHeightScale.Value or 1
                local ws = (hum and hum:FindFirstChild("BodyWidthScale")) and hum.BodyWidthScale.Value or 1
                local ds = (hum and hum:FindFirstChild("BodyDepthScale")) and hum.BodyDepthScale.Value or 1
                local kPart = Instance.new("Part")
                kPart.Name = "KorbloxRightLegPart"
                kPart.Size = Vector3.new(1, 2, 1)
                kPart.Color = Color3.fromRGB(255, 255, 255)
                kPart.Material = Enum.Material.SmoothPlastic
                kPart.CanCollide = false
                kPart.CanQuery = false
                kPart.CanTouch = false
                kPart.Massless = true
                local kMesh = Instance.new("SpecialMesh")
                kMesh.Name = "KorbloxMesh"
                kMesh.MeshType = Enum.MeshType.FileMesh
                kMesh.MeshId = KORBLOX_MESH_ID
                kMesh.TextureId = KORBLOX_TEXTURE_ID
                kMesh.VertexColor = Vector3.new(1, 1, 1)
                kMesh.Scale = Vector3.new(ws, hs, ds)
                kMesh.Parent = kPart
                local hipAtt = rUpper:FindFirstChild("RightHipRigAttachment")
                local offsetY = hipAtt and (hipAtt.Position.Y - (0.92 * hs)) or (-0.5 * hs)
                kPart.CFrame = rUpper.CFrame * CFrame.new(0, offsetY, 0)
                kPart.Parent = char
                local kWeld = Instance.new("Weld")
                kWeld.Name = "KorbloxWeld"
                kWeld.Part0 = rUpper
                kWeld.Part1 = kPart
                kWeld.C0 = CFrame.new(0, offsetY, 0)
                kWeld.C1 = CFrame.new(0, 0, 0)
                kWeld.Parent = kPart
                return true, "Korblox Right Leg aktif!"
            elseif r6Leg and r6Leg:IsA("BasePart") then
                for _, item in ipairs(char:GetChildren()) do
                    if item:IsA("CharacterMesh") and item.BodyPart == Enum.BodyPart.RightLeg then item:Destroy() end
                end
                if r6Leg:GetAttribute("OrigColor") == nil then r6Leg:SetAttribute("OrigColor", r6Leg.Color:ToHex()) end
                r6Leg.Color = Color3.fromRGB(255, 255, 255)
                local ex = r6Leg:FindFirstChild("KorbloxMesh")
                if ex then ex:Destroy() end
                local kMesh = Instance.new("SpecialMesh")
                kMesh.Name = "KorbloxMesh"
                kMesh.MeshType = Enum.MeshType.FileMesh
                kMesh.MeshId = KORBLOX_MESH_ID
                kMesh.TextureId = KORBLOX_TEXTURE_ID
                kMesh.VertexColor = Vector3.new(1, 1, 1)
                kMesh.Parent = r6Leg
                return true, "Korblox Right Leg aktif!"
            end
            return false, "Right Leg tidak ditemukan"
        end
        for _, partName in ipairs(r15Parts) do
            local part = char:FindFirstChild(partName)
            if part and part:IsA("BasePart") then
                local o = part:GetAttribute("OrigTransparency")
                part.Transparency = (o ~= nil) and o or 0
                part:SetAttribute("OrigTransparency", nil)
            end
        end
        if r6Leg and r6Leg:IsA("BasePart") then
            local km = r6Leg:FindFirstChild("KorbloxMesh")
            if km then km:Destroy() end
            local hex = r6Leg:GetAttribute("OrigColor")
            if hex then
                r6Leg.Color = Color3.fromHex(hex)
                r6Leg:SetAttribute("OrigColor", nil)
            end
        end
        return true, "Korblox dimatikan"
    end

    local function registerPreset(key, label)
        CreateToggle(PresetSection, label, false, function(state)
            if active[key] == state then return end
            active[key] = state
            task.spawn(function()
                local ok, msg
                if key == "Headless" then ok, msg = applyHeadless(state)
                elseif key == "Korblox" then ok, msg = applyKorblox(state)
                else ok, msg = applyPresetAccessory(key, state) end
                ShowToast("Preset", tostring(msg))
            end)
        end)
    end
    registerPreset("DelinquentDemon", "Delinquent Demon")
    registerPreset("RoyalCrown8Bit", "Royal Crown 8-Bit")
    registerPreset("BarHP8Bit", "8-Bit HP Bar")
    registerPreset("Extra8Bit", "8-Bit Extra")
    registerPreset("Headless", "Headless")
    registerPreset("Korblox", "Korblox Right Leg")

    -- ===== DRAGON WINGS (dari TianHub) =====
    do
        local RunServiceSvc = game:GetService("RunService")
        local V3, W = Vector3.new, Color3.fromRGB
        local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
        local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
        local DW = { on = false, color = W(150, 110, 255), size = 90, folder = nil, conn = nil, extra = {}, token = 0 }

        local function fxPart(p)
            local x = Instance.new("Part")
            x.Anchored = false; x.CanCollide = false; x.CanQuery = false; x.CanTouch = false
            x.Massless = true; x.CastShadow = false
            x.Material = Enum.Material.Neon
            x.TopSurface = Enum.SurfaceType.Smooth; x.BottomSurface = Enum.SurfaceType.Smooth
            x.Size = V3(0.2, 0.2, 0.2)
            for k, v in pairs(p) do x[k] = v end
            return x
        end
        local function fxWedge(color, mat, tr)
            local x = Instance.new("WedgePart")
            x.Anchored = false; x.CanCollide = false; x.CanQuery = false; x.CanTouch = false
            x.Massless = true; x.CastShadow = false
            x.Material = mat or Enum.Material.Neon
            x.Color = color; x.Transparency = tr or 0
            x.TopSurface = Enum.SurfaceType.Smooth; x.BottomSurface = Enum.SurfaceType.Smooth
            return x
        end
        local function newRig(anchor, c0)
            local r = fxPart({ Name = "r", Transparency = 1, Material = Enum.Material.SmoothPlastic })
            r.CFrame = anchor.CFrame * c0
            r.Parent = DW.folder
            local w = Instance.new("Weld")
            w.Part0 = anchor; w.Part1 = r; w.C0 = c0; w.Parent = r
            return r, w
        end
        local function attach(root, p)
            p.Parent = root
            local wc = Instance.new("WeldConstraint")
            wc.Part0 = root; wc.Part1 = p; wc.Parent = p
            return p
        end
        local function tri(root, a, b, c, color, mat, tr, th)
            local cf = root.CFrame
            a, b, c = cf:PointToWorldSpace(a), cf:PointToWorldSpace(b), cf:PointToWorldSpace(c)
            local ab, ac, bc = b - a, c - a, c - b
            local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
            if abd > acd and abd > bcd then c, a = a, c
            elseif acd > bcd and acd > abd then a, b = b, a end
            ab, ac, bc = b - a, c - a, c - b
            local cr = ac:Cross(ab)
            if cr.Magnitude < 1e-4 or bc.Magnitude < 1e-4 then return end
            local right = cr.Unit
            local up = bc:Cross(right).Unit
            local back = bc.Unit
            local height = math.abs(ab:Dot(up))
            th = th or 0.04
            local w1 = fxWedge(color, mat, tr)
            w1.Size = V3(th, math.max(height, 0.01), math.max(math.abs(ab:Dot(back)), 0.01))
            w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
            attach(root, w1)
            local w2 = fxWedge(color, mat, tr)
            w2.Size = V3(th, math.max(height, 0.01), math.max(math.abs(ac:Dot(back)), 0.01))
            w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
            attach(root, w2)
        end
        local function emitter(parent, p)
            local e = Instance.new("ParticleEmitter")
            e.Texture = p.tex or SPARK
            e.Rate = p.rate or 10
            e.Lifetime = NumberRange.new(p.life1 or 1, p.life2 or p.life1 or 1)
            e.Speed = NumberRange.new(p.s1 or 1, p.s2 or p.s1 or 1)
            e.Size = NumberSequence.new(p.size or 0.4, p.size2 or 0)
            e.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, p.t0 or 0.2),
                NumberSequenceKeypoint.new(0.7, p.t1 or 0.5),
                NumberSequenceKeypoint.new(1, 1),
            })
            e.LightEmission = p.glow or 0.8
            e.Color = ColorSequence.new(p.color)
            e.Rotation = NumberRange.new(0, 360)
            local rs = p.rot or 60
            e.RotSpeed = NumberRange.new(-rs, rs)
            local sp = p.spread or 180
            e.SpreadAngle = Vector2.new(sp, sp)
            e.Parent = parent
            return e
        end

        local function buildMembrane(root, side, k, acc, stars)
            local SX, SY = 0.8, 0.85
            -- titik 3D: z naik ke arah ujung sayap supaya lengkung ke belakang (bukan datar)
            local function P(x, y, zz) return V3(x * side * k * SX, y * k * SY, (zz or 0) * k) end
            local Sh = P(0.1, 0, 0)
            local Wr = P(2.1, 1.1, 0.35)
            local Cn = P(4.2, 0.9, 0.7)
            local T = { P(0.2, -0.9, 0.1), P(1.3, -1.9, 0.3), P(2.7, -2.4, 0.5), P(4.1, -2.2, 0.7), P(5.2, -1.4, 0.85) }
            local boneCol, edge = W(20, 12, 36), W(245, 238, 255)
            local h, sat = acc:ToHSV()
            local light = Color3.fromHSV(h, math.clamp(sat - 0.05, 0, 1), 1)
            local dark  = Color3.fromHSV(h, math.clamp(sat + 0.2, 0, 1), 0.72)
            local memMat, memTr, memTh = Enum.Material.SmoothPlastic, 0.1, 0.07 * k

            local function ball(p, d, col, mat)
                local b = fxPart({ Shape = Enum.PartType.Ball, Size = V3(d, d, d), Color = col, Material = mat })
                b.CFrame = root.CFrame * CFrame.new(p)
                attach(root, b)
            end
            -- batang silinder 3D, ujungnya ditutup bola biar sambungan mulus
            local function bar(a, b, col, th, mat, caps)
                local d = b - a
                if d.Magnitude < 1e-3 then return end
                local pt = fxPart({ Shape = Enum.PartType.Cylinder, Size = V3(d.Magnitude, th, th), Color = col,
                    Material = mat, Transparency = 0 })
                pt.CFrame = root.CFrame * CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
                attach(root, pt)
                if caps then ball(a, th * 1.08, col, mat); ball(b, th * 1.08, col, mat) end
            end

            -- tulang utama (tebal, 3D)
            local spike = Wr + V3(0.1 * side * k, 0.95 * k, 0.15 * k)
            bar(Sh, Wr, boneCol, 0.2 * k, Enum.Material.Metal, true)
            bar(Wr, spike, boneCol, 0.13 * k, Enum.Material.Metal, true)
            bar(Wr, Cn, boneCol, 0.15 * k, Enum.Material.Metal, true)
            bar(Cn, T[5], boneCol, 0.1 * k, Enum.Material.Metal, true)

            local function Vt(i)
                local m = (T[i] + T[i + 1]) / 2
                return m + (Wr - m).Unit * 0.8 * k
            end

            -- membran: warna naik pelan dari gelap (pangkal) ke terang (ujung), bukan belang-belang
            local function panel(a, b, c, u)
                tri(root, a, b, c, dark:Lerp(light, u), memMat, memTr, memTh)
            end
            panel(Sh, T[1], Wr, 0.15)
            for i = 1, 4 do
                local v = Vt(i)
                local u = 0.25 + 0.18 * i
                panel(Wr, T[i], v, u)
                panel(Wr, v, T[i + 1], u)
            end
            panel(Wr, T[5], Cn, 0.9)

            -- jari-jari tulang ke tiap ujung
            for _, t in ipairs(T) do bar(Wr, t, boneCol, 0.09 * k, Enum.Material.Metal, true) end
            -- tepi bergerigi (garis putih tipis, rapi)
            for i = 1, 4 do
                local v = Vt(i)
                bar(T[i], v, edge, 0.05 * k, Enum.Material.Neon, false)
                bar(v, T[i + 1], edge, 0.05 * k, Enum.Material.Neon, false)
            end

            local rnd = Random.new(7 + side)
            for _ = 1, 22 do
                local i = rnd:NextInteger(1, 4)
                local a, b = rnd:NextNumber(), rnd:NextNumber()
                if a + b > 1 then a, b = 1 - a, 1 - b end
                local pos = Wr + (T[i] - Wr) * a + (T[i + 1] - Wr) * b
                local sz = rnd:NextNumber(0.04, 0.08) * k
                local st = fxPart({ Shape = Enum.PartType.Ball, Size = V3(sz, sz, sz), Color = Color3.new(1, 1, 1), Transparency = 0.3 })
                st.CFrame = root.CFrame * CFrame.new(pos + V3(0, 0, 0.06 * k))
                attach(root, st)
                stars[#stars + 1] = st
            end

            local box = fxPart({ Size = V3(6 * k, 4.5 * k, 1.2), Transparency = 1, Material = Enum.Material.SmoothPlastic })
            box.CFrame = root.CFrame * CFrame.new(side * 2.4 * k, -0.6 * k, 0.4 * k)
            attach(root, box)
            local lightAcc = acc:Lerp(Color3.new(1, 1, 1), 0.45)
            emitter(box, { color = lightAcc, rate = 9, life1 = 3, life2 = 5, s1 = 0.1, s2 = 0.4, size = 0.1, size2 = 0.1, t0 = 0.25, t1 = 0.45, glow = 1, rot = 20 })
            emitter(box, { color = W(255, 255, 255), rate = 5, life1 = 3, life2 = 5, s1 = 0.05, s2 = 0.3, size = 0.07, size2 = 0.07, t0 = 0.3, t1 = 0.5, glow = 1, rot = 0 })
            emitter(box, { color = acc, tex = SMOKE, rate = 1.5, life1 = 3, life2 = 4.5, s1 = 0.1, s2 = 0.3, size = 3, size2 = 5, t0 = 0.88, t1 = 0.95, glow = 0.3, rot = 10 })
        end

        local function destroyWings()
            if DW.conn then DW.conn:Disconnect(); DW.conn = nil end
            if DW.folder then pcall(function() DW.folder:Destroy() end); DW.folder = nil end
            for _, o in ipairs(DW.extra) do pcall(function() o:Destroy() end) end
            DW.extra = {}
        end

        local function buildWings()
            destroyWings()
            if not DW.on then return end
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not (char and hum and hrp) then return end
            local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or hrp
            DW.folder = Instance.new("Folder")
            DW.folder.Name = "TianDragonWings"
            DW.folder.Parent = workspace
            local k = DW.size / 100
            local tz = torso.Size.Z / 2 + 0.06
            local rigs, stars = {}, {}
            for _, side in ipairs({ 1, -1 }) do
                local base = CFrame.new(side * 0.3, 0.45, tz)
                local root, w = newRig(torso, base)
                buildMembrane(root, side, k, DW.color, stars)
                rigs[#rigs + 1] = { w = w, side = side, base = base }
            end
            local light = Instance.new("PointLight")
            light.Color = DW.color; light.Range = 14; light.Brightness = 1.2; light.Shadows = false
            light.Parent = torso
            DW.extra[#DW.extra + 1] = light

            local speed, amp, sweep, flapAmt = 0.62, 0.10, 0.12, 0.62
            local ph = 0
            local function wave(p) return math.sin(p) + 0.16 * math.sin(2 * p + 0.8) end
            local t0 = os.clock()
            DW.conn = RunServiceSvc.RenderStepped:Connect(function(dt)
                dt = math.min(dt or 0.016, 0.05)
                local t = os.clock() - t0
                for i, st in ipairs(stars) do
                    if st.Parent then st.Transparency = 0.1 + 0.6 * (0.5 + 0.5 * math.sin(t * 3 + i * 1.7)) end
                end
                ph = ph + dt * speed * 2 * math.pi
                local breathe = math.sin(t * 1.3) * 0.014 + math.sin(t * 0.7) * 0.01
                local a = sweep + wave(ph) * amp + breathe
                local al = 1 - math.exp(-dt * 24)
                for _, r in ipairs(rigs) do
                    local goal = r.base * CFrame.Angles(0, -r.side * a, r.side * wave(ph) * flapAmt * 0.5)
                    r.cur = r.cur and r.cur:Lerp(goal, al) or goal
                    if r.w.Parent then r.w.C0 = r.cur end
                end
            end)
        end

        local function rebuildSoon()
            DW.token = DW.token + 1
            local my = DW.token
            task.delay(0.15, function()
                if DW.token == my then pcall(buildWings) end
            end)
        end

        CreateToggle(PresetSection, "Dragon Wings", false, function(state)
            DW.on = state
            if state then rebuildSoon() else DW.token = DW.token + 1; destroyWings() end
        end)
        CreateColorPicker(PresetSection, "Dragon Wings Color", DW.color, function(c)
            DW.color = c
            if DW.on then rebuildSoon() end
        end)

        LocalPlayer.CharacterAdded:Connect(function()
            destroyWings()
            if DW.on then task.wait(1.8); rebuildSoon() end
        end)
    end

    -- Pasang ulang preset yang aktif setelah respawn.
    LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1.5)
        for key in pairs(PRESET_ACCESSORIES) do
            if active[key] then pcall(applyPresetAccessory, key, true) end
        end
        if active.Headless then pcall(applyHeadless, true) end
        if active.Korblox then pcall(applyKorblox, true) end
    end)
end, function(e) logQuiet("[TianHub] preset avatar error: " .. tostring(e)) end)


local VisualCamera = CreateSection(VisualTab, "FIELD OF VIEW", false)

-- Custom FOV and Lock FOV are independent toggles; Lock FOV takes priority.
local cameraFovState = {
    CustomEnabled = false,
    CustomValue = 70,
    LockEnabled = false,
    LockValue = 80,
    OriginalByCamera = setmetatable({}, { __mode = "k" }),
}

CreateToggle(VisualCamera, "Custom FOV", false, function(enabled)
    cameraFovState.CustomEnabled = enabled and true or false
end)
CreateSlider(VisualCamera, "FOV", 40, 120, 70, " deg", function(v)
    cameraFovState.CustomValue = math.clamp(tonumber(v) or 70, 40, 120)
end)

CreateToggle(VisualCamera, "Lock FOV", false, function(enabled)
    cameraFovState.LockEnabled = enabled and true or false
end)
CreateSlider(VisualCamera, "Lock FOV Value", 40, 120, 80, " deg", function(v)
    cameraFovState.LockValue = math.clamp(tonumber(v) or 80, 40, 120)
end)

-- Re-apply camera settings each frame because some games overwrite them.
pcall(function() RunService:UnbindFromRenderStep("Tian_CameraControls") end)
RunService:BindToRenderStep("Tian_CameraControls", Enum.RenderPriority.Last.Value + 2, function()
    local cam = workspace.CurrentCamera
    if not cam then return end

    local targetFov
    if cameraFovState.LockEnabled then
        targetFov = cameraFovState.LockValue
    elseif cameraFovState.CustomEnabled then
        targetFov = cameraFovState.CustomValue
    end

    if targetFov then
        if cameraFovState.OriginalByCamera[cam] == nil then
            cameraFovState.OriginalByCamera[cam] = cam.FieldOfView
        end
        if math.abs(cam.FieldOfView - targetFov) > 0.05 then
            cam.FieldOfView = targetFov
        end
    elseif next(cameraFovState.OriginalByCamera) ~= nil then
        for savedCamera, originalFov in pairs(cameraFovState.OriginalByCamera) do
            if savedCamera then
                pcall(function() savedCamera.FieldOfView = originalFov end)
            end
            cameraFovState.OriginalByCamera[savedCamera] = nil
        end
    end
end)

-- Crosshair overlay with compact controls, styled to match TianHub.
xpcall(function()
    local Crosshair = { Enabled = false, Style = "Dot", Size = 8, Thickness = 2, OffsetX = 0, OffsetY = 0, Color = Color3.fromRGB(255, 255, 255), Gui = nil, Parts = {} }
    local function clearCrosshair()
        if Crosshair.Gui then pcall(function() Crosshair.Gui:Destroy() end) end
        Crosshair.Gui = nil
        Crosshair.Parts = {}
    end
    local function makeCrosshair()
        clearCrosshair()
        if not Crosshair.Enabled then return end
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianCrosshairUI"
        gui.IgnoreGuiInset = true
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 999
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = CoreGui
        Crosshair.Gui = gui
        local function frame(size, position)
            local f = Instance.new("Frame")
            f.BorderSizePixel = 0
            f.BackgroundColor3 = Crosshair.Color
            f.AnchorPoint = Vector2.new(0.5, 0.5)
            f.Size = size
            f.Position = position
            f.ZIndex = 999
            f.Parent = gui
            table.insert(Crosshair.Parts, f)
            return f
        end
        local center = UDim2.new(0.5, Crosshair.OffsetX, 0.5, Crosshair.OffsetY)
        if Crosshair.Style == "Plus" then
            frame(UDim2.fromOffset(Crosshair.Size * 2, Crosshair.Thickness), center)
            frame(UDim2.fromOffset(Crosshair.Thickness, Crosshair.Size * 2), center)
        elseif Crosshair.Style == "Circle" then
            local f = frame(UDim2.fromOffset(Crosshair.Size * 2, Crosshair.Size * 2), center)
            f.BackgroundTransparency = 1
            local stroke = Instance.new("UIStroke")
            stroke.Color = Crosshair.Color
            stroke.Thickness = Crosshair.Thickness
            stroke.Parent = f
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = f
        else
            local f = frame(UDim2.fromOffset(Crosshair.Size, Crosshair.Size), center)
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = f
        end
    end
    local function refreshCrosshair()
        if not Crosshair.Enabled then clearCrosshair(); return end
        makeCrosshair()
    end
    local CrosshairSection = CreateSection(VisualTab, "CROSSHAIR", false)
    CreateToggle(CrosshairSection, "Enable Crosshair", false, function(v)
        Crosshair.Enabled = v
        refreshCrosshair()
    end)
    TianHubState.CreateDropdown(CrosshairSection, "Crosshair Style", {"Dot", "Plus", "Circle"}, "Dot", function(v)
        Crosshair.Style = v
        refreshCrosshair()
    end)
    CreateSlider(CrosshairSection, "Crosshair Size", 2, 30, 8, " px", function(v)
        Crosshair.Size = tonumber(v) or 8
        refreshCrosshair()
    end)
    CreateSlider(CrosshairSection, "Crosshair Thickness", 1, 8, 2, " px", function(v)
        Crosshair.Thickness = tonumber(v) or 2
        refreshCrosshair()
    end)
    CreateSlider(CrosshairSection, "Crosshair Offset X", -300, 300, 0, " px", function(v)
        Crosshair.OffsetX = tonumber(v) or 0
        refreshCrosshair()
    end)
    CreateSlider(CrosshairSection, "Crosshair Offset Y", -300, 300, 0, " px", function(v)
        Crosshair.OffsetY = tonumber(v) or 0
        refreshCrosshair()
    end)
    CreateColorPicker(CrosshairSection, "Crosshair Color", Crosshair.Color, function(c)
        Crosshair.Color = c
        refreshCrosshair()
    end)
    setConn("Tian_CrosshairCleanup", LocalPlayer.CharacterAdded:Connect(function()
        task.delay(0.5, function() if Crosshair.Enabled then refreshCrosshair() end end)
    end))
end, function(e) logQuiet("[TianHub] crosshair error: " .. tostring(e)) end)

-- ============================================================
-- TIANHUB KILLER INTEGRATION - STAGE 1: INFINITE LUNGE + AIM LOCK
-- Native TianHub controls for the Killer backend.
-- ============================================================
do
    local KillerCombatState = getgenv().TianHub_KillerCombat or {}
    getgenv().TianHub_KillerCombat = KillerCombatState
    KillerCombatState.InfiniteLunge = KillerCombatState.InfiniteLunge == true

    local lungeOriginal = nil
    local lungeCharacter = nil

    local function isTianHubKiller()
        return LocalPlayer and LocalPlayer.Team and string.lower(LocalPlayer.Team.Name) == "killer"
    end

    local function restoreLunge()
        if lungeCharacter and lungeCharacter.Parent and lungeOriginal ~= nil then
            pcall(function() lungeCharacter:SetAttribute("lungeboost", lungeOriginal) end)
        end
        lungeOriginal = nil
        lungeCharacter = nil
    end

    local function updateInfiniteLunge()
        local character = LocalPlayer.Character
        if not character then restoreLunge(); return end
        if not isTianHubKiller() or not KillerCombatState.InfiniteLunge then
            restoreLunge()
            return
        end
        if lungeCharacter ~= character then
            restoreLunge()
            lungeCharacter = character
            lungeOriginal = character:GetAttribute("lungeboost")
            if lungeOriginal == nil then lungeOriginal = 1 end
        end
        if character:GetAttribute("lungeboost") ~= 999999 then
            pcall(function() character:SetAttribute("lungeboost", 999999) end)
        end
    end

    CreateSection(KillerTab, "KILLER COMBAT", false) -- tetap dibuat agar urutan GroupBox tidak berubah
    local killerAttackSection = CreateSection(KillerTab, "KILLER ATTACK", false)
    CreateToggle(killerAttackSection, "Infinite Lunge (Basic Attack)", KillerCombatState.InfiniteLunge, function(value)
        KillerCombatState.InfiniteLunge = value == true
        if not value then restoreLunge() end
    end)

    -- Aim Lock Attack (BARU): tahan M2 / tombol serang -> kunci survivor TERDEKAT (berdasarkan jarak).
    -- Tanpa FOV dan tanpa visibility check: tetap lock walau survivor ketutup tembok.
    local AimLockState = getgenv().TianHub_AimLockV2 or {}
    getgenv().TianHub_AimLockV2 = AimLockState
    AimLockState.Enabled = AimLockState.Enabled == true
    AimLockState.Holding = false
    AimLockState.Strength = tonumber(AimLockState.Strength) or 1
    AimLockState.PredictStrength = tonumber(AimLockState.PredictStrength) or 0.12
    AimLockState.AimPart = AimLockState.AimPart or "HumanoidRootPart"
    AimLockState.LockDistance = tonumber(AimLockState.LockDistance) or 25
    AimLockState.RunId = (AimLockState.RunId or 0) + 1
    local aimRunId = AimLockState.RunId

    -- Matikan sisa aimlock versi lama kalau script pernah dijalankan sebelumnya.
    pcall(function()
        local old = getgenv().TianHub_AimLockAttack
        if old then old.Enabled = false; old.Holding = false end
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local oldFov = pg and pg:FindFirstChild("TianHub_AimLock_FOV")
        if oldFov then oldFov:Destroy() end
    end)

    local CurrentAimAttackButton
    local AimAttackPaths = {
        "Slasher-mob.Controls.attack",
        "Masked-mob.Controls.attack",
        "Killer-mob.Controls.attack",
        "Hidden-mob.Controls.attack",
    }

    local function GetAimAttackButton()
        for _, path in ipairs(AimAttackPaths) do
            local current = LocalPlayer:FindFirstChild("PlayerGui")
            for segment in string.gmatch(path, "[^%.]+") do
                current = current and current:FindFirstChild(segment)
            end
            if current and current:IsA("GuiObject") then return current end
        end
        return nil
    end

    -- Survivor yang lagi knock (downed), digantung di hook, atau digendong killer: jangan di-lock.
    local function IsAimBlocked(char)
        if char:GetAttribute("Knocked") == true
                or char:GetAttribute("IsHooked") == true
                or char:GetAttribute("IsCarried") == true then
            return true
        end
        local st = char:GetAttribute("State")
        if st == "Downed" or st == "Dead" or st == "Hooked" then return true end
        return false
    end

    -- Survivor terdekat (jarak dari karakter kita) dalam Max Lock Distance. Tidak cek tembok.
    -- Survivor yang knock / di hook / digendong dilewati.
    local function GetNearestAimTarget()
        local camera = workspace.CurrentCamera
        if not camera then return nil end
        local myChar = LocalPlayer.Character
        local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
        local origin = myRoot and myRoot.Position or camera.CFrame.Position
        local closest, shortest = nil, AimLockState.LockDistance
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Team
                    and string.find(string.lower(player.Team.Name), "survivor", 1, true)
                    and player.Character then
                local char = player.Character
                local humanoid = char:FindFirstChildOfClass("Humanoid")
                local root = char:FindFirstChild("HumanoidRootPart")
                local part = char:FindFirstChild(AimLockState.AimPart) or root
                if part and root and humanoid and humanoid.Health > 0 and not IsAimBlocked(char) then
                    local distance = (root.Position - origin).Magnitude
                    if distance <= shortest then
                        shortest, closest = distance, part
                    end
                end
            end
        end
        return closest
    end

    -- FIX: jalan SETELAH camera script game (Camera priority + 1), kalau ga kameranya ditimpa lagi
    pcall(function() RunService:UnbindFromRenderStep("TianHub_AimLock_Render") end)
    RunService:BindToRenderStep("TianHub_AimLock_Render", Enum.RenderPriority.Camera.Value + 1, function()
        if not AimLockState.Enabled or not AimLockState.Holding then return end
        local ok, err = pcall(function()
            local camera = workspace.CurrentCamera
            if not camera then return end
            local target = GetNearestAimTarget()
            if not target then return end
            local targetPosition = target.Position + target.AssemblyLinearVelocity * AimLockState.PredictStrength
            local desired = CFrame.new(camera.CFrame.Position, targetPosition)
            camera.CFrame = camera.CFrame:Lerp(desired, math.clamp(AimLockState.Strength, 0.1, 1))
        end)
        if not ok then logQuiet("[TianHub AimLock] " .. tostring(err)) end
    end)

    setConn("TianHub_AimLock_InputBegan", UserInputService.InputBegan:Connect(function(input)
        -- FIX: jangan skip kalau M2 sudah "diproses" game (tombol serang killer sering ke-sink)
        if UserInputService:GetFocusedTextBox() then return end
        if input.UserInputType == Enum.UserInputType.MouseButton2 and AimLockState.Enabled then
            AimLockState.Holding = true
        end
    end))
    setConn("TianHub_AimLock_InputEnded", UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton2 then
            AimLockState.Holding = false
        end
    end))

    -- Dukungan tombol serang di HP (touch).
    task.spawn(function()
        while AimLockState.RunId == aimRunId do
            task.wait(1)
            local button = GetAimAttackButton()
            if button and button ~= CurrentAimAttackButton then
                CurrentAimAttackButton = button
                setConn("TianHub_AimLock_TouchBegan", button.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Touch and AimLockState.Enabled then
                        AimLockState.Holding = true
                    end
                end))
                setConn("TianHub_AimLock_TouchEnded", button.InputEnded:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.Touch then
                        AimLockState.Holding = false
                    end
                end))
            end
        end
    end)

    local AimFloat
    local function AimLockLabel() return AimLockState.Enabled and "AIM LOCK ON" or "AIM LOCK OFF" end
    CreateToggle(killerAttackSection, "Enable Aim Lock", AimLockState.Enabled, function(value)
        AimLockState.Enabled = value == true
        if not value then AimLockState.Holding = false end
        if AimFloat then AimFloat.SetText(AimLockLabel()) end
        if value then TianHub_Notify("Aim Lock", "Hold M2 / attack button to lock", 2) end
    end)
    CreateToggle(killerAttackSection, "Show Aim Lock Floating Button", false, function(on)
        if AimFloat then AimFloat.Destroy(); AimFloat = nil end
        if not on then return end
        AimFloat = TianHubState.MakeFloat("TianAimLockButton", AimLockLabel(), UDim2.new(0.85, 0, 0.55, 0), function()
            local reg = ToggleRegistry["enable_aim_lock"]
            if reg and reg.setState then
                reg.setState(not AimLockState.Enabled, true)
            else
                AimLockState.Enabled = not AimLockState.Enabled
                if not AimLockState.Enabled then AimLockState.Holding = false end
            end
            if AimFloat then AimFloat.SetText(AimLockLabel()) end
        end, false, nil, true)
    end)
    TianHubState.CreateDropdown(killerAttackSection, "Aim Part", {"Head", "HumanoidRootPart", "UpperTorso", "Torso"}, AimLockState.AimPart, function(value)
        AimLockState.AimPart = type(value) == "table" and value[1] or value or "HumanoidRootPart"
    end)
    CreateSlider(killerAttackSection, "Max Lock Distance", 10, 300, AimLockState.LockDistance, " studs", function(value)
        AimLockState.LockDistance = math.clamp(tonumber(value) or 25, 10, 300)
    end, 0)
    CreateSlider(killerAttackSection, "Aim Smoothness", 0.1, 1, AimLockState.Strength, "", function(value)
        AimLockState.Strength = math.clamp(tonumber(value) or 1, 0.1, 1)
    end, 2)
    CreateSlider(killerAttackSection, "Prediction Strength", 0, 1, AimLockState.PredictStrength, "", function(value)
        AimLockState.PredictStrength = math.clamp(tonumber(value) or 0.12, 0, 1)
    end, 2)

    setConn("TianHub_KillerCombatStage1", RunService.Heartbeat:Connect(function()
        local ok, err = pcall(function()
            updateInfiniteLunge()
        end)
        if not ok then logQuiet("[TianHub Killer Stage 1] " .. tostring(err)) end
    end))
    setConn("TianHub_KillerCombatCharacter", LocalPlayer.CharacterRemoving:Connect(function(character)
        if lungeCharacter == character then restoreLunge() end
    end))
end

-- ============================================================
-- TIANHUB KILLER INTEGRATION - STAGE 2: COUNTER AUTO PARRY
-- Adapted from the integrated animation set and behavior.
-- Uses native TianHub controls; does not create a second GUI.
-- ============================================================
do
    local CounterState = getgenv().TianHub_KillerCounter or {}
    getgenv().TianHub_KillerCounter = CounterState
    CounterState.Enabled = CounterState.Enabled == true

    -- Exact attack animation IDs used by TianHub Counter Auto Parry.
    local CounterParryAnimIds = {
        "78432063483146", "121216847022485", "74968262036854",
        "132817836308238", "82666958311998", "111920872708571",
        "106871536134254", "109402730355822", "130593238885843",
        "138720291317243", "139369275981139", "133963973694098",
        "78935059863801", "118907603246885", "135002183282873",
        "113255068724446", "129784271201071", "105374834496520",
        "117070354890871", "115244153053858", "110355011987939",
        "117042998468241", "122812055447896",
    }

    local function isCounterKiller()
        local team = LocalPlayer and LocalPlayer.Team
        return team ~= nil and string.find(string.lower(team.Name), "killer", 1, true) ~= nil
    end

    local function hasNearbySurvivor(root)
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Team
                    and string.find(string.lower(player.Team.Name), "survivor", 1, true) then
                local character = player.Character
                local targetRoot = character and character:FindFirstChild("HumanoidRootPart")
                if targetRoot and (root.Position - targetRoot.Position).Magnitude <= 15 then
                    return true
                end
            end
        end
        return false
    end

    local function playCounterAnimation()
        local character = LocalPlayer.Character
        if not character then return end
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if not animator then return end

        local id = CounterParryAnimIds[math.random(1, #CounterParryAnimIds)]
        local animation = Instance.new("Animation")
        animation.AnimationId = "rbxassetid://" .. id

        local track
        local ok = pcall(function()
            track = animator:LoadAnimation(animation)
            track:Play(0)
            track:AdjustWeight(0)
            task.wait(0.05)
            track:Stop(0)
        end)
        if track then pcall(function() track:Destroy() end) end
        animation:Destroy()
        if not ok then return end
    end

    local counterSection = CreateSection(KillerTab, "COUNTER AUTO PARRY", false)
    CreateToggle(counterSection, "Counter Auto Parry", CounterState.Enabled, function(value)
        CounterState.Enabled = value == true
        if CounterState.Enabled then
            TianHub_Notify("Counter Auto Parry", "Enabled", 2)
        end
    end)

    -- One persistent worker prevents duplicate loops if the script is re-executed.
    if not CounterState.WorkerStarted then
        CounterState.WorkerStarted = true
        task.spawn(function()
            while true do
                task.wait(0.5)
                if CounterState.Enabled and isCounterKiller() then
                    local character = LocalPlayer.Character
                    local root = character and character:FindFirstChild("HumanoidRootPart")
                    if root and hasNearbySurvivor(root) then
                        playCounterAnimation()
                    end
                end
            end
        end)
    end
end

-- ============================================================
-- TIANHUB KILLER INTEGRATION - STAGE 3
-- Ported Killer modules from the integrated source.
-- Stage 1 Infinite Lunge and Stage 2 Counter Auto Parry
-- remain single-instance and are intentionally not recreated here.
-- ============================================================
do
    local State = getgenv().TianHub_KillerStage3 or {}
    getgenv().TianHub_KillerStage3 = State
    State.AntiBlind = State.AntiBlind == true
    State.DestroyPallets = State.DestroyPallets == true
    State.UnlockCarry = State.UnlockCarry == true
    State.AutoStalk = State.AutoStalk == true
    State.AutoHook = State.AutoHook == true
    State.DropAllPallet = State.DropAllPallet == true
    State.BlockAllVault = State.BlockAllVault == true
    State.AutoStalkRange = math.clamp(tonumber(State.AutoStalkRange) or 150, 20, 500)
    State.MaskedPower = State.MaskedPower or "Cobra"

    local function isKiller()
        return TianHub_IsKiller(LocalPlayer)
    end
    local function notify(title, message)
        pcall(function() TianHub_Notify(title, message, 2) end)
    end
    local function findRemote(...)
        local node = ReplicatedStorage:FindFirstChild("Remotes")
        for _, name in ipairs({...}) do
            node = node and node:FindFirstChild(name)
        end
        return node
    end

    -- Anti Blind: preserve the existing GotBlinded remote interception behavior.
    local function setupAntiBlind()
        if State.AntiBlindHooked or type(getrawmetatable) ~= "function"
                or type(newcclosure) ~= "function" or type(getnamecallmethod) ~= "function"
                or type(checkcaller) ~= "function" then return end
        local gotBlinded = findRemote("Items", "Flashlight", "GotBlinded")
        if not gotBlinded then return end
        local ok, mt = pcall(getrawmetatable, game)
        if not ok or not mt then return end
        pcall(function()
            if setreadonly then setreadonly(mt, false) end
            local old = mt.__namecall
            mt.__namecall = newcclosure(function(self, ...)
                if State.AntiBlind and not checkcaller() and self == gotBlinded
                        and getnamecallmethod() == "FireServer" and isKiller() then
                    return nil
                end
                return old(self, ...)
            end)
            if setreadonly then setreadonly(mt, true) end
            State.AntiBlindHooked = true
        end)
    end

    -- Destroy Pallet: preserving the existing tagged-point and remote sequence.
    local breakingPallet = false
    local CollectionService = game:GetService("CollectionService")
    local function destroyNearestPallet()
        if not State.DestroyPallets or not isKiller() or breakingPallet then return end
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root then return end
        if char:GetAttribute("IsStunned") or char:GetAttribute("isStunned")
                or char:GetAttribute("Immobile") or char:GetAttribute("immobile")
                or char:GetAttribute("IsCarrying") or char:GetAttribute("isCarrying") then return end
        local check = char:FindFirstChild("CheckInterractable")
        if check and (check:GetAttribute("action") or check:GetAttribute("Action")) then return end
        local nearest, nearestDistance
        for _, point in ipairs(CollectionService:GetTagged("PalletPointSlide")) do
            if point:IsA("BasePart") and not CollectionService:HasTag(point, "doing action") then
                local distance = (point.Position - root.Position).Magnitude
                if distance <= 6 and (not nearestDistance or distance < nearestDistance) then
                    nearest, nearestDistance = point, distance
                end
            end
        end
        if not nearest then return end
        breakingPallet = true
        task.spawn(function()
            pcall(function()
                local remotes = ReplicatedStorage:FindFirstChild("Remotes")
                local jason = remotes and remotes:FindFirstChild("Pallet") and remotes.Pallet:FindFirstChild("Jason")
                local destroy = jason and jason:FindFirstChild("Destroy-Global")
                local commit = jason and jason:FindFirstChild("PalletBreakCommit")
                if destroy and destroy:IsA("RemoteEvent") then destroy:FireServer(nearest) end
                if commit and commit:IsA("RemoteEvent") then commit:FireServer(nearest) end
            end)
            task.wait(0.2)
            local started = os.clock()
            while char.Parent and (char:GetAttribute("Immobile") or char:GetAttribute("immobile")) do
                if os.clock() - started > 3 then break end
                task.wait(0.1)
            end
            breakingPallet = false
        end)
    end

    -- Unlock skill while carrying: original IsCarrying attribute override.
    local function setupCarryHook()
        if State.CarryHooked or type(getrawmetatable) ~= "function"
                or type(newcclosure) ~= "function" or type(getnamecallmethod) ~= "function"
                or type(checkcaller) ~= "function" then return end
        local ok, mt = pcall(getrawmetatable, game)
        if not ok or not mt then return end
        pcall(function()
            if setreadonly then setreadonly(mt, false) end
            local old = mt.__namecall
            mt.__namecall = newcclosure(function(self, ...)
                local method = getnamecallmethod()
                local args = {...}
                if State.UnlockCarry and not checkcaller() and method == "GetAttribute"
                        and args[1] == "IsCarrying" then return false end
                return old(self, ...)
            end)
            if setreadonly then setreadonly(mt, true) end
            State.CarryHooked = true
        end)
    end

    -- Masked Power selector and actions use the existing game remote names.
    local maskedPowers = {"Cobra", "Richter", "Brandon", "Rabbit", "Alex", "Tony"}
    local function maskedAction(action)
        local event = findRemote("Killers", "Masked", action)
        if not event then notify("Select Masked Power", action .. " remote not found"); return end
        pcall(function()
            if action == "Activatepower" then event:FireServer(State.MaskedPower)
            else event:FireServer() end
        end)
        notify("Select Masked Power", action == "Activatepower" and ("Activated: " .. State.MaskedPower) or "Deactivated")
    end

    -- ===== KILLER ABILITIES: kode asli TianHub (KA_*) =====
    local function KA_IsSurvivor(plr)
        if not plr or not plr.Team or not plr.Team.Name then return false end
        return string.find(string.lower(plr.Team.Name), "survivor", 1, true) ~= nil
    end
    local function KA_GetClosestSurvivor(range, minHealth)
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return nil end
        local closest, shortest = nil, (range or math.huge)
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and KA_IsSurvivor(plr) then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                if hum and hrp and hum.Health > (minHealth or 30) then
                    local d = (hrp.Position - root.Position).Magnitude
                    if d <= shortest then shortest = d; closest = plr end
                end
            end
        end
        return closest
    end

    local stalkConnection
    local function setAutoStalk(enabled)
        State.AutoStalk = enabled == true
        if stalkConnection then pcall(function() stalkConnection:Disconnect() end); stalkConnection = nil end
        if not State.AutoStalk then return end
        stalkConnection = RunService.Heartbeat:Connect(function()
            if not State.AutoStalk then return end
            if not isKiller() then return end
            local target = KA_GetClosestSurvivor(State.AutoStalkRange, 30)
            if not target or not target.Character then return end
            local stalkEvent = ReplicatedStorage:FindFirstChild("Remotes", true)
                and ReplicatedStorage.Remotes:FindFirstChild("Killers", true)
                and ReplicatedStorage.Remotes.Killers:FindFirstChild("Stalker", true)
                and ReplicatedStorage.Remotes.Killers.Stalker:FindFirstChild("StartStalking")
            if stalkEvent then pcall(function() stalkEvent:FireServer(target) end) end
        end)
    end

    local lastDropAllPallet = 0
    local function dropAllPallets()
        if not State.DropAllPallet then return end
        if not isKiller() then return end
        local now = tick()
        if now - lastDropAllPallet < 2 then return end
        lastDropAllPallet = now
        pcall(function()
            local remotes = ReplicatedStorage:FindFirstChild("Remotes")
            local palletFold = remotes and remotes:FindFirstChild("Pallet")
            local dropEvent = palletFold and palletFold:FindFirstChild("PalletDropEvent")
            if not dropEvent then return end
            local map = workspace:FindFirstChild("Map")
            if not map then return end
            for _, obj in ipairs(map:GetDescendants()) do
                if obj.Name == "Palletwrong" and (obj:IsA("Model") or obj:IsA("Folder")) then
                    local target = obj:FindFirstChild("PalletPointSlide") or obj:FindFirstChild("PalletPoint")
                    if target then pcall(function() dropEvent:FireServer(target) end) end
                end
            end
        end)
    end

    local function blockAllVaults()
        if not State.BlockAllVault then return end
        local VaultEvent = ReplicatedStorage:FindFirstChild("Remotes")
            and ReplicatedStorage.Remotes:FindFirstChild("Window")
            and ReplicatedStorage.Remotes.Window:FindFirstChild("VaultEvent")
        if not VaultEvent then return end
        local map = workspace:FindFirstChild("Map")
        if not map then return end
        for _, trigger in ipairs(map:GetDescendants()) do
            if trigger.Name == "VaultTrigger" then
                pcall(function() VaultEvent:FireServer(trigger, true) end)
            end
        end
    end

    -- Auto Hook: retain original target/hook discovery and remote sequence.
    local autoHookBusy = false
    local function doAutoHook()
        if not State.AutoHook or not isKiller() or autoHookBusy then return end
        local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        local map = workspace:FindFirstChild("Map")
        if not map then return end
        local hooks = {}
        for _, obj in ipairs(map:GetDescendants()) do
            if obj:IsA("Model") and obj.Name == "Hook" then
                local part = obj:FindFirstChild("HookPoint") or obj:FindFirstChild("HookHitbox") or obj:FindFirstChildWhichIsA("BasePart", true)
                if part then hooks[#hooks + 1] = {model = obj, part = part} end
            end
        end
        if #hooks == 0 then return end
        local targetRoot, targetChar, targetDistance
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Team and string.find(string.lower(player.Team.Name), "survivor", 1, true) and player.Character then
                local char = player.Character
                local root = char:FindFirstChild("HumanoidRootPart")
                local hum = char:FindFirstChildOfClass("Humanoid")
                local pct = hum and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
                if root and hum and pct > 0 and pct <= 0.25 and char:GetAttribute("IsCarried") ~= true then
                    local onHook = false
                    for _, hook in ipairs(hooks) do
                        if (hook.part.Position - root.Position).Magnitude < 6 then onHook = true; break end
                    end
                    local distance = (root.Position - myRoot.Position).Magnitude
                    if not onHook and (not targetDistance or distance < targetDistance) then
                        targetRoot, targetChar, targetDistance = root, char, distance
                    end
                end
            end
        end
        if not targetRoot then return end
        local nearestHook, hookDistance
        for _, hook in ipairs(hooks) do
            local distance = (hook.part.Position - targetRoot.Position).Magnitude
            if not hookDistance or distance < hookDistance then nearestHook, hookDistance = hook, distance end
        end
        if not nearestHook then return end
        autoHookBusy = true
        task.spawn(function()
            local carry = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Carry")
            local carryEvent = carry and carry:FindFirstChild("CarrySurvivorEvent")
            local hookEvent = carry and carry:FindFirstChild("HookEvent")
            local hookCommit = carry and carry:FindFirstChild("HookCommit")
            pcall(function() myRoot.CFrame = CFrame.new(targetRoot.Position + Vector3.new(0, 3, 0), targetRoot.Position) end)
            task.wait(0.2)
            pcall(function() if carryEvent then carryEvent:FireServer(targetChar) end end)
            task.wait(0.5)
            local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if root then
                pcall(function() root.CFrame = CFrame.new(nearestHook.part.Position + Vector3.new(0, 3, 0)) end)
                task.wait(0.3)
                local point = nearestHook.model:FindFirstChild("HookPoint") or nearestHook.model:FindFirstChild("HookHitbox") or nearestHook.part
                pcall(function() if hookEvent then hookEvent:FireServer(point) end; if hookCommit then hookCommit:FireServer(point) end end)
            end
            task.wait(1)
            autoHookBusy = false
        end)
    end

    local antiBlindSection = CreateSection(KillerTab, "ANTI BLIND", false)
    CreateToggle(antiBlindSection, "Anti Blind (Flashlight)", State.AntiBlind, function(value)
        State.AntiBlind = value == true
        if State.AntiBlind then setupAntiBlind(); notify("Anti Blind", "Enabled") end
    end)

    local palletSection = CreateSection(KillerTab, "DESTROY PALLET", false)
    CreateToggle(palletSection, "Auto Destroy Pallet", State.DestroyPallets, function(value)
        State.DestroyPallets = value == true
        if value then notify("Destroy Pallet", "Enabled") end
    end)

    local maskedSection = CreateSection(KillerTab, "SELECT MASKED POWER", false)
    TianHubState.CreateDropdown(maskedSection, "Masked Power", maskedPowers, State.MaskedPower, function(value)
        State.MaskedPower = type(value) == "table" and value[1] or value
    end)
    CreateButton(maskedSection, "Activate Power", function() maskedAction("Activatepower") end)
    CreateButton(maskedSection, "Deactivate Power", function() maskedAction("Deactivatepower") end)

    local carrySection = CreateSection(KillerTab, "UNLOCK SKILL WHILE CARRYING", false)
    CreateToggle(carrySection, "Unlock Skill While Carrying", State.UnlockCarry, function(value)
        State.UnlockCarry = value == true
        if State.UnlockCarry then setupCarryHook() end
        notify("Unlock Skill While Carrying", State.UnlockCarry and "Enabled" or "Disabled")
    end)

    local abilitySection = CreateSection(KillerTab, "KILLER ABILITIES", false)
    CreateToggle(abilitySection, "Auto Stalk", State.AutoStalk, function(value)
        setAutoStalk(value)
        notify("Auto Stalk", value and "Enabled" or "Disabled")
    end)
    CreateSlider(abilitySection, "Stalk Range", 20, 500, State.AutoStalkRange, "", function(value)
        State.AutoStalkRange = math.clamp(tonumber(value) or 150, 20, 500)
    end, 0)
    CreateToggle(abilitySection, "Drop All Pallet", State.DropAllPallet, function(value)
        State.DropAllPallet = value == true
        notify("Drop All Pallet", value and "Enabled" or "Disabled")
    end)
    CreateToggle(abilitySection, "Block All Vault", State.BlockAllVault, function(value)
        State.BlockAllVault = value == true
        notify("Block All Vault", value and "Enabled" or "Disabled")
    end)
    CreateButton(abilitySection, "Drop Pallets", function()
        lastDropAllPallet = 0; pcall(dropAllPallets)
    end)
    CreateButton(abilitySection, "Block Vaults", function()
        pcall(blockAllVaults)
    end)
    CreateButton(abilitySection, "Unblock Vaults", function()
        local VaultCompleteEvent = ReplicatedStorage:FindFirstChild("Remotes")
            and ReplicatedStorage.Remotes:FindFirstChild("Window")
            and ReplicatedStorage.Remotes.Window:FindFirstChild("VaultCompleteEvent")
        if not VaultCompleteEvent then return end
        local count = 0
        local map = workspace:FindFirstChild("Map"); if not map then return end
        for _, trigger in ipairs(map:GetDescendants()) do
            if trigger.Name == "VaultPointInUse" then
                local vaultParent = trigger.Parent
                if vaultParent then
                    pcall(function()
                        VaultCompleteEvent:FireServer(vaultParent, false)
                        count = count + 1
                    end)
                end
            end
        end
        notify("Block Vault", "Unblock " .. count .. " vaults!")
    end)

    local hookSection = CreateSection(KillerTab, "AUTO HOOK", false)
    CreateToggle(hookSection, "Auto Hook", State.AutoHook, function(value)
        State.AutoHook = value == true
        notify("Auto Hook", State.AutoHook and "Enabled" or "Disabled")
    end)


    -- ============================================================
    -- AUTO PICKUP (killer)
    -- ============================================================
    State.AutoPickup = false
    State.PickupRange = 100

    local mapCache = { hooks = {}, at = 0 }
    local function refreshMapCache()
        local now = os.clock()
        if now - mapCache.at < 5 then return end
        mapCache.at = now
        local map = workspace:FindFirstChild("Map")
        if not map then mapCache.hooks = {}; return end
        local hooks = {}
        for _, obj in ipairs(map:GetDescendants()) do
            if obj:IsA("Model") and obj.Name == "Hook" then hooks[#hooks + 1] = obj end
        end
        mapCache.hooks = hooks
    end

    local pickupBusy = false
    local function doAutoPickup()
        if not State.AutoPickup or State.AutoHook or not isKiller() or pickupBusy or autoHookBusy then return end
        local char = LocalPlayer.Character
        local myRoot = char and char:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        if char:GetAttribute("IsCarrying") or char:GetAttribute("isCarrying") then return end
        if char:GetAttribute("IsStunned") or char:GetAttribute("isStunned") then return end
        refreshMapCache()
        local range = tonumber(State.PickupRange) or 100
        local targetRoot, targetChar, targetDist
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Team
                    and string.find(string.lower(player.Team.Name), "survivor", 1, true) and player.Character then
                local c = player.Character
                local root = c:FindFirstChild("HumanoidRootPart")
                local hum = c:FindFirstChildOfClass("Humanoid")
                if root and hum and hum.Health > 0 and c:GetAttribute("IsCarried") ~= true then
                    local pct = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
                    local knocked = c:GetAttribute("IsKnocked") == true or c:GetAttribute("Knocked") == true
                        or c:GetAttribute("Downed") == true or pct <= 0.25
                    if knocked then
                        local onHook = false
                        for _, h in ipairs(mapCache.hooks) do
                            local hp = h:FindFirstChild("HookPoint") or h:FindFirstChild("HookHitbox")
                                or h:FindFirstChildWhichIsA("BasePart", true)
                            if hp and (hp.Position - root.Position).Magnitude < 6 then onHook = true; break end
                        end
                        local d = (root.Position - myRoot.Position).Magnitude
                        if not onHook and d <= range and (not targetDist or d < targetDist) then
                            targetRoot, targetChar, targetDist = root, c, d
                        end
                    end
                end
            end
        end
        if not targetRoot then return end
        pickupBusy = true
        task.spawn(function()
            local carry = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Carry")
            local carryEvent = carry and carry:FindFirstChild("CarrySurvivorEvent")
            if targetDist > 8 then
                pcall(function() myRoot.CFrame = CFrame.new(targetRoot.Position + Vector3.new(0, 3, 0), targetRoot.Position) end)
                task.wait(0.2)
            end
            pcall(function() if carryEvent then carryEvent:FireServer(targetChar) end end)
            task.wait(2)
            pickupBusy = false
        end)
    end

    local pickupSection = CreateSection(KillerTab, "AUTO PICKUP", false)
    CreateToggle(pickupSection, "Auto Pickup", false, function(value)
        State.AutoPickup = value == true
        notify("Auto Pickup", State.AutoPickup and "Enabled" or "Disabled")
    end)
    CreateSlider(pickupSection, "Pickup Range", 10, 300, 100, "", function(value)
        State.PickupRange = math.clamp(tonumber(value) or 100, 10, 300)
    end, 0)

    setConn("TianHub_KillerGenPickupWorker", RunService.Heartbeat:Connect(function()
        if not State.AutoPickup then return end
        local now = os.clock()
        if State.LastGP and now - State.LastGP < 0.4 then return end
        State.LastGP = now
        pcall(doAutoPickup)
    end))

    -- One shared worker for Stage 3 toggles; no extra per-feature infinite loops.
    setConn("TianHub_KillerStage3Worker", RunService.Heartbeat:Connect(function()
        if not isKiller() then return end
        if State.DestroyPallets then pcall(destroyNearestPallet) end
        if State.DropAllPallet or State.BlockAllVault then
            local now = os.clock()
            if not State.LastKA or now - State.LastKA >= 0.12 then
                State.LastKA = now
                if State.DropAllPallet then pcall(dropAllPallets) end
                if State.BlockAllVault then pcall(blockAllVaults) end
            end
        end
        if State.AutoHook then
            local now = os.clock()
            if not State.LastHook or now - State.LastHook >= 1 then
                State.LastHook = now
                pcall(doAutoHook)
            end
        end
    end))
end

-- ============================================================
-- TIANHUB KILLER STAGE 4 - REMAINING TIANHUB MODULES
-- Stage 1/2/3 systems above remain the only instances of existing features.
-- New modules below are sourced from the supplied source script.
-- ============================================================
local Stage4IntegrationOK, Stage4IntegrationError = xpcall(function()
    local W = getgenv()
    local VD = W.TianHubKillerState or {}
    W.TianHubKillerState = VD
    local Workspace = workspace
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local LocalPlayer = Players.LocalPlayer
    local function TeamIs(plr, role)
        local name = plr and plr.Team and string.lower(plr.Team.Name or "") or ""
        return string.find(name, string.lower(role), 1, true) ~= nil
    end
    local function GetRole()
        if TeamIs(LocalPlayer, "Killer") then return "Killer" end
        if TeamIs(LocalPlayer, "Survivor") then return "Survivor" end
        return nil
    end
    local function VD_Notify(title, content, duration)
        TianHub_Notify(title, content, duration or 2)
    end

    -- DASH LOCK (HIDDEN): diganti pakai logika Dash Lock dari TianHub (built-in, tanpa loadstring pastefy).
    -- Tiap anim dash Hidden main -> kamera lock ke survivor terdekat selama Duration detik.
    local DL = {
        Enabled = false, Active = false, Duration = 1.5, Freeze = false,
        AnimId = "98163597193511",
    }
    local DL_G = (getgenv and getgenv()) or _G
    local DL_STEP = "TianHub_DashLock_Step"
    local DL_NOTIFY = function(t, m, d) pcall(function() VD_Notify(t, m, d or 2) end) end

    -- Survivor knock / di-hook / digendong tidak di-lock.
    local function DashLock_IsDown(char)
        if char:GetAttribute("Knocked") == true
                or char:GetAttribute("IsHooked") == true
                or char:GetAttribute("IsCarried") == true
                or game:GetService("CollectionService"):HasTag(char, "Knocked") then
            return true
        end
        local st = char:GetAttribute("State")
        return st == "Downed" or st == "Dead" or st == "Hooked"
    end

    local function DashLock_Update()
        if not DL.Enabled or not DL.Active then return end
        local myChar = LocalPlayer.Character
        local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        local target, bestDist = nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Team and string.find(string.lower(plr.Team.Name), "survivor", 1, true) then
                local char = plr.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if root and hum and hum.Health > 0 and not DashLock_IsDown(char) then
                    local d = (myRoot.Position - root.Position).Magnitude
                    if d < bestDist then bestDist, target = d, root end
                end
            end
        end
        if not target then return end
        local cam = workspace.CurrentCamera
        if cam then
            cam.CFrame = CFrame.new(cam.CFrame.Position, target.Position)
        end
        if DL.Freeze then
            local hum = myChar:FindFirstChildOfClass("Humanoid")
            if hum and hum.WalkSpeed ~= 0 then hum.WalkSpeed = 0 end
        end
    end

    local function DashLock_SetActive(active)
        active = active and true or false
        if active == DL.Active then return end
        DL.Active = active
        pcall(function() RunService:UnbindFromRenderStep(DL_STEP) end)
        if active then
            RunService:BindToRenderStep(DL_STEP, Enum.RenderPriority.Camera.Value + 1, function() pcall(DashLock_Update) end)
        elseif DL.Freeze then
            local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if hum and hum.WalkSpeed == 0 then hum.WalkSpeed = 16 end
        end
    end

    local function DashLock_HookCharacter(char)
        if DL_G.TianDashLockAnimConn then pcall(function() DL_G.TianDashLockAnimConn:Disconnect() end); DL_G.TianDashLockAnimConn = nil end
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
        local anim = hum and (hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 5))
        if not anim then return end
        DL_G.TianDashLockAnimConn = anim.AnimationPlayed:Connect(function(track)
            if not DL.Enabled then return end
            local aid = track.Animation and tostring(track.Animation.AnimationId) or ""
            if string.find(aid, DL.AnimId, 1, true) then
                DashLock_SetActive(true)
                pcall(DashLock_Update) -- instant lock: tidak menunggu frame berikutnya
                local myToken = (DL.Token or 0) + 1
                DL.Token = myToken
                task.delay(DL.Duration, function()
                    if DL.Token == myToken then DashLock_SetActive(false) end
                end)
            end
        end)
    end
    task.spawn(function() DashLock_HookCharacter(LocalPlayer.Character) end)
    if DL_G.TianDashLockCharConn then pcall(function() DL_G.TianDashLockCharConn:Disconnect() end) end
    DL_G.TianDashLockCharConn = LocalPlayer.CharacterAdded:Connect(function(c)
        task.wait(0.5); DashLock_HookCharacter(c)
    end)

    local dashLockState = false
    local function SetDashLock(enabled)
        enabled = enabled == true
        if enabled == dashLockState then return end
        dashLockState = enabled
        DL.Enabled = enabled
        pcall(function() VD.DashLockEnabled = enabled end)
        if enabled then
            task.spawn(function() DashLock_HookCharacter(LocalPlayer.Character) end)
            DL_NOTIFY("Dash Lock", "Enabled - otomatis lock pas dash", 3)
        else
            DashLock_SetActive(false)
            DL_NOTIFY("Dash Lock", "Disabled", 2)
        end
    end

    -- Auto Kill All: existing target-follow and BasicAttack remote behavior.
    local AutoKillAll = false
    local KillAllTarget = nil
    local function getClosestSurvivor(range, minHealth)
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return nil end
        local closest, shortest = nil, range or math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and TeamIs(plr, "Survivor") then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                if hum and hrp and hum.Health > (minHealth or 30) then
                    local d = (hrp.Position - root.Position).Magnitude
                    if d <= shortest then shortest, closest = d, plr end
                end
            end
        end
        return closest
    end
    local function updateAutoKillAll()
        if not AutoKillAll or GetRole() ~= "Killer" then KillAllTarget = nil; return end
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local tChar = KillAllTarget and KillAllTarget.Character
        local hum = tChar and tChar:FindFirstChildOfClass("Humanoid")
        if not KillAllTarget or not tChar or not tChar.Parent or not hum or hum.Health <= 35 then
            KillAllTarget = getClosestSurvivor(math.huge, 30)
            tChar = KillAllTarget and KillAllTarget.Character
        end
        if not tChar then return end
        local targetRoot = tChar:FindFirstChild("HumanoidRootPart")
        if targetRoot then
            local targetPos = targetRoot.Position + targetRoot.AssemblyLinearVelocity * 0.15
            local behind = targetRoot.CFrame.LookVector * -3
            root.CFrame = CFrame.new(targetPos + behind, targetPos)
        end
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local attacks = remotes and remotes:FindFirstChild("Attacks")
        local basic = attacks and attacks:FindFirstChild("BasicAttack")
        if basic then pcall(function() basic:FireServer(false) end) end
    end

    local veilSection = CreateSection(KillerTab, "SILENT VEIL SPEAR AIM", false)
    UI.CreateVipToggle(veilSection, "Enable Veil")
    UI.CreateVipToggle(veilSection, "FOV Check")
    UI.CreateVipToggle(veilSection, "Show FOV")
    UI.CreateVipToggle(veilSection, "Aim Prediction")

    local veil2Section = CreateSection(KillerTab, "SILENT AIM VEIL V2", false)
    UI.CreateVipToggle(veil2Section, "Enable Silent Aim")
    UI.CreateVipToggle(veil2Section, "Enable FOV Filter")
    UI.CreateVipToggle(veil2Section, "Enable Target Prediction")

    local butcherSection = CreateSection(KillerTab, "SILENT AIM BUTCHER", false)
    UI.CreateVipToggle(butcherSection, "Enable Silent Aim Butcher")
    UI.CreateVipToggle(butcherSection, "Prediction")
    UI.CreateVipToggle(butcherSection, "Target Highlight")

    local dashSection = CreateSection(KillerTab, "DASH LOCK (HIDDEN)", false)
    CreateToggle(dashSection, "Dash Lock (Hidden)", false, function(v) SetDashLock(v) end)
    CreateSlider(dashSection, "Dash Lock Duration", 0.5, 5, DL.Duration, "s", function(v) DL.Duration = tonumber(v) or 1.5 end, 1)
    CreateToggle(dashSection, "Dash Lock Freeze", false, function(v)
        DL.Freeze = v == true
        if not DL.Freeze then
            local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
            if hum and hum.WalkSpeed == 0 then hum.WalkSpeed = 16 end
        end
    end)
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or UserInputService:GetFocusedTextBox() then return end
        if input.KeyCode == Enum.KeyCode.V then SetDashLock(not dashLockState) end
    end)

    local flaskSection = CreateSection(KillerTab, "SILENT FLASK (THE CURE)", false)
    UI.CreateVipToggle(flaskSection, "Enable Silent Flask")
    UI.CreateVipToggle(flaskSection, "Show Flask Beam")
    UI.CreateVipToggle(flaskSection, "Show Landing Marker")
    UI.CreateVipToggle(flaskSection, "Enable Flask Prediction")

    local autoKillSection = CreateSection(KillerTab, "AUTO KILL ALL", false)
    CreateToggle(autoKillSection, "Auto Kill All", false, function(v)
        AutoKillAll = v == true
        if not AutoKillAll then KillAllTarget = nil end
        VD_Notify("Auto Kill All", v and "Enabled" or "Disabled", 2)
    end)
    CreateButton(autoKillSection, "Instant Auto Kill (1x)", function()
        local old = AutoKillAll
        AutoKillAll = true
        task.spawn(function()
            pcall(updateAutoKillAll)
            task.wait(0.3)
            AutoKillAll = old
        end)
    end)

    -- Veil Target Priority is intentionally hidden; it is fixed to Nearest.

    setConn("TianHubAimAndKillerWorker", RunService.Heartbeat:Connect(function()
        if AutoKillAll then pcall(updateAutoKillAll) end
    end))
end, function(err)
        return tostring(err)
end)
if not Stage4IntegrationOK then
    pcall(function() warn("[TianHub Stage 4 integration] " .. tostring(Stage4IntegrationError)) end)
end

-- Auto Run: PC keeps LeftShift held; mobile toggles the in-game sprint button while moving.
do
    local MovementSection = CreateSection("Main", "MOVEMENT", false)
    local AutoRunPCEnabled, AutoRunMobileEnabled = false, false
    local AutoRunPCThread, AutoRunMobileThread
    local AutoRunVIM = game:GetService("VirtualInputManager")
    local AutoRunGuiService = game:GetService("GuiService")

    local function AutoRunPCStart()
        if AutoRunPCThread then return end
        AutoRunPCThread = task.spawn(function()
            while AutoRunPCEnabled do
                pcall(function()
                    AutoRunVIM:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse())
                end)
                task.wait(0.1)
            end
            pcall(function()
                AutoRunVIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse())
            end)
            AutoRunPCThread = nil
        end)
    end
    local function AutoRunPCStop()
        AutoRunPCEnabled = false
        if AutoRunPCThread then task.cancel(AutoRunPCThread); AutoRunPCThread = nil end
        pcall(function() AutoRunVIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse()) end)
    end
    local function AutoRunMobilePress()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local mob = pg and pg:FindFirstChild("Survivor-mob")
        local controls = mob and mob:FindFirstChild("Controls")
        local sprint = controls and controls:FindFirstChild("sprint")
        if not sprint then return false end
        local btn = sprint:IsA("GuiButton") and sprint or sprint:FindFirstChildWhichIsA("GuiButton", true)
        if not btn then return false end
        pcall(function()
            if type(firesignal) == "function" then
                firesignal(btn.MouseButton1Click)
                firesignal(btn.MouseButton1Down)
                task.wait(0.04)
                firesignal(btn.MouseButton1Up)
            else
                local pos, size = btn.AbsolutePosition, btn.AbsoluteSize
                local inset = AutoRunGuiService:GetGuiInset()
                local id = 9901
                AutoRunVIM:SendTouchEvent(id, 0, pos.X + size.X/2 + inset.X, pos.Y + size.Y/2 + inset.Y)
                task.wait(0.04)
                AutoRunVIM:SendTouchEvent(id, 2, pos.X + size.X/2 + inset.X, pos.Y + size.Y/2 + inset.Y)
            end
        end)
        return true
    end
    local function AutoRunMobileStep()
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        local moving = hum.MoveDirection.Magnitude > 0.12
        if root then
            local velocity = root.AssemblyLinearVelocity
            moving = moving or Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 1.5
        end
        local crouching = char:GetAttribute("Crouching") == true or char:GetAttribute("Crouchingserver") == true
        local sprinting = char:GetAttribute("Sprinting") == true or char:GetAttribute("IsRunning") == true
        if crouching then
            if sprinting then AutoRunMobilePress() end
        elseif moving and not sprinting then
            AutoRunMobilePress()
        elseif not moving and sprinting then
            AutoRunMobilePress()
        end
    end
    local function AutoRunMobileStart()
        if AutoRunMobileThread then return end
        AutoRunMobileThread = task.spawn(function()
            while AutoRunMobileEnabled do
                pcall(AutoRunMobileStep)
                task.wait(0.12)
            end
            AutoRunMobileThread = nil
        end)
    end

    CreateToggle(MovementSection, "Auto Run [PC]", false, function(v)
        AutoRunPCEnabled = v
        if v then AutoRunPCStart() else AutoRunPCStop() end
    end)
    CreateToggle(MovementSection, "Auto Run [Mobile]", false, function(v)
        AutoRunMobileEnabled = v
        if v then AutoRunMobileStart() end
    end)

    setConn("Tian_AutoRun_Respawn", LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1)
        if AutoRunPCEnabled then AutoRunPCStart() end
        if AutoRunMobileEnabled then AutoRunMobileThread = nil; AutoRunMobileStart() end
    end))
end

-- TIANHUB: Killer Break Speed, Third Person Camera and Profile Spoofer.
do
    CreateSection("Main", "CAMERA SETTINGS", false)
    local FakeAvatarProfileSection = CreateSection("Main", "FAKE AVATAR", false)
    local KillerCombatSection = CreateSection("Killer", "KILLER COMBAT", false)
    local KillerAttackSection = CreateSection("Killer", "KILLER ATTACK", false)

    -- Profile spoofing: restore original text and attributes when the toggles are disabled.
    local TH_FakeNameEnabled = false
    local TH_FakeProfileEnabled = false
    local TH_FakeDisplayName = "TianHub"
    local TH_FakeLevel = tonumber(LocalPlayer:GetAttribute("Level")) or 1
    local TH_FakeGears = tonumber(LocalPlayer:GetAttribute("Gears")) or 0
    local TH_FakeScrews = tonumber(LocalPlayer:GetAttribute("Screws")) or 0
    local TH_ProfileOriginal = {
        Level = LocalPlayer:GetAttribute("Level"),
        Gears = LocalPlayer:GetAttribute("Gears"),
        Screws = LocalPlayer:GetAttribute("Screws"),
    }
    local TH_ProfileHasOriginal = {
        Level = TH_ProfileOriginal.Level ~= nil,
        Gears = TH_ProfileOriginal.Gears ~= nil,
        Screws = TH_ProfileOriginal.Screws ~= nil,
    }
    local TH_FakeNameConnections = {}
    local function TH_DisconnectFakeName()
        for _, connection in ipairs(TH_FakeNameConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(TH_FakeNameConnections)
    end
    local function TH_RestoreFakeNameText(root)
        if not root then return end
        for _, obj in ipairs(root:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                local original = obj:GetAttribute("TianHubOriginalText")
                if original ~= nil then
                    pcall(function()
                        obj.Text = tostring(original)
                        obj:SetAttribute("TianHubOriginalText", nil)
                    end)
                end
            end
        end
    end
    local function TH_ApplyFakeNameToObject(obj)
        if not TH_FakeNameEnabled or not obj then return end
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            local textNow = obj.Text
            if obj:GetAttribute("TianHubOriginalText") == nil then
                obj:SetAttribute("TianHubOriginalText", textNow)
            end
            local changed = textNow
            local matched = false
            for _, player in ipairs(Players:GetPlayers()) do
                if player.Name ~= "" and string.find(changed, player.Name, 1, true) then
                    changed = string.gsub(changed, player.Name, TH_FakeDisplayName)
                    matched = true
                end
                if player.DisplayName ~= "" and string.find(changed, player.DisplayName, 1, true) then
                    changed = string.gsub(changed, player.DisplayName, TH_FakeDisplayName)
                    matched = true
                end
            end
            if matched and changed ~= textNow then
                pcall(function() obj.Text = changed end)
            end
            local conn = obj:GetPropertyChangedSignal("Text"):Connect(function()
                if TH_FakeNameEnabled then
                    task.defer(function()
                        if TH_FakeNameEnabled and obj.Parent then
                            local latest = obj.Text
                            local replaced = latest
                            local didMatch = false
                            for _, player in ipairs(Players:GetPlayers()) do
                                if player.Name ~= "" and string.find(replaced, player.Name, 1, true) then
                                    replaced = string.gsub(replaced, player.Name, TH_FakeDisplayName)
                                    didMatch = true
                                end
                                if player.DisplayName ~= "" and string.find(replaced, player.DisplayName, 1, true) then
                                    replaced = string.gsub(replaced, player.DisplayName, TH_FakeDisplayName)
                                    didMatch = true
                                end
                            end
                            if didMatch and replaced ~= latest then pcall(function() obj.Text = replaced end) end
                        end
                    end)
                end
            end)
            table.insert(TH_FakeNameConnections, conn)
        end
    end
    local function TH_SetFakeName(enabled)
        TH_FakeNameEnabled = enabled == true
        TH_DisconnectFakeName()
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not playerGui then return end
        if TH_FakeNameEnabled then
            for _, obj in ipairs(playerGui:GetDescendants()) do
                TH_ApplyFakeNameToObject(obj)
            end
            table.insert(TH_FakeNameConnections, playerGui.DescendantAdded:Connect(function(obj)
                task.defer(function()
                    if TH_FakeNameEnabled then TH_ApplyFakeNameToObject(obj) end
                end)
            end))
        else
            TH_RestoreFakeNameText(playerGui)
        end
    end
    local function TH_SetFakeProfile(enabled)
        TH_FakeProfileEnabled = enabled == true
        if TH_FakeProfileEnabled then
            pcall(function() LocalPlayer:SetAttribute("Level", TH_FakeLevel) end)
            pcall(function() LocalPlayer:SetAttribute("Gears", TH_FakeGears) end)
            pcall(function() LocalPlayer:SetAttribute("Screws", TH_FakeScrews) end)
        else
            for _, key in ipairs({"Level", "Gears", "Screws"}) do
                pcall(function()
                    if TH_ProfileHasOriginal[key] then
                        LocalPlayer:SetAttribute(key, TH_ProfileOriginal[key])
                    else
                        LocalPlayer:SetAttribute(key, nil)
                    end
                end)
            end
        end
    end
    CreateToggle(FakeAvatarProfileSection, "TianHub Fake Name", false, TH_SetFakeName)
    CreateToggle(FakeAvatarProfileSection, "TianHub Fake Profile", false, TH_SetFakeProfile)
    CreateTextBox(FakeAvatarProfileSection, "Profile Display Name", "TianHub", function(value)
        local cleaned = tostring(value or ""):sub(1, 32)
        if cleaned ~= "" then
            TH_FakeDisplayName = cleaned
            if TH_FakeNameEnabled then TH_SetFakeName(true) end
        end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Level", tostring(TH_FakeLevel), function(value)
        local n = tonumber(value)
        if n then TH_FakeLevel = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Gears", tostring(TH_FakeGears), function(value)
        local n = tonumber(value)
        if n then TH_FakeGears = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Screws", tostring(TH_FakeScrews), function(value)
        local n = tonumber(value)
        if n then TH_FakeScrews = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)

    -- Killer-only role check follows the game's Team/Role attributes.
    local function TH_IsLocalKiller()
        local char = LocalPlayer.Character
        local function roleIsKiller(inst)
            if not inst then return false end
            local role = tostring(inst:GetAttribute("Role") or ""):lower()
            return role == "killer" or inst:GetAttribute("IsKiller") == true
        end
        if roleIsKiller(LocalPlayer) or roleIsKiller(char) then return true end
        local teamName = LocalPlayer.Team and tostring(LocalPlayer.Team.Name):lower() or ""
        return teamName:find("killer", 1, true) ~= nil
    end

    local TH_BreakSpeed = 1
    CreateSlider(KillerAttackSection, "Break Speed", 1, 10, 1, "x", function(value)
        TH_BreakSpeed = math.clamp(math.floor(tonumber(value) or 1), 1, 10)
    end, 0)
    local TH_ThirdPersonEnabled = false
    local TH_ThirdPersonMode = "Classic"
    local TH_ThirdPersonConn = nil
    local TH_CameraOriginal = nil
    local function TH_ApplyThirdPerson()
        if not TH_ThirdPersonEnabled or not TH_IsLocalKiller() then return end
        pcall(function()
            LocalPlayer.CameraMode = Enum.CameraMode.Classic
            LocalPlayer.CameraMinZoomDistance = 7
            LocalPlayer.CameraMaxZoomDistance = 40
            LocalPlayer.DevComputerCameraMode = Enum.DevComputerCameraMovementMode[TH_ThirdPersonMode] or Enum.DevComputerCameraMovementMode.Classic
            LocalPlayer.DevTouchCameraMode = Enum.DevTouchCameraMovementMode[TH_ThirdPersonMode] or Enum.DevTouchCameraMovementMode.Classic
        end)
    end
    local function TH_SetThirdPerson(enabled)
        TH_ThirdPersonEnabled = enabled == true
        if TH_ThirdPersonConn then
            TH_ThirdPersonConn:Disconnect()
            TH_ThirdPersonConn = nil
        end
        if TH_ThirdPersonEnabled then
            if not TH_CameraOriginal then
                TH_CameraOriginal = {
                    CameraMode = LocalPlayer.CameraMode,
                    MinZoom = LocalPlayer.CameraMinZoomDistance,
                    MaxZoom = LocalPlayer.CameraMaxZoomDistance,
                    DevComputer = LocalPlayer.DevComputerCameraMode,
                    DevTouch = LocalPlayer.DevTouchCameraMode,
                }
            end
            TH_ApplyThirdPerson()
            TH_ThirdPersonConn = RunService.RenderStepped:Connect(TH_ApplyThirdPerson)
        elseif TH_CameraOriginal then
            local original = TH_CameraOriginal
            TH_CameraOriginal = nil
            pcall(function()
                LocalPlayer.CameraMode = original.CameraMode
                LocalPlayer.CameraMinZoomDistance = original.MinZoom
                LocalPlayer.CameraMaxZoomDistance = original.MaxZoom
                LocalPlayer.DevComputerCameraMode = original.DevComputer
                LocalPlayer.DevTouchCameraMode = original.DevTouch
            end)
        end
    end
    CreateToggle(KillerCombatSection, "3rd Person Camera", false, TH_SetThirdPerson)
    TianHubState.CreateDropdown(KillerCombatSection, "3rd Person Mode", {"Classic", "Follow"}, TH_ThirdPersonMode, function(value)
        if type(value) == "table" then value = value[1] end
        if value == "Classic" or value == "Follow" then
            TH_ThirdPersonMode = value
            TH_ApplyThirdPerson()
        end
    end)

    local TH_BreakSpeedConn = RunService.Heartbeat:Connect(function()
        if TH_IsLocalKiller() then
            local character = LocalPlayer.Character
            if character and character:GetAttribute("breakspeed") ~= TH_BreakSpeed then
                pcall(function() character:SetAttribute("breakspeed", TH_BreakSpeed) end)
            end
        end
    end)

    -- Keep the camera modes and profile values clean on script teardown/re-execution.
    table.insert(TianHubState.Connections or {}, TH_BreakSpeedConn)
    LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.5)
        if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end
        if TH_FakeNameEnabled then TH_SetFakeName(true) end
        if TH_ThirdPersonEnabled then TH_ApplyThirdPerson() end
    end)
end

-- INVISIBLE (VIP): fitur dihapus, tampilan toggle VIP saja.
do
    local InvisSection = CreateSection("Survivor", "INVISIBLE", false)
    UI.CreateVipToggle(InvisSection, "Invisible")
end

-- ============================================================
-- UTILITY (tab Home): Anti AFK, Auto Rejoin, Rejoin, Server Hop
-- ============================================================
xpcall(function()
    local TeleportService = game:GetService("TeleportService")
    local HttpService = game:GetService("HttpService")
    local GuiService = game:GetService("GuiService")
    local VirtualUser = game:GetService("VirtualUser")
    local placeId, jobId = game.PlaceId, game.JobId
    local say = function(text) pcall(function() UI.toast(text) end) end

    local UtilitySection = CreateSection("Home", "UTILITY", true)

    -- Anti AFK: tiap kali Roblox mengirim sinyal idle, kirim input palsu supaya tidak di-kick.
    CreateToggle(UtilitySection, "Anti AFK", true, function(v)
        if v then
            setConn("Tian_AntiAFK", LocalPlayer.Idled:Connect(function()
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new())
                end)
            end))
        else
            disconnect("Tian_AntiAFK")
        end
    end)

    -- Auto Rejoin: kalau muncul pesan error / kick / disconnect, masuk lagi ke game yang sama.
    local rejoining = false
    local function rejoin()
        if rejoining then return end
        rejoining = true
        say("Rejoin...")
        pcall(function()
            if #Players:GetPlayers() <= 1 then
                TeleportService:Teleport(placeId, LocalPlayer)
            else
                TeleportService:TeleportToPlaceInstance(placeId, jobId, LocalPlayer)
            end
        end)
        task.delay(8, function() rejoining = false end)
    end
    CreateToggle(UtilitySection, "Auto Rejoin", false, function(v)
        if v then
            setConn("Tian_AutoRejoin", GuiService.ErrorMessageChanged:Connect(function()
                task.wait(1.5)
                rejoin()
            end))
        else
            disconnect("Tian_AutoRejoin")
        end
    end)
    CreateButton(UtilitySection, "Rejoin Server", rejoin)

    -- Server Hop: ambil daftar server publik lewat API Roblox, pilih yang belum penuh.
    local hopping = false
    local function httpGet(url)
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and type(body) == "string" and body ~= "" then return body end
        local req = (syn and syn.request) or http_request or request or (fluxus and fluxus.request)
        if req then
            local ok2, res = pcall(req, { Url = url, Method = "GET" })
            if ok2 and res and res.Body then return res.Body end
        end
        return nil
    end
    local function serverHop(fewPlayers)
        if hopping then return end
        hopping = true
        say(fewPlayers and "Mencari server baru (sedikit pemain)..." or "Mencari server...")
        task.spawn(function()
            local target
            local cursor = ""
            for _ = 1, 3 do
                local url = string.format(
                    "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&excludeFullGames=true&limit=100%s",
                    placeId, fewPlayers and "Asc" or "Desc", cursor ~= "" and ("&cursor=" .. cursor) or "")
                local body = httpGet(url)
                local okJ, data = pcall(function() return body and HttpService:JSONDecode(body) end)
                if okJ and data and data.data then
                    local pool = {}
                    for _, srv in ipairs(data.data) do
                        if srv.id ~= jobId and (srv.playing or 0) < (srv.maxPlayers or 0) then
                            pool[#pool + 1] = srv
                        end
                    end
                    if #pool > 0 then
                        target = fewPlayers and pool[1] or pool[math.random(1, #pool)]
                        break
                    end
                    cursor = data.nextPageCursor or ""
                    if cursor == "" then break end
                else
                    break
                end
            end
            if target then
                say("Pindah server (" .. tostring(target.playing) .. "/" .. tostring(target.maxPlayers) .. ")")
                pcall(function() TeleportService:TeleportToPlaceInstance(placeId, target.id, LocalPlayer) end)
            else
                say("Server lain tidak ditemukan")
            end
            task.delay(6, function() hopping = false end)
        end)
    end
    CreateButton(UtilitySection, "Server Hop", function() serverHop(false) end)
    CreateButton(UtilitySection, "Server Hop (Server Baru / Sepi)", function() serverHop(true) end)

    -- Anti AFK menyala sejak awal.
    if ToggleRegistry["anti_afk"] then ToggleRegistry["anti_afk"].setState(true, true) end
end, function(e) logQuiet("[TianHub] utility error: " .. tostring(e)) end)

-- ============================================================
-- AUTO HIT (Killer) - GroupBox AUTO HIT
-- ============================================================
;(function()
    local ML = getgenv().TianHub_AutoHit or {}
    getgenv().TianHub_AutoHit = ML
    ML.enabled = ML.enabled == true
    ML.face = ML.face ~= false
    ML.cam = ML.cam ~= false
    ML.needLOS = ML.needLOS ~= false
    ML.skipDown = ML.skipDown ~= false
    ML.range = math.clamp(tonumber(ML.range) or 7, 3, 20)
    ML.gap = math.clamp(tonumber(ML.gap) or 0.9, 0.3, 3)
    ML.hold = math.clamp(tonumber(ML.hold) or 0.05, 0.03, 0.8)
    ML.runId = (ML.runId or 0) + 1
    local runId = ML.runId
    local function alive() return ML.runId == runId end

    local LP, UIS = LocalPlayer, UserInputService
    local CS = game:GetService("CollectionService")
    local VIM = nil
    pcall(function() VIM = game:GetService("VirtualInputManager") end)
    local ZERO = Vector3.new(0, 0, 0)
    local PRI = Enum.RenderPriority.Last.Value + 1

    local connId = 0
    local function keep(c)
        connId = connId + 1
        setConn("TianHub_AutoHit_" .. connId, c)
        return c
    end
    local function log(tag, msg) logQuiet("[AutoHit] " .. tostring(msg)) end
    local function flatv(v) return Vector3.new(v.X, 0, v.Z) end
    local function isMobile() return UIS.TouchEnabled and not UIS.KeyboardEnabled end
    local function teamKind(t)
        local name = t and t.Name:lower() or ""
        if name:find("killer", 1, true) then return "killer" end
        if name:find("surviv", 1, true) then return "survivor" end
        return "other"
    end
    local function me()
        local ch = LP.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        if not (hum and root) or hum.Health <= 0 then return nil end
        return ch, hum, root
    end

  local function parseBind(raw)
    if raw=="MouseButton1"then return"mouse",0 end
    if raw=="MouseButton2"then return"mouse",1 end
    local ok,kc=pcall(function()return Enum.KeyCode[raw]end)
    if ok and kc then return"key",kc end
    return nil
  end
  local function viewCenter()
    local cam=workspace.CurrentCamera
    local s=cam and cam.ViewportSize or Vector2.new(800,600)
    return s.X/2,s.Y/2
  end
  local function newInput(kind,v,pos)
    local cx,cy=viewCenter()
    local utype,kcode
    if kind=="mouse"then
      utype=(v==0)and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2
      kcode=Enum.KeyCode.Unknown
    elseif kind=="touch"then
      utype=Enum.UserInputType.Touch
      kcode=Enum.KeyCode.Unknown
    else
      utype=Enum.UserInputType.Keyboard
      kcode=v
    end
    local be=Instance.new("BindableEvent")
    local obj={
      UserInputType=utype,
      KeyCode=kcode,
      UserInputState=Enum.UserInputState.Begin,
      Position=pos or Vector3.new(cx,cy,0),
      Delta=Vector3.new(0,0,0),
      Changed=be.Event,
    }
    function obj:GetPropertyChangedSignal()return be.Event end
    function obj:IsModifierKeyDown()return false end
    obj.__be=be
    return obj
  end
  local function setState(obj,st)
    obj.UserInputState=st
    pcall(function()obj.__be:Fire("UserInputState")end)
  end
  local function isOurs(f)
    if not isexecutorclosure then return false end
    local ok,r=pcall(isexecutorclosure,f)
    return ok and r==true
  end
  local ownerCache=setmetatable({},{__mode="k"})
  local function ownerOf(f)
    local c=ownerCache[f]
    if c~=nil then return c or nil end
    local name
    if debug and debug.info then
      local ok,s=pcall(debug.info,f,"s")
      if ok and type(s)=="string"and s~=""and s~="[C]"then name=s end
    end
    if not name and getfenv then
      local ok,env=pcall(getfenv,f)
      if ok and type(env)=="table"then
        local ok2,sc=pcall(function()return env.script end)
        if ok2 and typeof(sc)=="Instance"then name=sc:GetFullName()end
      end
    end
    ownerCache[f]=name or false
    return name
  end
  local function fireHandlers(sig,obj,filter)
    local ok,conns=pcall(getconnections,sig)
    if not ok or not conns then return 0,0 end
    local n,total=0,0
    for _,c in ipairs(conns)do
      local okf,f=pcall(function()return c.Function end)
      local en=true
      pcall(function()if c.Enabled==false then en=false end end)
      if en and okf and type(f)=="function"and not isOurs(f)then
        total=total+1
        if(not filter)or filter(ownerOf(f)or"")then
          task.spawn(pcall,f,obj,false)
          n=n+1
        end
      end
    end
    return n,total
  end
  local function press(raw,hold,tier,filter)
    local kind,v=parseBind(raw)
    if not kind then return false,"bind ga dikenal: "..tostring(raw)end
    hold=hold or 0.04
    tier=tier or"all"
    if tier=="vim"then
      if not VIM then return false,"VIM ga ada"end
      local cx,cy=viewCenter()
      local ok=pcall(function()
        if kind=="mouse"then VIM:SendMouseButtonEvent(cx,cy,v,true,game,0)
        else VIM:SendKeyEvent(true,v,false,game)end
      end)
      if not ok then return false,"VIM error"end
      task.delay(hold,function()
        pcall(function()
          if kind=="mouse"then VIM:SendMouseButtonEvent(cx,cy,v,false,game,0)
          else VIM:SendKeyEvent(false,v,false,game)end
        end)
      end)
      return true,"vim"
    end
    if not getconnections then return false,"getconnections ga ada"end
    local flt=(tier=="owner")and filter or nil
    local obj=newInput(kind,v)
    local n,total=fireHandlers(UIS.InputBegan,obj,flt)
    if n==0 then
      pcall(function()obj.__be:Destroy()end)
      return false,string.format("%s: ga ada handler (0/%d)",tier,total)
    end
    task.delay(hold,function()
      setState(obj,Enum.UserInputState.End)
      fireHandlers(UIS.InputEnded,obj,flt)
      task.delay(0.05,function()pcall(function()obj.__be:Destroy()end)end)
    end)
    return true,string.format("%s %d/%d handler",tier,n,total)
  end

    ------------------------------------------------------------------ AUTO HIT
    local KS={nextAt=0,scanAt=0,tgt=nil,tgtAt=0,tiers=nil,tierI=1,fails=0,cycles=0,pause=0,
      busyUntil=0,lastAnim=0,btn=nil,btnAt=0,arSet=false,wasAR=true,animHum=nil,animConn=nil,swings=0}
    local rp=RaycastParams.new()
    rp.FilterType=Enum.RaycastFilterType.Exclude
    pcall(function()rp.RespectCanCollide=true end)

    local function clearLOS(ch,tc,a,b)
      local ign={ch,tc}
      local cam=workspace.CurrentCamera
      if cam then ign[#ign+1]=cam end
      local from=a+Vector3.new(0,1,0)
      local dir=(b+Vector3.new(0,1,0))-from
      for _=1,5 do
        rp.FilterDescendantsInstances=ign
        local res=workspace:Raycast(from,dir,rp)
        if not res then return true end
        local part=res.Instance
        if part.Transparency>=0.9 then ign[#ign+1]=part else return false end
      end
      return false
    end

    local function pickTarget(ch,root)
      local pos=root.Position
      local best,bestD
      for _,p in ipairs(Players:GetPlayers())do
        if p~=LP and teamKind(p.Team)=="survivor"then
          local c=p.Character
          local h=c and c:FindFirstChildOfClass("Humanoid")
          local r=c and c:FindFirstChild("HumanoidRootPart")
          if h and r and h.Health>0 and not c:GetAttribute("IsHooked")and not c:GetAttribute("IsCarried")
          and not(ML.skipDown and(c:GetAttribute("Knocked")or CS:HasTag(c,"Knocked")))then
            local d=r.Position-pos
            local fd=flatv(d).Magnitude
            if fd<=ML.range and math.abs(d.Y)<=6 and(not bestD or fd<bestD)then
              if not ML.needLOS or clearLOS(ch,c,pos,r.Position)then best,bestD=c,fd end
            end
          end
        end
      end
      return best,bestD
    end

    local function ownerFilter(name)return name:find("KillerActionController",1,true)~=nil end

    local function attackBind()
      local ok,at=pcall(function()return LP:GetAttributes()end)
      if ok and type(at)=="table"then
        for k,v in pairs(at)do
          local l=tostring(k):lower()
          if type(v)=="string"and l:sub(1,2)=="kb"and l:find("attack",1,true)and parseBind(v)then return v end
        end
      end
      return"MouseButton1"
    end

    local function attackButton()
      if KS.btn and KS.btn.Parent then return KS.btn end
      local now=os.clock()
      if now-KS.btnAt<3 then return nil end
      KS.btnAt=now
      local pg=LP:FindFirstChildOfClass("PlayerGui")
      if not pg then return nil end
      for _,d in ipairs(pg:GetDescendants())do
        if d:IsA("GuiButton")and d.Name:lower()=="attack"and d.Parent and d.Parent.Name=="Controls"then
          KS.btn=d
          return d
        end
      end
      return nil
    end

    local function tapBtn(b,hold)
      local ok=false
      if firesignal then ok=pcall(firesignal,b.MouseButton1Down)end
      if not ok and getconnections then
        local okc,cs=pcall(getconnections,b.MouseButton1Down)
        if okc and cs then
          for _,c in ipairs(cs)do
            ok=true
            pcall(function()c:Fire()end)
          end
        end
      end
      if not ok then return false,"tombol attack ga bisa ditekan"end
      task.delay(hold,function()
        if not alive()then return end
        if firesignal then pcall(firesignal,b.MouseButton1Up)end
        local obj=newInput("touch")
        setState(obj,Enum.UserInputState.End)
        fireHandlers(UIS.InputEnded,obj,ownerFilter)
        task.delay(0.05,function()pcall(function()obj.__be:Destroy()end)end)
      end)
      return true,"btn"
    end

    local function buildTiers()
      local t={}
      local mob=LP:GetAttribute("platform")=="Mobile"or isMobile()
      if mob then
        if(firesignal or getconnections)and attackButton()then t[#t+1]="btn"end
        if getconnections then t[#t+1]="owner"end
        if VIM then t[#t+1]="vim"end
      else
        if type(mouse1press)=="function"and type(mouse1release)=="function"then t[#t+1]="m1"end
        if VIM then t[#t+1]="vim"end
        if getconnections then t[#t+1]="owner"end
      end
      if getconnections then t[#t+1]="all"end
      return t
    end

    local function watchAnim(hum)
      if KS.animHum==hum and KS.animConn then return end
      local now=os.clock()
      if now<(KS.animRetry or 0)then return end
      KS.animRetry=now+0.5
      if KS.animConn then pcall(function()KS.animConn:Disconnect()end);KS.animConn=nil end
      KS.animHum=nil
      local an=hum:FindFirstChildOfClass("Animator")
      if an then
        KS.animHum=hum
        KS.animConn=keep(an.AnimationPlayed:Connect(function(tr)
          local okl,looped=pcall(function()return tr.Looped end)
          if okl and not looped then KS.lastAnim=os.clock()end
        end))
      end
    end
    do
      local okT,sig=pcall(function()return CS:GetInstanceAddedSignal("doing action")end)
      if okT and sig then
        KS.tagConn=keep(sig:Connect(function(inst)
          local chh=LP.Character
          if chh and inst==chh:FindFirstChild("HumanoidRootPart")then KS.lastAnim=os.clock()end
        end))
      end
    end
    function KS.why(now,txt)
      if KS.whyTxt~=txt or now-(KS.whyAt or 0)>3 then
        KS.whyTxt,KS.whyAt=txt,now
        log("HIT","nahan: "..txt)
      end
    end

    local function swing()
      local now=os.clock()
      if now<KS.busyUntil then return end
      local list=KS.tiers
      if not list or#list==0 then
        list=buildTiers()
        KS.tiers,KS.tierI=list,table.find(list,KS.good)or 1
      end
      if#list==0 then
        KS.pause=now+10
        KS.tiers=nil
        log("HIT","ga ada cara kirim klik (mouse1press/VIM/getconnections ga ada) -> auto hit jeda 10 detik lalu dicoba lagi")
        return
      end
      local tier=list[KS.tierI]or list[1]
      local hold=math.clamp(ML.hold,0.03,0.8)
      local raw=attackBind()
      local ok,how
      if tier=="btn"then
        local b=attackButton()
        if b then ok,how=tapBtn(b,hold)else ok,how=false,"tombol attack ga ketemu"end
      elseif tier=="m1"then
        local kd,vv=parseBind(raw)
        if type(isrbxactive)=="function"and not isrbxactive()then
          ok,how=false,"m1: window game ga fokus"
        elseif kd=="mouse"and vv==0 and type(mouse1press)=="function"and type(mouse1release)=="function"then
          local okp=pcall(mouse1press)
          if okp then
            task.delay(hold,function()pcall(mouse1release)end)
            ok,how=true,"m1"
          else
            ok,how=false,"mouse1press error"
          end
        else
          ok,how=false,"m1: bind serang bukan MouseButton1"
        end
      elseif tier=="owner"then
        ok,how=press(raw,hold,"owner",ownerFilter)
      else
        ok,how=press(raw,hold,tier)
      end
      KS.busyUntil=now+hold+0.05
      KS.swings=KS.swings+1
      if not ok then
        log("HIT",string.format("%s gagal: %s",tier,tostring(how)))
        KS.fails,KS.failSince=99,0
      else
        task.delay(0.6,function()
          if not alive()then return end
          if KS.lastAnim>=now then
            KS.fails,KS.cycles,KS.failSince=0,0,nil
            KS.good=tier
          elseif KS.animConn or KS.tagConn then
            KS.fails=KS.fails+1
            KS.failSince=KS.failSince or now
          end
        end)
      end
      -- cara yang sudah terbukti diberi waktu lebih lama supaya cooldown serang tidak dianggap gagal
      local patience=KS.good==tier and 5 or 0.6
      if KS.fails>=3 and os.clock()-(KS.failSince or os.clock())>=patience then
        KS.fails,KS.failSince=0,nil
        if KS.good==tier then KS.good=nil end
        KS.tierI=KS.tierI%#list+1
        if KS.tierI==1 then KS.cycles=KS.cycles+1 end
        log("HIT","tier "..tier.." ga ngaruh -> pindah ke "..(list[KS.tierI]or"?"))
        if KS.cycles>=2 then
          KS.cycles=0
          KS.pause=os.clock()+0.8
          KS.tiers=nil
          log("HIT","semua tier gagal 2 putaran -> ulang dari awal (Salin log)")
        end
      end
    end

    local function restoreAR()
      if KS.arSet then
        local ch=LP.Character
        local hum=ch and ch:FindFirstChildOfClass("Humanoid")
        if hum then pcall(function()hum.AutoRotate=KS.wasAR end)end
        KS.arSet=false
      end
    end

    local function dropTarget()
      KS.tgt=nil
      restoreAR()
    end

    -- badan menghadap target SEKARANG (dipanggil di Stepped dan di render step terakhir)
    local function applyBody()
      local tgt=KS.tgt
      if not tgt then return end
      local ch,hum,root=me()
      if not ch then return end
      local r=tgt:FindFirstChild("HumanoidRootPart")
      if not r then return end
      local p,tp=root.Position,r.Position
      local d=Vector3.new(tp.X-p.X,0,tp.Z-p.Z)
      if d.Magnitude<0.05 then return end
      if not KS.arSet then
        KS.wasAR=hum.AutoRotate
        KS.arSet=true
      end
      hum.AutoRotate=false
      root.CFrame=CFrame.lookAt(p,p+d.Unit)
      root.AssemblyAngularVelocity=ZERO
    end

    local function applyCam()
      local tgt=KS.tgt
      if not tgt then return end
      local ch,_,root=me()
      if not ch then return end
      local r=tgt:FindFirstChild("HumanoidRootPart")
      local cam=workspace.CurrentCamera
      if not(r and cam)then return end
      if flatv(r.Position-root.Position).Magnitude<0.05 then return end
      cam.CFrame=CFrame.lookAt(cam.CFrame.Position,r.Position)
    end

    local function meleeTick(ch,hum,root,ms,now)
      if not ML.enabled or teamKind(LP.Team)~="killer"or ch:GetAttribute("IsCarrying")then
        if KS.tgt then dropTarget()end
        return
      end
      watchAnim(hum)
      if now>=KS.scanAt then
        KS.scanAt=now+0.03
        local c=pickTarget(ch,root)
        if c then
          KS.tgt,KS.tgtAt=c,now
        elseif KS.tgt and now-KS.tgtAt>0.12 then
          dropTarget()
        end
      end
      local tgt=KS.tgt
      if not tgt or not tgt.Parent then return end
      if now<KS.nextAt then return end
      if now<KS.pause then KS.why(now,string.format("jeda %.0f dtk lagi",KS.pause-now))return end
      local blocked
      if ch:GetAttribute("IsStunned")or ch:GetAttribute("Immobile")then
        blocked="stun/immobile"
      elseif root:HasTag("doing action")then
        blocked="doing action"
      elseif ms and(ms:GetAttribute("isVaulting")==true or ms:GetAttribute("action")==true)then
        blocked="action/vault"
      end
      if blocked then
        KS.blockSince=KS.blockSince or now
        if now-KS.blockSince<(blocked=="stun/immobile"and 4 or 1.2)then
          KS.why(now,blocked)
          return
        end
        KS.why(now,blocked.." nyangkut -> tetap swing")
      else
        KS.blockSince=nil
      end
      local r=tgt:FindFirstChild("HumanoidRootPart")
      if not r then return end
      local to=flatv(r.Position-root.Position)
      if to.Magnitude<0.05 then return end
      -- hadapkan badan tepat sebelum swing supaya tidak cuma kamera yang ngelock
      if ML.face or ML.cam then applyBody()end
      local fwd=flatv(root.CFrame.LookVector)
      if fwd.Magnitude>0.01 and math.deg(math.acos(math.clamp(fwd.Unit:Dot(to.Unit),-1,1)))>30 then
        KS.why(now,"badan belum menghadap target")
        return
      end
      KS.nextAt=now+math.max(ML.gap,0.2)
      swing()
    end


    ------------------------------------------------------------------ LOOP
    keep(RunService.Heartbeat:Connect(function()
        if not alive() then return end
        local ch, hum, root = me()
        if not ch then
            if KS.tgt then dropTarget() end
            return
        end
        local ok, err = pcall(meleeTick, ch, hum, root, ch:FindFirstChild("CheckInterractable"), os.clock())
        if not ok then log("HIT", err) end
    end))

    keep(RunService.Stepped:Connect(function()
        if alive() and KS.tgt and ML.enabled and ML.face then pcall(applyBody) end
    end))

    pcall(function() RunService:UnbindFromRenderStep("TianHub_AutoHit_Face") end)
    RunService:BindToRenderStep("TianHub_AutoHit_Face", PRI, function()
        if not (alive() and KS.tgt and ML.enabled) then return end
        local ok, err = pcall(function()
            if ML.face then applyBody() elseif KS.arSet then restoreAR() end
            if ML.cam then applyCam() end
        end)
        if not ok then log("HIT", err) end
    end)

    ------------------------------------------------------------------ UI
    local section = CreateSection(KillerTab, "AUTO HIT", false)
    CreateToggle(section, "Auto Hit", ML.enabled, function(v)
        ML.enabled = v == true
        if not ML.enabled then dropTarget() end
    end)
    CreateToggle(section, "Auto Hit Face Target", ML.face, function(v)
        ML.face = v == true
    end)
    CreateToggle(section, "Auto Hit Camera Lock", ML.cam, function(v)
        ML.cam = v == true
    end)
    CreateToggle(section, "Auto Hit Wall Check", ML.needLOS, function(v)
        ML.needLOS = v == true
    end)
    CreateToggle(section, "Auto Hit Skip Knocked", ML.skipDown, function(v)
        ML.skipDown = v == true
    end)
    CreateSlider(section, "Auto Hit Range", 3, 20, ML.range, " studs", function(v)
        ML.range = math.clamp(tonumber(v) or 7, 3, 20)
    end, 1)
    CreateSlider(section, "Auto Hit Delay", 0.3, 3, ML.gap, "s", function(v)
        ML.gap = math.clamp(tonumber(v) or 0.9, 0.3, 3)
    end, 2)
    CreateSlider(section, "Auto Hit Click Hold", 0.03, 0.8, ML.hold, "s", function(v)
        ML.hold = math.clamp(tonumber(v) or 0.05, 0.03, 0.8)
    end, 2)

    -- Hotkey Delete (sama seperti versi asli)
    keep(UIS.InputBegan:Connect(function(input, processed)
        if not alive() or processed or UIS:GetFocusedTextBox() then return end
        if input.KeyCode == Enum.KeyCode.Delete then
            local reg = ToggleRegistry["auto_hit"]
            if reg then reg.setState(not reg.getState(), true) end
        end
    end))
end)()

-- ============================================================
-- ANTI STUN (Killer) - diport dari Killer Toolkit raw, versi aman:
--  * modul terisolasi (closure), tanpa local baru di level file
--  * TIDAK mematikan handler bawaan game (tanpa getconnections)
--  * TIDAK menyentuh vaultspeedboost / breakspeed (itu urusan BREAK SPEED)
--  * cuma jalan kalau kamu killer DAN lagi IsStunned, default OFF
-- ============================================================
;(function()
    local AS = getgenv().TianHub_AntiStun or {}
    getgenv().TianHub_AntiStun = AS
    AS.enabled = false
    AS.runId = (AS.runId or 0) + 1
    local runId = AS.runId
    local function alive() return AS.runId == runId end

    local LP = LocalPlayer
    local stunR, stunOverR, hooked = nil, nil, false
    local lastOver, lastResolve = 0, 0

    local connId = 0
    local function keep(c)
        connId = connId + 1
        setConn("TianHub_AntiStun_" .. connId, c)
        return c
    end

    local function isKiller(ch)
        if LP.Team and LP.Team.Name == "Killer" then return true end
        return ch:GetAttribute("breakspeed") ~= nil or ch:GetAttribute("swift") ~= nil
    end

    local function clearStun(ch)
        ch = ch or LP.Character
        if not ch or not ch.Parent then return end
        local now = os.clock()
        if stunOverR and now - lastOver >= 0.15 then
            lastOver = now
            pcall(function() stunOverR:FireServer(ch) end)
        end
        if ch:GetAttribute("IsStunned") then ch:SetAttribute("IsStunned", false) end
        if ch:GetAttribute("Immobile") then ch:SetAttribute("Immobile", false) end
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if hum then
            if not ch:GetAttribute("IsCarrying") then
                local spd = (tonumber(ch:GetAttribute("Speed")) or 16) * (tonumber(ch:GetAttribute("speedboost")) or 1)
                if hum.WalkSpeed < spd - 0.01 then hum.WalkSpeed = spd end
            end
            hum.AutoRotate = true
            local animator = hum:FindFirstChildOfClass("Animator")
            if animator then
                for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                    if string.find(string.lower(tostring(t.Name or "")), "stun", 1, true) then
                        pcall(function() t:Stop(0) end)
                    end
                end
            end
        end
    end

    -- remote stun cuma ada di map tertentu -> dicari pelan-pelan tanpa yield
    local function resolveRemotes()
        local r = ReplicatedStorage:FindFirstChild("Remotes")
        local pallet = r and r:FindFirstChild("Pallet")
        local jason = pallet and pallet:FindFirstChild("Jason")
        if not jason then return end
        stunR = stunR or jason:FindFirstChild("Stun")
        stunOverR = stunOverR or jason:FindFirstChild("Stunover")
        if stunR and not hooked and stunR:IsA("RemoteEvent") then
            hooked = true
            -- handler tambahan, handler bawaan game dibiarkan
            keep(stunR.OnClientEvent:Connect(function()
                if alive() and AS.enabled then task.defer(clearStun) end
            end))
        end
    end

    keep(RunService.Heartbeat:Connect(function()
        if not alive() or not AS.enabled then return end
        local ch = LP.Character
        if not ch or not ch.Parent then return end
        local now = os.clock()
        if (not stunR or not stunOverR) and now - lastResolve > 3 then
            lastResolve = now
            pcall(resolveRemotes)
        end
        if not isKiller(ch) then return end
        if ch:GetAttribute("IsStunned") then pcall(clearStun, ch) end
    end))

    local section = CreateSection(KillerTab, "ANTI STUN", false)
    CreateToggle(section, "Anti Stun (Pallet)", false, function(v)
        AS.enabled = v == true
        if AS.enabled then
            pcall(resolveRemotes)
            TianHub_Notify("Anti Stun", "Enabled", 2)
        end
    end)
end)()

-- TianHub UI is finalized without a legacy loading renderer.
task.wait()
xpcall(function()
    local function arrange(tab, left, right)
        local entries = CardList[tab] or {}
        local byTitle = {}
        for _, entry in ipairs(entries) do byTitle[entry.title] = entry end
        local used = {}
        local function place(column, titles)
            for order, title in ipairs(titles) do
                local entry = byTitle[title]
                if entry then
                    entry.card.Parent = UI.pages[tab].columns[column]
                    entry.card.LayoutOrder = order
                    used[title] = true
                end
            end
        end
        place(1, left)
        place(2, right)
        -- Preserve any unlisted existing sections instead of dropping them.
        local leftOrder, rightOrder = #left + 1, #right + 1
        for _, entry in ipairs(entries) do
            if not used[entry.title] then
                local column = (#UI.pages[tab].columns[1]:GetChildren() <= #UI.pages[tab].columns[2]:GetChildren()) and 1 or 2
                entry.card.Parent = UI.pages[tab].columns[column]
                if column == 1 then
                    entry.card.LayoutOrder = leftOrder
                    leftOrder += 1
                else
                    entry.card.LayoutOrder = rightOrder
                    rightOrder += 1
                end
            end
        end
    end

    -- TIANHUB STUN INDICATOR (isolated module)
    -- Its controls are merged into the existing ESP > INFORMATION GroupBox.
    do
        local THS = {
            Enabled = false,
            Range = 500,
            SoundEnabled = true,
            SoundVolume = 5,
            SelectedSound = "Default",
            Cache = {},
            Conn = nil,
            Sounds = {
                ["an anime"]="128090092396552",
                ["Default"]="18843924331",
                ["Clash Royale"]="114072050006157",
                ["Blash"]="89068385567682",
                ["antek asing"]="129760109847577",
                ["hidup Jokowi"]="116121992738402",
                ["Kururin Kuru"]="119896940405402",
                ["Spongebob"]="6835794541",
                ["Fahhhh"]="123562480982353",
                ["Aughhh"]="9095205664",
                ["iPhone"]="4203251375",
                ["Siren"]="130677853589923",
            },
        }

        local function THS_IsKiller(player, character)
            if not player or player == LocalPlayer or not character then return false end
            local function hasRole(inst)
                if not inst then return false end
                local role = tostring(inst:GetAttribute("Role") or ""):lower()
                return role == "killer" or inst:GetAttribute("IsKiller") == true
            end
            if hasRole(player) or hasRole(character) then return true end
            if player.Team then
                local teamName = player.Team.Name:lower()
                if teamName:find("killer") or teamName:find("slasher")
                        or teamName:find("hunter") or teamName:find("monster") then
                    return true
                end
            end
            local killersFolder = workspace:FindFirstChild("Killers")
            if killersFolder and character:IsDescendantOf(killersFolder) then return true end
            return false
        end

        local function THS_IsStunned(character)
            if not character then return false end
            for _, attribute in ipairs({"IsStunned", "isStunned", "Stunned", "stunned", "IsStun", "Stun"}) do
                if character:GetAttribute(attribute) == true then return true end
            end
            local check = character:FindFirstChild("CheckInterractable")
            if check and (check:GetAttribute("isStunned") == true or check:GetAttribute("Stunned") == true) then
                return true
            end
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local stunValue = humanoid and humanoid:FindFirstChild("StunValue")
            return stunValue ~= nil and tonumber(stunValue.Value) ~= nil and stunValue.Value > 0
        end

        local function THS_Remove(character, instant)
            local data = THS.Cache[character]
            if not data then return end
            THS.Cache[character] = nil
            if data.Stop then data.Stop() end
            if data.Gui then
                if instant then
                    pcall(function() data.Gui:Destroy() end)
                else
                    task.delay(0.22, function()
                        pcall(function() if data.Gui then data.Gui:Destroy() end end)
                    end)
                end
            end
        end

        local function THS_PlaySound(character)
            if not THS.SoundEnabled then return end
            local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            if not head then return end
            pcall(function()
                local sound = Instance.new("Sound")
                sound.Name = "TianHubStunAlert"
                sound.SoundId = "rbxassetid://" .. tostring(THS.Sounds[THS.SelectedSound] or THS.Sounds.Default)
                sound.Volume = THS.SoundVolume
                sound.RollOffMaxDistance = 500
                sound.RollOffMinDistance = 10
                sound.RollOffMode = Enum.RollOffMode.InverseTapered
                sound.Parent = head
                sound:Play()
                sound.Ended:Connect(function() pcall(function() sound:Destroy() end) end)
                task.delay(6, function() pcall(function() if sound.Parent then sound:Destroy() end end) end)
            end)
        end

        local function THS_CreateIndicator(character)
            if THS.Cache[character] then return end
            local head = character and character:FindFirstChild("Head")
            if not head then return end

            local billboard = Instance.new("BillboardGui")
            billboard.Name = "TianHubStunIndicator"
            billboard.Size = UDim2.fromOffset(136, 40)
            billboard.StudsOffset = Vector3.new(0, 3, 0)
            billboard.AlwaysOnTop = true
            billboard.LightInfluence = 0
            billboard.MaxDistance = 2000
            billboard.Adornee = head
            billboard.Parent = character

            -- Reuse the exact artwork ID used by TianHub's floating menu button.
            local background = Instance.new("ImageLabel")
            background.Name = "TianHubMenuBackground"
            background.Size = UDim2.fromScale(1, 1)
            background.Position = UDim2.fromScale(0, 0)
            background.BackgroundColor3 = Color3.fromRGB(17, 10, 32)
            background.BackgroundTransparency = 0
            background.BorderSizePixel = 0
            background.ClipsDescendants = true
            background.Image = "rbxassetid://134541569123256"
            background.ImageColor3 = Color3.fromRGB(190, 190, 190)
            background.ImageTransparency = 0.12
            background.ScaleType = Enum.ScaleType.Crop
            background.Parent = billboard
            Instance.new("UICorner", background).CornerRadius = UDim.new(0, 9)

            local shade = Instance.new("Frame")
            shade.Name = "ReadabilityOverlay"
            shade.Size = UDim2.fromScale(1, 1)
            shade.BackgroundColor3 = Color3.fromRGB(5, 5, 10)
            shade.BackgroundTransparency = 0.38
            shade.BorderSizePixel = 0
            shade.Parent = background
            Instance.new("UICorner", shade).CornerRadius = UDim.new(0, 9)

            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(255, 255, 255)
            stroke.Thickness = 1
            stroke.Transparency = 0.28
            stroke.Parent = background

            local title = Instance.new("TextLabel")
            title.Name = "StunText"
            title.BackgroundTransparency = 1
            title.Size = UDim2.fromScale(1, 1)
            title.Position = UDim2.fromScale(0, 0)
            title.Font = Enum.Font.GothamBlack
            title.Text = "STUNNED!"
            title.TextColor3 = Color3.new(1, 1, 1)
            title.TextSize = 15
            title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            title.TextStrokeTransparency = 0.55
            title.TextXAlignment = Enum.TextXAlignment.Center
            title.TextYAlignment = Enum.TextYAlignment.Center
            title.Parent = background

            background.Size = UDim2.fromOffset(0, 0)
            TweenService:Create(background, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.fromScale(1, 1)
            }):Play()

            THS.Cache[character] = {
                Gui = billboard,
                Stop = function() end,
            }
            return THS.Cache[character]
        end

        local function THS_SetEnabled(value)
            THS.Enabled = value == true
            if THS.Conn then
                THS.Conn:Disconnect()
                THS.Conn = nil
            end
            if not THS.Enabled then
                for character in pairs(THS.Cache) do THS_Remove(character, true) end
                return
            end

            THS.Conn = RunService.Heartbeat:Connect(function()
                local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if not myRoot then return end
                local seen = {}
                for _, player in ipairs(Players:GetPlayers()) do
                    local character = player.Character
                    if character and THS_IsKiller(player, character) then
                        local root = character:FindFirstChild("HumanoidRootPart")
                        if root then
                            local distance = (root.Position - myRoot.Position).Magnitude
                            local stunned = distance <= THS.Range and THS_IsStunned(character)
                            seen[character] = true
                            local existing = THS.Cache[character]
                            if stunned and not existing then
                                local created = THS_CreateIndicator(character)
                                if created then THS_PlaySound(character) end
                            elseif not stunned and existing then
                                THS_Remove(character, false)
                            end
                        end
                    end
                end
                for character in pairs(THS.Cache) do
                    if not seen[character] or not character.Parent then
                        THS_Remove(character, true)
                    end
                end
            end)
        end

        local stunSection = CreateSection(VisualTab, "STUN INDICATOR")
        CreateToggle(stunSection, "Enable Stun Indicator", false, THS_SetEnabled)
        TianHubState.CreateDropdown(stunSection, "Stun Sound", {
            "an anime", "Default", "Clash Royale", "Blash", "antek asing", "hidup Jokowi",
            "Kururin Kuru", "Spongebob", "Fahhhh", "Aughhh", "iPhone", "Siren"
        }, "Default", function(value)
                THS.SelectedSound = value
        end)
        CreateToggle(stunSection, "Stun Sound Alert", true, function(value)
            THS.SoundEnabled = value == true
        end)
        CreateButton(stunSection, "Preview Sound", function()
            pcall(function()
                local sound = Instance.new("Sound")
                sound.SoundId = "rbxassetid://" .. tostring(THS.Sounds[THS.SelectedSound] or THS.Sounds.Default)
                sound.Volume = THS.SoundVolume
                sound.Parent = LocalPlayer:FindFirstChildOfClass("PlayerGui") or workspace
                sound:Play()
                sound.Ended:Connect(function() pcall(function() sound:Destroy() end) end)
                task.delay(6, function() pcall(function() if sound.Parent then sound:Destroy() end end) end)
            end)
        end)
    end

    arrange("Main",
        { "MOVEMENT", "CAMERA SETTINGS", "CROSSHAIR", "STREAMER MODE" },
        { "GRAPHICS", "LIGHTING", "WEATHER & SKY", "FAKE AVATAR", "PRESET AKSESORIS & BODY" }
    )
    arrange("ESP",
        { "PLAYER ESP", "INFORMATION" },
        { "OBJECT ESP" }
    )
    arrange("Survivor",
        { "AUTO PARRY", "AUTO SKILL CHECK", "AUTO SKILL CHECK TRAP", "INVISIBLE", "ANTI SLOW VAULT" },
        { "INSTANT CHARGE 50/50", "SILENT AIM TOF", "AIMBOT SURVIVOR", "SILENT FLASHLIGHT", "SURVIVAL", "FLOWSTATE", "FAKE PERKS" }
    )
    arrange("Killer",
        { "SILENT VEIL SPEAR AIM", "SILENT AIM VEIL V2", "SILENT AIM BUTCHER", "SILENT FLASK (THE CURE)", "DASH LOCK (HIDDEN)" },
        { "KILLER COMBAT", "KILLER ATTACK", "KILLER ABILITIES", "SELECT MASKED POWER", "AUTO KILL ALL", "AUTO HIT" }
    )

    -- Settings cards are created directly by the UI builder, so order them here.
    -- Slots 1-2 of the right column are reserved for CONFIG MANAGER / INFO CONFIG (created after this block).
    local settingsLeft = { "GeneralCard", "AccentColorCard", "CustomBackgroundCard", "WindowCard", "PreferencesCard", "PlayerCard" }
    local settingsRight = { "CONFIGMANAGERCard", "INFOCONFIGCard", "ServerCard", "AboutCard" }
    local settingsCols = UI.pages.Settings.columns
    for column, names in ipairs({ settingsLeft, settingsRight }) do
        for order, name in ipairs(names) do
            local card = settingsCols[1]:FindFirstChild(name, true) or settingsCols[2]:FindFirstChild(name, true)
            if card then
                card.Parent = settingsCols[column]
                card.LayoutOrder = order
            end
        end
    end
end, function(e) logQuiet("[TianHub] arrange error: " .. tostring(e)) end)

--====================================================--
-- TIANHUB CONFIG MANAGER (ported from supplied TianHub)
-- Native TianHub Settings card; keeps existing feature code untouched.
--====================================================--
do
    local ConfigSection = CreateSection("Settings", "CONFIG MANAGER", false)
    pcall(function()
        local card = ConfigSection.Parent.Parent
        card.Parent = UI.pages.Settings.columns[2]
        card.LayoutOrder = 1
    end)
    local ConfigDir = "TianHub/Configs"
    local configName = ""
    local selectedConfig = nil
    local configDropdown = nil
    local autoLoadEnabled = false
    local autoLoadPath = ConfigDir .. "/_autoload.json"

    local function configNotify(message)
        pcall(function()
            if UI.toast then UI.toast("[CONFIG] " .. tostring(message)) end
        end)
    end

    local function ensureConfigDir()
        if type(isfolder) == "function" and type(makefolder) == "function" then
            pcall(function() if not isfolder("TianHub") then makefolder("TianHub") end end)
            pcall(function() if not isfolder(ConfigDir) then makefolder(ConfigDir) end end)
        end
    end

    local function getConfigFiles()
        local names = {}
        ensureConfigDir()
        if type(listfiles) == "function" then
            local ok, files = pcall(listfiles, ConfigDir)
            if ok and type(files) == "table" then
                for _, filePath in ipairs(files) do
                    local name = tostring(filePath):match("([^/\\]+)%.json$")
                    if name and name ~= "_autoload" then
                        table.insert(names, name)
                    end
                end
            end
        end
        table.sort(names)
        return names
    end

    local function refreshConfigDropdown()
        local names = getConfigFiles()
        if configDropdown and configDropdown.Holder then
            pcall(function() configDropdown.Holder:Destroy() end)
        end
        if #names == 0 then names = {"No saved configs"} end
        if not table.find(names, selectedConfig) then selectedConfig = nil end
        configDropdown = UI.makeDropdown(ConfigSection, "SAVED CONFIGS", names,
            selectedConfig or names[1], function(value)
                selectedConfig = value ~= "No saved configs" and value or nil
        end)
        return names
    end

    local function buildConfigSnapshot()
        local snapshot = {
            _version = 1,
            _timestamp = os.time(),
            _name = configName,
            _controls = {},
        }
        local keys = {}
        for key, control in pairs(UI.controls) do
            if type(control) == "table" and type(control.Get) == "function" and type(control.Set) == "function" then
                table.insert(keys, key)
            end
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local control = UI.controls[key]
            local ok, value = pcall(control.Get)
            if ok and (type(value) == "boolean" or type(value) == "number"
                    or type(value) == "string" or type(value) == "table") then
                local encodedOK = pcall(function() HttpService:JSONEncode(value) end)
                if encodedOK then snapshot._controls[key] = value end
            end
        end
        return snapshot
    end

    local function saveConfig(name)
        name = tostring(name or ""):gsub("[\\/:*?\"<>|]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
        if name == "" then return false, "Isi nama config terlebih dahulu" end
        if type(writefile) ~= "function" then return false, "Executor tidak mendukung writefile" end
        ensureConfigDir()
        local snapshot = buildConfigSnapshot()
        snapshot._name = name
        local okEncode, encoded = pcall(function() return HttpService:JSONEncode(snapshot) end)
        if not okEncode then return false, "Gagal membuat data config" end
        local path = ConfigDir .. "/" .. name .. ".json"
        local okWrite = pcall(writefile, path, encoded)
        if not okWrite then return false, "Gagal menyimpan config" end
        configName, selectedConfig = name, name
        refreshConfigDropdown()
        return true, "Config tersimpan: " .. name
    end

    local function loadConfig(name, quiet)
        name = tostring(name or "")
        if name == "" or name == "No saved configs" then return false, "Pilih config terlebih dahulu" end
        if type(readfile) ~= "function" or type(isfile) ~= "function" then
            return false, "Executor tidak mendukung readfile/isfile"
        end
        local path = ConfigDir .. "/" .. name .. ".json"
        if not isfile(path) then return false, "Config tidak ditemukan: " .. name end
        local okRead, raw = pcall(readfile, path)
        if not okRead or type(raw) ~= "string" then return false, "Gagal membaca config" end
        local okDecode, snapshot = pcall(function() return HttpService:JSONDecode(raw) end)
        if not okDecode or type(snapshot) ~= "table" or type(snapshot._controls) ~= "table" then
            return false, "Format config tidak valid"
        end

        local applied, failed = 0, 0
        for key, value in pairs(snapshot._controls) do
            local control = UI.controls[key]
            if control and type(control.Set) == "function" then
                local okSet = pcall(function() control.Set(value, true) end)
                if okSet then applied = applied + 1 else failed = failed + 1 end
            else
                failed = failed + 1
            end
        end
        configName, selectedConfig = name, name
        if not quiet then
            configNotify("Loaded " .. name .. " • " .. applied .. " setting" .. (failed > 0 and (" • " .. failed .. " gagal") or ""))
        end
        return true, "Config dimuat: " .. name
    end

    CreateTextBox(ConfigSection, "CONFIG NAME", "Masukkan nama config", function(value)
        configName = value
    end)

    CreateButton(ConfigSection, "SAVE CONFIG", function()
        local ok, message = saveConfig(configName)
        configNotify(message)
    end)

    refreshConfigDropdown()

    CreateButton(ConfigSection, "LOAD CONFIG", function()
        local ok, message = loadConfig(selectedConfig or configName, false)
        if not ok then configNotify(message) end
    end)

    CreateButton(ConfigSection, "DELETE CONFIG", function()
        local name = selectedConfig
        if not name then configNotify("Pilih config terlebih dahulu"); return end
        local path = ConfigDir .. "/" .. name .. ".json"
        if type(isfile) == "function" and type(delfile) == "function" and isfile(path) then
            local ok = pcall(delfile, path)
            if ok then
                selectedConfig = nil
                refreshConfigDropdown()
                configNotify("Config dihapus: " .. name)
            else
                configNotify("Gagal menghapus config")
            end
        else
            configNotify("File config tidak ditemukan atau executor tidak mendukung delfile")
        end
    end)

    CreateButton(ConfigSection, "REFRESH CONFIG LIST", function()
        refreshConfigDropdown()
        configNotify("Daftar config diperbarui")
    end)

    CreateToggle(ConfigSection, "AUTO LOAD LAST CONFIG", false, function(enabled)
        autoLoadEnabled = enabled == true
        ensureConfigDir()
        if type(writefile) == "function" then
            local ok, encoded = pcall(function()
                return HttpService:JSONEncode({Enabled = autoLoadEnabled, Name = selectedConfig or configName})
            end)
            if ok then pcall(writefile, autoLoadPath, encoded) end
        end
    end)

    -- Restore the auto-load preference and last selected config after controls exist.
    task.defer(function()
        ensureConfigDir()
        if type(readfile) == "function" and type(isfile) == "function" and isfile(autoLoadPath) then
            local ok, raw = pcall(readfile, autoLoadPath)
            if ok and type(raw) == "string" then
                local decodedOK, data = pcall(function() return HttpService:JSONDecode(raw) end)
                if decodedOK and type(data) == "table" then
                    autoLoadEnabled = data.Enabled == true
                    local rememberedName = tostring(data.Name or "")
                    if autoLoadEnabled and rememberedName ~= "" then
                        task.wait(0.35)
                        local loaded, err = loadConfig(rememberedName, true)
                        if loaded then
                            configNotify("Auto loaded: " .. rememberedName)
                        else
                            warn("[TianHub Config] Auto load failed: " .. tostring(err))
                        end
                    end
                end
            end
        end
    end)
end

-- INFO CONFIG: adapted from the Config Info paragraph in the supplied TianHub.
do
    local InfoConfigSection = CreateSection("Settings", "INFO CONFIG", false)
    pcall(function()
        local card = InfoConfigSection.Parent.Parent
        card.Parent = UI.pages.Settings.columns[2]
        card.LayoutOrder = 2
    end)
    local info = Instance.new("TextLabel")
    info.Name = "ConfigUsageInfo"
    info.BackgroundTransparency = 1
    info.BorderSizePixel = 0
    info.Size = UDim2.new(1, -8, 0, 0)
    info.AutomaticSize = Enum.AutomaticSize.Y
    info.Font = Enum.Font.Gotham
    info.TextSize = 12
    info.TextColor3 = C.muted
    info.TextXAlignment = Enum.TextXAlignment.Left
    info.TextYAlignment = Enum.TextYAlignment.Top
    info.TextWrapped = true
    info.RichText = false
    info.Text = "CARA PAKAI CONFIG\n• Save: tulis nama config, klik Save\n• Load: pilih Saved Configs, klik Load\n• Load akan menerapkan kembali setting fitur yang tersimpan\n• Auto Load: config terakhir dapat dipulihkan saat script start\n• Delete: hapus config yang dipilih"
    info.Parent = InfoConfigSection
end

-- KEY MANAGER: reset key yang disimpan lewat toggle "Save Key" di key gate.
-- Nama file harus sama dengan CFG.SaveFile di bagian KEY SYSTEM (bawah).
do
    local KeyFile = "TianHubPremium_Key.txt"
    local KeySection = CreateSection("Settings", "KEY MANAGER", false)
    pcall(function()
        local card = KeySection.Parent.Parent
        card.Parent = UI.pages.Settings.columns[2]
        card.LayoutOrder = 3
    end)

    local function keyNotify(message)
        pcall(function()
            if UI.toast then UI.toast("[KEY] " .. tostring(message)) end
        end)
    end

    local function hasSavedKey()
        if type(isfile) ~= "function" then return false end
        local ok, has = pcall(isfile, KeyFile)
        return ok and has == true
    end

    local statusLabel = Instance.new("TextLabel")
    statusLabel.Name = "KeyStatus"
    statusLabel.BackgroundTransparency = 1
    statusLabel.BorderSizePixel = 0
    statusLabel.Size = UDim2.new(1, -8, 0, 0)
    statusLabel.AutomaticSize = Enum.AutomaticSize.Y
    statusLabel.Font = Enum.Font.Gotham
    statusLabel.TextSize = 12
    statusLabel.TextColor3 = C.muted
    statusLabel.TextXAlignment = Enum.TextXAlignment.Left
    statusLabel.TextYAlignment = Enum.TextYAlignment.Top
    statusLabel.TextWrapped = true
    statusLabel.Parent = KeySection

    local function refreshKeyStatus()
        if type(isfile) ~= "function" or type(writefile) ~= "function" then
            statusLabel.Text = "Executor ini tidak mendukung Save Key."
        elseif hasSavedKey() then
            statusLabel.Text = "Status: key tersimpan. Execute berikutnya langsung masuk tanpa input key."
        else
            statusLabel.Text = "Status: tidak ada key tersimpan. Execute berikutnya akan minta key."
        end
    end
    refreshKeyStatus()

    CreateButton(KeySection, "RESET SAVED KEY", function()
        if not hasSavedKey() then
            keyNotify("Tidak ada key yang tersimpan")
            refreshKeyStatus()
            return
        end
        local removed = false
        if type(delfile) == "function" then
            removed = pcall(delfile, KeyFile)
        end
        -- fallback: executor tanpa delfile -> kosongkan isi file (key gate menganggap kosong = belum ada key)
        if not removed and type(writefile) == "function" then
            removed = pcall(writefile, KeyFile, "")
        end
        refreshKeyStatus()
        if removed then
            keyNotify("Save key direset. Execute berikutnya akan minta key lagi")
        else
            keyNotify("Gagal mereset save key")
        end
    end)

    CreateButton(KeySection, "REFRESH KEY STATUS", function()
        refreshKeyStatus()
        keyNotify("Status key diperbarui")
    end)
end

-- Show the TianHub interface even if an optional Killer integration fails.
-- Keep logo resolution isolated so it cannot prevent the menu from opening.
UI.gui.Enabled = true
pcall(function() UI.startLogoResolver(UI.gui) end)
pcall(function() UI.openUI() end)
originalPrint("TianHub loaded")
]=]
-- ============================================================
--  TianHub Premium | KEY SYSTEM  (License Authentication UI)
--  Tidak ada tombol tutup/kembali, script lanjut HANYA setelah key valid.
--  Key otomatis tersimpan di dalam kode (tanpa tombol Save Key).
--  Ukuran UI mengikuti tinggi layar (proporsi sama di HP maupun PC).
-- ============================================================
do
    local Players = game:GetService("Players")
    local TweenService = game:GetService("TweenService")
    local Lighting = game:GetService("Lighting")
    local LP = Players.LocalPlayer
    while not LP do task.wait() LP = Players.LocalPlayer end

    -- ===== KONFIGURASI (GANTI KEY DI SINI) =====
    local CFG = {
        Title       = "License Authentication",
        Subtitle    = "Enter your license key to verify your session.",
        Placeholder = "JNK-XXXX-XXXX-XXXX",
        Footer      = "HWID Bound \u{2022} v2.4",
        Keys     = { "VIP-9X7K-2PVM-84QZ-7LXA" },   -- << ganti / tambah key lu di sini (tidak peduli huruf besar/kecil)
        KeyURL   = "",                               -- opsional: link raw teks, 1 key per baris
        AutoSave = true,                             -- key otomatis disimpan di dalam kode setelah valid
        SaveFile = "TianHubPremium_Key.txt",
        ShowDelay = 4,                               -- detik: UI muncul setelah execute (script utama dicompile di belakang)
        MaxTries = 5,                                -- salah sebanyak ini -> dikunci sementara
        LockSecs = 15,
    }

    local WHITE = Color3.fromRGB(255, 255, 255)
    local RED   = Color3.fromRGB(255, 85, 85)
    local GREEN = Color3.fromRGB(52, 199, 89)
    local GRAY_ICON = Color3.fromRGB(150, 150, 160)

    local function trim(s)
        return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end

    local function new(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props or {}) do pcall(function() o[k] = v end) end
        if parent then o.Parent = parent end
        return o
    end

    local function tw(obj, t, props, style, dir)
        local tween = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
        tween:Play()
        return tween
    end

    local function font(weight)
        return Font.new("rbxasset://fonts/families/Roboto.json", weight, Enum.FontStyle.Normal)
    end
    local function mono()
        return Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal)
    end

    local function guiParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        local ok2 = pcall(function() return game:GetService("CoreGui"):GetChildren() end)
        if ok2 then return game:GetService("CoreGui") end
        return LP:WaitForChild("PlayerGui")
    end

    -- ===== IKON (digambar pakai Frame, tanpa asset eksternal) =====
    local function round(o, r) return new("UICorner", { CornerRadius = r or UDim.new(1, 0) }, o) end

    local function seg(parent, x1, y1, x2, y2, th, col)
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        local f = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2),
            Size = UDim2.fromOffset(len + th - 0.6, th - 0.6), Rotation = math.deg(math.atan2(dy, dx)),
            BackgroundColor3 = col, BorderSizePixel = 0,
        }, parent)
        round(f)
        new("UIStroke", { Color = col, Thickness = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
        return f
    end

    -- polyline: pts di grid 24, dipetakan ke piksel: px = (x - gx) * s + pad
    local function poly(parent, pts, gx, gy, s, pad, th, col)
        local P = {}
        for i, p in ipairs(pts) do P[i] = { (p[1] - gx) * s + pad, (p[2] - gy) * s + pad } end
        for i = 1, #P - 1 do seg(parent, P[i][1], P[i][2], P[i + 1][1], P[i + 1][2], th, col) end
    end

    local function ring(parent, cx, cy, rOuter, th, col)
        local d = math.max(2, 2 * (rOuter - th))
        local f = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
            Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1, BorderSizePixel = 0,
        }, parent)
        round(f)
        new("UIStroke", { Color = col, Thickness = th, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
        return f
    end

    local function cubic(p0, p1, p2, p3, n, out)
        for i = 1, n do
            local t = i / n
            local u = 1 - t
            out[#out + 1] = {
                u*u*u*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t*t*t*p3[1],
                u*u*u*p0[2] + 3*u*u*t*p1[2] + 3*u*t*t*p2[2] + t*t*t*p3[2],
            }
        end
    end

    -- KUNCI: dirakit lurus (cincin kiri, batang ke kanan, 2 gigi ke bawah) lalu diputar -45 derajat
    local function keyGlyph(parent, cx, cy, rr, total, ringTh, shTh, toothLen, toothTh, col)
        local box = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy),
            Size = UDim2.fromOffset(total, total), BackgroundTransparency = 1, Rotation = -45,
        }, parent)
        local mid = total / 2
        ring(box, rr, mid, rr, ringTh, col)
        local sx = 2 * rr - ringTh * 0.5
        local shaft = new("Frame", {
            Position = UDim2.fromOffset(sx, mid - shTh / 2), Size = UDim2.fromOffset(total - sx, shTh),
            BackgroundColor3 = col, BorderSizePixel = 0,
        }, box)
        round(shaft, UDim.new(0, shTh * 0.4))
        for _, x in ipairs({ total - toothTh - 0.2, total - toothTh - 4.4 }) do
            local t = new("Frame", {
                Position = UDim2.fromOffset(x, mid), Size = UDim2.fromOffset(toothTh, shTh / 2 + toothLen),
                BackgroundColor3 = col, BorderSizePixel = 0,
            }, box)
            round(t, UDim.new(0, toothTh * 0.4))
        end
    end

    -- ikon perisai + kunci (kiri atas). Semua angka diukur dari gambar asli (koordinat kartu - (36,40)).
    local function shieldIcon(parent)
        local OX, OY = 36, 40
        local TH = 4
        local C1, C2 = { 188, 190, 205 }, { 144, 146, 159 }   -- gradasi kiri-atas -> kanan-bawah
        local function colAt(x, y)
            local t = math.clamp(((x - 41) / 46 + (y - 43) / 55.5) / 2, 0, 1)
            return Color3.fromRGB(
                math.floor(C1[1] + (C2[1] - C1[1]) * t), math.floor(C1[2] + (C2[2] - C1[2]) * t), math.floor(C1[3] + (C2[3] - C1[3]) * t))
        end
        local function line(x1, y1, x2, y2)
            seg(parent, x1 - OX, y1 - OY, x2 - OX, y2 - OY, TH, colAt((x1 + x2) / 2, (y1 + y2) / 2))
        end

        -- titik tengah garis (koordinat kartu)
        local L, R, MID = 43, 85, 64
        local yCorner, yApex, ySide, yTip = 53.4, 45.2, 75, 96.3

        -- ATAS: dua garis lurus membentuk atap
        line(L, yCorner, MID, yApex)
        line(MID, yApex, R, yCorner)
        -- SISI lurus
        line(L, yCorner, L, ySide)
        line(R, yCorner, R, ySide)

        -- BAWAH: kurva bezier (hasil fitting ke gambar asli) kiri & kanan
        local function bez(p0, p1, p2, p3, t)
            local u = 1 - t
            return u*u*u*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t*t*t*p3[1],
                   u*u*u*p0[2] + 3*u*u*t*p1[2] + 3*u*t*t*p2[2] + t*t*t*p3[2]
        end
        local function curve(sign)
            local function X(x) return MID + sign * (MID - x) end
            local p0, p1, p2, p3 = { X(43), ySide }, { X(43), 80 }, { X(53), 92.8 }, { X(64), yTip }
            local px, py = p0[1], p0[2]
            local N = 16
            for i = 1, N do
                local x, y = bez(p0, p1, p2, p3, i / N)
                line(px, py, x, y)
                px, py = x, y
            end
        end
        curve(1)
        curve(-1)

        -- KUNCI: cincin (pusat 58.5,74.5 r luar 7), batang 45 derajat ke kanan-atas, 2 gigi kecil
        local KC = Color3.fromRGB(172, 174, 188)
        local total = 31
        local ringCx, ringCy, rr = 58.5 - OX, 74.5 - OY, 7
        local k = (total / 2 - rr) * 0.7071
        keyGlyph(parent, ringCx + k, ringCy - k, rr, total, 3.8, 3.2, 3.6, 2.4, KC)
    end

    -- ikon kunci kecil (di dalam kotak input)
    local function keyIcon(parent, col)
        keyGlyph(parent, 12, 12, 5, 21, 2, 2, 3.4, 2, col)
    end

    -- ===== VALIDASI KEY =====
    local function loadKeys()
        local list = {}
        for _, k in ipairs(CFG.Keys) do list[trim(k):lower()] = true end
        if CFG.KeyURL ~= "" then
            local ok, body = pcall(function() return game:HttpGet(CFG.KeyURL) end)
            if ok and type(body) == "string" then
                for line in body:gmatch("[^\r\n]+") do
                    local k = trim(line)
                    if k ~= "" then list[k:lower()] = true end
                end
            end
        end
        return list
    end

    local done = false
    local compiled
    local function precompile()
        if compiled or type(__TIAN_SRC) ~= "string" or type(loadstring) ~= "function" then return end
        local f, err = loadstring(__TIAN_SRC)
        if f then compiled = f else warn("[TianHub] compile error: " .. tostring(err)) end
    end

    -- key tersimpan: kalau ada dan masih valid -> langsung masuk tanpa UI.
    -- Kalau key di script diganti, key lama otomatis ditolak (file lama dihapus) dan UI muncul lagi.
    local fsOK = type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function"
    if fsOK then
        local okf, saved = pcall(function() return isfile(CFG.SaveFile) and readfile(CFG.SaveFile) or nil end)
        if okf and saved and trim(saved) ~= "" then
            if loadKeys()[trim(saved):lower()] then
                done = true
            else
                pcall(function() if type(delfile) == "function" then delfile(CFG.SaveFile) end end)
            end
        end
    end

    if not done then
        local t0 = os.clock()
        precompile()  -- compile script utama selagi nunggu, jadi UI nanti mulus
        local remain = CFG.ShowDelay - (os.clock() - t0)
        if remain > 0 then task.wait(remain) end

        -- bersihkan instance lama kalau script dijalankan ulang
        local parent = guiParent()
        local old = parent:FindFirstChild("TianHubPremiumKey")
        if old then old:Destroy() end
        local oldBlur = Lighting:FindFirstChild("TianHubKeyBlur")
        if oldBlur then oldBlur:Destroy() end

        local gui = new("ScreenGui", {
            Name = "TianHubPremiumKey", IgnoreGuiInset = true, ResetOnSpawn = false,
            DisplayOrder = 2147483647, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })
        pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
        gui.Parent = parent

        -- latar gelap + penahan input (Modal = true supaya kursor PC bebas & klik tidak tembus)
        local dim = new("TextButton", {
            Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(12, 10, 20), BackgroundTransparency = 1,
            Text = "", AutoButtonColor = false, Modal = true, BorderSizePixel = 0, ZIndex = 1,
        }, gui)

        local glows = {}
        local glowScale = { Scale = 1 }

        -- root 670x390 (ukuran dari desain), diskalakan ikut tinggi layar
        local root = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(670, 390), BackgroundTransparency = 1, ZIndex = 3,
        }, gui)
        local viewScale = new("UIScale", { Scale = 1 }, root)
        local function updateScale()
            local cam = workspace.CurrentCamera
            local sz = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local sc = math.clamp(math.min(sz.Y * 0.52 / 390, sz.X * 0.92 / 670), 0.3, 2.2)
            viewScale.Scale = sc
            glowScale.Scale = math.max(sz.X, sz.Y) / 1400 * 0.9
        end
        updateScale()
        local camConn
        local function hookCam()
            if camConn then camConn:Disconnect() end
            local cam = workspace.CurrentCamera
            if cam then camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale) end
        end
        hookCam()
        workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function() hookCam(); updateScale() end)

        -- ===== KARTU UTAMA =====
        local modal = new("CanvasGroup", {
            Name = "Modal", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(17, 17, 19),
            BorderSizePixel = 0, GroupTransparency = 1,
        }, root)
        round(modal, UDim.new(0, 24))
        new("UIStroke", { Color = Color3.fromRGB(44, 44, 49), Thickness = 1.5 }, modal)
        local pop = new("UIScale", { Scale = 0.92 }, modal)

        -- ikon perisai
        local iconBox = new("Frame", {
            Position = UDim2.fromOffset(36, 40), Size = UDim2.fromOffset(60, 66), BackgroundTransparency = 1,
        }, modal)
        shieldIcon(iconBox)

        -- judul + badge PROTECTED
        local head = new("Frame", {
            Position = UDim2.fromOffset(117, 36), Size = UDim2.fromOffset(530, 36), BackgroundTransparency = 1,
        }, modal)
        new("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 16),
        }, head)
        new("TextLabel", {
            LayoutOrder = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), BackgroundTransparency = 1,
            Text = CFG.Title, TextColor3 = WHITE, TextSize = 29, TextXAlignment = Enum.TextXAlignment.Left,
            FontFace = font(Enum.FontWeight.SemiBold),
        }, head)
        local pill = new("Frame", {
            LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30),
            BackgroundColor3 = Color3.fromRGB(30, 30, 33), BorderSizePixel = 0,
        }, head)
        round(pill)
        new("UIStroke", { Color = Color3.fromRGB(56, 56, 62), Thickness = 1.2 }, pill)
        new("UIPadding", { PaddingLeft = UDim.new(0, 13), PaddingRight = UDim.new(0, 15) }, pill)
        new("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7),
        }, pill)
        -- ikon gembok
        local lock = new("Frame", { LayoutOrder = 1, Size = UDim2.fromOffset(12, 15), BackgroundTransparency = 1 }, pill)
        local sh = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(6, 1.5), Size = UDim2.fromOffset(6.5, 8),
            BackgroundTransparency = 1, BorderSizePixel = 0,
        }, lock)
        round(sh, UDim.new(0, 3.5))
        new("UIStroke", { Color = GRAY_ICON, Thickness = 1.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, sh)
        local lb = new("Frame", {
            Position = UDim2.fromOffset(0, 6.5), Size = UDim2.fromOffset(12, 8.5), BackgroundColor3 = GRAY_ICON, BorderSizePixel = 0,
        }, lock)
        round(lb, UDim.new(0, 2.5))
        new("TextLabel", {
            LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), BackgroundTransparency = 1,
            Text = "PROTECTED", TextColor3 = Color3.fromRGB(150, 150, 158), TextSize = 14,
            TextXAlignment = Enum.TextXAlignment.Left, FontFace = font(Enum.FontWeight.Bold),
        }, pill)

        new("TextLabel", {
            Position = UDim2.fromOffset(117, 78), Size = UDim2.fromOffset(520, 28), BackgroundTransparency = 1,
            Text = CFG.Subtitle, TextColor3 = Color3.fromRGB(142, 142, 152), TextSize = 19,
            TextXAlignment = Enum.TextXAlignment.Left, FontFace = font(Enum.FontWeight.Regular),
        }, modal)

        -- ===== KOTAK INPUT =====
        local inputFrame = new("Frame", {
            Position = UDim2.fromOffset(34, 142), Size = UDim2.fromOffset(602, 59),
            BackgroundColor3 = Color3.fromRGB(21, 21, 23), BorderSizePixel = 0,
        }, modal)
        round(inputFrame, UDim.new(0, 15))
        local inputStroke = new("UIStroke", { Color = Color3.fromRGB(50, 50, 56), Thickness = 1.5 }, inputFrame)

        local kIcon = new("Frame", {
            Position = UDim2.fromOffset(19, 18), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1,
        }, inputFrame)
        keyIcon(kIcon, Color3.fromRGB(128, 128, 138))

        local box = new("TextBox", {
            Position = UDim2.fromOffset(60, 0), Size = UDim2.fromOffset(415, 59), BackgroundTransparency = 1,
            Text = "", PlaceholderText = CFG.Placeholder, PlaceholderColor3 = Color3.fromRGB(86, 86, 95),
            TextColor3 = WHITE, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.AtEnd,
            FontFace = font(Enum.FontWeight.Regular),
        }, inputFrame)

        -- tombol Paste
        local pasteBtn = new("TextButton", {
            Position = UDim2.fromOffset(489, 12), Size = UDim2.fromOffset(95, 34), AutoButtonColor = false, Text = "",
            BackgroundColor3 = Color3.fromRGB(38, 38, 42), BorderSizePixel = 0,
        }, inputFrame)
        round(pasteBtn, UDim.new(0, 9))
        new("UIStroke", { Color = Color3.fromRGB(62, 62, 69), Thickness = 1.2 }, pasteBtn)
        -- ikon clipboard
        local clipBody = new("Frame", {
            Position = UDim2.fromOffset(14, 9), Size = UDim2.fromOffset(13, 16), BackgroundTransparency = 1, BorderSizePixel = 0,
        }, pasteBtn)
        round(clipBody, UDim.new(0, 3))
        new("UIStroke", { Color = Color3.fromRGB(225, 225, 230), Thickness = 1.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, clipBody)
        local clipTop = new("Frame", {
            Position = UDim2.fromOffset(17, 6.5), Size = UDim2.fromOffset(7, 4), BackgroundColor3 = Color3.fromRGB(38, 38, 42), BorderSizePixel = 0,
        }, pasteBtn)
        round(clipTop, UDim.new(0, 2))
        new("UIStroke", { Color = Color3.fromRGB(225, 225, 230), Thickness = 1.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, clipTop)
        new("TextLabel", {
            Position = UDim2.fromOffset(37, 0), Size = UDim2.fromOffset(55, 34), BackgroundTransparency = 1,
            Text = "Paste", TextColor3 = Color3.fromRGB(232, 232, 236), TextSize = 17,
            TextXAlignment = Enum.TextXAlignment.Left, FontFace = font(Enum.FontWeight.Medium),
        }, pasteBtn)
        pasteBtn.MouseEnter:Connect(function() tw(pasteBtn, 0.15, { BackgroundColor3 = Color3.fromRGB(52, 52, 58) }) tw(clipTop, 0.15, { BackgroundColor3 = Color3.fromRGB(52, 52, 58) }) end)
        pasteBtn.MouseLeave:Connect(function() tw(pasteBtn, 0.15, { BackgroundColor3 = Color3.fromRGB(38, 38, 42) }) tw(clipTop, 0.15, { BackgroundColor3 = Color3.fromRGB(38, 38, 42) }) end)

        box.Focused:Connect(function() tw(inputStroke, 0.2, { Color = Color3.fromRGB(96, 96, 108) }) end)
        box.FocusLost:Connect(function() tw(inputStroke, 0.2, { Color = Color3.fromRGB(50, 50, 56) }) end)

        -- ===== TOMBOL VERIFY (dengan glow lembut) =====
        local glowA = new("Frame", {
            Position = UDim2.fromOffset(28, 218), Size = UDim2.fromOffset(614, 62), BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.94, BorderSizePixel = 0,
        }, modal)
        round(glowA, UDim.new(0, 18))
        local glowB = new("Frame", {
            Position = UDim2.fromOffset(23, 213), Size = UDim2.fromOffset(624, 72), BackgroundColor3 = WHITE,
            BackgroundTransparency = 0.975, BorderSizePixel = 0,
        }, modal)
        round(glowB, UDim.new(0, 22))
        glowB.ZIndex = 1; glowA.ZIndex = 1

        local BTN_COL = Color3.fromRGB(245, 245, 247)
        local btn = new("TextButton", {
            Position = UDim2.fromOffset(34, 224), Size = UDim2.fromOffset(602, 50), AutoButtonColor = false,
            BackgroundColor3 = BTN_COL, BorderSizePixel = 0, Text = "Verify License",
            TextColor3 = Color3.fromRGB(10, 10, 12), TextSize = 21, FontFace = font(Enum.FontWeight.Medium), ZIndex = 2,
        }, modal)
        round(btn, UDim.new(0, 12))
        btn.MouseEnter:Connect(function() tw(btn, 0.15, { BackgroundColor3 = WHITE }) end)
        btn.MouseLeave:Connect(function() tw(btn, 0.15, { BackgroundColor3 = BTN_COL }) end)
        btn.MouseButton1Down:Connect(function() tw(btn, 0.08, { Size = UDim2.fromOffset(594, 47), Position = UDim2.fromOffset(38, 225.5) }) end)
        local function btnUp() tw(btn, 0.15, { Size = UDim2.fromOffset(602, 50), Position = UDim2.fromOffset(34, 224) }, Enum.EasingStyle.Back) end
        btn.MouseButton1Up:Connect(btnUp)
        btn.MouseLeave:Connect(btnUp)

        -- ===== GARIS + FOOTER =====
        new("Frame", {
            Position = UDim2.fromOffset(34, 308), Size = UDim2.fromOffset(602, 1),
            BackgroundColor3 = Color3.fromRGB(38, 38, 43), BorderSizePixel = 0,
        }, modal)

        local dot = new("Frame", {
            Position = UDim2.fromOffset(38, 338), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = GREEN, BorderSizePixel = 0,
        }, modal)
        round(dot)
        local status = new("TextLabel", {
            Position = UDim2.fromOffset(56, 328), Size = UDim2.fromOffset(330, 30), BackgroundTransparency = 1,
            Text = "Auth Online", TextColor3 = Color3.fromRGB(142, 142, 152), TextSize = 18,
            TextXAlignment = Enum.TextXAlignment.Left, FontFace = font(Enum.FontWeight.Regular),
        }, modal)
        new("TextLabel", {
            Position = UDim2.fromOffset(386, 328), Size = UDim2.fromOffset(250, 30), BackgroundTransparency = 1,
            Text = CFG.Footer, TextColor3 = Color3.fromRGB(120, 120, 130), TextSize = 17,
            TextXAlignment = Enum.TextXAlignment.Right, FontFace = mono(),
        }, modal)

        -- pesan status tampil di footer kiri (kembali ke "Auth Online" kalau kosong)
        local function setStatus(text, col)
            if text == "" then
                status.Text = "Auth Online"
                status.TextColor3 = Color3.fromRGB(142, 142, 152)
                dot.BackgroundColor3 = GREEN
            else
                status.Text = text
                status.TextColor3 = col or RED
                dot.BackgroundColor3 = col or RED
            end
        end

        -- ===== PASTE =====
        local function readClip()
            local readers = {
                function() return getclipboard() end,
                function() return readclipboard() end,
                function() return get_clipboard() end,
            }
            for _, fn in ipairs(readers) do
                local ok, v = pcall(fn)
                if ok and type(v) == "string" and v ~= "" then return v end
            end
            return nil
        end
        pasteBtn.Activated:Connect(function()
            local txt = readClip()
            if txt then
                box.Text = trim(txt)
                setStatus("", RED)
            else
                setStatus("Clipboard not supported, paste manually", RED)
                box:CaptureFocus()
            end
        end)

        -- ===== EFEK =====
        local function shake()
            task.spawn(function()
                for i = 1, 6 do
                    local dx = (i % 2 == 0 and 1 or -1) * (16 - i * 2)
                    tw(modal, 0.04, { Position = UDim2.new(0, dx, 0, 0) })
                    task.wait(0.045)
                end
                tw(modal, 0.06, { Position = UDim2.new(0, 0, 0, 0) })
            end)
            tw(inputStroke, 0.1, { Color = RED })
            task.delay(0.5, function() tw(inputStroke, 0.3, { Color = Color3.fromRGB(50, 50, 56) }) end)
        end

        -- intro
        tw(dim, 0.45, { BackgroundTransparency = 0.78 })
        for _, g in ipairs(glows) do tw(g, 0.8, { BackgroundTransparency = 0.975 }) end
        tw(modal, 0.5, { GroupTransparency = 0 }, Enum.EasingStyle.Quint)
        tw(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
        -- compile script utama di belakang, setelah UI tampil & animasi masuk selesai
        task.delay(0.9, precompile)

        -- ===== LOGIKA VERIFIKASI =====
        local verifying, tries, lockedUntil = false, 0, 0
        local function submit()
            if verifying or done then return end
            local now = os.clock()
            if now < lockedUntil then
                setStatus(string.format("Too many attempts. Wait %ds", math.ceil(lockedUntil - now)), RED)
                shake()
                return
            end
            local key = trim(box.Text)
            if key == "" then
                setStatus("Please enter your license key", RED)
                shake()
                return
            end
            verifying = true
            btn.Text = "Verifying..."
            setStatus("", RED)
            task.spawn(function()
                task.wait(0.35)
                local ok = loadKeys()[key:lower()] == true
                if ok then
                    setStatus("License verified. Welcome!", GREEN)
                    btn.Text = "Verified"
                    -- AUTO SAVE: key langsung disimpan (tanpa tombol)
                    if fsOK and CFG.AutoSave then
                        pcall(writefile, CFG.SaveFile, key)
                    end
                    task.wait(0.45)
                    tw(modal, 0.45, { GroupTransparency = 1 }, Enum.EasingStyle.Quint)
                    tw(pop, 0.45, { Scale = 1.06 }, Enum.EasingStyle.Quint)
                    tw(dim, 0.5, { BackgroundTransparency = 1 })
                    for _, g in ipairs(glows) do tw(g, 0.5, { BackgroundTransparency = 1 }) end
                    task.wait(0.55)
                    pcall(function() gui:Destroy() end)
                    done = true
                else
                    tries = tries + 1
                    btn.Text = "Verify License"
                    if tries >= CFG.MaxTries then
                        lockedUntil = os.clock() + CFG.LockSecs
                        tries = 0
                        setStatus(string.format("Too many attempts. Wait %ds", CFG.LockSecs), RED)
                    else
                        setStatus("Invalid license key", RED)
                    end
                    shake()
                end
                verifying = false
            end)
        end
        btn.Activated:Connect(submit)
        box.FocusLost:Connect(function(enter) if enter then submit() end end)

        -- tahan script di sini sampai key valid (UI dipasang ulang kalau dihapus paksa)
        while not done do
            task.wait(0.1)
            if gui and not gui.Parent and not done then
                pcall(function() gui.Parent = guiParent() end)
            end
        end
    end

    -- KEY VALID -> jalankan script utama (sudah dicompile di belakang saat UI tampil)
    if type(__TIAN_SRC) == "string" then
        precompile()
        if compiled then compiled() else error("[TianHub] script utama gagal dimuat (loadstring)") end
    end
end
-- ============================================================
--  KEY VALID -> script utama lanjut di bawah ini
-- ============================================================
