-- OtterhookLib.lua  (bundled 2026-12-17)  generated builders + runtime; source: ui-otterlib/
-- ===== runtime/core.lua =====
-- otterhook lib runtime, part 1 (core): the Library table, the internal helper table L, theme, flags, popups, search registry,
-- keybind list, dragging with snap guides, the ScreenGui, menu open / close, notifications, watermark, unload.
-- Bundle order: core.lua -> generated/ui_build.lua -> elements.lua -> popups.lua -> window.lua -> panels.lua -> music.lua -> config.lua -> players.lua.
-- `Build` (the generated builders) is declared AFTER this file, so nothing here names it: window.lua calls L.bindBuild(Build) and core reads L.Build
-- at run time. See runtime/CORE_API.md for the helper contract.

local Library = {}
local L = {}

-- ===== services, a second copy =====
L.Players = game:GetService("Players")
L.UIS = game:GetService("UserInputService")
L.TweenService = game:GetService("TweenService")
L.RunService = game:GetService("RunService")
L.Http = game:GetService("HttpService")
L.GuiService = game:GetService("GuiService")
L.TextService = game:GetService("TextService")
L.LocalPlayer = L.Players.LocalPlayer

do
	local ok, genv = pcall(function() return getgenv() end)
	L.genv = ok and type(genv) == "table" and genv or nil
	local old = L.genv and rawget(L.genv, "Library")
	if type(old) == "table" and type(old.Unload) == "function" then pcall(function() old:Unload() end) end
end

-- ===== the Library table =====
Library.__index = Library
Library.Flags = {}
Library.SetFlags = {}
Library.Connections = {}
Library.Threads = {}
Library.OnUnload = {}
Library.Windows = {}
Library.Alive = true
Library.Open = true
Library.FlagCount = 0
Library.Animations = true
Library.FadeTime = 0.2
Library.MenuKeybind = tostring(Enum.KeyCode.RightShift)
Library.Name = "Otterhook"
Library.Site = "otterhook.xyz"
Library.Tier = nil          -- footer text; "Lifetime" when nil
Library.TagGame = nil       -- window subtitle; the place's name when nil
Library.Env = (L.genv and (rawget(L.genv, "OtterhookLibEnv") or rawget(L.genv, "OtterhookEnv"))) or {}
Library.Folders = { Directory = "Otterhook", Configs = "Otterhook/configs", Assets = "Otterhook/assets", Icons = "Otterhook/icons" }
if type(Library.Env.Folders) == "table" then for k, v in Library.Env.Folders do Library.Folders[k] = v end end
Library.IsMobile = L.UIS.TouchEnabled and not L.UIS.KeyboardEnabled
if L.genv then L.genv.Library = Library end

-- ===== small helpers =====
-- Data.Name / Data.name: the first of the given keys that is set (the exact key, then its lower-case form)
function L.field(Data, ...)
	if type(Data) ~= "table" then return nil end
	for _, k in { ... } do
		local v = Data[k]
		if v == nil then v = Data[string.lower(k)] end
		if v ~= nil then return v end
	end
	return nil
end
Library.field = L.field

function L.warn(...) warn("[otterhook lib]", ...) end

-- a user callback: errors are caught, printed and shown as a notification
function L.safe(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if not ok then
		L.warn("callback error: " .. tostring(err))
		if Library.Notification then pcall(Library.Notification, Library, "Callback error: " .. tostring(err), 4, Color3.fromRGB(235, 80, 80)) end
	end
	return ok
end
function Library:SafeCall(fn, ...) return L.safe(fn, ...) end

-- run a piece of setup that must not stop the rest (e.g. an element of the settings page)
function L.try(what, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then L.warn(tostring(what) .. ": " .. tostring(err)) end
	return ok, err
end

function L.escape(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

function L.root(P) return P and (P.root or P.Root) end

-- ===== connections and threads (all dropped on Unload) =====
function L.conn(signal, fn)
	local c = signal:Connect(fn)
	Library.Connections[#Library.Connections + 1] = c
	return c
end
function Library:Connect(signal, fn) return L.conn(signal, fn) end
function Library:Disconnect(c) if c then pcall(function() c:Disconnect() end) end end

function L.thread(fn, ...)
	local th = task.spawn(fn, ...)
	Library.Threads[#Library.Threads + 1] = th
	return th
end
-- calls fn every `interval` seconds while the library is loaded (fn returning false stops it)
function L.loop(interval, fn)
	return L.thread(function()
		while Library.Alive do
			local ok, r = pcall(fn)
			if not ok then L.warn("loop: " .. tostring(r)) elseif r == false then break end
			task.wait(interval)
		end
	end)
end

-- ===== tween =====
function L.tween(inst, props, t, style, dir)
	if not inst then return nil end
	t = (Library.Animations == false) and 0 or (tonumber(t) or 0.15)
	local ok, tw = pcall(function()
		return L.TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	end)
	if ok and tw then tw:Play() return tw end
	for k, v in props do pcall(function() inst[k] = v end) end
	return nil
end
function Library:TweenTo(inst, props, t) return L.tween(inst, props, t) end

-- ===== fonts (Inter = Roblox cloud font rbxassetid://12187365364; Env.FontFace replaces the family) =====
do
	local cache = {}
	local FAMILY = "rbxassetid://12187365364"
	if typeof(Library.Env.FontFace) == "Font" then FAMILY = Library.Env.FontFace.Family end
	local W = Enum.FontWeight
	function L.font(weight)
		local w = weight
		if type(w) == "number" then
			w = (w >= 800 and W.ExtraBold) or (w >= 700 and W.Bold) or (w >= 600 and W.SemiBold) or (w >= 500 and W.Medium) or W.Regular
		elseif type(w) == "string" then
			local ok, e = pcall(function() return W[w] end)
			w = ok and e or W.Medium
		elseif typeof(w) ~= "EnumItem" then
			w = W.Medium
		end
		if cache[w] then return cache[w] end
		local ok, f = pcall(function() return Font.new(FAMILY, w) end)
		if not ok then f = Font.fromEnum(Enum.Font.GothamMedium) end
		cache[w] = f
		return f
	end
	Library.Font = L.font("Medium")
	Library.FontSemi = L.font("SemiBold")
	Library.FontBold = L.font("Bold")
	Library.FontLight = L.font("Regular")
end

-- width of a single-line text (no yield; approximated with the enum font)
function L.textWidth(text, size)
	local ok, v = pcall(function()
		return L.TextService:GetTextSize(tostring(text), size or 12, Enum.Font.GothamMedium, Vector2.new(10000, 100)).X
	end)
	return ok and v or #tostring(text) * (size or 12) * 0.55
end

-- ===== theme =====
do
	local rgb = Color3.fromRGB
	Library.Themes = {}
	Library.Themes.Monochrome = {
		["Background"] = rgb(12, 12, 12), ["Panel"] = rgb(16, 16, 16), ["Section"] = rgb(19, 19, 19), ["Element"] = rgb(25, 25, 25),
		["Element Hover"] = rgb(31, 31, 31), ["Active"] = rgb(36, 36, 36), ["Border"] = rgb(32, 32, 32), ["Border Light"] = rgb(46, 46, 46),
		["Text"] = rgb(218, 218, 218), ["Bright Text"] = rgb(255, 255, 255), ["Dim Text"] = rgb(128, 128, 128), ["Faint Text"] = rgb(74, 74, 74),
		["Accent"] = rgb(235, 235, 235), ["Accent Dim"] = rgb(120, 120, 120), ["Risky"] = rgb(235, 80, 80), ["Shadow"] = rgb(0, 0, 0),
	}
	L.THEME_KEYS = { "Background", "Panel", "Section", "Element", "Element Hover", "Active", "Border", "Border Light", "Text", "Bright Text",
		"Dim Text", "Faint Text", "Accent", "Accent Dim", "Risky", "Shadow" }
	-- the old lib's keys (scripts still pass them to ChangeTheme / read them from Library.Theme)
	L.ALIAS = {
		["Window Background"] = "Background", ["Section Background"] = "Section", ["Inline"] = "Element", ["Outline"] = "Border",
		["Dark Liner"] = "Panel", ["Highlight"] = "Active", ["Header"] = "Section", ["Scrollbar"] = "Border Light",
	}
	-- the old THEME_LIST: name, tint r g b, brightness (the old Monochrome had 0.85 = our Monochrome greys), accent
	local THEME_LIST = {
		{ "Midnight",   0.85, 0.92, 1.20, 1.00, 88, 140, 255 },
		{ "Ocean",      0.80, 1.00, 1.15, 1.00, 40, 190, 230 },
		{ "Mint",       0.85, 1.10, 1.05, 1.00, 80, 230, 190 },
		{ "Emerald",    0.85, 1.12, 0.92, 1.00, 70, 205, 125 },
		{ "Lime",       0.98, 1.06, 0.85, 1.00, 170, 240, 50 },
		{ "Gold",       1.12, 1.02, 0.80, 1.00, 240, 190, 55 },
		{ "Sunset",     1.15, 0.98, 0.85, 1.00, 255, 125, 50 },
		{ "Rose",       1.12, 0.92, 1.00, 1.00, 255, 110, 165 },
		{ "Violet",     0.98, 0.90, 1.20, 1.00, 150, 105, 255 },
		{ "Cyberpunk",  0.95, 0.82, 1.25, 1.00, 255, 46, 196 },
		{ "Nord",       0.90, 0.98, 1.12, 1.35, 136, 192, 208 },
		{ "Dracula",    0.95, 0.95, 1.20, 1.25, 189, 147, 249 },
		{ "Gruvbox",    1.10, 1.02, 0.85, 1.20, 250, 189, 47 },
		{ "Graphite",   1.00, 1.00, 1.04, 1.10, 150, 160, 175 },
		{ "Pitch Black", 1.00, 1.00, 1.00, 0.45, 120, 160, 252 },
	}
	local GREYS = { ["Background"] = 12, ["Panel"] = 16, ["Section"] = 19, ["Element"] = 25, ["Element Hover"] = 31, ["Active"] = 36, ["Border"] = 32, ["Border Light"] = 46 }
	local function makeTheme(d)
		local k = d[5] / 0.85
		local function grey(v)
			v = v * k
			return rgb(math.clamp(v * d[2], 0, 255), math.clamp(v * d[3], 0, 255), math.clamp(v * d[4], 0, 255))
		end
		-- text takes only half of the tint so it stays readable
		local function ink(v)
			local function half(t) return math.clamp(v * (1 + t) / 2, 0, 255) end
			return rgb(half(d[2]), half(d[3]), half(d[4]))
		end
		local t = {}
		for key, v in GREYS do t[key] = grey(v) end
		t["Text"], t["Bright Text"], t["Dim Text"], t["Faint Text"] = ink(218), rgb(255, 255, 255), ink(128), ink(74)
		t["Accent"] = rgb(d[6], d[7], d[8])
		t["Accent Dim"] = t["Accent"]:Lerp(t["Background"], 0.5)
		t["Risky"], t["Shadow"] = rgb(235, 80, 80), rgb(0, 0, 0)
		return t
	end
	Library.ThemeOrder = { "Monochrome" }
	for _, d in THEME_LIST do
		Library.Themes[d[1]] = makeTheme(d)
		table.insert(Library.ThemeOrder, d[1])
	end
	Library.Themes.Light = {
		["Background"] = rgb(232, 233, 237), ["Panel"] = rgb(238, 239, 242), ["Section"] = rgb(244, 245, 248), ["Element"] = rgb(224, 226, 231),
		["Element Hover"] = rgb(212, 215, 222), ["Active"] = rgb(200, 203, 212), ["Border"] = rgb(204, 207, 214), ["Border Light"] = rgb(176, 180, 190),
		["Text"] = rgb(48, 50, 58), ["Bright Text"] = rgb(14, 15, 20), ["Dim Text"] = rgb(112, 116, 128), ["Faint Text"] = rgb(162, 165, 174),
		["Accent"] = rgb(70, 110, 220), ["Accent Dim"] = rgb(150, 172, 232), ["Risky"] = rgb(205, 50, 50), ["Shadow"] = rgb(90, 92, 100),
	}
	table.insert(Library.ThemeOrder, "Light")
	Library.Themes.Default = Library.Themes.Monochrome   -- the old lib's "Default" name keeps working
	for _, th in Library.Themes do for key, v in Library.Themes.Monochrome do if th[key] == nil then th[key] = v end end end

	-- the current palette; old key names read through the alias map
	Library.Theme = setmetatable(table.clone(Library.Themes.Monochrome), {
		__index = function(t, key) local a = L.ALIAS[key] return a and rawget(t, a) or nil end,
	})
	Library.CurrentTheme = "Monochrome"
end

-- bindings: inst -> { prop = key }. Every binding is re-applied by ChangeTheme.
L.bound = {}
L.themeListeners = {}
function L.color(key) return Library.Theme[L.ALIAS[key] or key] end
function L.theme(inst, prop, key)
	if typeof(inst) ~= "Instance" or prop == nil or key == nil then return inst end
	key = L.ALIAS[key] or key
	local m = L.bound[inst]
	if not m then m = {} L.bound[inst] = m end
	m[prop] = key
	local c = Library.Theme[key]
	if c ~= nil then pcall(function() inst[prop] = c end) end
	return inst
end
-- re-bind to another key and tween there (active / inactive states)
function L.themeTween(inst, prop, key, t)
	if typeof(inst) ~= "Instance" then return end
	key = L.ALIAS[key] or key
	local m = L.bound[inst]
	if not m then m = {} L.bound[inst] = m end
	m[prop] = key
	local c = Library.Theme[key]
	if c ~= nil then return L.tween(inst, { [prop] = c }, t or 0.15) end
end
-- a fixed colour (e.g. a notification's custom colour): the property leaves the theme
function L.unbind(inst, prop)
	local m = L.bound[inst]
	if not m then return end
	if prop then m[prop] = nil else L.bound[inst] = nil end
end
function L.onTheme(fn) table.insert(L.themeListeners, fn) end

function L.applyTheme(only)
	for inst, m in L.bound do
		local dead = false
		if inst.Parent == nil then
			-- a destroyed instance's Parent is locked: setting it errors
			dead = not pcall(function() inst.Parent = nil end)
		end
		if dead then
			L.bound[inst] = nil
		else
			for prop, key in m do
				if only == nil or key == only then
					local c = Library.Theme[key]
					if c ~= nil then pcall(function() inst[prop] = c end) end
				end
			end
		end
	end
	for _, fn in L.themeListeners do pcall(fn, only) end
end

-- Library:ChangeTheme("Ocean") applies a palette; Library:ChangeTheme("Accent", Color3) changes one key (the old lib's form)
function Library:ChangeTheme(name, color)
	if typeof(color) == "Color3" then
		local key = L.ALIAS[name] or name
		rawset(Library.Theme, key, color)
		if key == "Accent" and Library.AutoAccentDim ~= false then
			rawset(Library.Theme, "Accent Dim", color:Lerp(rawget(Library.Theme, "Background") or Color3.new(), 0.5))
			L.applyTheme("Accent Dim")
		end
		L.applyTheme(key)
		return true
	end
	local th = type(name) == "table" and name or Library.Themes[name]
	if type(th) ~= "table" then return false end
	for key, v in th do rawset(Library.Theme, L.ALIAS[key] or key, v) end
	if type(name) == "string" then Library.CurrentTheme = name end
	L.applyTheme(nil)
	return true
end
-- old helpers
function Library:AddToTheme(item, props)
	local inst = typeof(item) == "Instance" and item or (type(item) == "table" and item.Instance)
	if typeof(inst) ~= "Instance" then return end
	for prop, key in props do
		if type(key) == "string" then L.theme(inst, prop, key) else L.unbind(inst, prop) pcall(function() inst[prop] = key end) end
	end
end
function Library.themed(inst, prop, keyOrColor)
	if type(keyOrColor) == "string" then L.theme(inst, prop, keyOrColor) else L.unbind(inst, prop) inst[prop] = keyOrColor end
end
function Library:ChangeItemTheme(item, props)
	local inst = typeof(item) == "Instance" and item or (type(item) == "table" and item.Instance)
	if typeof(inst) ~= "Instance" then return end
	L.bound[inst] = nil
	for prop, key in props do local m = L.bound[inst] or {} L.bound[inst] = m m[prop] = L.ALIAS[key] or key end
end
function Library.Wrap(inst) return { Instance = inst } end

-- ===== instances =====
-- L.new(class, props, parent): props.Theme = { Prop = "Theme Key" } binds colours
function L.new(class, props, parent)
	local inst = Instance.new(class)
	local theme
	if inst:IsA("GuiObject") then inst.BorderSizePixel = 0 end
	if props then
		for k, v in props do
			if k == "Theme" then theme = v else inst[k] = v end
		end
	end
	if theme then for p, key in theme do L.theme(inst, p, key) end end
	if parent then inst.Parent = parent end
	return inst
end
function L.corner(inst, r) return L.new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, inst) end
function L.stroke(inst, key, thickness, transparency)
	local s = L.new("UIStroke", { Thickness = thickness or 1, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, inst)
	L.theme(s, "Color", key or "Border")
	return s
end
function L.pad(inst, l, r, t, b)
	return L.new("UIPadding", { PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or l or 0), PaddingTop = UDim.new(0, t or l or 0), PaddingBottom = UDim.new(0, b or t or l or 0) }, inst)
end
function L.list(parent, padding, dir, halign, valign)
	return L.new("UIListLayout", {
		Padding = UDim.new(0, padding or 0), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = dir or Enum.FillDirection.Vertical,
		HorizontalAlignment = halign or Enum.HorizontalAlignment.Left, VerticalAlignment = valign or Enum.VerticalAlignment.Top,
	}, parent)
end
Library.listLayout = function(parent, pad, dir) return L.list(parent, pad, dir) end
-- removes the sample children a design sheet left in a container (keeps layouts / paddings / corners / strokes)
function L.clearSamples(container)
	if not container then return end
	for _, c in container:GetChildren() do if c:IsA("GuiObject") then c:Destroy() end end
end
-- an invisible button over inst (returns it); fn runs on left click
function L.click(inst, fn, z)
	local b = L.new("TextButton", { Name = "hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = z or (inst.ZIndex + 5) }, inst)
	if fn then L.conn(b.MouseButton1Click, fn) end
	return b
end
Library.click = function(inst, fn) return L.click(inst, fn) end
function L.hover(inst, enter, leave)
	if enter then L.conn(inst.MouseEnter, enter) end
	if leave then L.conn(inst.MouseLeave, leave) end
end
-- product of the UIScales above inst (offsets measured from AbsoluteSize must be divided by it)
function L.scaleOf(inst)
	local k, p = 1, inst
	while p and p ~= L.gui do
		local s = p:FindFirstChildOfClass("UIScale")
		if s and s.Scale > 0 then k *= s.Scale end
		p = p.Parent
	end
	return k
end
-- every GuiObject from inst up to the ScreenGui is Visible
function L.visible(inst)
	local p = inst
	while p do
		if p:IsA("GuiObject") and not p.Visible then return false end
		if p:IsA("LayerCollector") then return p.Enabled end
		p = p.Parent
	end
	return false
end
function L.mouse() return L.UIS:GetMouseLocation() - L.GuiService:GetGuiInset() end
function L.isMouseOver(frame)
	if not (frame and frame.Parent) then return false end
	local m, a, s = L.mouse(), frame.AbsolutePosition, frame.AbsoluteSize
	return m.X >= a.X and m.X <= a.X + s.X and m.Y >= a.Y and m.Y <= a.Y + s.Y
end
function Library:IsMouseOverFrame(frame) return L.isMouseOver(frame) end

-- ===== icons (filled by L.bindBuild from Build.IconPng / Build.IconAsset) =====
function L.icon(name)
	if name == nil or name == "" then return nil end
	if type(name) == "number" then return "rbxassetid://" .. name end
	name = tostring(name)
	if name:find("^rbxasset") or name:find("^rbxthumb") or name:find("^https?://") then return name end
	if name:match("^%d+$") then return "rbxassetid://" .. name end
	local A = (L.Build and L.Build.IconAsset) or {}
	local key = name:lower():gsub("[^%w]", "")
	-- common names scripts use -> the glyphs the design ships
	local ALIAS = { settings = "gear", setting = "gear", cog = "gear", config = "folder", configs = "folder", music = "play", spotify = "play",
		player = "users", players = "users", aim = "crosshair", aimbot = "crosshair", combat = "crosshair", visuals = "eye", esp = "eye",
		world = "globe", misc = "sliders", vehicle = "car", vehicles = "car", keybind = "keyboard", keybinds = "keyboard", color = "palette" }
	key = ALIAS[key] or key
	local v = A[name] or A[key] or A["tab_" .. key] or A["icon_" .. key] or A["nav_" .. key]
	if v and v ~= "" then return v end
	return nil
end
function Library.Logo() return L.icon("otter") or L.icon("logo") or L.icon("logoIcon") end

-- hooks the generated builders up to the runtime: theme bindings, fonts, icon images. window.lua calls it right after the builders.
function L.bindBuild(B)
	if type(B) ~= "table" or L.Build == B then return end
	L.Build = B
	B.Theme = function(inst, map) for prop, key in map do L.theme(inst, prop, key) end end
	B.Font, B.FontMedium, B.FontRegular = Library.Font, Library.Font, Library.FontLight
	B.FontSemi, B.FontSemiBold, B.FontBold = Library.FontSemi, Library.FontSemi, Library.FontBold
	B.IconAsset = B.IconAsset or {}
	local getasset = (type(getcustomasset) == "function" and getcustomasset) or (type(getsynasset) == "function" and getsynasset) or nil
	local b64 = nil
	pcall(function() b64 = (crypt and (crypt.base64decode or (crypt.base64 and crypt.base64.decode))) or base64decode or (base64 and base64.decode) end)
	if type(B.IconPng) == "table" and getasset and b64 and type(writefile) == "function" then
		pcall(function()
			for _, f in { Library.Folders.Directory, Library.Folders.Icons } do
				if type(makefolder) == "function" and not (type(isfolder) == "function" and isfolder(f)) then makefolder(f) end
			end
		end)
		for name, ic in B.IconPng do
			if type(ic) == "table" and type(ic.b64) == "string" and (B.IconAsset[name] == nil or B.IconAsset[name] == "") then
				pcall(function()
					-- the length in the name: getcustomasset caches by path for the session, a changed icon needs a new path
					local path = Library.Folders.Icons .. "/" .. tostring(name) .. "_" .. #ic.b64 .. ".png"
					if not (type(isfile) == "function" and isfile(path)) then writefile(path, b64(ic.b64)) end
					B.IconAsset[name] = getasset(path)
				end)
			end
		end
	end
end

-- ===== flags =====
function Library:NextFlag()
	Library.FlagCount += 1
	return "Flag_" .. Library.FlagCount
end
L.flagWatchers = {}
-- registers a flag: Library.Flags[flag] = default, Library.SetFlags[flag] = apply (configs call it). Returns the flag name.
function L.flag(flag, default, apply)
	if flag == nil or flag == "" then flag = Library:NextFlag() end
	flag = tostring(flag)
	if default ~= nil then Library.Flags[flag] = default end
	if type(apply) == "function" then
		Library.SetFlags[flag] = function(v)
			local ok, err = pcall(apply, v)
			if not ok then L.warn("SetFlags." .. flag .. ": " .. tostring(err)) end
		end
	end
	return flag
end
-- elements call this whenever their value changes (stores it and runs the watchers)
function L.setFlag(flag, value)
	if flag == nil then return end
	Library.Flags[flag] = value
	local w = L.flagWatchers[flag]
	if w then for _, fn in w do pcall(fn, value) end end
end
function L.watchFlag(flag, fn)
	local w = L.flagWatchers[flag]
	if not w then w = {} L.flagWatchers[flag] = w end
	table.insert(w, fn)
	return function() local i = table.find(w, fn) if i then table.remove(w, i) end end
end

-- ===== keys =====
L.KEY_SHORT = {
	MouseButton1 = "MB1", MouseButton2 = "MB2", MouseButton3 = "MB3", LeftShift = "LSHIFT", RightShift = "RSHIFT",
	LeftControl = "LCTRL", RightControl = "RCTRL", LeftAlt = "LALT", RightAlt = "RALT", Return = "ENTER", Backspace = "BACK",
	Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
	CapsLock = "CAPS", PageUp = "PGUP", PageDown = "PGDN", Insert = "INS", Delete = "DEL", Escape = "ESC",
}
-- "Enum.KeyCode.X" / Enum.KeyCode.X / "X" / { Key = ... } -> "X"; nil when unbound
function L.keyName(k)
	if typeof(k) == "EnumItem" then
		if k == Enum.KeyCode.Unknown then return nil end
		return k.Name
	end
	if type(k) == "table" then k = k.Key end
	if typeof(k) == "EnumItem" then return k.Name end
	if type(k) ~= "string" then return nil end
	local n = k:match("^Enum%.%w+%.(%w+)$") or k:gsub("[%[%]]", "")
	if n == "" or n == "None" or n == "NONE" or n == "-" or n == "Unknown" or n == "..." then return nil end
	return n
end
function L.keyEnum(k)
	local n = L.keyName(k)
	if not n then return nil end
	local ok, e = pcall(function() return Enum.KeyCode[n] end)
	if ok and e then return e end
	ok, e = pcall(function() return Enum.UserInputType[n] end)
	return ok and e or nil
end
function L.keyText(k)
	local n = L.keyName(k)
	if not n then return "NONE" end
	return L.KEY_SHORT[n] or n:upper()
end
function L.inputMatches(input, k)
	local n = L.keyName(k)
	if not n then return false end
	if input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode.Name == n then return true end
	return input.UserInputType.Name == n
end

-- ===== the ScreenGui and its layers =====
do
	local gui = Instance.new("ScreenGui")
	gui.Name = L.Http:GenerateGUID(false):gsub("-", ""):sub(1, 12)
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 100000
	pcall(function()
		if syn and type(syn.protect_gui) == "function" then syn.protect_gui(gui)
		elseif type(protect_gui) == "function" then protect_gui(gui)
		elseif type(protectgui) == "function" then protectgui(gui) end
	end)
	local parented = false
	if type(gethui) == "function" then
		parented = pcall(function() gui.Parent = gethui() end) and gui.Parent ~= nil
	end
	if not parented then pcall(function() gui.Parent = game:GetService("CoreGui") end) end
	if not gui.Parent then gui.Parent = L.LocalPlayer:WaitForChild("PlayerGui") end
	L.gui = gui
	Library.ScreenGui = gui
	Library.Holder = { Instance = gui }
	function Library.Holder:Clean() pcall(function() gui:Destroy() end) end
	-- the panels are direct children of the gui (ZIndex 10 + raise counter); these layers sit above them
	L.overlay = L.new("Frame", { Name = "popups", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5000 }, gui)
	L.notifLayer = L.new("Frame", { Name = "notifications", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6000 }, gui)
	L.snapLayer = L.new("Frame", { Name = "snap", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7000 }, gui)
	L.tipLayer = L.new("Frame", { Name = "tips", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8000 }, gui)
	-- parked frames (persistent popups while closed): parented, so their theme bindings stay alive
	L.store = L.new("Frame", { Name = "store", BackgroundTransparency = 1, Size = UDim2.fromScale(0, 0), Visible = false }, gui)
end

-- ===== one move / release listener for every drag (sliders, pickers, panels) =====
do
	local MOVE, TOUCH, MB1 = Enum.UserInputType.MouseMovement, Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1
	local moveSubs, endSubs = {}, {}
	L.conn(L.UIS.InputChanged, function(i)
		if next(moveSubs) == nil then return end
		if i.UserInputType ~= MOVE and i.UserInputType ~= TOUCH then return end
		for fn in moveSubs do pcall(fn, i) end
	end)
	L.conn(L.UIS.InputEnded, function(i)
		if next(endSubs) == nil then return end
		if i.UserInputType ~= MB1 and i.UserInputType ~= TOUCH then return end
		local list = {}
		for fn in endSubs do list[#list + 1] = fn end
		for _, fn in list do pcall(fn, i) end
	end)
	-- onMove(input) on every move until the button is released, then onEnd(input) once. Returns a function that ends it early.
	function L.beginDrag(onMove, onEnd)
		local finish
		finish = function(i)
			if onMove then moveSubs[onMove] = nil end
			endSubs[finish] = nil
			if onEnd then onEnd(i) end
		end
		if onMove then moveSubs[onMove] = true end
		endSubs[finish] = true
		return finish
	end
	Library.beginDrag = L.beginDrag
end

-- ===== panels: registry, raise, keep on screen, drag with snap guides =====
L.panels = {}      -- { frame = Frame, name = string, menu = bool (hides with the menu) }
do
	local z = 10
	function L.front(frame)
		z += 1
		frame.ZIndex = z
	end
	function L.panel(frame, opts)
		opts = opts or {}
		for _, p in L.panels do if p.frame == frame then for k, v in opts do p[k] = v end return p end end
		local p = { frame = frame, name = opts.name or frame.Name, menu = opts.menu == true }
		table.insert(L.panels, p)
		if L.applyDPI then L.applyDPI(frame) end
		L.front(frame)
		return p
	end
	function L.unpanel(frame)
		for i, p in L.panels do if p.frame == frame then table.remove(L.panels, i) return end end
	end
	function L.screen()
		local a, s = L.gui.AbsolutePosition, L.gui.AbsoluteSize
		return a, s
	end
	-- moves a panel back inside the screen (whole panel when it fits)
	function L.keepOnScreen(frame)
		if not (frame and frame.Parent) then return end
		local sa, ss = L.screen()
		local a, s = frame.AbsolutePosition, frame.AbsoluteSize
		local x = math.clamp(a.X, sa.X, math.max(sa.X, sa.X + ss.X - s.X))
		local y = math.clamp(a.Y, sa.Y, math.max(sa.Y, sa.Y + ss.Y - s.Y))
		if x ~= a.X or y ~= a.Y then
			local p = frame.Position
			frame.Position = UDim2.new(p.X.Scale, p.X.Offset + (x - a.X), p.Y.Scale, p.Y.Offset + (y - a.Y))
		end
	end
	Library.keepOnScreen = L.keepOnScreen

	-- the two guide lines (1 px Accent across the whole screen)
	local lineX = L.new("Frame", { Name = "snapX", BackgroundTransparency = 0.4, Size = UDim2.new(0, 1, 1, 0), Visible = false, ZIndex = 2, Theme = { BackgroundColor3 = "Accent" } }, L.snapLayer)
	local lineY = L.new("Frame", { Name = "snapY", BackgroundTransparency = 0.4, Size = UDim2.new(1, 0, 0, 1), Visible = false, ZIndex = 2, Theme = { BackgroundColor3 = "Accent" } }, L.snapLayer)
	L.snapLines = { x = lineX, y = lineY }
	Library.SnapDistance = 6

	-- the best snap of my three coordinates (edge, centre, edge) onto the targets: delta, target coordinate
	local function best(mine, targets, range)
		local bd, bt = nil, nil
		for _, m in mine do
			for _, t in targets do
				local d = t - m
				if math.abs(d) <= range and (bd == nil or math.abs(d) < math.abs(bd)) then bd, bt = d, t end
			end
		end
		return bd, bt
	end

	L.dragging = nil
	-- L.drag(handle, frame, opts): drag `frame` by `handle`. opts.snap (default true), opts.canStart(input) -> bool, opts.onMove(frame), opts.onEnd(frame)
	function L.drag(handle, frame, opts)
		opts = opts or {}
		local TOUCH, MB1 = Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1
		return L.conn(handle.InputBegan, function(i)
			if i.UserInputType ~= MB1 and i.UserInputType ~= TOUCH then return end
			if i.UserInputState ~= Enum.UserInputState.Begin then return end
			if L.dragging then return end
			if opts.canStart and not opts.canStart(i) then return end
			local start = Vector2.new(i.Position.X, i.Position.Y)
			local startPos, startAbs = frame.Position, frame.AbsolutePosition
			L.dragging = frame
			for _, p in L.panels do if p.frame == frame then p.moved = true end end
			L.front(frame)
			L.beginDrag(function(m)
				local d = Vector2.new(m.Position.X, m.Position.Y) - start
				local x, y = startAbs.X + d.X, startAbs.Y + d.Y
				local s = frame.AbsoluteSize
				local sa, ss = L.screen()
				local gx, gy
				if opts.snap ~= false and Library.Snap ~= false then
					local tx, ty = { sa.X + ss.X / 2 }, { sa.Y + ss.Y / 2 }
					for _, p in L.panels do
						local f = p.frame
						if f ~= frame and f.Parent and L.visible(f) then
							local a, z2 = f.AbsolutePosition, f.AbsoluteSize
							table.insert(tx, a.X) table.insert(tx, a.X + z2.X / 2) table.insert(tx, a.X + z2.X)
							table.insert(ty, a.Y) table.insert(ty, a.Y + z2.Y / 2) table.insert(ty, a.Y + z2.Y)
						end
					end
					local range = tonumber(Library.SnapDistance) or 6
					local dx, ax = best({ x, x + s.X / 2, x + s.X }, tx, range)
					local dy, ay = best({ y, y + s.Y / 2, y + s.Y }, ty, range)
					if dx then x += dx gx = ax end
					if dy then y += dy gy = ay end
				end
				-- stays on screen
				x = math.clamp(x, sa.X, math.max(sa.X, sa.X + ss.X - s.X))
				y = math.clamp(y, sa.Y, math.max(sa.Y, sa.Y + ss.Y - s.Y))
				frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + (x - startAbs.X), startPos.Y.Scale, startPos.Y.Offset + (y - startAbs.Y))
				lineX.Visible, lineY.Visible = gx ~= nil, gy ~= nil
				if gx then lineX.Position = UDim2.fromOffset(math.floor(gx - sa.X + 0.5), 0) end
				if gy then lineY.Position = UDim2.fromOffset(0, math.floor(gy - sa.Y + 0.5)) end
				if opts.onMove then pcall(opts.onMove, frame) end
			end, function()
				lineX.Visible, lineY.Visible = false, false
				L.dragging = nil
				if opts.onEnd then pcall(opts.onEnd, frame) end
			end)
		end)
	end
	Library.MakeDraggable = function(handle, target) return L.drag(handle, target or handle) end
end

-- ===== menu open / close: every menu panel fades together =====
L.openListeners = {}
do
	local fade = { token = 0, members = {} }
	local function group()
		if fade.group and fade.group.Parent then return fade.group end
		fade.group = L.new("CanvasGroup", { Name = "fade", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Visible = false }, L.gui)
		return fade.group
	end
	-- puts every frame back where it was with its final visibility
	local function settle()
		for f, m in fade.members do
			if f.Parent == fade.group then pcall(function() f.Parent = m.home end) end
			f.Visible = m.show
		end
		fade.members = {}
		if fade.group then fade.group.Visible = false fade.group.GroupTransparency = 0 end
	end
	-- fades `frames` in (show = true) or out together; text in a CanvasGroup is softer, so the frames sit in it only while it runs
	function L.fadeFrames(frames, show, t)
		settle()
		t = (Library.Animations == false) and 0 or (t or Library.FadeTime or 0.2)
		if #frames == 0 then return end
		if t <= 0 then for _, f in frames do f.Visible = show end return end
		local g = group()
		fade.token += 1
		local my = fade.token
		for _, f in frames do
			fade.members[f] = { home = f.Parent, show = show }
			f.Parent = g
			f.Visible = true
		end
		g.GroupTransparency = show and 1 or 0
		g.Visible = true
		L.tween(g, { GroupTransparency = show and 0 or 1 }, t, Enum.EasingStyle.Quad, show and Enum.EasingDirection.Out or Enum.EasingDirection.In)
		task.delay(t + 0.03, function() if fade.token == my then settle() end end)
	end
	function L.setOpen(open, t)
		open = open and true or false
		Library.Open = open
		for _, w in Library.Windows do w.IsOpen = open end
		if not open and L.popup then pcall(L.popup.close, L.popup) end
		local frames = {}
		for _, p in L.panels do
			if p.menu and p.frame.Parent and p.hidden ~= true then frames[#frames + 1] = p.frame end
		end
		L.fadeFrames(frames, open, t)
		for _, fn in L.openListeners do pcall(fn, open) end
	end
	function L.onOpen(fn) table.insert(L.openListeners, fn) end
	-- the first appearance: every panel (menu and HUD) fades in together, like the video
	function L.reveal(t)
		local frames = {}
		for _, p in L.panels do
			if p.frame.Parent and p.frame.Visible and (Library.Open or not p.menu) then frames[#frames + 1] = p.frame end
		end
		L.fadeFrames(frames, true, t or 0.6)
	end
	function Library:SetOpen(b) L.setOpen(b) end
	function Library:ToggleMenu() L.setOpen(not Library.Open) end
	L.listening = false   -- elements set it while a keybind waits for a key (the menu key then does nothing)
	L.conn(L.UIS.InputBegan, function(i)
		if L.listening or L.UIS:GetFocusedTextBox() then return end
		if L.inputMatches(i, Library.MenuKeybind) then L.setOpen(not Library.Open) end
	end)
end

-- ===== DPI scale: one UIScale ("dpi") on every panel, popup and the notification stack =====
-- Auto picks the size from the screen: desktop grows with the resolution (1080p 1.2x, 1440p 1.6x, 4K 2.4x),
-- touch devices (phone / tablet) fit the window to the screen. Library:SetDPIScale("Auto" | number | "125%")
-- multiplies the auto size by the given factor.
do
	Library.DPIScale = Library.DPIScale or "Auto"
	local DESIGN_W, DESIGN_H = 726, 450
	L._dpi = 1
	function L.device()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize or Vector2.new(1920, 1080)
		local touch = L.UIS.TouchEnabled and not L.UIS.KeyboardEnabled
		if touch then return (math.min(vs.X, vs.Y) < 600) and "Mobile" or "Tablet", vs end
		return "Desktop", vs
	end
	function L.autoScale()
		local kind, vs = L.device()
		local fit = math.min(vs.X * 0.94 / DESIGN_W, vs.Y * 0.86 / DESIGN_H)
		if kind ~= "Desktop" then return math.clamp(fit, 0.45, 1.6), kind end
		return math.clamp(math.min(vs.Y / 1080 * 1.2, fit), 0.6, 2.6), kind
	end
	local function factor(v)
		if type(v) == "number" then return v > 4 and v / 100 or v end
		if type(v) == "string" then
			local n = tonumber((v:gsub("%%", "")))
			if n then return n > 4 and n / 100 or n end
		end
		return 1
	end
	function L.computeDPI()
		local auto = L.autoScale()
		local v = Library.DPIScale
		local s = (v == nil or v == "Auto") and auto or auto * factor(v)
		return math.clamp(s, 0.3, 4)
	end
	function L.dpi() return L._dpi end
	-- hud = true: a small HUD piece (notifications) grows only a little with the menu (1.6x menu -> ~1.25x)
	function L.applyDPI(frame, hud)
		if not (frame and frame.Parent ~= nil) then return end
		local sc = frame:FindFirstChild("dpi")
		if not sc then sc = L.new("UIScale", { Name = "dpi" }, frame) end
		sc.Scale = hud and math.clamp(1 + (L._dpi - 1) * 0.4, 0.8, 1.4) or L._dpi
	end
	function L.refreshDPI(force)
		local s = L.computeDPI()
		if math.abs(s - L._dpi) < 0.001 and not force then return end
		L._dpi = s
		Library.Scale = s
		for _, p in L.panels do if p.frame.Parent then L.applyDPI(p.frame) end end
		if L.notifStack then L.applyDPI(L.notifStack, true) end
		if L.popup then pcall(L.popup.close, L.popup) end
		-- panels that were never dragged go back to their scene spots at the new size; moved ones stay on screen
		task.defer(function()
			for _, p in L.panels do
				if p.frame.Parent then
					if not p.moved and L.placePanel then L.placePanel(p.name, p.frame) else L.keepOnScreen(p.frame) end
				end
			end
		end)
	end
	function Library:SetDPIScale(v) Library.DPIScale = v L.refreshDPI(true) end
	function Library:GetDevice() return (L.device()) end
	L._dpi = L.computeDPI()
	Library.Scale = L._dpi
	local cam = workspace.CurrentCamera
	if cam then L.conn(cam:GetPropertyChangedSignal("ViewportSize"), function() L.refreshDPI() end) end
end

-- ===== mobile toggle: a round button with the otter logo that opens / closes the menu; drag it anywhere, tap to toggle.
-- Shown by itself on phones and tablets; Library:MobileButton(true / false) forces it on or off on any device. =====
do
	local btn
	local SIZE = 50
	local function build()
		if btn then return btn end
		local root = L.new("Frame", { Name = "mobile", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 16 + SIZE / 2, 0.38, 0),
			Size = UDim2.fromOffset(SIZE, SIZE), ZIndex = 4000, Theme = { BackgroundColor3 = "Section" } }, L.gui)
		L.new("UICorner", { CornerRadius = UDim.new(1, 0) }, root)
		local stroke = L.stroke(root, "Border")
		if stroke then stroke.Thickness = 1.5 end
		local sc = L.new("UIScale", { Name = "press", Scale = 1 }, root)
		local icon = L.new("ImageLabel", { Name = "icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(26, 26), ScaleType = Enum.ScaleType.Fit, Image = L.icon("otter") or "", ZIndex = 4001, Theme = { ImageColor3 = "Accent" } }, root)
		local hit = L.new("TextButton", { Name = "hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 4002 }, root)
		local function state(open)
			if stroke then L.themeTween(stroke, "Color", open and "Accent" or "Border", 0.2) end
			L.tween(icon, { ImageTransparency = open and 0 or 0.25 }, 0.2)
		end
		state(Library.Open)
		L.onOpen(state)
		-- press: shrink; release without moving = toggle; moving = drag (kept on screen)
		L.conn(hit.InputBegan, function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
			if i.UserInputState ~= Enum.UserInputState.Begin then return end
			local start = Vector2.new(i.Position.X, i.Position.Y)
			local startAbs = root.AbsolutePosition + root.AbsoluteSize / 2
			local moved = false
			L.tween(sc, { Scale = 0.9 }, 0.1)
			L.beginDrag(function(m)
				local d = Vector2.new(m.Position.X, m.Position.Y) - start
				if not moved and d.Magnitude < 6 then return end
				moved = true
				local sa, ss = L.screen()
				local half = root.AbsoluteSize / 2
				local x = math.clamp(startAbs.X + d.X, sa.X + half.X, sa.X + ss.X - half.X) - sa.X
				local y = math.clamp(startAbs.Y + d.Y, sa.Y + half.Y, sa.Y + ss.Y - half.Y) - sa.Y
				root.Position = UDim2.fromOffset(x, y)
			end, function()
				L.tween(sc, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
				if not moved then L.setOpen(not Library.Open) end
			end)
		end)
		btn = { Instance = root }
		function btn:SetVisibility(b) root.Visible = b and true or false end
		return btn
	end
	-- Library:MobileButton(on?) -> button. nil = automatic (phones / tablets only)
	function Library:MobileButton(on)
		if on == nil then on = L.device and L.device() ~= "Desktop" end
		Library.MobileButtonOn = on and true or false
		if on then build():SetVisibility(true) elseif btn then btn:SetVisibility(false) end
		return btn
	end
	L.mobileButton = function() return btn end
	task.defer(function()
		if Library.MobileButtonOn == nil and L.device and L.device() ~= "Desktop" then pcall(Library.MobileButton, Library, true) end
	end)
end

-- ===== popups: one chain at a time (a popup opened from inside another is its child) =====
do
	local popup = { stack = {} }
	L.popup = popup
	local function placeEntry(e)
		local root, anchor = e.root, e.anchor
		if not (root.Parent and anchor and anchor.Parent) then return end
		local o = e.opts
		local base = L.overlay.AbsolutePosition
		local a, as, rs = anchor.AbsolutePosition, anchor.AbsoluteSize, root.AbsoluteSize
		local sa, ss = L.screen()
		local gap = o.gap or 4
		local x, y
		if o.side == "right" then
			x, y = a.X + as.X + gap, a.Y
		elseif o.side == "left" then
			x, y = a.X - rs.X - gap, a.Y
		else
			x = (o.align == "right") and (a.X + as.X - rs.X) or a.X
			y = a.Y + as.Y + gap
			if y + rs.Y > sa.Y + ss.Y - 4 and a.Y - gap - rs.Y >= sa.Y then y = a.Y - gap - rs.Y end
		end
		if o.offset then x += o.offset.X y += o.offset.Y end
		x = math.clamp(x, sa.X + 4, math.max(sa.X + 4, sa.X + ss.X - rs.X - 4))
		y = math.clamp(y, sa.Y + 4, math.max(sa.Y + 4, sa.Y + ss.Y - rs.Y - 4))
		e.x, e.y = x - base.X, y - base.Y
		if not e.sliding then root.Position = UDim2.fromOffset(e.x, e.y) end
	end
	local function closeEntry(e)
		for _, c in e.conns do pcall(function() c:Disconnect() end) end
		if e.onClose then pcall(e.onClose) end
		if e.opts.onClose then pcall(e.opts.onClose) end
		if e.opts.persist then
			e.root.Visible = false
			pcall(function() e.root.Parent = L.store end)
			pcall(function() e.host:Destroy() end)
		else
			pcall(function() e.host:Destroy() end)
		end
	end
	-- closes the entries from index i up
	function popup:closeFrom(i)
		for j = #self.stack, math.max(i, 1), -1 do
			local e = table.remove(self.stack, j)
			if e then closeEntry(e) end
		end
	end
	-- close(): all popups; close(root or anchor): that popup and its children
	function popup:close(which)
		if which == nil then self:closeFrom(1) return end
		for i, e in self.stack do if e.root == which or e.anchor == which then self:closeFrom(i) return end end
	end
	function popup:closeTop() self:closeFrom(#self.stack) end
	function popup:isOpen(anchorOrRoot)
		for _, e in self.stack do if e.anchor == anchorOrRoot or e.root == anchorOrRoot then return true end end
		return false
	end
	function popup:reposition() for _, e in self.stack do placeEntry(e) end end
	-- open(anchor, buildFn, opts) -> root | nil. buildFn(host) returns the popup's root GuiObject (and optionally an onClose function).
	-- The same anchor again closes it (toggle) and returns nil. opts: side "below"|"right"|"left", align "left"|"right", gap, offset (Vector2),
	-- persist (the root is parked instead of destroyed; buildFn may return the same frame next time), onClose.
	function popup:open(anchor, buildFn, opts)
		opts = opts or {}
		for i, e in self.stack do
			if e.anchor == anchor then self:closeFrom(i) return nil end
		end
		local parentIdx = 0
		for i = #self.stack, 1, -1 do
			if anchor and anchor:IsDescendantOf(self.stack[i].root) then parentIdx = i break end
		end
		self:closeFrom(parentIdx + 1)
		local host = L.new("Frame", { Name = "popup", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = #self.stack + 1 }, L.overlay)
		local ok, root, onClose = pcall(buildFn, host)
		if not ok then L.warn("popup: " .. tostring(root)) host:Destroy() return nil end
		if typeof(root) ~= "Instance" then host:Destroy() return nil end
		root.AnchorPoint = Vector2.new(0, 0)
		root.Visible = true
		root.Parent = host
		L.applyDPI(root)
		local e = { anchor = anchor, root = root, host = host, onClose = onClose, opts = opts, conns = {} }
		table.insert(self.stack, e)
		placeEntry(e)
		local function re() placeEntry(e) end
		if anchor then table.insert(e.conns, anchor:GetPropertyChangedSignal("AbsolutePosition"):Connect(re)) end
		table.insert(e.conns, root:GetPropertyChangedSignal("AbsoluteSize"):Connect(re))
		-- open: fade + 4 px slide (~0.12 s) inside a temporary CanvasGroup
		if Library.Animations ~= false then
			local g = L.new("CanvasGroup", { Name = "in", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), GroupTransparency = 1 }, host)
			root.Parent = g
			e.sliding = true
			root.Position = UDim2.fromOffset(e.x or 0, (e.y or 0) - 4)
			L.tween(g, { GroupTransparency = 0 }, 0.12)
			L.tween(root, { Position = UDim2.fromOffset(e.x or 0, e.y or 0) }, 0.12)
			task.delay(0.13, function()
				e.sliding = false
				if root.Parent == g then root.Parent = host end
				pcall(function() g:Destroy() end)
				placeEntry(e)
			end)
		end
		return root
	end
	-- outside click closes from the top down; Escape closes the top one
	L.conn(L.UIS.InputBegan, function(i)
		local t = i.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.Touch then
			for j = #popup.stack, 1, -1 do
				local e = popup.stack[j]
				if L.isMouseOver(e.root) or (e.anchor and L.isMouseOver(e.anchor)) then break end
				popup:closeFrom(j)
			end
		elseif i.KeyCode == Enum.KeyCode.Escape and #popup.stack > 0 and not L.listening then
			popup:closeTop()
		end
	end)
	-- an anchor that went off screen (page switched, section folded) takes its popup with it
	L.conn(L.RunService.Heartbeat, function()
		for j = #popup.stack, 1, -1 do
			local e = popup.stack[j]
			if e and e.anchor and not (e.anchor.Parent and L.visible(e.anchor)) then popup:closeFrom(j) end
		end
	end)
end

-- ===== tooltips =====
do
	local tip, tipText, current, since
	local function ensure()
		if tip then return tip end
		tip = L.new("Frame", { Name = "tooltip", AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), Visible = false, ZIndex = 1, Theme = { BackgroundColor3 = "Section" } }, L.tipLayer)
		L.corner(tip, 5)
		L.stroke(tip, "Border")
		L.pad(tip, 7, 7, 4, 4)
		tipText = L.new("TextLabel", { Name = "text", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0),
			FontFace = Library.Font, TextSize = 11, Text = "", ZIndex = 2, Theme = { TextColor3 = "Text" } }, tip)
		return tip
	end
	function L.tooltip(inst, text)
		if type(text) ~= "string" or text == "" or not inst then return end
		local e = { inst = inst, text = text }
		L.conn(inst.MouseEnter, function() current, since = e, os.clock() end)
		L.conn(inst.MouseLeave, function() if current == e then current = nil if tip then tip.Visible = false end end end)
	end
	Library.attachTooltip = L.tooltip
	L.conn(L.RunService.Heartbeat, function()
		if not current then return end
		if not (current.inst.Parent and L.visible(current.inst)) then current = nil if tip then tip.Visible = false end return end
		if os.clock() - since < 0.4 then return end
		local t = ensure()
		tipText.Text = current.text
		local m = L.mouse() - L.tipLayer.AbsolutePosition
		t.Position = UDim2.fromOffset(m.X + 14, m.Y + 16)
		t.Visible = true
	end)
	L.conn(L.UIS.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 and tip then tip.Visible = false current = nil end
	end)
end

-- ===== search registry (window.lua filters with it) =====
-- L.registerSearch(element, name, pageOrSection): element = a row GuiObject (or a table with Root / Frame / Instance)
function L.registerSearch(element, name, owner)
	local root = element
	if type(element) == "table" then root = element.Root or element.Frame or element.Instance or element.root end
	if typeof(root) ~= "Instance" or type(owner) ~= "table" then return end
	local section = owner.Page and owner or nil
	local page = section and section.Page or owner
	local window = page and page.Window
	if not window then return end
	window.SearchItems = window.SearchItems or {}
	local item = { root = root, name = tostring(name or ""), section = section, page = page }
	table.insert(window.SearchItems, item)
	if L.searchChanged then L.searchChanged(window) end
	return item
end
Library.regSearch = function(section, root, name) return L.registerSearch(root, name, section) end

-- ===== keybind list =====
L.keylist = { entries = {}, seq = 0 }
-- set(id, name, key, active): a row per id; a key of nil / "None" hides the row
function L.keylist:set(id, name, key, active)
	local e = self.entries[id]
	if not e then
		self.seq += 1
		e = { order = self.seq }
		self.entries[id] = e
	end
	e.name, e.key, e.active = tostring(name or "Keybind"), key, active == true
	self:render(id)
end
function L.keylist:remove(id)
	local e = self.entries[id]
	if not e then return end
	if e.row then pcall(function() e.row.root:Destroy() end) end
	self.entries[id] = nil
	if self.fit then self.fit() end
end
function L.keylist:render(id)
	if not self.list then return end
	local e = self.entries[id]
	if not e then return end
	local B = L.Build
	if not e.row and B and B.KeybindListRow then
		local P = B.KeybindListRow(self.list)
		local r = { root = L.root(P), name = P.name, key = P.key }
		r.root.Size = UDim2.new(1, 0, 0, r.root.Size.Y.Offset > 0 and r.root.Size.Y.Offset or 21)
		r.root.BackgroundTransparency = 1
		if r.name then r.name.TextTruncate = Enum.TextTruncate.AtEnd end
		e.row = r
	end
	local r = e.row
	if not r then return end
	r.root.LayoutOrder = e.order
	local shown = L.keyName(e.key) ~= nil
	r.root.Visible = shown
	if r.name then r.name.Text = e.name L.themeTween(r.name, "TextColor3", e.active and "Bright Text" or "Dim Text", 0.15) end
	if r.key then r.key.Text = L.keyText(e.key) L.themeTween(r.key, "TextColor3", e.active and "Accent" or "Faint Text", 0.15) end
	if self.fit then self.fit() end
end

function Library:KeybindList()
	if Library.KeyList then Library.KeyList:SetVisibility(true) return Library.KeyList end
	local B = L.Build
	if not (B and B.KeybindList) then L.warn("KeybindList: builders not loaded") return nil end
	local P = B.KeybindList(L.gui)
	local root = L.root(P)
	local list = P.list
	local designH = root.Size.Y.Offset
	local gap = math.max(6, designH - (list.Position.Y.Offset + designH * list.Size.Y.Scale + list.Size.Y.Offset))
	L.clearSamples(list)
	local layout = list:FindFirstChildOfClass("UIListLayout") or L.list(list, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if P.title then P.title.Text = "Keybinds" end
	if P.icon and L.icon("keyboard") then P.icon.Image = L.icon("keyboard") end
	local function fit()
		local h = math.ceil(layout.AbsoluteContentSize.Y / L.scaleOf(list))
		list.Size = UDim2.new(list.Size.X.Scale, list.Size.X.Offset, 0, h)
		root.Size = UDim2.new(root.Size.X.Scale, root.Size.X.Offset, 0, list.Position.Y.Offset + h + (h > 0 and gap or 4))
	end
	L.conn(layout:GetPropertyChangedSignal("AbsoluteContentSize"), fit)
	L.keylist.list, L.keylist.fit = list, fit
	for id in L.keylist.entries do L.keylist:render(id) end
	fit()
	L.panel(root, { name = "keybinds", menu = false })
	if L.placePanel then L.placePanel("keybinds", root) end
	L.drag(root, root)

	-- the old lib's object: list:Add(Mode, Name, Key) -> row { Set(mode, name, key, show), SetStatus(on) }
	local obj = { Instance = root, Rows = {} }
	function obj:SetVisibility(b) root.Visible = b and true or false end
	function obj:SetTitle(t) if P.title then P.title.Text = tostring(t) end end
	function obj:Add(Mode, Name, Key)
		local id = {}
		local st = { mode = Mode, name = Name, key = Key, on = false, show = true }
		local row = { Instance = nil }
		local function push()
			if st.show then L.keylist:set(id, st.name, st.key, st.on) else L.keylist:set(id, st.name, nil, st.on) end
			local e = L.keylist.entries[id]
			row.Instance = e and e.row and e.row.root
			row.Label = e and e.row and e.row.name
		end
		function row:Set(m, n, k, show)
			st.mode, st.name, st.key = m, n, k
			if show ~= nil then st.show = show and true or false end
			push()
		end
		function row:SetStatus(on) st.on = on == true push() end
		function row:Remove() L.keylist:remove(id) end
		push()
		self.Rows[#self.Rows + 1] = row
		return row
	end
	Library.KeyList = obj
	return obj
end

-- ===== notifications: the old Otterhook (Cadia) style - stacked in the top left corner under the Roblox top bar,
-- one line pill with the accent bar on the left and a draining progress line at the bottom; pops in (scale + fade), fades away =====
do
	local stack
	local function cornerY()
		local ok, on = pcall(function() return game:GetService("StarterGui"):GetCore("TopbarEnabled") end)
		if ok and on == false then return 12 end
		local ok2, inset = pcall(function() return game:GetService("GuiService"):GetGuiInset() end)
		return (ok2 and inset.Y or 58) + 8
	end
	local function ensure()
		if stack and stack.Parent then return stack end
		stack = L.new("Frame", { Name = "stack", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(12, cornerY()),
			Size = UDim2.fromOffset(10, 10), AutomaticSize = Enum.AutomaticSize.XY }, L.notifLayer)
		L.list(stack, 6, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
		L.notifStack = stack
		if L.applyDPI then L.applyDPI(stack, true) end
		return stack
	end
	local count = 0
	local live = {}   -- text -> entry, so the same message twice refreshes instead of stacking
	local active = {} -- newest first; at most Library.MaxNotifications (5) on screen, the oldest (bottom) leaves first
	Library.MaxNotifications = Library.MaxNotifications or 5
	local MAXW, H, PADX = 280, 24, 10
	function Library:Notification(text, duration, color, icon)
		if type(text) == "table" then
			local d = text
			text = d.Text or d.text or d.Description or d.description or d.Content or d.Name or d.name or d.Title or d.title
			duration = d.Duration or d.duration or d.Time or d.time
			color = d.Color or d.color
		end
		duration = tonumber(duration) or 4
		text = tostring(text or "")
		local again = live[text]
		if again and again.root.Parent then
			-- a repeat jumps back to the top and starts its timer again
			count += 1
			again.root.LayoutOrder = -count
			for i, e in active do if e == again then table.remove(active, i) break end end
			table.insert(active, 1, again)
			again.restart(duration)
			return again.root
		end
		count += 1
		local root = L.new("Frame", { Name = "notification", LayoutOrder = -count, Size = UDim2.fromOffset(40, H), BorderSizePixel = 0,
			Theme = { BackgroundColor3 = "Section" } }, ensure())
		L.corner(root, 4)
		local stroke = L.stroke(root, "Border")
		local sc = L.new("UIScale", { Scale = 0.85 }, root)
		local bar = L.new("Frame", { Name = "bar", BorderSizePixel = 0, Size = UDim2.new(0, 2, 1, 0), Theme = { BackgroundColor3 = "Accent" } }, root)
		local label = L.new("TextLabel", { Name = "text", BackgroundTransparency = 1, Position = UDim2.fromOffset(PADX + 2, 0), Size = UDim2.fromOffset(MAXW - PADX * 2, H),
			RichText = true, TextWrapped = true, Text = text, TextSize = 11, LineHeight = 1.05,
			FontFace = L.font("Medium"), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, Theme = { TextColor3 = "Bright Text" } }, root)
		local track = L.new("Frame", { Name = "track", BackgroundTransparency = 1, ClipsDescendants = true, Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1) }, root)
		local progress = L.new("Frame", { Name = "progress", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Theme = { BackgroundColor3 = "Accent" } }, track)
		if typeof(color) == "Color3" then
			L.unbind(bar, "BackgroundColor3") L.unbind(progress, "BackgroundColor3")
			bar.BackgroundColor3, progress.BackgroundColor3 = color, color
		end
		-- one line when it fits, else wrapped inside MAXW and the pill grows in height
		-- size from the font's real metrics (GetTextBoundsAsync, off the UI thread): one line when it fits, else wrapped at MAXW.
		-- The label always fills the pill, so the text can never sit outside it.
		local inner = MAXW - PADX * 2
		label.Size = UDim2.new(1, -(PADX * 2 + 2), 1, 0)
		local function fit()
			task.spawn(function()
				local ok, one, multi = pcall(function()
					local p = Instance.new("GetTextBoundsParams")
					p.Text, p.Font, p.Size, p.Width = label.ContentText, label.FontFace, label.TextSize, 100000
					local a1 = L.TextService:GetTextBoundsAsync(p)
					local a2
					if a1.X > inner then p.Width = inner a2 = L.TextService:GetTextBoundsAsync(p) end
					return a1, a2
				end)
				if not root.Parent then return end
				if not ok then one = Vector2.new(#label.ContentText * 6, 12) multi = one.X > inner and Vector2.new(inner, 28) or nil end
				if multi then
					label.TextWrapped = true
					root.Size = UDim2.fromOffset(MAXW + 2, math.max(H, math.ceil(multi.Y) + 12))
				else
					label.TextWrapped = false
					root.Size = UDim2.fromOffset(math.ceil(one.X) + 4 + PADX * 2 + 2, H)
				end
			end)
		end
		fit()
		local function alpha(a, t)
			L.tween(root, { BackgroundTransparency = a }, t)
			L.tween(label, { TextTransparency = a }, t)
			L.tween(bar, { BackgroundTransparency = a }, t)
			L.tween(progress, { BackgroundTransparency = a == 1 and 1 or 0.3 }, t)
			if stroke then L.tween(stroke, { Transparency = a }, t) end
		end
		root.BackgroundTransparency, label.TextTransparency, bar.BackgroundTransparency, progress.BackgroundTransparency = 1, 1, 1, 1
		if stroke then stroke.Transparency = 1 end
		alpha(0, 0.22)
		L.tween(sc, { Scale = 1 }, 0.35, Enum.EasingStyle.Back)
		local entry = { root = root, tok = 0 }
		live[text] = entry
		function entry.dismiss()
			if entry.gone then return end
			entry.gone = true
			entry.tok += 1
			if live[text] == entry then live[text] = nil end
			for i, e in active do if e == entry then table.remove(active, i) break end end
			alpha(1, 0.2)
			L.tween(sc, { Scale = 0.9 }, 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.22, function() pcall(function() root:Destroy() end) end)
		end
		function entry.restart(d)
			entry.tok += 1
			local my = entry.tok
			progress.Size = UDim2.fromScale(1, 1)
			L.tween(progress, { Size = UDim2.fromScale(0, 1) }, d, Enum.EasingStyle.Linear)
			sc.Scale = 0.95
			L.tween(sc, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
			task.delay(d, function()
				if entry.tok ~= my or not root.Parent then return end
				entry.dismiss()
			end)
		end
		table.insert(active, 1, entry)
		while #active > math.max(1, tonumber(Library.MaxNotifications) or 5) do active[#active].dismiss() end
		entry.restart(duration)
		return root
	end
	Library.NotifHolder = { Instance = L.notifLayer }
end

-- ===== watermark: "otterhook.xyz / 240 fps / 28 ms / 02:01", live =====
do
	local fps, frames, last = 0, 0, os.clock()
	L.conn(L.RunService.RenderStepped, function()
		frames += 1
		local now = os.clock()
		if now - last >= 0.5 then fps = frames / (now - last) frames, last = 0, now end
	end)
	function L.fps() return math.floor(fps + 0.5) end
	function L.ping()
		local ok, v = pcall(function() return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() end)
		if ok and type(v) == "number" then return math.floor(v + 0.5) end
		ok, v = pcall(function() return L.LocalPlayer:GetNetworkPing() * 1000 end)
		return ok and math.floor(v + 0.5) or 0
	end

	function Library:Watermark(text, icon)
		if L.watermark then
			if text ~= nil then L.watermark:SetText(text) end
			L.watermark:SetVisibility(true)
			return L.watermark
		end
		local B = L.Build
		if not (B and B.Watermark) then L.warn("Watermark: builders not loaded") return nil end
		local P = B.Watermark(L.gui)
		local root, label, logo = L.root(P), P.text, P.logo
		local name = tostring(text or Library.Site or "otterhook.xyz")
		local live = not name:lower():find("fps", 1, true)
		local designW = root.Size.X.Offset
		local rightPad = 9
		if label then
			rightPad = math.max(6, designW - (label.Position.X.Offset + label.Size.X.Offset))
			label.RichText = true
			label.TextWrapped = false
			label.AutomaticSize = Enum.AutomaticSize.X
			label.Size = UDim2.new(0, 0, label.Size.Y.Scale, label.Size.Y.Offset)
		end
		if logo then
			local img = (icon and L.icon(icon)) or Library.Logo()
			if img then logo.Image = img end
		end
		local function hex(key) local c = L.color(key) return c and ("#" .. c:ToHex()) or "#ffffff" end
		local function draw()
			if not label then return end
			local sep = ('<font color="%s"> / </font>'):format(hex("Faint Text"))
			local s = ('<font color="%s" weight="semibold">%s</font>'):format(hex("Bright Text"), L.escape(name))
			if live and Library.WatermarkLive ~= false then
				s = s .. sep .. L.fps() .. " fps" .. sep .. L.ping() .. " ms" .. sep .. os.date("%H:%M")
			end
			label.Text = s
		end
		local function fit()
			if not label then return end
			root.Size = UDim2.new(0, label.Position.X.Offset + math.ceil(label.AbsoluteSize.X / L.scaleOf(label)) + rightPad, root.Size.Y.Scale, root.Size.Y.Offset)
		end
		if label then L.conn(label:GetPropertyChangedSignal("AbsoluteSize"), fit) end
		draw()
		fit()
		L.onTheme(draw)
		L.loop(0.5, function() if root.Parent and root.Visible then draw() end end)
		L.panel(root, { name = "watermark", menu = false })
		if L.placePanel then L.placePanel("watermark", root) end
		L.drag(root, root)
		local wm = { Instance = root }
		function wm:SetText(t)
			name = tostring(t or "")
			live = not name:lower():find("fps", 1, true)
			draw()
		end
		function wm:SetLive(b) live = b and true or false draw() end
		function wm:SetVisibility(b) root.Visible = b and true or false end
		L.watermark = wm
		Library.WatermarkObject = wm
		return wm
	end
end

-- ===== game name (window subtitle, config meta) =====
function L.gameName(cb)
	if Library.GameName then if cb then cb(Library.GameName) end return Library.GameName end
	task.spawn(function()
		local ok, info = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end)
		if ok and type(info) == "table" and type(info.Name) == "string" and info.Name ~= "" then Library.GameName = info.Name end
		if cb and Library.GameName then pcall(cb, Library.GameName) end
	end)
	return nil
end

-- ===== unload =====
function Library:Unload()
	if not Library.Alive then return end
	Library.Alive = false
	pcall(function() L.popup:close() end)
	for _, c in Library.Connections do pcall(function() c:Disconnect() end) end
	local me = coroutine.running()
	for _, th in Library.Threads do if th ~= me then pcall(task.cancel, th) end end
	local cbs = Library.OnUnload
	if type(cbs) == "function" then pcall(cbs)
	elseif type(cbs) == "table" then for _, fn in cbs do if type(fn) == "function" then pcall(fn) end end end
	pcall(function() L.gui:Destroy() end)
	L.bound = {}
	if L.genv and rawget(L.genv, "Library") == Library then L.genv.Library = nil end
end


-- ===== generated/ui_build.lua =====
local Build = (function()
-- GENERATED by ui-otterlib/tools/gen.mjs from the React design sheet (?view=sheet). Do not edit by hand.
-- Build.<Comp>(parent) -> parts table. Part names = SPEC.md component contract (parts.root, parts.label, ...).
local Build = { IconAsset = {}, IconPng = {}, Theme = nil }
local function face(w) local ok, f = pcall(function() return Font.new("rbxassetid://12187365364", w) end) return ok and f or Font.fromEnum(Enum.Font.BuilderSans) end
Build.FontRegular = face(Enum.FontWeight.Regular)
Build.Font = face(Enum.FontWeight.Medium)
Build.FontSemi = face(Enum.FontWeight.SemiBold)
Build.FontBold = face(Enum.FontWeight.Bold)
Build.FontMedium, Build.FontSemiBold = Build.Font, Build.FontSemi
local function N(class, props, parent) local i = Instance.new(class) for k, v in props do i[k] = v end i.Parent = parent return i end
Build.New = N
-- Th(inst, { Prop = "Theme Key" }): Build.Theme (if set) else core.lua's L.theme; without either the literal colour stays
local function Th(inst, map)
	if Build.Theme then return Build.Theme(inst, map) end
	if type(L) == "table" and type(L.theme) == "function" then for prop, key in map do L.theme(inst, prop, key) end end
end
-- images created before Build.LoadIcons ran are filled in when it runs
local pendingIcons = {}
local function IconRef(img, name) if img.Image == "" then pendingIcons[#pendingIcons + 1] = { img, name } end end

-- icons: white PNGs (Font Awesome Free solid, CC BY 4.0 + stroke glyphs), base64. name -> { w, h, file, b64 }
Build.IconPng["crosshair"] = { w = 32, h = 32, file = "crosshair_5495786d.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADlklEQVR4nOydAW7CMAxF3Wn3opwMOBnhZIyMRMoY0DixY7f8J01DW4SKf76TNE75ImDKFwFTIIAxEMAYCGAMBDAGAhgDAYyBAMZAAGO+yTnX63VOL+PvXfGv+aFpKF5f8t+maQrkmImcUQT8QP+D3Eq4/VxuYhzJGW4EuAX+SPcePr9rdwvitPA+V1rm5EUMUwFSb2f1dCEBMuZCmAjQEviMsAAZMyGGz4JSqjmTXH6X4HC9c6TBDHNAT68vUXLAI8McMcQBTnv9Ow6j3KC+Drh9kDUFviSKQNpOUHNATDkrDn4minAu1ibiqIwB6YLPpMCgMeAZe41VtbgDNINvjIoTRAXYcPAz4iJIO+BA20f0M4oJsIEBt5Y8uRBBRIA0Z57pc5il1gnds6B0IcNSj+Es6BndMyMJAUZ+YG8CxA2fPXXQlYIsbl45ozsVdTlgdO+POHNApjkVNTsAvf8PzWNgswOMeppXB0SaXNDkAPT+pzS5oMkBhr3MswMibBew9wPQ+2VpSUE7Aq9gpyF2CjK2+BpgpSFWCkL6kYebgpB+lmGlIVYKQvqpY2mmVlLtAM2N6a3BiRVnDJgJiIMDGjrMtQ3dH9BYKdWTFY4Av2/KGWBa0B7ovV0/UpAx1b0hKwsHvIcbJzjAGAhgDAQwhiNAICAO1gE6hNqGLTtiq74hN+j6L7UNOSmo+k1BPRgDjMEYoEOobYgNGQVUNmQSgcASgdOYKwAG4mVYMYID5Amcxi11QaZnwZyXJrIPbLTcCzoReAU7RWMaKkjLcyXYDkhld4HAI02ZobU8fSajE/Fex4DWnbam/QC44B/N42LPEaWZDFzg0QE9+8zNO2LJBZgRdcYAB7U76a2ykNgT7jopvnK6M0C3AB+cik6TwPPkxIqURt2icJKCup8RkZEUYKYBsyIPAkhW14nVBaVU9AnjgehnFC3M+gAR9pPwkxPFK+M2LIJ48CMqpYkbFEEl+BG12tB4wWmwCrReAikGP6JenJuma2tcJ8R5vmrwI0M2ZOKCJc0Ohz3crxP1wGeGladHEVJK8uyG2OunUcGPqB7XeUVatMUf/tNFdBZige7BDzQYkz3hvKFTxMoqNQUyCnzGxAHPqH0ArIADAt2rF1x8yZsbATJFetqR8Be5kcNv1nMnwCOFIJF8An1+0TwUr38He28Bf8S9AFsHpySNgQDGQABjIIAxEMAYCGAMBDAGAhgDAYz5AQAA//+U4zvAAAAABklEQVQDAC34fsvi53GlAAAAAElFTkSuQmCC" }
Build.IconPng["crosshairs"] = { w = 32, h = 32, file = "crosshairs_5fa153d1.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAFR0lEQVR4nOydC3KjMAxARWfvVedkbU4W9WQsau2NyyaAfpad4c1k0g+JsWXJsiTgDU5CeYOTUP7AwMzznOh9miaEQRlSA5aBvy2vefnxRq/5h08YkAkGgwZ/eUtP/o2LNlxgIIbSgDzL08YhKQtoGIbSgGx2dlm0YJh+DaMBZcG1Pjaa0w0N5hRAMKcAgul6saps+Qdsez+PuOZ37Hmj1pUA8oDT6x34A74HLq+vRRif0BFdCCAPvGSWS/nWjh6EESqAgIF/xDVSECEC6GTg14QIoqkAOh34muZCaCaAHMf5gDFoJogmAtiJYPZKEyG4C2DQwS+4h7fdBJDt/VCh4Q0uXps5l1BEtvevMvjEzSvjZq4BxjMf4R5SAMb3FrORwHZXba4JHgI4lDTZAeFnEcTqexMwBLAeKCsvzDrZY2qCDNKBNOiE/UxbPJo8eFdQYJ3yNJOmcoYhrGb8kzbMUpLa87Xyjkw0QNmZC2PGHznm0AzPPr5UG5LVomyiAUK7j3Bg1j9oy7QsRek0qE2lWgOEMwGldj4P8PXZdwITOodsshD46Bd1UCA0PWb207o0UbhrV2mBVgBs02PtxlkjEIJqQolNkND0jFA2yF2Yk6YOSTwbBbM/NPPEQbAwi7VApAGC2T/M4BPZpiPjI2ItaFIXNNLgV3BNkcgjkgqA05hq6x9F1gLOuYu0gC0ArvkZdPZ/Izj3BEwkGvDOOHbI2b8CGcdyxuYbthfE8X569/mPwPWIuH1maQDTxiG8AFyPiLsOcE1QYhz7BQ5QB2kdKhfqZdxShhk3U+rphiIYU+Wa18Vd9PNHJ1dLstzRTXv1QJ04u8N/O0OLYBkz8Gey8Vv1X9R3Yqv/05OGPWp5xIMijLpq2mvW/6lR4wVRzESR6GeHilv3/23V+Kdj4wT7Ol6lTU+cgyP6P61OwKKkZBeOr6yckSyNi+j/W9V4gkYw2+IcK/5sVP/PqySDOU3Q77biTFAGwR/urlKzo+Z+FsGfX/3v3g3V1O1IgoGhbiixUXdj3vgRBImRgqgPrft/hiK220zVry6hiM17xj0o8abfExxkMiqYyt/1mdfIPSGYDH5uE+md6aKyyi25bmhohmtVYo7VvzD/7TL5pEATOOF510SaqQgOTO3zzJxUIzKO9U1JguPFbS3xTMNKdsLIOFZdPRwNMxiIwEQiAM7mJsH4cCYRe9PorQHacHIoLWqgRGUjgt3ikGsBc70Tub/SaGiTuslIWmmuuHDqlbVAkoOWxJ0ITT6AqwW3lkkPKfP9nkYcxBtUsQYQrS/naUHry660GTHJ5Tyi0PIjcpVcAiOE56YKz6gEILiShFALYXZ4foAwD6AO/KlMEKFJmIB93Y404bMudTyExvQU1El5RcKEYBXVzsbPD6gmTwI+JpFhtQQLylTeIVU+ukDuzUzNrM+Y5RzMylKy6iPI+Niz45zFduvYqsI6gQy0DIeb1gUZuJi7gpCQvaWycKt25dZutJkJKigX5TUIPxFGzL9zb1lGaEzNf9879X7LMkKylR+A6+SQiXMRAGGsCdG4xbHcBFCYfQudvHEPnbgX5zoWOnnTJG7V8l4RIwnh2ipo6G6C1nS+QCMI7mOnobkAiA6FgNB44AshAih0IAiEoIEvhAqgUO18WwkDIXjgC10IoCYLg0oBE9iCkHfVPeWmuxNAzXx/rhjBvj0m3B9XhdApXQughrmzvvQ86DXnVZLBnAII5hRAMMOsAYRVSrInRtMAPHDMUIG/oTSAsC5LiWa4NWAyfn5ANMNpQM1s/PyACIYWwCtwuqHB/AUAAP//IWOU2gAAAAZJREFUAwCYgPY0TPELKwAAAABJRU5ErkJggg==" }
Build.IconPng["eye"] = { w = 32, h = 32, file = "eye_832b4027.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAE0ElEQVR4nOydgXaqMAyGA+e+17onU5/M+GReq61DBphC/qS4fue4eZRJzZ+kbVpYTw1Xemq40gRwpgngTBPAmSaAM00AZ5oAzjQBnGkCOPOPdsb1eg1L73ddx7QjOqqUZOj4+EovBSqDb49Lfl6rMNUIMPDsA5UbW8op/riJcaRKcBcgGR5p9Dn49rh4i+EigKPR5zh5CWEqQIWGH2MuhIkAOzD8GDMh4ALcjH+kh/H3CFwImAA79Po5mB5CMAGACLBzr58DEg3qAtyMf6b9e/0c6iKoCfBBKUfCt1ZKUhEgGf9MfwuVaNhcDU35/q8ZP3JI330TmyLAuLNlehTXOL+Q08CoQpqfW7VrUySsFsDI+EwbhoADD0W3c7UIqwQwML76aKPWNhcLAP4iTMBJTwTc/mIRigQAN/67M1o0AY/aikQQCwBsNBPY6+cAThrFzlQiwJX0cavDZ4BRLRJBNA9InqKNu/EjqQ0n0kck6tsIAHlIXCT/pg1MpESmtAi/RlhQOnrrZIsCoMLz1iitEsiS0YoiDNjHLaaidwIg8r7aaEdoNLEQHiL0C41B5X0mWw7S75LaxqTPbBaZFCClnkDKOHa64fogCI5FdMhhrnA3mYL2NOQsbauk/7EcmvYzJ1cHZPxAhUjSETBSf4n6IgBQeURYRwKVE4ROxqRPGDvNOAI+bSF9joMgelBO82LjZz5EFtq0xv1jNvZVbyeDoL4w8uwPhxEAK9ESAIW+KgiOYcLwlZ/cBUB1vCgGOzA0PmeJC2F49gU5ApC5n0kfrUliePM+E467zfs9eX/0GuUZ+hf5cY+C3rkR4rH8YPuL6PidcOiAPf2ddyOgdH6mtOVkYqtJTo+B/NoHoxYB3PBuX0xBTEDWlAtqwaDtHAVAzfjEjSA/mHy59MAa+B5AjfNFxNlwngcgoyC8ed87ApcIhOP+ve8CgKNgcZjrsEI2PPeRnJiqBcGm3YJjmOyRRB68PvYyBPPaKeZxgYdg+Hkkg+rweD3ApAY+Jolj2Rd49jsv5/7lBagoEK7FWpQaRGvTVuviUwIEwqQDzy/+xHNRfurc/cRBTKC9ksKZ5aYtiwtwwWebrYvPegMoHYj3hCqfv+S8RzLcC7u0Oxq1QSlIDkwN1mjDqcD4gTCpZ/b8/cIfMWHSwblAhGPKm2uEYHoMf48FfwPp+5be3NX29MHqXZxdh+Hnpd8vawqFn13f9vSMV+Os8HQyqQCBHIemSCyHnJPHkRDkRXrdxqtl1gC+uci3NA2K7xUBnB+UbB1XYeBMgfQpugai6GYdwAvaIucreIvMYFtLFdcIR8QpaAiyUphQ7xs+5lYFGYMvFNl0p1twnh+y2mFWCxAxEiGTUx/nF7r529WM5wlINkXrJgEixiLUxuZUuVmAyB8VQTzUXEJFgIjHsqITTIqX26oJkPnwaFCfNBbNAySA5wqenDrAjF09AjKGQ0A0TMAr/GECZHaekuDFQrgAmZ0JwWR0XwszATKVC8FkZPiMuQCZyoRg8rmTSxX/xOdItqWDDJOT0Ye4CzDkir/TLdNPgY+pAqoSYMj15x+5RdZECKffqxfqLahWgDnerZzVaug5difAp6FeimiU0QRwpgngTBPAmSaAM00AZ5oAzjQBnGkCOPMfAAD//+F4sgIAAAAGSURBVAMAnIeMCUtkV5QAAAAASUVORK5CYII=" }
Build.IconPng["users"] = { w = 32, h = 32, file = "users_4cef4dbb.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAETklEQVR4nOycC3LjIAyGlczeq+rJ6pys5GTZkEKG5lEkEEhgvpnG2a6nxvySkEH4CAtVjrBQZQmgzBJAmSWAMksAZZYAyiwBlPkHjblcLng9fCW/wuS7C8ez/344HBzsjAM0IOl0BD6nqxAb7ARRASo7/pFdCCEmwLXzN/gdaqT4nDk0iQzCDTvf8x3+/pRUe8C1c75BJuTkmDIkVXlAsEyEPnzN6AnFHtA47PzFVGNCkQCKnX/jKkDr9DmC4ejC8Ryuv4EQpQJcQBfR8aDQoETawBZA2/ojEl4gdC9VQpQIoG39kaobF87e/DTKJxTAyoJCjLTCBxTg76FB6uz/5qWkf7hpKIIdsNAgWj63sMMZV4Aiq7NCsPyWIPcaI3uAh2xxHR8akfPAyBqEDQ3AEfLg17vt1CyN7AHGBuAIUk7SmMKgXpPsAUGA1jGUDcXStDyX0rbp14Q1J/AoUWN0ARzYJpskkAUYeAbSdOrM9QAHtjjD4DQvSzEAgh6YO4H7HIBgKBOynAFFcm1khSBj48CJeJ4DPVzuhJIsiHrjCwJsAYxUJoxSIZFNEkqfA1S9gNn5pj22piqiVz3QI2zrn3IqonQJrpLS0KPhBaRrVi1sd05LXY3ow09Hv7mIux56eIIT8LieXkC+lmR1dKsxQSzj6TRusYxFen/ABnI1Qw5+Ot+BIK1F4NYriU5He0sNDahxdwc/9Z+takBbhSIHBeG4SY1lJFkMyXmFg877xKwUZjUV4JFXK0Sa80tDlibOyFDFuTOThMy4iobh6JLTRBODJYAya6e8MksAZZYAyiwBlOn1so4IvjnN+Y+Ba4+KEc+Ckg4vflmH/xhkybEaEQEetnciyOGuP+eZxVivKggEI/I/jw9hHheO90V2qbaMuFNecn0Aoe71OtXhsmSbKoJ+dVztFtUN5I2nqE3c0sQNDGzSTmCtGXRqP0sIzhalDWx1vuebuQGjR6n6F2enJMkDFGuAqJCtrnN1RNZDsx4wQOd7OO8S6lkdkfXQPz3AaNj5C5InKBjV23a9FWDAzo9k3V4pk3vZrpcCDNz5EYoI3UPrq5KVdwJY2xHPJVuloOQFT+16GoSZaZ1VMLdHN3iIg748teuXABOEnhTKfWhUTf9q18wLMpa9YIv/uI8Bk1n/nVcDX4rW3FZsV+oBpneUl5LzAi1iu1IPGD3zeQclI9J42r+1619owAbzgmAT9B+7qIoghCGNbOjWrkP4Mmv4iVDCkEYfnI6Th58IEs5x0J+P3RRmWc2GVmWcMj4LmjL/HwTckwdg5v/PoID3AISFGnvygFyodaDAGoSV8QI42Ae5GI/QH7eHtyZGHNjj7D1AZR6kN4QSRpV0/Ki0KtQbipEh9OVWK7SH9YBssZbCauB9cvCeBQm85cQinwZ315zSmdmn9dJkp4hnxGkK9ltXONXMFcTNHC795XpVgTLrQUyZJYAySwBllgDK/AcAAP//t2BEtwAAAAZJREFUAwBn9voH0e03IgAAAABJRU5ErkJggg==" }
Build.IconPng["car"] = { w = 32, h = 32, file = "car_a45f8a10.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADRklEQVR4nOydAW7qMAyGXbR7rZwMONmyk/U1j6QrbJTYies0+T8JwSTYZv+xE6dOOREw5UTAFAhgDAQwBgIYAwGM+aAdmKZpDC/98+fqdU24+fEdXw/D4GgHBlIkOP5C9Tk7ldssxJUUURGgAcc/oyZEcQFm51/p7vwWKS5EUQEad36kqAjFBOjE+ZFiIhQRoDPnR4qIkC1Ap86PZItQQoCJ+uacUzNkVcJh9PdOVvRnRQBG/4I4CsQRgNH/gDgKxBGQMfod3ScvRxURqnf/kDpTFAWizbiM0X+uzfGR8H+52Tb//EU7IYoA4eiv1vnPhGjgiuB3UM/EhD0HrLaWOVSXcraI0UA8RolvJJPwSHwcHY8b8WHPHxIBuH/EHWn0R4RRwIYlgDD9fNNx4UYBOw1xI2AkJtpXlCqElSFYqyDB6ke0MqiJ2WS/Gho5n5ltTvZrcgQI1/5HTj8R9mTMSUOqbSkdpp9IchpKDhVB+rm1IoBmGkqKAGy86aUhtRTUUvoR1jFJaShVAG7xJakia8cRjzHlTW8FQPpZUElDKimoxdWPVhpKEQDp5wdHPN5uTWxekBGmn8v8uV7bVNi8jIDO+31K8rU1kH8VCw12NtfEr+L0QQCM+l14EGERQHgdFMhYro+vBUCT1Y7EvaL/kzCKrf2JPh/CDxj9Bvgo+MDot8PPu7scUwUvuXgBPgmYMSD/24JbFRgDAYyBAMbkCuDoXlYPobLzTVitXw8oam/OJPyy37/RTT0Ve6URsNnvH3b7Dt2S+ISavRIBkhqu9mrv3gFVeyUCOMZ7W5gPHOO9bHvZcwCn89dz9EJP214sQ41RPaQ3yU7UVIW2vdpnxEY6Pqr2ik5JpijdUC2gaq90DtjsdVm1trSCmr2529F+2bUcQ+2gp6i4vbgeYAyWocZAAGMggDEQwBgIYAwEMAYCGAMBjIEAxkAAYyCAMRDAGAhgDAQwptgBDW73wNEptY2PCDAGAhgDAYyBAMZAAGO8AI6ABEcFKLUMbflUjCY3HwFwnowifjsVOEiRdIChNUr5bX27mivJvpyhpaNIbHL99tcds+jNL3ThefPcVE/k+K2r/ZsaQR1gDAQwBgIYAwGMgQDG/AMAAP//5z0aCgAAAAZJREFUAwAJkm7n8O15iAAAAABJRU5ErkJggg==" }
Build.IconPng["globe"] = { w = 32, h = 32, file = "globe_d5c12b35.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAFtklEQVR4nOydC3LiMAyGf5jeq+rJgJNVPRmLwWZDSGLZlmW7zTfT3WlxXnpbTsgRA3K9Xun28339zxmDcsBgOOHf/vte+fhyOBzOGIgjBsJb+vfGkNNo3tDEA7wVn24/P1KLjVj+nEvCfsM4vm3DMMZUARPB0/3gNxK2kwo/8CUVqMsn/pwu/rzOMMIkBIWkiYcQyf/5krCLE9L59oqTcJkc52SZ2Kt6wNziXw4st/4z8hTgcGHlSzJw4gUv2+MRzhiVqOYBk4RJCx+LrL9Q+A7K8IKX7fHwpDMqoa6ASbhZFZxxqShSoLdyXttHrbCkqoCI1QesrD9ACYKLnZt6mauWA6QCS4j9VyiifFxxbomh4gGxkDMhxfpV8ecogQVjyIckQiFFCvDx3lkMQReN0DNHmpBTyuPiBJ2tAEFb4A1J8q1cf1NsQCQZL1GUF7IUMKnvU0ixrFp8Cselnmu2EpKTcGZbwCFqDWgnX+Pz+EqdtOV4QI7wIbzoM+oj9VxGOintjztJCkioJOZIXbpG8p1TIxlPSVKCWAHeOgl5cGyAkfVbITYkkQJKZ6Ut+uwRJBNGRl4Ycohn31EFZFY8U3oKPwESjvtBPidJKJJ4QHXBaMwoKx2TUUY0Z24qoDDuB1gwhmCPNAwVEStcjhsbEhSsX3gR0glSCxhlbFZdWx5AKEca/wn2SMvRkjwQWDXkRQWUVj0pDFB+MspZVXbtRXlG35jkga1jvfWCNK1fsgiyshhuhvActfpTb72iHu6MI/QPQ4c3w35RgFbl4+mh/RzFMBE73nLB3AMIhrSYgGXC0OPFwI9bHxpAaE/Ta34qoII1Mn4J2s3EqaynHkBQZKAZMMGep9c9S7AW9+EYLD9KiS4lapfLQT5Hv3OCLoydTYLMQwgiGDNQBRTQKkUD9zAUFKAdi7VPtjaERjTzADS86EwYupD75wM7jibVmAvDHwPG4l+F8wCCPowdCdSyG9rzMuQblW6t+Qw5QLVzKTzZH4xXLWl3eHm4ryr4bfSwIPOn2RXQmF0BjdkV0JhdAY3ZFdCYXQGNCb0ggi4sWGEioJ+OaKtHaA+V7gM1X+IrpdESKrsQxNjh2IBKXeOfljlgtD5QFY6VunyEsWhlDBw8gGEPYywIyjjjr7UkOVSvvyXBA/Z4bM99baFZCOrs4W0WjKni1XcFFD4VvgRhZ5Mw8WvdimB0gNAbCXo8lzaPS3/U4I8+fJHMUwGNYnIPyT96DtrGNO07zUMQQw8SjGGMAUEPnv4yV4BmGIpWDZ1UQgxbXjzuRQEVqqHusX6SZ972XqqCtLyAhOMY/UPQ4U22bwrQ9ALjZ3BzYBiytOizNg+wfMia0Q5JBXSGDosyXVSAohdYfhlGDgwj1pY8t2bCGl5AwnGMBhgm4FVZrirAn1yxEip/R2cJVl8mddla8N/sBfkNGX8UjRlw7G4LSTOu1Dprf0dnFgfZa1QIZURlF1WAQigi9AcLx5XE/4tEyaJ2dGko6jAPSOcehDxY6GHy9QD/zhRGHl2FIYO74MTGlLQgc1B6cc0GFrPi2p4WvStwSs6KWI4SpN/RyeiHnNs1k4TvSFaAP0COEroIQxXDT9YrD7PWhDOVQMJxNUOEdN+p1Y+o4lmi6DHVjPfJNH2PjOQO6Izjf+VYfqDorgh3YH9RLNxEGldreIH2S+QYhcJ3qD2onfCcQRMv+NWvMnT4GCixshZeoGn9F81yXM0DAhJPSLBGladoFK2/OOTMUb8zznmCv+BVq1N8vazaPiLn5Kz+oC18R7VbEyOKEJV5CvMCcU9mbXs8rP6MSlS/N3QlN4hf81TYg8p9eTTjIXj1kDNHPQdsMRH6/WITYjMh/RWK4snRJPYzMme0uZgqYIpXxqe0okh8nDZF+G7cJ4wFH2imgByEShAL3++TWgg+MJQCHBElJAm/B4ZTQGCmCEajEFLKPwAAAP//xqaROwAAAAZJREFUAwCC7bcqIDenhAAAAABJRU5ErkJggg==" }
Build.IconPng["folder"] = { w = 32, h = 32, file = "folder_10862a1c.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAB9klEQVR4nOzd0W6CMBhA4R+y9xo+mfpk1idzFKvR4dSLyaHN+RKjmzFRji3gBe1DqD6EMgDMADADwAwA+3r25Ol0GsrDbbkfYllpvB3zg67rdtGg7tE/y4bPG32Iddm3FmIWoGz8Q6xbMyHu9gHjxt/F+jd+ti3vtXrXEVA+0DbqkuI8GlJU6jbAKepV7ZQ0TUENDOdqp6RpBFT+7b+VorIpqW9lZ1YM4+2QP9PNOcyqfUWb8sHEFhzYKd48gezGN5kPO4fQJ/15kNA1NP/XYBbCH+OWNTtacwQwNpcjNUcA43A5SjMAZ/rZxymItXEEwBwBrOQIgDkCYI4AmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgOUAKUVKrly6uxTGPgH0I4wgA5csY9+UKrim0tGnmuSzgMEQdi/c0Y/ziT9u+L3+k8W4TWsp1v3s9DygR3CF/3t0l7B8t5JafrG05q1psfq9vMzsTznXK/ORo+D8pHmz8rHv1ypsFB77DpU7elcr9+UjnyapOLwPos/wxDmYAmAFgBoAZAGYAmAFgBoAZAGYAmAFgPwAAAP//VrNpMwAAAAZJREFUAwCov4HulZWF3AAAAABJRU5ErkJggg==" }
Build.IconPng["gear"] = { w = 32, h = 32, file = "gear_537e5077.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEUklEQVR4nOydjY7qIBCFjzf7XotPpj6Z45N5ixa3VbTQMsOp5UtMzG5CW4ZhmL/6A0KuHVBg1wEy/oGMbu6PUKIb24EMOgEocwAZP+DjFxuCbk/U2v8DbHaAaguy2KPZ7ACbDXDQx4EIRhugDZWNYROAxeQ4ELHFLYjKDtBoAKOTZAGTBjjY4UDCFo2wh8YQMwnAclIcSEj2Cod7dOdMCgqj7QFH2Jd+jjBHOeNO2gA/aPc5d18fn+udc4nI5WB8axbff3/vrp8Lv4CG83NNGX83cYEj0iKI0n0uneSPSKRfLX5sh/qcUu99sBOk3vvHsXcTF5qzMgUfhEE28c9EJ2vGpD/zdrv7JIAjlsfPBQNhFBpTm5sQCkz6EOnG3Mf+ERWA0kQJOFe9FVHteicA6xPJVnjZil5OQVfFnGzjdVd50YC2+tUZacFIA9rqN2GkBQ8BrOSE8g24UVQhfGlbjymPY+lNA9rWY44Lc37TgLb66+BLZH7a6q+HtwVbTciwcNhabSgdXgM2VYtJxsVrwAmNaoRTkI/7O/AjGCyYoUvfOzf+84uVPIv3BYaOGLMQkjNWgRV49reY0CgYRygEwX3yBTMhFcQjIDc6BfXusYCD001FF1Yu9JrDYucET9FQy4xYDtlbzhQEzxRNS0b9gMqrpvjkewieKT0nHKiwalQmf0gFOzevLCVgKQSL/q0F5TZzmFxQk6GIfoA99DHZHnoDaHGtJG3OrQ1VWzkWq3+Icgg++fSWHIy7OQ33SRKUR2CPQIesozNLNPQCezS2Icn1W1jyAYLvwCETCgEs9XbXTLbh0zBe1gY4wPAsLSNWmTkCEBTmutEWVc9mk/IsQt9yVYRDeQSZzNmCHMpTI0ysUYzgcjUrWQB9N6CW++5gj4MO55xityQBWEQQLSv0DK51SL0GVTgaCs3TMQxrYZeFoyskZNSvZVwLO6kJbwVQKYfqlN8beoT9M30UQkvK2xFNysea9Fhqg4oJgag26EUI7IVZi4RA/FqEx2FjLT1i312auIKbDQju2TOJFOYGGFd8jHtxrnGZRmPM3gfjHBq1OLQOmcq0jFhlWotSXS6tUbsiPoEftqCmBfbc5nwtPWJfRyhfGRrhpgV2/HV6Dv/atMCEUUDu+RjatECfUSHyc5ekoAlBk5egYnttpSGxutF3nrBFSxIzgvJEd5Z3bapS6CYEf83JO6xjewsN4uF+BQV4l8/Qenm3J/qKAeIsleDDaxH6nMncF4GcsgUwuGjq6+vvnl1iXQ9ZEigr45YpjCJ9wrGLCTIn/cP4tQSxKOfsmZqfqbnJ6ua4zviJjoyxv+YnTDypY1dpDYph7YXXaot6Zqv9AQISmDJilkfUGn3JUVpKsjI0AtgZlKUPEJDApgECA4yF/ZEtGmEBEWwaYGGIaQywpxnhytA4YgFtj5jFAQswaoBgQzAKQHOPFpCxNQ2gMsAeOhvg0QrMse3/nv8AAAD//9tULVgAAAAGSURBVAMAzLcvZvwlLkUAAAAASUVORK5CYII=" }
Build.IconPng["list"] = { w = 32, h = 32, file = "list_d8115bfa.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAB6ElEQVR4nOzaUY6CMBhF4R/jvqauDFjZ1JUxxdREiQ8gjgflfIlDNGQ0Xlug3EMIdQihDABmADADgBkAzABgBgAzANjDAIZh6Mrjd5hv3LcLLdZMXxi/zLJJ8ZzcNM0pNNvdCKi/4hTPS46EZY6T5z+x3uL/UUJLZdPWpym+Vz/+KbNEd33hbgoaJ/N4gfIGzdx9V055n6q/hoCeBb1gyvtUbf3hcSOgfvlt7NvpGCK15Ah4yXt9uEweA3IoOQWxenIE9CHuNLQcJnLsexq6XAug1wF13WiPIyFfL8Smx4Ac6y+M8pKdxw9yc0L0zdcFuW77OvovpgGcY30A54X7366NdLEzLkfDHl4w1WWCcVUzxTy5PM63q3yaZ/aqpf6H94RhBgAzAJgBwAwAZgAwA4AZAMwAYAYAMwCY7WiYy9Ew29Ew29HvZTt6I2xHw1rb0dtgOxpmOxpmOxpmOxpmO5pmO5pjOxpkOxqQ69Z29Ja4HA2zHQ2zHQ3znjDMAGAGADMAmAHADABmADADgBkAzABgBgCzHQ1zORpmOxpmO/q9bEdvhO1oWGs7ehtsR8NsR8NsR8NsR8NsR9NsR3NsR4NsRwNy3dqO3hKXo2G2o2G2o2HeE4YZAMwAYAYAMwCYAcAMAGYAsD8AAAD//xBMhpkAAAAGSURBVAMAnpGVOt0WiNMAAAAASUVORK5CYII=" }
Build.IconPng["toggle"] = { w = 32, h = 32, file = "toggle_3bfca164.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADcElEQVR4nOycAZaqMAxFA+fvS1yZuLKJK/NTp9UKhaE0JbS8e44jOiN18ppQ0rQtAVVaAqpAAGUggDIQQBkIoAwEUAYCKAMBlIEAykAAZSCAMhBAGQigDARQBgIo84924Pl8dsNTZ19evF91dAzYPj/8N5um6SkzDWXAGtxwo+MYeSt38yOXGKICWMPXYPQ5eHg8JMUQEeAEhg9xlxAiSYCTGn5MkhCbBIDhJ2wWIVoAa/wfAiGugxAc84Go+4DB+D3B+Ev8WButZrUH2BPfCKxhdUhaJQCMv4lVIvwpAIyfxJ8iLAoA44uwKMKsABjtiDI7OloS4ElAkqAIwWFo7FAKrCIYyicCIO5no/OyxG8mIajy0MNk08sGFxI8w7jnXB2Qhzav/htfAlTc+6NzNRlt8XUtGAtQW+9PThlnEOLLC5qMDWkTnRibI8OQ/P3d/IvwheqASdD4BnOu4dHQZ+44lXdH9z2givBjDZUFYU94dZLWnrinOrhSRqxXibZRU13QXTLszGHbuFM6rzD0ctcawk/O0BNCwmbmO7eVhB+JHrl7m+aaUkUI2qOCLVObVQig0fsdTImgODeNVPEvpji39BswpoKBByjTlD4E3Xv4OSbVfvAAZYwATAUTmmUqqG2GByizyxKliukojYfxgAeVTdGTSDV4QEd6JItf/EXYoJFQlGoT6eiNiKWj7TFT4ezpBUJtvfJIrf+icG573BN46+NEaLyT1lIJLVoRMUYqXLuQ2doXTBWEIUuWYanppMNDqpOyO/DvhGsIQwZjqKdkOPIiREcyvO+9xqWJko0cgSOWJn6N2Ma5oFq8wHGz3tBTJOYzNt5Lh7QvG4fK02vzAh/3z7P5EShPN2TdAWB8vxISoCOsDcvFJCRO0tGVjYiORPB6FLx9hxfIM5cqaWf+mClzoevJmLXl7IyYYBHq2VksGsZWBXlJ26rAARE2IbNZhwMiRCG7XY0DIqwiKv2BLctkiU6FR9cFeSsGMUL6wLRxHiJ128qezh2SmBLXpklt3NrTuYRgEloUKL11cU+/6w06qhMm4dWYORc19/awdM9g+mzgzSTMLrU0gQkRtyqno2PA3rGbLuSck/sO1cUNAAs01IEAykAAZSCAMhBAGQigDARQBgIoAwGUgQDKQABlIIAyEEAZCKAMBFDmPwAAAP//Y1Z45gAAAAZJREFUAwANdWpdnPq3bAAAAABJRU5ErkJggg==" }
Build.IconPng["pointer"] = { w = 32, h = 32, file = "pointer_0afa05f6.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADOUlEQVR4nOydAW6rQAxEh+rfq87J2pws/idLIcVVgiCwsMvaXj8JRWoj0TCZZ6CBfCAz9/ud+uV2/+V7WBAs0iEj48b+mvkV98u16zpG8EK2AN5s/GeGEL4R/PGBc/kKJb2SswH3hKczQkkPzm6AQP1yizbUC0BoXkm1FDSF0aiSajdAIDSqJC0BCM0pSYuCpjAaUZK2BgiERpSkNQDBvZK0KmgKw6mStDdAIDhVkpUABHdKsqKgKQwnSrLWAIHgRElWAxDMK8mqgqYwjCrJegMEglEleQlAMKckLwqawjCiJG8NEAhGlOQ1AEG9krwqaApDqZK8N0AgKFVSKwEI6pTUioKmMJQoqbUGCAQlSmo1AKG6klpV0BRGJSW13gCBUElJEcArpyspFDQP4yQlRQPmIZykpAjgPcWVFAraBqOQkqIB2yAUUlIEkEZ2JYWC9sHIpKRowD4ImZQUARzjsJJCQXlg7FRSNCAPhJ1KigDykqykCCA/SSHEDCjHZctMiAaUY+3OMQ8igMpEAJX5h6AU/7c8KQIow+Y7g0UAeWEkHhF7DuDSxfUBVdm0G1gbzwEM9y8lKMf9BRpQjvcA1LfAWgCMdFS3wFIA13FJRXULrATwOLAZdysZ6ahtgYXT0dxv+MvTeqh/uCEdlccFFhrwoh1vLdAewNJhvZtZoDmAxRNanlqg9r6hz95fWB/BwSzQ2oBVxXhpgcYAUk7nmp8F2gLY/I+MAQ8t0DQDVr2/sF6C4VmgqQF7dGK+BVoCOPpZe7OzQEMASd6fw3ILas+AXd5fWD/B4Cyo3YBd3p/DagtqBnAt8M4zNwtqBXDY+3NYbEGNGZDN+wt/B8HQLKjRgGzen8NaC3IGwBuecz3pXWZmFuQMYO1FF/H+HJZakC2A8UUvhXDaxn9eJ9I5vQVZv1F7YLxA7fPpR9eu0oHO8NXq+L2ENIWiOwlTsgegCQt7RK4/mmhhFrRwjZjqWeA+AO0tcD0DhL2zoA+v+PZp4jLVvS04Q0NNNGBgTwuiARk5MAuK0tqV8il7REVPGgrNKEgYj9RX93DO0M9Ac/eKGM9JvXt3c7/EqYjSjEN5WD7HR0aF81Y/AAAA///HV4g6AAAABklEQVQDAIeErQVLE2CbAAAAAElFTkSuQmCC" }
Build.IconPng["sliders"] = { w = 32, h = 32, file = "sliders_fcddaa32.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACqklEQVR4nOydAW7bMAxF6WD3mnKyyiebdrLMyuTUDdqidkR9kv4PSO0WBQLo16osPjMXIVAuQqAwADC/BMjtdkvLob5+tx+ldizL6+/6e9M0ZQnKJADawL/J+4D/hDliEEMDODjwz4QKYlgAy+Bn+T/4PQgTwpAAOg/+SogQ1ANQGvwV9yGoBtDm/D+iy3UJoYhTtO8DtP7yR7+HGmoBtKkniT6pvZdLPkxBm2ViJQnpzVy/bP9vPQJYBr/O1UnICB6Lh3sAyisV8jllCeE6cfChXKGbcUTe6hVwE4Ki1GVoEYIicQrCMtcrYBYC49L2UYqQ0dzvBbY3Ylm4HB3F/R6gnjxvReR2yiD6U9px3u7eqm1HD76i3NYFtOsBI/aXHpezR7TrASNWWK5XcaoBtLlOc4Bmz9WwCovyYKilgBktZmV5LYQiAaadLSg1Mcu+IIoEG/gVSAArT8X0Kuimdl7asQq6JeLAr0ADQGHJyj5VABat7FMEYNnKDh+A9eVv6AA83ACGDcCLlR0yAE9WdtSnJN1Y2eEC8GZl044eC+1oI9CONgDtaAPQjgZDOxoM7WgwtKPB0I5GQzsaB+1oILSjAZR2HGNHo/BmZUetB7ixsqPWA9xY2SED8GRlsyi/Hxbl90AtxQCWreyzqYlZjFnZZ5Vz8+ZbqJU96hGlJCfvEf0VI9pWskf0N6gEYNlGtkb3APgw3j66BsDHUffTLQD2iD5GlwDYI/o4vTbj2CP6IC8HwB7Rr0E7eiy0o41AO9oAtKMNQDsaDO1oMLSjwdCOBkM7Gg3taBy0o4HQjgZQ2rGvHc0e0a/Rqx7AHtEH6VUPYI/og3QJwJONbA0W5cFQSwGjJWZlYY/oH6GtJmZhj+hvGfn5AStQG9kap9TTLRH1KUk3MAAw/wAAAP//54derQAAAAZJREFUAwAZWn2ouMT0fAAAAABJRU5ErkJggg==" }
Build.IconPng["search"] = { w = 32, h = 32, file = "search_74746abe.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEfklEQVR4nOydDXLiMAyFRYZ7kZ6M9GQVJ8vi1mmzKYFYevJf9c2wMDClqZ+fFPlvz1SQeZ7H+HJ5vqw+Xt7j+Hzb/DifTiemxjlRZmKjX+mngbW8h3/uYkzUIOYCrHo5stH34Pvj1pIYZgIY9PRUmnAGXIAKGn7Le80iQAW4N/4H1dPwW6oUYiAA94af7o+Z6m38wHX+YqKKUDug8l6/RzVuEAtQYayX8Fa6lhAJEBv/g/qgqBuSc0CMob00fuBaMi8kOSBe6JX6pIgTDgtg2Pgcn2+r17TE5lUlHVheW3WC7CIcEsCg8Zl+KlUmAVGY8LgQ9kYga2J+KQA44TJ99TImICsxUJ0kmwhHBJhJD5NBw29ZJVOtEGGo+40ycH72IejuIF9vivE79hmNCGMoMHOIsOsAQNzP1ov2AFTp5kn5mQCa0FNNqa/tSPe/w3TO5GEhpgw9VY06xmt5JyHRRWacdn6ptPdXO/audIJZHvvlAEXvr3viQ+cEs+r/PwcoeknxhHsURWI2cQFkQqaVxg8ortXEBQPgl4gTXEEkIoybcSkI3wIIY3/VcX+PGEqYKmDtgAv9LSTOhYeh7yQsuPVssvevkSRkdGE2xAuZKB2m9kl2AToPSO+C+lgYK8sF0DA0CL/0Rv2Q6oKRgAxCSzH9YZBhKDhgpER6CD8LpW9JJTmgxcILzUggIEMRHVAsp0kEYOoPpjRgReuZ/l4FXBUeggpzSh2CsJ4jLUWpdnAHFCYIwCk/YDEmXpqSf9OZHAlMIDwEFSYIkFqEjNQfI6UBK9wkIcjrBiDJSbhTiu36keSAsac7odLD8UNPQ8tCRkoE2WaLA5jS6GmjXmpOgw7HD8Iv7SIMrbY2FeNTAKGlenDBSOkwARkUX9y0C6QLkdE5cy1AFSvFKgc+HasdimjSBYrePxGY7f4A0dr51uYIhDuATJZibh0gspj1PioktV3rr56r2EFS/WJdzT4xK5c/ygHifVSgjd0mKDfpma2F+iWAcqVYlSJoG9/S2b5R+wVFNmpHNLa71pDs4jVoahXzZZhP1Z0xJyJmdwPoiJ0sW2+fzoiFCwCIcF2imbUQLZ7kmPvApmBp+O4aw4Y3d8HRI8tGwp6UyBTPiFMeWRaw7vGmItRwaF9gSXa8vPHk0L7L6nUuzETwYyuPYyJC8j2ui4AVQXp08UQuAgTt4d3NjIKCgYkgnpAJSTKW6S1u2mPSze2OqEpfvThXeyZbAUJl/hZ7MJMciAjo/8JkonpzA9ODw2MBlb4qHJmM9FUmBNOLU3tLimA21Ao8RlgKU8JxyaVEyDKZHsVAn3K+h3i8qYQI2VczGDiDSXkU/prcIhRdTrKzNnM71sObz2/Le+hR1YWcIhQVoGaUU7KBQyL4Jr19tJXuoTrBHfCEHFObLsALrEVwAQ5gKYILcBArEVyABCxEcAESQYvgAghAiuACCAGJ4AJoAIjAXgkriGNRqorZHQBA4wQXAIRQBA9BKITh6OYOAJPghM99Ey6AES8WJnghloMHc+FMm4UC/wAAAP//oWihhAAAAAZJREFUAwDwZlbHlb9nmgAAAABJRU5ErkJggg==" }
Build.IconPng["checkbox"] = { w = 32, h = 32, file = "checkbox_74a8c421.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADUElEQVR4nOydjXIqIQyFo3Pfq/hk6pNJn8zrtuyUaRdIVpYEON9Mp3ZEazmbw0/C9kxAlTMBVSCAMhBAGQigDARQ5h/t4Pl8uvDwGr47mhP/+vpcHpxOpxvt4CRpHDp+6XRHYIu7VAi2AKHzHwQ4sIVgjQGvzr8ROl/CNfRZkWIEhDe6EtjD5RUJPteAI8CTwDtkRchaEDeMQJase2QjAFd/NZJRkFwH4OpvA1bCbUjaUG4l/EHgcJJjAPy/Lq8xYLOvYUHKQABlIIAyEEAZCKAMBFAGAigDAZTZlRMeFE8hv0sN8x9YCSfSh7UTUamV8OwCZHO3ry5Y0rCOKgABNkh1ykrNQgTsBf3lXmpQyufWYNZBWFy/cxQzCuC5nd8iKzjdGFDy/ZiafZD6vbNFQNH3V1rlxGcS4C60niaLsVksaPH9C7fxEX/77BZkznpWZhDgzp3Pa9TBjm5BEt93dGAF+JRbEcIpZ7V9H8lnGdmCpL7vSIFRBTA55dxiRAtSn3JuMY0FCTtf/djVaAJ04fsxIwnQje/HjDIGmPT9GAsZscUeLuGDXEhgF8z3ZmHt5E+rCEhVHjh6f/XZhfVoroRLlQeO9otgZquhhKYAxcPKezvH0lZDCbUxgLMTGdqwB9FAd1POLQ4X4Plza5ssQhG6nHJu0WIW5LgNmSKwqxoCpu9z0WoWdDkJipxyY0JPvh+jvQ54cK1oIRMJQ/h+TMuF2LsiDOP7MRpbEXvs6Gp9q6GEtZSkSAQJVq9+C3tBMSI74tKT9axo74ZWiwTtrYYS1iJgpWYkdHXlr1g4oPG2CL1MObewckJmtwg9+n6MtYyYeEywOOXcwuoY8BtRJFioangXi4f0WCL07PsxVk9JZkXo3fdjLB9TfWwl0Efq/IUeylI8fd/D4SP87KhDrO0FTUcvs6DpgADKQABlIIAyEEAZCKAMBFAmJ4AnUAufegJ3TWzDZ+qJXATUPEABEiACGpArKDtnXuQJ40ANsk7S7LaNs1IqJj4XXuxJfnAC/FAcR4vrgCACBmQ5rGJiSa39jfBPPbmwqzvYK+FFzeBniIY0noSlNewI+E2Ur11ShY7mxIfvXxflnjrX3QKAOmAzThkIoAwEUAYCKAMBlPkPAAD//9BT2kgAAAAGSURBVAMAexSdu4kv2QwAAAAASUVORK5CYII=" }
Build.IconPng["prev"] = { w = 32, h = 32, file = "prev_d5e09551.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACt0lEQVR4nOydW27CMBBFh6oLoysDVkZ2RmPVlBFvOzh3HvdIiI+GEufMTeLYJF9CoHwJgUIBYCgADAWAoQAwiwScTqft/DrWV2FfXhKMO+38WFs30klZmflt++DPh81msxfnlA0/v+3kcTsLi9raJaCa371YbJpX7Eec8mYb/5nb2rUtm3dBDSu2rRXkivPuRho2fv3cUToYfRBuagSaWlzPdq3P6Cq4HgGuNuo79Fb9HZo//y1j2YpxWvf1n6b5wFHOv1qW7z04jebNM5xmWts7OgEmQVe9JpWAWvVdZyujSCPgRccRRngBFqteE1qA1arXhBRgveo1oS5Hqw6Vi41fCJMAS6eWLbgXMKpDtRauBXiteo1LAd6rXuNOQISq17gREKnqNS4ERKt6jWkBUateY1ZA5KrXmBOQoeo1pgRkqXqNCQHZql4DF5Cx6jUwAZmrXgMRkL3qNasKYNXfspoAD8ODCIYL8DQ8iGD4zLhstM6M40+UwFAAGAoAQwFgKAAMBYChADAUAIYCwFAAGAoAQwFgKAAMBYChADAUAIYCwKwh4CDkIcMFlNt51WE6irjDarugel81Srhi1WMA03AL5CDMNFyAnQUxDX/AT0Ozp8FEPyBzGkx1xGoays1eJ0mCuZ7wLOF8x90UaTB7KSJLGkxfC8qQBhcX4yKnwc3V0KhpcHc5Otopq9vxgCgdONcDMhHSEGJEzHMawgxJek1DuDFhb2kIOSjvKQ2hZ0V4SEP4aSnW05BmXpDVNKSamGUxDSlnxllKQ9qpiVbS0CNgkkB8OA3N/2d0Alx0iJBp6BEQdnRqYRqmnsfa9j7O9p27Xx16VsgKZh9nW7/s1cjU5HnjFxqGQae6XN/3yALUI713clnRUvmTBOKqnWcm+UBbFwkgy+FPlMBQABgKAEMBYCgAzC8AAAD//wO54lQAAAAGSURBVAMAuT8cwIQ8Vz4AAAAASUVORK5CYII=" }
Build.IconPng["next"] = { w = 32, h = 32, file = "next_b369f102.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACy0lEQVR4nOydW1LDMAxFVYaFpStLuzK0sxAPDoRHC7JTriTfM5NpP/oR+1h5yK78JATKkxAoFACGAsBQABgKANMtYFmWaT1e6rFxKYck44e2drfzJI2Uk1k/5vWY7vxM1+N6Op1UglM6XW63tbTxIg30CFgMP28+QQ/UUT7/8jNd23gWI02XoDoaLMxbyEow/tj5haleFUyYBdQTmqSNOeO9YcdfRH0C8RQULRrMnWrBfA8wXvt/w/29wdretT2mPkW/B4S9NxyFlxex7PeGm3h6Ex4yGjymIoaKBq+5oGGiwXsyLn00RMiGpo6GSOnolNEQbT4gXTREnZBJEw2RZ8RSREOGKcnQ0ZBlTjhsNDxLLuaavNQo06DodPQjOSTVnT0d/UjmunphEsdkXxc0rceL53vDKAuz3EbDSCvjJnEYDSMuTXT1yDry2lAXL3CjL86FRwNXR78BiwYK+AASDRTwnX+NhsypiCO4inFpojUVQQEHw1xQMCgADAWAoQAwFACGAsBQABgKAEMBYCgADAWAoQAwFACGAsBQABgKAEMBYCjgPuYCTFay/T/gKN6rXz16BpYR8Bldj3NL6bFWGAEfQGoXUQC4suPoAuAVu0YVoOKknumIAlzVqRtJgIrDKr6jCHBbnTG7ABXntaszCwhRrzqjAJVAFduzCQhXpT2LAJWg+xRkEBB6b4LIAlQS7M4RVUDoUb8nmgCVJHvSbEQScM7U8RsRBDRtjhMF7wJSjvo9XgWkHvV7PApIP+r3eBIwzKjf42FZiso/LwXxRIsAleMoz/RDXXK+gooAlbdRfxH/qDyQFgFX6SPzqDf3jVlA7TgVOypxRv2e3gF3l9ZLkPWkwo56w4BrShA27ydcWO5vclxQybOh80VuV89qfoTuElDY1VfbTk7rZ6qsZeFLW7V+72pntwDSB/8fAIYCwFAAGAoAQwFgXgEAAP//CNXa5AAAAAZJREFUAwDwiV/qoxwXOwAAAABJRU5ErkJggg==" }
Build.IconPng["play"] = { w = 32, h = 32, file = "play_c99354a1.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACyUlEQVR4nOydbW6rMBBFh+rt69GVkays05WluGHULwO2sT0e+x4J8QOqSnPiO44h8EJAlRcCqkCAMhCgDAQoAwHKXBbweDzmdXvbNuHmNgKnTJSIK/y6W9ZtPjn1Pk3TjYCXKwIeEaffP/8ZRPzhHyXg4obiWLa/g4RfRPeALdtnSmORHkHgE61ZEERsRPeAyOwPZdhG3YoAYTgRSU24IIv4HUVEawIcQ82YWosgH13HkgUBQpciLAkQuhJhUYCD1+29BxEtNuEQZrdtnwVeRTAZxeoI+I3ZWOpFgGBORG8CBDMiehUgNC/CahMOpfmljd4FOJpe2ug9gnw0FUsjChCaEDGyAEFVBAR8oSJihCYcisqMCQJ+Un3GhAg6pngsQUAYxURAQBzZRUBAGtlEoAmnkW3GBAHpZJkxIYLykRRLEJCfKBEQUI4gEfiRXjmWkNvvIaAspxIQQXV43bt3CSOgDvPeAXwPqMP/vQOIoEqsEeStNSJIGURQHXjvAATU4X3vAHpABfby34ERUJ770UEIKMvpehAElIHpWXw+OxEC8hO1HA0B+Ui6IAMB12EKjBsfEJAO04XCCxAQD1OGwgsQEA5TxsILEBBGsVsTIeCY4jfnQoAfpgJx4wMCfsJUqfACBDxhqlx4AQIO7liowciXJN0nfpqUH3Uz4ghwzxd6pUYYaQQwPeOmmeI7RhgBTEoNNoSeBTA1XHihVwHFv8HmojcBZgov9CKAyUDc+LAugMlo4QWrApiMF16wJoCpk8ILlgSYa7AhWBDQZeGFlgUwdRY3PloUwDRA4YWWBDANVHghZTWUKS9M2yrlaMV3aI+ArhtsCCkj4E7XkatRNxqcpLepbi/znCkepgFz/ohUAfO6i3mjKhMK7yX5fcKOgJHAhMIfckmA49vTQJZtz9sehQ/gsgBwDTyqQBkIUAYClIEAZSBAmQ8AAAD//3TMufYAAAAGSURBVAMAP1Ez2XgwyF4AAAAASUVORK5CYII=" }
Build.IconPng["pause"] = { w = 32, h = 32, file = "pause_4166ef88.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAB5klEQVR4nOzdQWrDMBQA0Z/Qe0U5WZOTVT2Za4EWpV1JsjUWzINg6KbfjOWIbHQPoe4hlAFgBoAZAGYA2EccYNu2tF/K51H/lKLdu17z7XbLcYIrznmLQftNvfbLZxzrvd/cKw501Tm7A9SnqdxQivM8R5+yq885EmCL85Vl/owBV5+z60u4LucZ0sj/WmHO5hVQl/RXzNW8xFeZs2cFpJgvRbsU86VodMg2dIJHrKF5zp4AR2/lzrLEnD3fATN2Ff/s79amWVeZ058iYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYAaAGQBmAJgBYD0BcqwhxwJWOcTnHWtonrNnBXzHGpaYc5VXUI52OebL0ag5QD0pbuYr4d1zUOYyc0anbdvKMYEpTtZ6LNRfV59zZBt69tOV98/QSarVpefsDlCWW61+xg2W5Tx8lnBx9TmHT9Qufh0VXvQcIZjrtexcZhxpXlxizkMCqJ8/RcAMADMAzAAwA8B+AAAA//+4C+E2AAAABklEQVQDAExjeGn+udOQAAAAAElFTkSuQmCC" }
Build.IconPng["keyboard"] = { w = 32, h = 32, file = "keyboard_74f4a621.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACNElEQVR4nOzcC46CMBSF4YtxX5aVOa7MujKGaiWoRa2Pe1T+LzES5M5MegZK28jCILUwSBGAGAGIEYAYAYgRgBgBiBGAGAGIEYAYAYgRgBgBiBGAGAGILac+6Lou5M11fg+GGrF/7dJG0zR/Uwc1pZ1946eCteGVNqUgTgLI//Wp4YPhHWIfQjvecR5AZ/DQ9kHEtDF0wn3bbw1ehsv7PoB8zQ8GLyG3+eESxKVHpl0ek4DG0qC0TgGsDDLNg9f/OLE/GPVVai9Bm2vD6uTGKHru9ReqzoD+lzf3HDf1M+deX1IzGxqfPDbavOuLmI4WIwAxAhAjADECEOM21LG+pOoMuGfi7toxc68vYSpCUz94NAC8CJ2wGAGIEYDYoyticWJ/MOqrsB7gW3+BgZhjfQnrAX71RXTCYgQgRgBiBCBGAGLchjrWl7Ae4FhfwnqApn7AeoAYnbAYAYgRgJjqGzLRPlMwZ94B3JxPV6udz3+W613QvQMZNc828ewDon2PaE7ohMUIQIwAxAhAjADEuA0t+NXb0Oq5cgXvv1E1HR3tMwVz1uQnZQWDQuRxNVq71AdsDDKcAUJpZniRH5/IWeBv3+bDfTmdsavhAa7jAEL/tjW83XhAuhjtjPmDaHiX2L9OHl18MRLOpwZ9wuul5dg297mDq3Mzo2H5yugfasX8fuhszxr+6Csmx34Z09FiBCBGAGIEIEYAYgQgRgBiBCBGAGIEIEYAYgQgRgBiBCBGAGL/AAAA//9QJA6QAAAABklEQVQDAC2UeCdczEo0AAAAAElFTkSuQmCC" }
Build.IconPng["palette"] = { w = 32, h = 32, file = "palette_44cfd7eb.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAEdklEQVR4nOydAZLqIAyGU8d7LZ7MejLjyXyiqQ8rbYECSZBvZldda5fykwQC1CMI5n6/G3pqH/9mbxvPR5Aeb+7fhmFAEMoAgqAKP9NLA3lBIGEegowgBHYBnEo3UJeL/cUtBosAjJW+BJsYVQUQWPE+LjWFqCKAkoqfU0WIogIorXgXfPzcSgpRTIBH5V9Bb8XPKWYN2QWgVn+FNskuxAEy8qj8EdqtfMuZrjEbWSygAV8fix1dnyADuwVo3OVscdqb5tjlghgrH+F18U/sc6DBVGWue11SsgXQPz5DfRZbHWOZkoNzkgCSL5TRKpNEiBZAQytjHINEx4SoGDBLF9cGI47liAeWqzOHEUSUBTxOfgcmKNgGw1lWiLCEYAsgs+6EEewlggQgv2+AkRjTjnUDBTCh3dNNARiD7pyYMhjg5xzSEDb9KrMvnbPpWwU1mCdbsWvVAnInnjKwOvJk7qV52Yqdw8oHRxB2MQ62m/lebqIgGbhouWsW8AfpIJTN1djKttZwJxeZe+CFkLf8iw3ZawE7W7/EXE0MpcrvPe+SAKmBV3KuJoSS5ffOIRw8/2CENIJyNdQKEORRuvzG1y31xYBUE8OIY7lyNWtgxLGp5f+q2w8XtMfHKcvVfFGx/B+xIOukfCeIjwZ+WHszBmW5mi8qlt+4Lw7OSUfYh7ZczZxq5XcFdC1gz8DLYkJahuCxQM3yvz8/OCfOFRQXu3PCxwATVco/Bf0DnXiEfJzt+dzWZJ9TUkrDpE6V8k/nH+jFCPJTBK3xHBkf6cVe/99JZLIAUYOiX8HGgaPEPvmvYOveuiADHTaO0OHEdAF4+bMC9B4QIz0bykwPwswMfQzAS3dBzOwVAEHGXi217OmGfq1zmVYMkFfryb0AUi3gMqwskqV8epZ9tI2DVgCEOLSv/5HELcUCMOLYHg9WsA05WoAhYhdgzLE/yLNxWgFu0KnO5MajY4D29T9CeLvmlBigff0PNx+dmNQpyZO2vVoCQPB03w/OmzFcte3VYgTh1WC9jXbPSPhMhqNpr1YNkB5t52bztsmTCzLwWzddQvh/s1YERkosTZQMwkYapTZuLwihbS5LfpgTV4CW0wZB+SsO5luUmnRDsduPajIfiCG0h2jLnluAgcZ6Q5Jbv+XDAhrM4SMIx5cLaikYi8/0fgnQZ7LqspQNbcUKxC+79ArQraAea/MBLVhB0NZTThYFaMgKRKfFV2fEhkz3yO8sEzIlqV0E0W5oUwByRdrjgVg3FDxMv+v/ViRxqWhLzKqIbgUFiL1LlAHFyTqJibmodUFkwmqDssRgnLo2VKs7MiCMpP0BNL2nUQRxuaHkLUqKRRDFz32Rm7RAvHuXpI0JdFEInWiybVOlvJF0l4QgjKz7hBXEBXFTlNk3alsRyCX1AB1A6a80H+HV9TMgAPUj4VjIGqTEBpEWWbVFaPy209KwmKSzu6aKGJJXx7EXrHCcQBC2H2COqJbhWEYOQcS6HRfRC1cpzWGcP03JNOM5HOkxaG+WFP4BAAD//z9/kKQAAAAGSURBVAMAGgQaSTHid6YAAAAASUVORK5CYII=" }
Build.IconPng["otter"] = { w = 32, h = 32, file = "otter_95ad580e.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAFS0lEQVR4nOydDXKjMAyFH8zeq8rJCCeLejI2TkzrEMDyryjxN9NN0iZg9GRZlk22R0OVHg1VmgDKNAGUaQIo0wRQpgmgTBNAmSaAMk0AZZoAyjQBlGkCKNMEUOYfEpmmiexTQjjcdR3jg+kQwd3o1/vDgLyMdzGu+DDEAlhPN0YnlOWjhBAJUMjjfXyEEF4BlIw/c3oRdgVQNv5MVRGcUPttf1U0Ueh2GnKFvvFnjBEuKIznmkfzT25n6CIasgXj12t8fCF8ML+UTlnv132DvF1ZeuaWABNkPLwyxTAhYt/PE5U2l2iLQ5IQ/UYjfJiQYEiOj6bx1rCj773WQ4thDeltx4JhenJFBA8BzMBjLs56vs8DxhLxWHjxZC/2FnvBknZIHWLBENOmLrDbFc9IAuNwjXHhivCwJG5XF3LBpWPwTMAYVCU7MkQIIXJWE4IIMkK7ZApSoxIqETE+iEKSEYAh4+V9ThU0mYRj1XSKIiL00gPOMc0O2CZE3OyASEjAhsCXY3UHLlFHikBbf+ztxfoOyM7zZSoYPVu23kEbx2LPxy9adaIIEW5bIvTCA0pnuA+ctNb9ua689WvxmoTnHLV7SYT4q44asyS5FOrFUHNIwdOY7s+wMpEaPa+PTkh7ac0Jg5ckjfJOlvgyE14JKWuNoPkz5vH+elw7VgiL7k2otNRpbRESgo0TvrRNKsDX8sSS9201Ak58j43jnhW6wTpJ8Ykjnr0gSAQ413/kXRF7YpqLkEwgo8oDgTDCILfH9sIDEWRIYqJ0QCfkYZgyzlmWRIa6nx4j7gESTxKktKKQUMFrc8MIg+YnPwIIlBR50k5Ky0LjE/KvxBEisSk15XaK2ZbLHuALIbe9hsz5P9YN+LgI3+fxPtFTwbmW+WfYmfkHzZMsDxt1KyeWVCLZOSnj1+AEGbz4PCFumVJEaBXXU/l8q8BOkevnpl1raagkrSL8GismXBDSPh9C0OQu1pgxmN60NggzzgEjrl5UxfgzyZtzD8RPWEiYUV9Rl+EUAtRaqStB6Zkwozw5C3iSUkpWSgnAeMbfi7PDgFEArTWBXOQKQWwfTWr5Vol0jWTj7OxphM+GUgSIqjRufSZ2EiaYt2xuEVmZdRMq8yaArdFDQNZ4ac/LyGuEccf4IfuPSsEpYwAhPzkH1NUe6mwqIByALQEYAnKXea23MgpxpFqT5Ts1C8o+a7R1FkYaW5XXqrNcCakCUInFjgwivFUnBevVKmwJEFJeLdKlE0Xgld9Vn2RJSBoDZqaE/fF7WBGCB+aNzIdwMB5b4bf+KFwXWBI1N5AwJdxJU2DwvSy248TY6rGusCdAap4c6rnivTzWoCQ9TqEav7m+lBn96OsBBJ2ULXsvqrnIImXupf3OGxg6DCUyq6PiS0MZOhxpslSCn/DsE0Bts+yZe4EbYnvPGxnnWSM+Ci9OLZkJ/7Ut44dmmWB4BdDqBYpJQEnenFlaC6rdCy44IWvptUiAir2AUeHmayVWnTh0y17JVSRGWQh6bE4uQwUgnD9Hz83u3fzBG5qaCGEsC4NLghdkBDdhNH7xJhNRK2Jd3PfqfBqjJJlI2lN5xCrjQRBncklrwq0nvMEITKOz7CpuA/OD3Wxniyybc7vnd8cZMRmfydhFfnFU1t3RsYvofxhG4re2FLux4eQDNCPTN7YUv7PkhEJkrVVVu7XH2Tf018Rg+zh2BYqE1QRw+QNiMDZuNsmNigBrTGn/FUoKPD/RKIMfRoBPpfRdkg0PTQBlmgDKNAGUaQIo0wRQpgmgTBNAmSaAMk0AZZoAyjQBlGkCKPMfAAD//7aeGawAAAAGSURBVAMAk3iRDsyXipAAAAAASUVORK5CYII=" }
Build.IconPng["bell"] = { w = 32, h = 32, file = "bell_4229a47b.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAADQElEQVR4nOyda27jMAyEmaD3WvVkTU623pNl7VYGgsIPPUYiac0HpPmRFmg04pCiZPsuDnm9XmF+/Y2vhcfyEofcxBnLoM9vYefj5+12e4gjXAkQZ/nXya9Nswif4oS7OCFx8BcWewriBDcCZJIilAk+xA9uBjUHFxFQYClubMhsEo4DuMz6IHU8lx9WqyNTAgAHfQ9zZaoJAToM/G/MCKEuwMnCqjXqQqgl4bWdIHqDv/C1tjJECZUIyFhU9UQlGroLYGDWH9FdhK4CGB/8la69pG4COBn8lW4idEnC0fOD+GEtEJrTXACjCTeF0KM6ampBjgf/nc/ZjiZpRGsBXuKfpvmgmQV53aPdoKkVNYmAi1jPb5pY0VV3xFrQZEK1ioAreP8W8CiAR8CFvH8LeBTAI+DCs38FGgXQTfmLz/4mMAnnA7UhqAUNYD/fzBYEGzdYBHg6jVYL8rsiLSjIOAQB4elknCX+CAikALB/aiRYBSmDjIAgJBtYOTVKCbqCKkVpQcpQAGUogDIUQBkKoAwFKATVD4KsA0ZqxKFhBCiDWgkHIUUwAsoJAoACKIOyoBFb0ZDvDGkojdaIW0E05KotaOSjKIjymzmgjuojKogcwK3ICqo9bFT/X6nNA1UWxKOI9XmgNgfQfirzQLEADi89bUXVzaFYBWEojoLiBDJ68t2g6LqBoghg8t2kKAqKIoCzf5fsKMiOAM7+Q7KjIEuAi17/iyT7ou4sC6L1JJNsRckRQOvJItklkgSg9WSTbEWnFhRXeV1uXnRBTq0oRQD6fjmnt7o5tCD6fjWntz7bFYC+D+OwWcdmXB92J/JHyR8RHLtJmMkXy97W5ZEFTUJQTHsf8Er5Pvzb++DIgoJwAQbh6OTE/eCPJonPXyFVHI5hykr4IayISjm9HX5yOzoKsRxDCUKOmOL7M6Ul7e5hnleDK2FlKIAyFEAZCqAMBVCGAihDAZShAMqYEyA+Y7IVDzGGyZVwq80g5D2fUVi1oBZdWJOdXasREAS8F2Fx9i+YjIDYRUQ+u6vbwzlzMVsFAUVIagtrYboMrdyVm+TnbOZDDONmPyBzZ+5pfeBX3G3IvNXy77tzU3w3bTdb/AcAAP//TSjETwAAAAZJREFUAwCWzqjj6qXrfwAAAABJRU5ErkJggg==" }
Build.IconPng["chevron"] = { w = 32, h = 32, file = "chevron_53df649a.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACHElEQVR4nOzbUU7CUBRF0VcmZhmZOjJwZNiTVGMiSAvvvn2vOSshfMBHezYFo3hohjo0QzkAzAFgDgBzAJgDwBwA5gAwB4A5AMwBYA4AcwCYA8AcAOYAMAeAOQDMAWAOAHMAmAPAHADmADAHgDkAzAFgDgBzAJgDwBwAFhLgcrnMy+203uStFTLy+KcWQAe+3M1XHjpO03RuiWn85e61/T7+83Lsx9ZZ9ytgfbXMNx4+rSeY0npst148c8SVEPEW9HLn8ZQRfoz/l3vnthv1IZwqwsbxQ0QE+Nj4vBQRdo6/9dw2G/0hfA32wbz3lb8cZ/e9ot6C3nc8F7kSHnjb6f4TkIRcAfLICY66EjIdW1gAyRgh2zGFBpBMJ5zxBREeQDKceNa3xCEBhBwg8+fRsABCDJF5fBkaQEYOkn18GR5ARgxTYXxBAkjkQFXGFyyARAxVaXxBA0jPwaqNL3gA6TFcxfElRQB5ZsCq40uaAPLEbyhLji+pAkjwX6dSjS/pAkhQhHTjS8oA0jlCyvElbQDpFCHt+JI6gDwZIfX4kj6APBgh/fhSIoDsjFBifCkTQDZGKDO+lAogdyKUGl/KBfiyflH2+7uaEd9cHqFsgP/C/yEDcwCYA8AcAOYAMAeAOQDMAWAOAHMAmAPAHADmADAHgDkAzAFgDgBzAJgDwBwA5gAwB4A5AMwBYA4AcwCYA8AcAOYAMAeAOQDsEwAA//9ercuZAAAABklEQVQDAFfeI2Xk3qb5AAAAAElFTkSuQmCC" }
Build.IconPng["check"] = { w = 32, h = 32, file = "check_e2c7259d.png", b64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACVElEQVR4nOzcbU7CQBSF4SlxX8LKhJVZV1Z7TImE8NH2zsyZe+c8icEEfsh5LSG0ekhCdUhCpQBkCkCmAGQKQKYAZApApgBkCkCmAGQKQKYAZApApgBkCkCmAGQKQKYAZApApgBkCkCmAGQKQKYAZAqwwjRN5/nre/qH788pgyHJSxh7vjk+ufsyDMM5GSjAC2/GvzJF+Ejy0Mrx4TMZ6Ah4YMP4f+YjYPeOOgLubB3fSgFu7Bx/TAYKsDD85v8kAwVIpvH1NtTKMP44j39KRl0fAezxodsALYwPXQZoZXzoLkBL40NXAVobH7oJ0OL40EWAVseH8AFaHh9CB2h9fAgbwMP4kOWccMlzpjt/Hhfjg/mzoGXoryd3mz+s2srT+GAK8Gb8q2pPzNv4YH0JWnM+9LgMU5TH8cF6BEwbHl7siXodH2pemFXkSPA8PlgDjGmbrBG8jw/WAHvOh2aJEGF8yPE2tPoQUcaHLOeEaw4SaXzIdlK+xjDRxoesV0WUHCji+JD9spQSQ0UdH4pcF5RzsMjjQ7ELs3IMF318KHplnGXA5faYtnMzPhQNAJUv93Y1PhQPAJUiuBsfqgSAwhFcjg/VAkChCG7Hh6oBIHME1+ND9QCQKYL78YESAIwRQowPtACw94/ioowP1ACwMUKo8YEeAFZGCDc+NPHfUpZhLy8eEnJ8aCIALFfQ3UcY569T1PGhiZegnjVzBPRKAcgUgEwByBSATAHIFIBMAcgUgEwByBSATAHIFIBMAcgUgEwByBSATAHIFIBMAcgUgEwByH4BAAD//1WrPnMAAAAGSURBVAMABmhUGvZ4zwAAAAAASUVORK5CYII=" }

-- Build.LoadIcons(folder): writes every icon to <folder>/<name>_<hash>.png (getcustomasset caches by path for the session,
-- so a changed icon gets a new name) and fills Build.IconAsset[name]. Safe without file functions (icons stay "").
function Build.LoadIcons(folder)
	folder = folder or "otterhooklib/icons"
	local getasset = getcustomasset or getsynasset
	local b64 = (crypt and (crypt.base64decode or (crypt.base64 and crypt.base64.decode))) or base64decode or (base64 and base64.decode)
	if not (type(writefile) == "function" and getasset and b64) then return false end
	pcall(function()
		local acc = ""
		for seg in folder:gmatch("[^/]+") do acc = acc == "" and seg or acc .. "/" .. seg if makefolder and not (isfolder and isfolder(acc)) then makefolder(acc) end end
	end)
	for name, ic in Build.IconPng do
		pcall(function()
			local path = folder .. "/" .. ic.file
			if not (isfile and isfile(path)) then writefile(path, b64(ic.b64)) end
			Build.IconAsset[name] = getasset(path)
		end)
	end
	for _, p in pendingIcons do if p[1] and p[1].Parent ~= nil and p[1].Image == "" then p[1].Image = Build.IconAsset[p[2]] or "" end end
	table.clear(pendingIcons)
	return true
end
-- a separate ImageLabel of an icon (runtime use: section icons, nav icons, the otter logo)
function Build.Icon(name, parent, size, color)
	local img = N("ImageLabel", { Name = name, BorderSizePixel = 0, BackgroundTransparency = 1, Size = UDim2.fromOffset(size or 12, size or 12), ScaleType = Enum.ScaleType.Fit, Image = Build.IconAsset[name] or "", ImageColor3 = color or Color3.new(1, 1, 1) }, parent)
	IconRef(img, name)
	return img
end

function Build.Window(parent)
	local P = {}
	local root = N("Frame", { Name = "Window", BorderSizePixel = 0, Size = UDim2.new(0, 726, 0, 450), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0, 8) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "sidebar", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(0, 152, 1, 0), BackgroundTransparency = 1 }, root)
	P["sidebar"] = n1
	local n1_1 = N("Frame", { Name = "logo", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 18), Size = UDim2.new(0, 24, 0, 24), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, n1)
	P["logo"] = n1_1
	Th(n1_1, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n1_1)
	local n1_1_1 = N("ImageLabel", { Name = "logoIcon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 4, 0, 4), Size = UDim2.new(0, 16, 0, 16), BackgroundTransparency = 1, Image = Build.IconAsset["otter"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(12, 12, 12) }, n1_1)
	P["logoIcon"] = n1_1_1
	IconRef(n1_1_1, "otter")
	Th(n1_1_1, { ImageColor3 = "Background" })
	local n1_2 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 43, 0, 18), Size = UDim2.new(0, 100, 0, 14), BackgroundTransparency = 1, Text = "Otterhook", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n1)
	P["title"] = n1_2
	Th(n1_2, { TextColor3 = "Bright Text" })
	local n1_3 = N("TextLabel", { Name = "subtitle", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 43, 0, 32), Size = UDim2.new(0, 100, 0, 12), BackgroundTransparency = 1, Text = "Baseplate", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, n1)
	P["subtitle"] = n1_3
	Th(n1_3, { TextColor3 = "Dim Text" })
	local n1_4 = N("Frame", { Name = "nav", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 55), Size = UDim2.new(0, 132, 0, 236), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0 }, n1)
	P["nav"] = n1_4
	Th(n1_4, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, n1_4)
	local n1_4S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n1_4)
	Th(n1_4S, { Color = "Border" })
	P["navStroke"] = n1_4S
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder }, n1_4)
	N("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }, n1_4)
	local n1_5 = N("Frame", { Name = "footer", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(0, 152, 0, 52), BackgroundTransparency = 1 }, n1)
	P["footer"] = n1_5
	local n1_5_1 = N("Frame", { Name = "avatar", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 11, 0, 7), Size = UDim2.new(0, 22, 0, 22), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, n1_5)
	P["avatar"] = n1_5_1
	Th(n1_5_1, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n1_5_1)
	local n1_5_1S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n1_5_1)
	Th(n1_5_1S, { Color = "Border" })
	P["avatarStroke"] = n1_5_1S
	local n1_5_1_1 = N("TextLabel", { Name = "avatarText", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 0), Size = UDim2.new(1, -2, 1, 0), BackgroundTransparency = 1, Text = "U", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(218, 218, 218) }, n1_5_1)
	P["avatarText"] = n1_5_1_1
	Th(n1_5_1_1, { TextColor3 = "Text" })
	local n1_5_2 = N("TextLabel", { Name = "userName", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 43, 0, 7), Size = UDim2.new(0, 100, 0, 12), BackgroundTransparency = 1, Text = "Username", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n1_5)
	P["userName"] = n1_5_2
	Th(n1_5_2, { TextColor3 = "Bright Text" })
	local n1_5_3 = N("TextLabel", { Name = "userTier", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 43, 0, 20), Size = UDim2.new(0, 100, 0, 12), BackgroundTransparency = 1, Text = "Lifetime", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, n1_5)
	P["userTier"] = n1_5_3
	Th(n1_5_3, { TextColor3 = "Dim Text" })
	local n2 = N("Frame", { Name = "content", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 153, 0, 7), Size = UDim2.new(1, -158, 1, -12), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0 }, root)
	P["content"] = n2
	Th(n2, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, n2)
	local n2S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2)
	Th(n2S, { Color = "Border" })
	P["contentStroke"] = n2S
	local n2_1 = N("Frame", { Name = "header", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 48), BackgroundTransparency = 1 }, n2)
	P["header"] = n2_1
	local n2_1_1 = N("Frame", { Name = "tabs", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 9), Size = UDim2.new(0, 0, 0, 29), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.X }, n2_1)
	P["tabs"] = n2_1_1
	Th(n2_1_1, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n2_1_1)
	local n2_1_1S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2_1_1)
	Th(n2_1_1S, { Color = "Border" })
	P["tabsStroke"] = n2_1_1S
	N("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, n2_1_1)
	N("UIPadding", { PaddingLeft = UDim.new(0, 1), PaddingRight = UDim.new(0, 1), PaddingTop = UDim.new(0, 1), PaddingBottom = UDim.new(0, 1) }, n2_1_1)
	local n2_1_2 = N("Frame", { Name = "search", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 9), Size = UDim2.new(0, 151, 0, 29), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, n2_1)
	P["search"] = n2_1_2
	Th(n2_1_2, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n2_1_2)
	local n2_1_2S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2_1_2)
	Th(n2_1_2S, { Color = "Border" })
	P["searchStroke"] = n2_1_2S
	local n2_1_2_1 = N("TextLabel", { Name = "searchBox", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 8, 0, 1), Size = UDim2.new(1, -15, 0, 27), BackgroundTransparency = 1, Text = "Search for 107 functions...", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(74, 74, 74) }, n2_1_2)
	P["searchBox"] = n2_1_2_1
	Th(n2_1_2_1, { TextColor3 = "Faint Text" })
	local n2_1_3 = N("Frame", { Name = "gear", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -11, 0, 9), Size = UDim2.new(0, 28, 0, 29), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, n2_1)
	P["gear"] = n2_1_3
	Th(n2_1_3, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n2_1_3)
	local n2_1_3S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2_1_3)
	Th(n2_1_3S, { Color = "Border" })
	P["gearStroke"] = n2_1_3S
	local n2_1_3_1 = N("ImageLabel", { Name = "gearIcon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 8, 0, 8.5), Size = UDim2.new(0, 12, 0, 12), BackgroundTransparency = 1, Image = Build.IconAsset["gear"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(128, 128, 128) }, n2_1_3)
	P["gearIcon"] = n2_1_3_1
	IconRef(n2_1_3_1, "gear")
	Th(n2_1_3_1, { ImageColor3 = "Dim Text" })
	local n2_2 = N("Frame", { Name = "columns", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 11, 0, 49), Size = UDim2.new(1, -22, 1, -50), BackgroundTransparency = 1 }, n2)
	P["columns"] = n2_2
	local n2_2_1 = N("Frame", { Name = "left", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 268, 0, 388), BackgroundTransparency = 1 }, n2_2)
	P["left"] = n2_2_1
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, n2_2_1)
	local n2_2_2 = N("Frame", { Name = "right", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 278, 0, 0), Size = UDim2.new(0, 268, 0, 388), BackgroundTransparency = 1 }, n2_2)
	P["right"] = n2_2_2
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, n2_2_2)
	return P
end

function Build.NavItem(parent)
	local P = {}
	local root = N("Frame", { Name = "NavItem", BorderSizePixel = 0, Size = UDim2.new(0, 126, 0, 32), BackgroundColor3 = Color3.fromRGB(46, 46, 46), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Border Light" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, root)
	N("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(173, 173, 173)) }, root)
	local n1 = N("ImageLabel", { Name = "icon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 9, 0, 9.5), Size = UDim2.new(0, 13, 0, 13), BackgroundTransparency = 1, Image = Build.IconAsset["crosshair"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["icon"] = n1
	IconRef(n1, "crosshair")
	Th(n1, { ImageColor3 = "Bright Text" })
	local n2 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 32, 0, 0), Size = UDim2.new(1, -36, 0, 32), BackgroundTransparency = 1, Text = "Aim Assistance", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["label"] = n2
	Th(n2, { TextColor3 = "Bright Text" })
	return P
end

function Build.SubTab(parent)
	local P = {}
	local root = N("Frame", { Name = "SubTab", BorderSizePixel = 0, Size = UDim2.new(0, 0, 0, 25), BackgroundColor3 = Color3.fromRGB(46, 46, 46), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.X }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Border Light" })
	N("UICorner", { CornerRadius = UDim.new(0, 5) }, root)
	N("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(173, 173, 173)) }, root)
	N("UIPadding", { PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 0) }, root)
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 0, 0, 25), BackgroundTransparency = 1, Text = "General", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255), AutomaticSize = Enum.AutomaticSize.X }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Bright Text" })
	return P
end

function Build.Section(parent)
	local P = {}
	local root = N("Frame", { Name = "Section", BorderSizePixel = 0, Size = UDim2.new(0, 268, 0, 0), BackgroundColor3 = Color3.fromRGB(19, 19, 19), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Section" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "header", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 23), BackgroundTransparency = 1 }, root)
	P["header"] = n1
	local n1_1 = N("ImageLabel", { Name = "icon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 7.5), Size = UDim2.new(0, 12, 0, 12), BackgroundTransparency = 1, Image = Build.IconAsset["list"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, n1)
	P["icon"] = n1_1
	IconRef(n1_1, "list")
	Th(n1_1, { ImageColor3 = "Accent" })
	local n1_2 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 29, 0, 5), Size = UDim2.new(1, -66, 0, 18), BackgroundTransparency = 1, Text = "Section", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n1)
	P["title"] = n1_2
	Th(n1_2, { TextColor3 = "Bright Text" })
	local n2 = N("Frame", { Name = "content", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 24), Size = UDim2.new(1, -2, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["content"] = n2
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, n2)
	N("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 3) }, n2)
	return P
end

function Build.Toggle(parent)
	local P = {}
	local root = N("Frame", { Name = "Toggle", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 25.5), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 0), Size = UDim2.new(1, -69, 0, 25.5), BackgroundTransparency = 1, Text = "Toggle", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Bright Text" })
	local n2 = N("Frame", { Name = "swatch", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -51, 0, 6.25), Size = UDim2.new(0, 13, 0, 13), BackgroundColor3 = Color3.fromRGB(88, 112, 214), BackgroundTransparency = 0 }, root)
	P["swatch"] = n2
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n2)
	local n2S = N("UIStroke", { Color = Color3.fromRGB(46, 46, 46), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2)
	Th(n2S, { Color = "Border Light" })
	P["swatchStroke"] = n2S
	local n3 = N("ImageLabel", { Name = "options", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -32, 0, 7.25), Size = UDim2.new(0, 11, 0, 11), BackgroundTransparency = 1, Image = Build.IconAsset["sliders"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["options"] = n3
	IconRef(n3, "sliders")
	Th(n3, { ImageColor3 = "Accent" })
	local n4 = N("Frame", { Name = "track", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 6.25), Size = UDim2.new(0, 24, 0, 13), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, root)
	P["track"] = n4
	Th(n4, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n4)
	local n4_1 = N("Frame", { Name = "knob", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 13, 0, 2), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0 }, n4)
	P["knob"] = n4_1
	Th(n4_1, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n4_1)
	return P
end

function Build.Checkbox(parent)
	local P = {}
	local root = N("Frame", { Name = "Checkbox", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 25.5), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 0), Size = UDim2.new(1, -20, 0, 25.5), BackgroundTransparency = 1, Text = "Checkbox", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Bright Text" })
	local n2 = N("Frame", { Name = "box", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 5.75), Size = UDim2.new(0, 14, 0, 14), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, root)
	P["box"] = n2
	Th(n2, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0, 4) }, n2)
	local n2_1 = N("ImageLabel", { Name = "check", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 2, 0, 2), Size = UDim2.new(0, 10, 0, 10), BackgroundTransparency = 1, Image = Build.IconAsset["check"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(12, 12, 12) }, n2)
	P["check"] = n2_1
	IconRef(n2_1, "check")
	Th(n2_1, { ImageColor3 = "Background" })
	return P
end

function Build.Slider(parent)
	local P = {}
	local root = N("Frame", { Name = "Slider", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 38), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 4), Size = UDim2.new(1, -66, 0, 18), BackgroundTransparency = 1, Text = "Slider", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Dim Text" })
	local n2 = N("TextLabel", { Name = "value", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 4), Size = UDim2.new(0, 60, 0, 18), BackgroundTransparency = 1, Text = "75%", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["value"] = n2
	Th(n2, { TextColor3 = "Dim Text" })
	local n3 = N("Frame", { Name = "track", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 24), Size = UDim2.new(1, -2, 0, 8), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, root)
	P["track"] = n3
	Th(n3, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n3)
	local n3_1 = N("Frame", { Name = "fill", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 185, 0, 8), BackgroundColor3 = Color3.fromRGB(120, 120, 120), BackgroundTransparency = 0 }, n3)
	P["fill"] = n3_1
	Th(n3_1, { BackgroundColor3 = "Accent Dim" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n3_1)
	local n3_2 = N("Frame", { Name = "knob", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 176, 0, -0.5), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0 }, n3)
	P["knob"] = n3_2
	Th(n3_2, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n3_2)
	local n3_2S = N("UIStroke", { Color = Color3.fromRGB(235, 235, 235), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n3_2)
	Th(n3_2S, { Color = "Accent" })
	P["knobStroke"] = n3_2S
	return P
end

function Build.Dropdown(parent)
	local P = {}
	local root = N("Frame", { Name = "Dropdown", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 52), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 4), Size = UDim2.new(1, -2, 0, 18), BackgroundTransparency = 1, Text = "Dropdown", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Dim Text" })
	local n2 = N("Frame", { Name = "box", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 23), Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, root)
	P["box"] = n2
	Th(n2, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n2)
	local n2S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2)
	Th(n2S, { Color = "Border" })
	P["boxStroke"] = n2S
	local n2_1 = N("TextLabel", { Name = "value", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 1), Size = UDim2.new(1, -37, 0, 24), BackgroundTransparency = 1, Text = "Any", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(218, 218, 218) }, n2)
	P["value"] = n2_1
	Th(n2_1, { TextColor3 = "Text" })
	local n2_2 = N("ImageLabel", { Name = "chevron", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6.5), Size = UDim2.new(0, 13, 0, 13), BackgroundTransparency = 1, Image = Build.IconAsset["chevron"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(128, 128, 128) }, n2)
	P["chevron"] = n2_2
	IconRef(n2_2, "chevron")
	Th(n2_2, { ImageColor3 = "Dim Text" })
	return P
end

function Build.DropdownList(parent)
	local P = {}
	local root = N("Frame", { Name = "DropdownList", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 0), BackgroundColor3 = Color3.fromRGB(19, 19, 19), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Section" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "list", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["list"] = n1
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, n1)
	N("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }, n1)
	return P
end

function Build.DropdownOption(parent)
	local P = {}
	local root = N("Frame", { Name = "DropdownOption", BorderSizePixel = 0, Size = UDim2.new(0, 240, 0, 22), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 5) }, root)
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(1, -31, 0, 22), BackgroundTransparency = 1, Text = "Option", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Accent" })
	local n2 = N("ImageLabel", { Name = "check", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 6), Size = UDim2.new(0, 10, 0, 10), BackgroundTransparency = 1, Image = Build.IconAsset["check"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["check"] = n2
	IconRef(n2, "check")
	Th(n2, { ImageColor3 = "Accent" })
	return P
end

function Build.Textbox(parent)
	local P = {}
	local root = N("Frame", { Name = "Textbox", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 52), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 4), Size = UDim2.new(1, -2, 0, 18), BackgroundTransparency = 1, Text = "Textbox", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Dim Text" })
	local n2 = N("Frame", { Name = "box", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 23), Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, root)
	P["box"] = n2
	Th(n2, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n2)
	local n2S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2)
	Th(n2S, { Color = "Border" })
	P["boxStroke"] = n2S
	local n2_1 = N("TextLabel", { Name = "input", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 1), Size = UDim2.new(1, -20, 0, 24), BackgroundTransparency = 1, Text = "Type here...", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(74, 74, 74) }, n2)
	P["input"] = n2_1
	Th(n2_1, { TextColor3 = "Faint Text" })
	return P
end

function Build.Button(parent)
	local P = {}
	local root = N("Frame", { Name = "Button", BorderSizePixel = 0, Size = UDim2.new(0, 77, 0, 30), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 0), Size = UDim2.new(1, -2, 1, 0), BackgroundTransparency = 1, Text = "Button", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(218, 218, 218) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Text" })
	return P
end

function Build.ButtonRow(parent)
	local P = {}
	local root = N("Frame", { Name = "ButtonRow", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 41), BackgroundTransparency = 1 }, parent)
	P.root = root
	N("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, root)
	N("UIPadding", { PaddingLeft = UDim.new(0, 0), PaddingRight = UDim.new(0, 0), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 0) }, root)
	return P
end

function Build.KeybindRow(parent)
	local P = {}
	local root = N("Frame", { Name = "KeybindRow", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 25.5), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "label", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 0), Size = UDim2.new(1, -86, 0, 25.5), BackgroundTransparency = 1, Text = "Keybind", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["label"] = n1
	Th(n1, { TextColor3 = "Bright Text" })
	local n2 = N("TextLabel", { Name = "key", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 0), Size = UDim2.new(0, 80, 0, 25.5), BackgroundTransparency = 1, Text = "V", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["key"] = n2
	Th(n2, { TextColor3 = "Accent" })
	return P
end

function Build.Paragraph(parent)
	local P = {}
	local root = N("Frame", { Name = "Paragraph", BorderSizePixel = 0, Size = UDim2.new(0, 248, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "text", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 7), Size = UDim2.new(1, -1, 0, 13), BackgroundTransparency = 1, Text = "Paragraph text.", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, FontFace = Build.Font, TextWrapped = true, LineHeight = 1.15, TextColor3 = Color3.fromRGB(128, 128, 128), AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["text"] = n1
	Th(n1, { TextColor3 = "Dim Text" })
	return P
end

function Build.Popup(parent)
	local P = {}
	local root = N("Frame", { Name = "Popup", BorderSizePixel = 0, Size = UDim2.new(0, 193, 0, 0), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "header", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 26), BackgroundTransparency = 1 }, root)
	P["header"] = n1
	local n1_1 = N("ImageLabel", { Name = "icon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 8.5), Size = UDim2.new(0, 11, 0, 11), BackgroundTransparency = 1, Image = Build.IconAsset["sliders"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, n1)
	P["icon"] = n1_1
	IconRef(n1_1, "sliders")
	Th(n1_1, { ImageColor3 = "Accent" })
	local n1_2 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 28, 0, 3), Size = UDim2.new(1, -38, 0, 22), BackgroundTransparency = 1, Text = "Options", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n1)
	P["title"] = n1_2
	Th(n1_2, { TextColor3 = "Bright Text" })
	local n2 = N("Frame", { Name = "content", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 27), Size = UDim2.new(1, -2, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["content"] = n2
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, n2)
	N("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 6) }, n2)
	return P
end

function Build.ColorPicker(parent)
	local P = {}
	local root = N("Frame", { Name = "ColorPicker", BorderSizePixel = 0, Size = UDim2.new(0, 172, 0, 190), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("Frame", { Name = "sv", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 3), Size = UDim2.new(0, 136, 0, 137), BackgroundColor3 = Color3.fromRGB(255, 0, 0), BackgroundTransparency = 0 }, root)
	P["sv"] = n1
	N("UICorner", { CornerRadius = UDim.new(0, 4) }, n1)
	local n1W = N("Frame", { Name = "white", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1) }, n1)
	N("UICorner", { CornerRadius = UDim.new(0, 4) }, n1W)
	N("UIGradient", { Transparency = NumberSequence.new(0, 1) }, n1W)
	local n1B = N("Frame", { Name = "black", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0) }, n1)
	N("UICorner", { CornerRadius = UDim.new(0, 4) }, n1B)
	N("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, n1B)
	local n1_1 = N("Frame", { Name = "svCursor", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 73.88, 0, 60.75), Size = UDim2.new(0, 10, 0, 10), BackgroundTransparency = 1 }, n1)
	P["svCursor"] = n1_1
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n1_1)
	local n1_1S = N("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n1_1)
	Th(n1_1S, { Color = "Bright Text" })
	P["svCursorStroke"] = n1_1S
	local n2 = N("Frame", { Name = "hue", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 148, 0, 3), Size = UDim2.new(0, 7, 0, 137), BackgroundTransparency = 1 }, root)
	P["hue"] = n2
	N("UICorner", { CornerRadius = UDim.new(0, 3) }, n2)
	n2.BackgroundColor3 = Color3.new(1, 1, 1)
	do local k = {} for i = 0, 6 do k[#k + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1)) end N("UIGradient", { Rotation = 90, Color = ColorSequence.new(k) }, n2) end
	local n2_1 = N("Frame", { Name = "hueCursor", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, -1, 0, -1), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = Color3.fromRGB(255, 0, 0), BackgroundTransparency = 0 }, n2)
	P["hueCursor"] = n2_1
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n2_1)
	local n2_1S = N("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n2_1)
	Th(n2_1S, { Color = "Bright Text" })
	P["hueCursorStroke"] = n2_1S
	local n3 = N("Frame", { Name = "alpha", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 165, 0, 3), Size = UDim2.new(0, 7, 0, 137), BackgroundTransparency = 1 }, root)
	P["alpha"] = n3
	N("UICorner", { CornerRadius = UDim.new(0, 3) }, n3)
	P.alphaGradient = N("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0, 0.8) }, n3)
	local n3_1 = N("Frame", { Name = "alphaCursor", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, -1, 0, 98.63), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = Color3.fromRGB(25, 25, 25), BackgroundTransparency = 0 }, n3)
	P["alphaCursor"] = n3_1
	Th(n3_1, { BackgroundColor3 = "Element" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n3_1)
	local n3_1S = N("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n3_1)
	Th(n3_1S, { Color = "Bright Text" })
	P["alphaCursorStroke"] = n3_1S
	local n4 = N("TextLabel", { Name = "hexLabel", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 146), Size = UDim2.new(0, 60, 0, 20), BackgroundTransparency = 1, Text = "Hex", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["hexLabel"] = n4
	Th(n4, { TextColor3 = "Dim Text" })
	local n5 = N("TextLabel", { Name = "hex", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 146), Size = UDim2.new(0, 80, 0, 20), BackgroundTransparency = 1, Text = "#843B36", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["hex"] = n5
	Th(n5, { TextColor3 = "Bright Text" })
	local n6 = N("TextLabel", { Name = "rainbowLabel", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 167), Size = UDim2.new(0, 80, 0, 20), BackgroundTransparency = 1, Text = "Rainbow", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["rainbowLabel"] = n6
	Th(n6, { TextColor3 = "Dim Text" })
	local n7 = N("Frame", { Name = "rainbow", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -1, 0, 170.5), Size = UDim2.new(0, 24, 0, 13), BackgroundColor3 = Color3.fromRGB(36, 36, 36), BackgroundTransparency = 0 }, root)
	P["rainbow"] = n7
	Th(n7, { BackgroundColor3 = "Active" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n7)
	local n7_1 = N("Frame", { Name = "rainbowKnob", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 2, 0, 2), Size = UDim2.new(0, 9, 0, 9), BackgroundColor3 = Color3.fromRGB(74, 74, 74), BackgroundTransparency = 0 }, n7)
	P["rainbowKnob"] = n7_1
	Th(n7_1, { BackgroundColor3 = "Faint Text" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n7_1)
	return P
end

function Build.ModeMenu(parent)
	local P = {}
	local root = N("Frame", { Name = "ModeMenu", BorderSizePixel = 0, Size = UDim2.new(0, 76, 0, 0), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "list", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["list"] = n1
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, n1)
	N("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }, n1)
	return P
end

function Build.Watermark(parent)
	local P = {}
	local root = N("Frame", { Name = "Watermark", BorderSizePixel = 0, Size = UDim2.new(0, 0, 0, 28), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.X }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	N("UIPadding", { PaddingLeft = UDim.new(0, 0), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 0) }, root)
	local n1 = N("ImageLabel", { Name = "logo", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 6.5), Size = UDim2.new(0, 15, 0, 15), BackgroundTransparency = 1, Image = Build.IconAsset["otter"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["logo"] = n1
	IconRef(n1, "otter")
	Th(n1, { ImageColor3 = "Accent" })
	local n2 = N("TextLabel", { Name = "text", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 32, 0, 1), Size = UDim2.new(0, 0, 0, 26), BackgroundTransparency = 1, Text = "<font color=\"rgb(255,255,255)\">Otterhook</font>   <font color=\"rgb(74,74,74)\">/</font>   <font color=\"rgb(218,218,218)\">240 fps</font>   <font color=\"rgb(74,74,74)\">/</font>   <font color=\"rgb(218,218,218)\">28 ms</font>   <font color=\"rgb(74,74,74)\">/</font>   <font color=\"rgb(218,218,218)\">02:01</font>", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(218, 218, 218), AutomaticSize = Enum.AutomaticSize.X }, root)
	P["text"] = n2
	Th(n2, { TextColor3 = "Text" })
	return P
end

function Build.KeybindList(parent)
	local P = {}
	local root = N("Frame", { Name = "KeybindList", BorderSizePixel = 0, Size = UDim2.new(0, 165, 0, 0), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.Y }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "header", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 0, 26), BackgroundTransparency = 1 }, root)
	P["header"] = n1
	local n1_1 = N("ImageLabel", { Name = "icon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 7), Size = UDim2.new(0, 13, 0, 13), BackgroundTransparency = 1, Image = Build.IconAsset["keyboard"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, n1)
	P["icon"] = n1_1
	IconRef(n1_1, "keyboard")
	Th(n1_1, { ImageColor3 = "Accent" })
	local n1_2 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 28, 0, 4), Size = UDim2.new(1, -43, 0, 20), BackgroundTransparency = 1, Text = "Keybinds", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n1)
	P["title"] = n1_2
	Th(n1_2, { TextColor3 = "Bright Text" })
	local n2 = N("Frame", { Name = "list", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 27), Size = UDim2.new(1, -2, 0, 0), BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y }, root)
	P["list"] = n2
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, n2)
	N("UIPadding", { PaddingLeft = UDim.new(0, 0), PaddingRight = UDim.new(0, 0), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 6) }, n2)
	return P
end

function Build.KeybindListRow(parent)
	local P = {}
	local root = N("Frame", { Name = "KeybindListRow", BorderSizePixel = 0, Size = UDim2.new(0, 163, 0, 21), BackgroundTransparency = 1 }, parent)
	P.root = root
	local n1 = N("TextLabel", { Name = "name", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 0), Size = UDim2.new(1, -93, 0, 21), BackgroundTransparency = 1, Text = "Toggle", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["name"] = n1
	Th(n1, { TextColor3 = "Bright Text" })
	local n2 = N("TextLabel", { Name = "key", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 0), Size = UDim2.new(0, 70, 0, 21), BackgroundTransparency = 1, Text = "MB2", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["key"] = n2
	Th(n2, { TextColor3 = "Accent" })
	return P
end

function Build.MusicPanel(parent)
	local P = {}
	local root = N("Frame", { Name = "MusicPanel", BorderSizePixel = 0, Size = UDim2.new(0, 247, 0, 285), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 8) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("Frame", { Name = "art", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 44, 0, 44), BackgroundTransparency = 1 }, root)
	P["art"] = n1
	N("UICorner", { CornerRadius = UDim.new(0, 4) }, n1)
	local n1_1 = N("ImageLabel", { Name = "otter", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 9, 0, 9), Size = UDim2.new(0, 26, 0, 26), BackgroundTransparency = 1, Image = Build.IconAsset["otter"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(150, 150, 150) }, n1)
	IconRef(n1_1, "otter")
	local n2 = N("Frame", { Name = "titleClip", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 64, 0, 7), Size = UDim2.new(0, 93, 0, 18), BackgroundTransparency = 1, ClipsDescendants = true }, root)
	P["titleClip"] = n2
	local n2_1 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 160.61, 0, 18), BackgroundTransparency = 1, Text = "Night Drive (Otter Tides Remix)", TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontBold, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, n2)
	P["title"] = n2_1
	Th(n2_1, { TextColor3 = "Bright Text" })
	local n3 = N("TextLabel", { Name = "artist", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 64, 0, 25), Size = UDim2.new(0, 90, 0, 14), BackgroundTransparency = 1, Text = "Otterhook", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["artist"] = n3
	Th(n3, { TextColor3 = "Dim Text" })
	local n4 = N("ImageLabel", { Name = "prev", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 161, 0, 20.5), Size = UDim2.new(0, 9, 0, 9), BackgroundTransparency = 1, Image = Build.IconAsset["prev"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(218, 218, 218) }, root)
	P["prev"] = n4
	IconRef(n4, "prev")
	Th(n4, { ImageColor3 = "Text" })
	local n5 = N("Frame", { Name = "play", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 187, 0, 12), Size = UDim2.new(0, 24, 0, 24), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, root)
	P["play"] = n5
	Th(n5, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n5)
	local n5_1 = N("ImageLabel", { Name = "playIcon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 7.5, 0, 7.5), Size = UDim2.new(0, 9, 0, 9), BackgroundTransparency = 1, Image = Build.IconAsset["pause"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(12, 12, 12) }, n5)
	P["playIcon"] = n5_1
	IconRef(n5_1, "pause")
	Th(n5_1, { ImageColor3 = "Background" })
	local n6 = N("ImageLabel", { Name = "next", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 228, 0, 20.5), Size = UDim2.new(0, 9, 0, 9), BackgroundTransparency = 1, Image = Build.IconAsset["next"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(218, 218, 218) }, root)
	P["next"] = n6
	IconRef(n6, "next")
	Th(n6, { ImageColor3 = "Text" })
	local n7 = N("TextLabel", { Name = "timeNow", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 64, 0, 42), Size = UDim2.new(0, 26, 0, 14), BackgroundTransparency = 1, Text = "0:06", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["timeNow"] = n7
	Th(n7, { TextColor3 = "Dim Text" })
	local n8 = N("Frame", { Name = "bar", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 91, 0, 47.5), Size = UDim2.new(0, 117, 0, 3), BackgroundColor3 = Color3.fromRGB(36, 36, 36), BackgroundTransparency = 0 }, root)
	P["bar"] = n8
	Th(n8, { BackgroundColor3 = "Active" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n8)
	local n8_1 = N("Frame", { Name = "barFill", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(0, 3.5, 0, 3), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, n8)
	P["barFill"] = n8_1
	Th(n8_1, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n8_1)
	local n8_2 = N("Frame", { Name = "barDot", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0.5, 0, -1.5), Size = UDim2.new(0, 6, 0, 6), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, n8)
	P["barDot"] = n8_2
	Th(n8_2, { BackgroundColor3 = "Accent" })
	N("UICorner", { CornerRadius = UDim.new(0.5, 0) }, n8_2)
	local n9 = N("TextLabel", { Name = "timeEnd", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 197, 0, 42), Size = UDim2.new(0, 40, 0, 14), BackgroundTransparency = 1, Text = "2:58", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["timeEnd"] = n9
	Th(n9, { TextColor3 = "Dim Text" })
	local n10 = N("Frame", { Name = "lyrics", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 64), Size = UDim2.new(0, 227, 0, 138), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0, ClipsDescendants = true }, root)
	P["lyrics"] = n10
	Th(n10, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n10)
	local n10S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n10)
	Th(n10S, { Color = "Border" })
	P["lyricsStroke"] = n10S
	local n10_1 = N("Frame", { Name = "lyricsList", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 7), Size = UDim2.new(1, -2, 0, 132), BackgroundTransparency = 1 }, n10)
	P["lyricsList"] = n10_1
	N("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, n10_1)
	local n11 = N("Frame", { Name = "viz", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 10, 0, 210), Size = UDim2.new(0, 227, 0, 64), BackgroundColor3 = Color3.fromRGB(12, 12, 12), BackgroundTransparency = 0, ClipsDescendants = true }, root)
	P["viz"] = n11
	Th(n11, { BackgroundColor3 = "Background" })
	N("UICorner", { CornerRadius = UDim.new(0, 6) }, n11)
	local n11S = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, n11)
	Th(n11S, { Color = "Border" })
	P["vizStroke"] = n11S
	return P
end

function Build.Notification(parent)
	local P = {}
	local root = N("Frame", { Name = "Notification", BorderSizePixel = 0, Size = UDim2.new(0, 240, 0, 50), BackgroundColor3 = Color3.fromRGB(16, 16, 16), BackgroundTransparency = 0 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Panel" })
	N("UICorner", { CornerRadius = UDim.new(0, 7) }, root)
	local rootS = N("UIStroke", { Color = Color3.fromRGB(32, 32, 32), Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, root)
	Th(rootS, { Color = "Border" })
	P["rootStroke"] = rootS
	local n1 = N("ImageLabel", { Name = "icon", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 12, 0, 12), Size = UDim2.new(0, 12, 0, 12), BackgroundTransparency = 1, Image = Build.IconAsset["bell"] or "", ScaleType = Enum.ScaleType.Fit, ImageColor3 = Color3.fromRGB(235, 235, 235) }, root)
	P["icon"] = n1
	IconRef(n1, "bell")
	Th(n1, { ImageColor3 = "Accent" })
	local n2 = N("TextLabel", { Name = "title", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 31, 0, 9), Size = UDim2.new(1, -40, 0, 18), BackgroundTransparency = 1, Text = "Otterhook", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.FontSemi, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(255, 255, 255) }, root)
	P["title"] = n2
	Th(n2, { TextColor3 = "Bright Text" })
	local n3 = N("TextLabel", { Name = "text", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 12, 0, 27), Size = UDim2.new(1, -24, 0, 14), BackgroundTransparency = 1, Text = "Config saved.", TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, FontFace = Build.Font, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = Color3.fromRGB(128, 128, 128) }, root)
	P["text"] = n3
	Th(n3, { TextColor3 = "Dim Text" })
	local n4 = N("Frame", { Name = "bar", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 1, 0, 47), Size = UDim2.new(0, 142.8, 0, 2), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0 }, root)
	P["bar"] = n4
	Th(n4, { BackgroundColor3 = "Accent" })
	return P
end

function Build.SnapLine(parent)
	local P = {}
	local root = N("Frame", { Name = "SnapLine", BorderSizePixel = 0, Size = UDim2.new(0, 1, 0, 60), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BackgroundTransparency = 0.4 }, parent)
	P.root = root
	Th(root, { BackgroundColor3 = "Accent" })
	return P
end

Build.Parts = {
	Window = { "root", "sidebar", "logo", "logoIcon", "title", "subtitle", "nav", "footer", "avatar", "avatarText", "userName", "userTier", "content", "header", "tabs", "search", "searchBox", "gear", "gearIcon", "columns", "left", "right" },
	NavItem = { "root", "icon", "label" },
	SubTab = { "root", "label" },
	Section = { "root", "header", "icon", "title", "content" },
	Toggle = { "root", "label", "swatch", "options", "track", "knob" },
	Checkbox = { "root", "label", "box", "check" },
	Slider = { "root", "label", "value", "track", "fill", "knob" },
	Dropdown = { "root", "label", "box", "value", "chevron" },
	DropdownList = { "root", "list" },
	DropdownOption = { "root", "label", "check" },
	Textbox = { "root", "label", "box", "input" },
	Button = { "root", "label" },
	ButtonRow = { "root" },
	KeybindRow = { "root", "label", "key" },
	Paragraph = { "root", "text" },
	Popup = { "root", "header", "icon", "title", "content" },
	ColorPicker = { "root", "sv", "svCursor", "hue", "hueCursor", "alpha", "alphaCursor", "hexLabel", "hex", "rainbowLabel", "rainbow", "rainbowKnob" },
	ModeMenu = { "root", "list" },
	Watermark = { "root", "logo", "text" },
	KeybindList = { "root", "header", "icon", "title", "list" },
	KeybindListRow = { "root", "name", "key" },
	MusicPanel = { "root", "art", "titleClip", "title", "artist", "prev", "play", "playIcon", "next", "timeNow", "bar", "barFill", "barDot", "timeEnd", "lyrics", "lyricsList", "viz" },
	Notification = { "root", "icon", "title", "text", "bar" },
	SnapLine = { "root" },
}
return Build

end)()

-- ===== runtime/elements.lua =====
-- otterhook lib runtime: section elements (Toggle / Checkbox / Slider / Dropdown / Colorpicker / Keybind / Textbox / Button(s) /
-- Label / Paragraph / Listbox). Uses L.* from core.lua and Build.* from generated/ui_build.lua. Shared helpers live on L.el (E) so
-- popups.lua / music.lua can use them; the popup look (options popup, colour picker, mode menu, dropdown list) is in popups.lua.
-- Every user callback runs in task.spawn (game code must never run on the UI thread).
do
	local UIS = game:GetService("UserInputService")
	local TweenService = game:GetService("TweenService")
	local GuiService = game:GetService("GuiService")

	local E = L.el or {}
	L.el = E

	-- ================================================================ adapters to core.lua (L.*) ==========================
	local DEFAULT_THEME = {
		Background = Color3.fromRGB(12, 12, 12), Panel = Color3.fromRGB(16, 16, 16), Section = Color3.fromRGB(19, 19, 19),
		Element = Color3.fromRGB(25, 25, 25), ["Element Hover"] = Color3.fromRGB(31, 31, 31), Active = Color3.fromRGB(36, 36, 36),
		Border = Color3.fromRGB(32, 32, 32), ["Border Light"] = Color3.fromRGB(46, 46, 46), Text = Color3.fromRGB(218, 218, 218),
		["Bright Text"] = Color3.fromRGB(255, 255, 255), ["Dim Text"] = Color3.fromRGB(128, 128, 128), ["Faint Text"] = Color3.fromRGB(74, 74, 74),
		Accent = Color3.fromRGB(235, 235, 235), ["Accent Dim"] = Color3.fromRGB(120, 120, 120), Risky = Color3.fromRGB(235, 80, 80),
	}
	function E.color(key)
		if typeof(key) == "Color3" then return key end
		local th = Library.Theme
		return (type(th) == "table" and th[key]) or DEFAULT_THEME[key] or Color3.new(1, 1, 1)
	end
	function E.tween(inst, props, t, style, dir)
		if L.tween then return L.tween(inst, props, t, style, dir) end
		local tw = TweenService:Create(inst, TweenInfo.new(t or 0.15, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
		tw:Play()
		return tw
	end
	function E.conn(signal, fn)
		if L.conn then return L.conn(signal, fn) end
		return signal:Connect(fn)
	end
	-- bind a colour property to a theme key; t > 0 cross-fades from the current colour
	function E.paint(inst, prop, key, t)
		local before = inst[prop]
		if L.theme then L.theme(inst, prop, key) end
		local target = E.color(key)
		if t and t > 0 then
			inst[prop] = before
			E.tween(inst, { [prop] = target }, t)
		else
			inst[prop] = target
		end
	end
	local fontCache = {}
	function E.font(weight)
		weight = weight or "Medium"
		if L.font then
			local ok, f = pcall(L.font, weight)
			if ok and f then return f end
		end
		if not fontCache[weight] then
			fontCache[weight] = Font.new("rbxassetid://12187365364", Enum.FontWeight[weight] or Enum.FontWeight.Medium)
		end
		return fontCache[weight]
	end
	function E.new(class, props, parent)
		if L.new then return L.new(class, props, parent) end
		local i = Instance.new(class)
		for k, v in props or {} do i[k] = v end
		if parent then i.Parent = parent end
		return i
	end
	function E.flag(flag, value, apply)
		L.flag(flag, value, apply)
		Library.Flags[flag] = value
	end
	-- every value change goes through here (flag watchers run)
	function E.setFlag(flag, value)
		if L.setFlag then L.setFlag(flag, value) else Library.Flags[flag] = value end
	end
	local flagN = 0
	function E.nextFlag()
		if Library.NextFlag then return Library:NextFlag() end
		flagN += 1
		return "Flag_" .. flagN
	end
	function E.search(el, name, section)
		if not L.registerSearch then return end
		pcall(L.registerSearch, el, name, section and section.Page)
	end
	function E.onUnload(fn)
		if type(Library.OnUnload) == "table" then table.insert(Library.OnUnload, fn) end
	end
	-- icon asset by name (generated builder icon table)
	function E.icon(name) return (L.icon and L.icon(name)) or "" end
	-- persistent popups are built into core's parking frame (parented, so theme bindings stay alive)
	function E.layer() return L.store or L.overlay or L.gui end

	-- ================================================================ small helpers =======================================
	function E.field(d, ...)
		if type(d) ~= "table" then return nil end
		for _, k in { ... } do
			local v = d[k]
			if v ~= nil then return v end
		end
		return nil
	end
	local field = E.field
	function E.part(p, name)
		if not p then return nil end
		return p[name] or p[name:sub(1, 1):upper() .. name:sub(2)]
	end
	local part = E.part
	function E.call(fn, ...)
		if type(fn) ~= "function" then return end
		task.spawn(function(...)
			local ok, err = pcall(fn, ...)
			if not ok then
				warn("[otterhook] callback error: " .. tostring(err))
				if Library.Notification then pcall(Library.Notification, Library, "Callback error: " .. tostring(err), 4) end
			end
		end, ...)
	end
	-- highest ZIndex inside a frame (so overlays sit above everything in it, whatever ZIndexBehavior is)
	function E.topZ(root)
		local z = root.ZIndex
		for _, d in root:GetDescendants() do
			if d:IsA("GuiObject") and d.ZIndex > z then z = d.ZIndex end
		end
		return z
	end
	-- the mouse in the coordinate space of `inst`'s ScreenGui (AbsolutePosition space)
	-- (AbsolutePosition and InputObject.Position both exclude the top bar inset, also in an IgnoreGuiInset gui)
	function E.mouse()
		if L.mouse then return L.mouse() end
		return UIS:GetMouseLocation() - GuiService:GetGuiInset()
	end
	function E.over(inst, pad)
		if not (inst and inst.Parent) then return false end
		pad = pad or 0
		local p = E.mouse(inst)
		local a, s = inst.AbsolutePosition, inst.AbsoluteSize
		return p.X >= a.X - pad and p.X <= a.X + s.X + pad and p.Y >= a.Y - pad and p.Y <= a.Y + s.Y + pad
	end
	-- a drag: onMove(mousePos) on every move until the button is released anywhere (also outside the frame)
	-- (core's shared move / release listener: L.beginDrag)
	function E.drag(ref, onMove, onEnd)
		local function move(i) onMove(Vector2.new(i.Position.X, i.Position.Y)) end
		L.beginDrag(move, function() if onEnd then onEnd() end end)
		onMove(E.mouse(ref))
	end
	function E.isClick(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
	-- transparent button covering a frame
	function E.hit(parent, z)
		return E.new("TextButton", {
			Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1), ZIndex = z or (E.topZ(parent) + 1),
		}, parent)
	end
	-- a generated text part as a real TextBox (the generator emits TextLabels)
	function E.toTextBox(lbl, colorKey)
		if lbl:IsA("TextBox") then return lbl end
		local tb = E.new("TextBox", {
			Name = lbl.Name, AnchorPoint = lbl.AnchorPoint, Position = lbl.Position, Size = lbl.Size, ZIndex = lbl.ZIndex,
			BackgroundTransparency = 1, BorderSizePixel = 0, FontFace = lbl.FontFace, TextSize = lbl.TextSize,
			TextXAlignment = lbl.TextXAlignment, TextYAlignment = lbl.TextYAlignment, TextTruncate = Enum.TextTruncate.AtEnd,
			ClearTextOnFocus = false, Text = "", LayoutOrder = lbl.LayoutOrder, ClipsDescendants = true,
		}, lbl.Parent)
		E.paint(tb, "TextColor3", colorKey or "Text")
		lbl:Destroy()
		return tb
	end
	-- show / hide a glyph part whatever class it is
	function E.glyph(inst, visible, t)
		local tr = visible and 0 or 1
		local prop = inst:IsA("ImageLabel") or inst:IsA("ImageButton")
		prop = prop and "ImageTransparency" or (inst:IsA("TextLabel") and "TextTransparency" or "BackgroundTransparency")
		if t and t > 0 then E.tween(inst, { [prop] = tr }, t) else inst[prop] = tr end
	end
	function E.glyphColor(inst, key, t)
		if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then E.paint(inst, "ImageColor3", key, t)
		elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then E.paint(inst, "TextColor3", key, t)
		else E.paint(inst, "BackgroundColor3", key, t) end
	end
	function E.stroke(inst) return inst and inst:FindFirstChildOfClass("UIStroke") end
	-- round swatch (the colour lives on an inner frame we own, so a theme binding on the part never repaints it)
	function E.swatch(parent, sizePx)
		local s = E.new("Frame", { Name = "Swatch", BackgroundTransparency = 1, Size = UDim2.fromOffset(sizePx or 12, sizePx or 12), AnchorPoint = Vector2.new(1, 0.5) }, parent)
		return s
	end
	function E.swatchFill(sw)
		local f = sw:FindFirstChild("SwatchFill")
		if f then return f end
		-- the generated toggle swatch is already a round frame with its stroke: it is the fill (its colour is not theme-bound)
		if sw:FindFirstChildOfClass("UICorner") then
			if L.unbind then L.unbind(sw, "BackgroundColor3") end
			sw.BackgroundTransparency = 0
			return sw
		end
		sw.BackgroundTransparency = 1
		f = E.new("Frame", { Name = "SwatchFill", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = sw.ZIndex + 1, BackgroundColor3 = Color3.new(1, 1, 1) }, sw)
		E.new("UICorner", { CornerRadius = UDim.new(1, 0) }, f)
		local st = E.new("UIStroke", { Thickness = 1, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
		E.paint(st, "Color", "Border Light")
		return f
	end

	-- key strings: "Enum.KeyCode.V" / "Enum.UserInputType.MouseButton2" / "None" (the old lib's format, kept for configs)
	local KEYNAMES = {
		LeftShift = "LSHIFT", RightShift = "RSHIFT", LeftControl = "LCTRL", RightControl = "RCTRL", LeftAlt = "LALT", RightAlt = "RALT",
		Return = "ENTER", Backspace = "BKSP", CapsLock = "CAPS", Delete = "DEL", Insert = "INS", Escape = "ESC", PageUp = "PGUP",
		PageDown = "PGDN", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
		LeftBracket = "[", RightBracket = "]", BackSlash = "\\", Minus = "-", Equals = "=", Backquote = "`",
	}
	function E.normKey(k)
		if k == nil or k == false then return "None" end
		if typeof(k) == "EnumItem" then
			if k == Enum.KeyCode.Escape or k == Enum.KeyCode.Backspace or k == Enum.KeyCode.Unknown then return "None" end
			return tostring(k)
		end
		k = tostring(k)
		if k == "" or k == "None" or k == "[-]" or k == "NONE" or k == "-" then return "None" end
		if k:match("^Enum%.") then return k end
		local mb = k:upper():match("^MB(%d)$") or k:match("^MouseButton(%d)$") or k:upper():match("^M(%d)$")
		if mb then return "Enum.UserInputType.MouseButton" .. mb end
		local ok, item = pcall(function() return Enum.KeyCode[k] end)
		if ok and item then return tostring(item) end
		ok, item = pcall(function() return Enum.KeyCode[k:sub(1, 1):upper() .. k:sub(2):lower()] end)
		if ok and item then return tostring(item) end
		return "None"
	end
	function E.keyName(k)
		if L.keyText then return L.keyText(k) end
		if not k or k == "None" then return "NONE" end
		local n = tostring(k):match("^Enum%.%w+%.(%w+)$") or tostring(k)
		local mb = n:match("^MouseButton(%d)$")
		if mb then return "MB" .. mb end
		return (KEYNAMES[n] or n):upper()
	end
	function E.keyOf(i)
		if i.UserInputType == Enum.UserInputType.Keyboard then return tostring(i.KeyCode) end
		return tostring(i.UserInputType)
	end

	-- defensive layout: a part that the generator left at fixed left offsets is pinned right / stretched (no-op when it already scales)
	local function designLeft(p, parentW)
		return p.Position.X.Scale * parentW + p.Position.X.Offset - p.AnchorPoint.X * p.Size.X.Offset
	end
	function E.fit(rights, stretches)
		local jobs = {}
		for _, p in rights or {} do
			if p and p.Parent and p.Position.X.Scale == 0 and p.Size.X.Scale == 0 and p.Parent:IsA("GuiObject") and p.Parent.Size.X.Scale == 0 then
				local W = p.Parent.Size.X.Offset
				local inset = W - (designLeft(p, W) + p.Size.X.Offset)
				jobs[#jobs + 1] = function()
					p.AnchorPoint = Vector2.new(1, p.AnchorPoint.Y)
					p.Position = UDim2.new(1, -inset, p.Position.Y.Scale, p.Position.Y.Offset)
				end
			end
		end
		for _, p in stretches or {} do
			if p and p.Parent and p.Size.X.Scale == 0 and p.Parent:IsA("GuiObject") and p.Parent.Size.X.Scale == 0 then
				local W = p.Parent.Size.X.Offset
				local left = designLeft(p, W)
				local inset = W - (left + p.Size.X.Offset)
				jobs[#jobs + 1] = function()
					p.AnchorPoint = Vector2.new(0, p.AnchorPoint.Y)
					p.Position = UDim2.new(0, left, p.Position.Y.Scale, p.Position.Y.Offset)
					p.Size = UDim2.new(1, -(left + inset), p.Size.Y.Scale, p.Size.Y.Offset)
				end
			end
		end
		for _, j in jobs do j() end
	end

	-- ================================================================ element base ========================================
	-- every row: LayoutOrder, full width, one hit button (hot spots for the add-ons), a dimmer for the disabled look, search entry
	-- a row whose public object is another table (keybind / colorpicker rows): the section lists that object
	function E.swapElement(section, el, obj)
		local holder = el._holder
		if type(holder) ~= "table" then return end
		for i, v in holder do if v == el then holder[i] = obj return end end
	end
	local function newElement(section, root, name, kind)
		section._n = (section._n or 0) + 1
		root.LayoutOrder = section._n
		root.Name = kind
		local h = root.Size.Y.Offset
		root.Size = UDim2.new(1, 0, root.Size.Y.Scale, h)
		local el = {
			Section = section, Root = root, Instance = root, Frame = root, Name = name, Kind = kind, Type = kind,
			Visible = true, Disabled = false, Listeners = {}, Items = {}, _hot = {}, _userDis = false, _depDis = false,
		}
		el.Items[kind] = root
		local holder = section.Elements
		if type(holder) == "table" then holder[#holder + 1] = el end
		el._holder = holder
		function el:SetVisibility(b)
			self.Visible = b ~= false
			root.Visible = self.Visible
			if not self.Visible and self._close then self._close() end
		end
		function el:SetDisabled(b)
			self._userDis = b and true or false
			self:_applyDisabled()
		end
		function el:_applyDisabled()
			local d = self._userDis or self._depDis
			if d == self.Disabled and self._dim then return end
			self.Disabled = d
			if d and self._close then self._close() end
			if self._onDisabled then self._onDisabled(d) end
			local dim = self._dim
			if not dim then
				dim = E.new("Frame", {
					Name = "Disabled", BorderSizePixel = 0, BackgroundTransparency = 1, Active = true, Visible = false,
					Size = UDim2.new(1, 4, 1, 0), Position = UDim2.fromOffset(-2, 0), ZIndex = E.topZ(root) + 3,
				}, root)
				E.paint(dim, "BackgroundColor3", section.IsPopup and "Panel" or "Section")
				self._dim = dim
			end
			if d then
				dim.Visible = true
				E.tween(dim, { BackgroundTransparency = 0.4 }, 0.18)
			else
				local tw = E.tween(dim, { BackgroundTransparency = 1 }, 0.18)
				task.delay(0.19, function() if not self.Disabled then dim.Visible = false end end)
				local _ = tw
			end
		end
		-- auto-disable while a toggle is off (Data.DependsOn); invert = disabled while it is on
		function el:DependOn(toggle, invert)
			if type(toggle) ~= "table" then return self end
			local function upd()
				local v = toggle.Value
				if toggle.Get then local ok, r = pcall(toggle.Get, toggle) if ok then v = r end end
				v = v and true or false
				self._depDis = (invert and v) or (not invert and not v)
				self:_applyDisabled()
			end
			toggle.Listeners = toggle.Listeners or {}
			table.insert(toggle.Listeners, upd)
			upd()
			return self
		end
		E.search(el, name, section)
		return el
	end
	E.newElement = newElement

	-- the row's single hit button; clicks on a hot spot (options icon, swatch, key text) go to that spot
	local function rowButton(el, z)
		local b = E.hit(el.Root, z)
		el.Hit = b
		local function spot(kind)
			for i = #el._hot, 1, -1 do
				local h = el._hot[i]
				if h.inst.Parent and h.inst.Visible and E.over(h.inst, 3) and h[kind] then return h end
			end
			return nil
		end
		E.conn(b.MouseButton1Click, function()
			if el.Disabled then return end
			local h = spot("left")
			if h then h.left() elseif el._left then el._left() end
		end)
		E.conn(b.MouseButton2Click, function()
			if el.Disabled then return end
			local h = spot("right")
			if h then h.right() elseif el._right then el._right() end
		end)
		E.conn(b.MouseEnter, function() el._hovering = true if el._hover and not el.Disabled then el._hover(true) end end)
		E.conn(b.MouseLeave, function() el._hovering = false if el._hover then el._hover(false) end end)
		return b
	end
	E.rowButton = rowButton
	function E.addHot(el, inst, left, right) el._hot[#el._hot + 1] = { inst = inst, left = left, right = right } end

	local function dependency(el, Data)
		local dep = field(Data, "DependsOn", "dependsOn", "Depends")
		if dep then el:DependOn(dep, field(Data, "DependsInvert", "Invert")) end
		if field(Data, "Disabled", "disabled") then el:SetDisabled(true) end
		local vis = field(Data, "Visible", "visible")
		if vis == false then el:SetVisibility(false) end
	end
	E.dependency = dependency

	-- ================================================================ Keybind core =======================================
	-- E.makeKeybind(opts): opts.keyLabel (TextLabel showing the key), opts.name (keybind list name), opts.data, opts.owner (toggle or nil),
	-- opts.el (row element for hot spots / disabled), opts.anchor (frame the mode menu opens at)
	local binds = {}
	local function wireBinds()
		if E._bindsWired then return end
		E._bindsWired = true
		E.conn(UIS.InputBegan, function(i, gp)
			if i.UserInputType ~= Enum.UserInputType.Keyboard and not tostring(i.UserInputType):find("MouseButton") then return end
			if UIS:GetFocusedTextBox() then return end
			local k = E.keyOf(i)
			for _, kb in binds do
				if kb.Picking then
					-- handled by the picker connection
				elseif kb.Key == k and not kb._dead then
					if kb.Mode == "Toggle" then kb:Press()
					elseif kb.Mode == "Hold" then kb:Press(true) end
				end
			end
		end)
		E.conn(UIS.InputEnded, function(i)
			local k = E.keyOf(i)
			for _, kb in binds do
				if kb.Key == k and kb.Mode == "Hold" and not kb.Picking and not kb._dead then kb:Press(false) end
			end
		end)
	end
	function E.makeKeybind(o)
		local Data = o.data or {}
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local callback = field(Data, "Callback", "callback")
		local passive = field(Data, "Passive", "passive") and true or false
		local owner = o.owner
		local linked = owner and not passive
		local keyLabel = o.keyLabel
		local kb = {
			Toggled = false, Key = "None", Mode = "Toggle", Flag = flag, Picking = false, Name = o.name,
			ShowInList = field(Data, "ShowInList", "showInList", "showinlist") ~= false, Items = { Key = keyLabel }, Listeners = {},
		}
		local function writeFlag()
			local f = Library.Flags[flag]
			if type(f) ~= "table" then f = {} Library.Flags[flag] = f end
			f.Mode, f.Key, f.Toggled = kb.Mode, kb.Key, kb.Toggled
			E.setFlag(flag, f)
		end
		local function paintKey()
			if kb.Picking then return end
			keyLabel.Text = E.keyName(kb.Key)
			E.paint(keyLabel, "TextColor3", kb.Key ~= "None" and "Accent" or "Faint Text", 0.12)
		end
		local function report()
			if not L.keylist then return end
			if kb.Key ~= "None" and kb.ShowInList and not kb._dead then
				pcall(L.keylist.set, L.keylist, flag, kb.Name or "Keybind", kb.Key, kb.Toggled and true or false)
			else
				pcall(L.keylist.remove, L.keylist, flag)
			end
		end
		local function update()
			if linked then kb.Toggled = owner.Value == true end
			writeFlag()
			paintKey()
			report()
			for _, l in kb.Listeners do l(kb.Toggled) end
		end
		kb._update = update
		local function fire() E.call(callback, kb.Toggled) end
		function kb:Get() return kb.Toggled, kb.Key, kb.Mode end
		function kb:GetKey() return kb.Key end
		function kb:SetVisibility(v) keyLabel.Visible = v ~= false end
		function kb:SetShowInList(b) kb.ShowInList = b and true or false report() end
		function kb:SetName(n) kb.Name = tostring(n) report() end
		function kb:SetMode(mode)
			if mode ~= "Toggle" and mode ~= "Hold" and mode ~= "Always" then return end
			kb.Mode = mode
			if linked then
				if mode == "Always" and not owner.Value then owner:Set(true) end
				kb.Toggled = owner.Value == true
			else
				kb.Toggled = mode == "Always"
			end
			update()
			fire()
		end
		function kb:Press(down)
			if linked then
				if kb.Mode == "Toggle" then owner:Set(not owner.Value)
				elseif kb.Mode == "Hold" then owner:Set(down == true)
				elseif kb.Mode == "Always" then owner:Set(true) end
				kb.Toggled = owner.Value == true
			elseif kb.Mode == "Toggle" then kb.Toggled = not kb.Toggled
			elseif kb.Mode == "Hold" then kb.Toggled = down == true
			else kb.Toggled = true end
			update()
			fire()
		end
		function kb:Set(v)
			if kb.Picking then task.delay(0.05, function() if not kb.Picking then L.listening = false end end) end
			kb.Picking = false
			if typeof(v) == "EnumItem" then
				kb.Key = E.normKey(v)
				update()
				fire()
			elseif type(v) == "string" and (v == "Toggle" or v == "Hold" or v == "Always") then
				kb:SetMode(v)
			elseif type(v) == "string" then
				kb.Key = E.normKey(v)
				update()
				fire()
			elseif type(v) == "table" then
				kb.Key = E.normKey(v.Key)
				local m = v.Mode
				kb:SetMode((m == "Toggle" or m == "Hold" or m == "Always") and m or "Toggle")
			end
		end
		function kb:Remove()
			kb._dead = true
			report()
		end
		-- picking: click -> "..." -> next key / mouse button; Escape or Backspace clears
		local pickConn
		function kb:Pick()
			if kb.Picking then return end
			kb.Picking = true
			L.listening = true
			keyLabel.Text = "..."
			E.paint(keyLabel, "TextColor3", "Accent", 0.12)
			if pickConn then pickConn:Disconnect() end
			task.defer(function()
				pickConn = UIS.InputBegan:Connect(function(i)
					local t = i.UserInputType
					if t ~= Enum.UserInputType.Keyboard and not tostring(t):find("MouseButton") then return end
					pickConn:Disconnect()
					pickConn = nil
					if t == Enum.UserInputType.Keyboard then kb:Set(i.KeyCode) else kb:Set(t) end
				end)
			end)
		end
		function kb:OpenModeMenu()
			if E.modeMenu then E.modeMenu(o.anchor or keyLabel, kb.Mode, function(m) kb:SetMode(m) end) end
		end
		if o.el then
			E.addHot(o.el, keyLabel, function() kb:Pick() end, function() kb:OpenModeMenu() end)
		end
		if owner then
			owner.Listeners = owner.Listeners or {}
			table.insert(owner.Listeners, function() update() end)
		end
		binds[#binds + 1] = kb
		wireBinds()
		local default = field(Data, "Default", "default", "Key", "key")
		local mode = field(Data, "Mode", "mode") or "Toggle"
		writeFlag()
		E.flag(flag, Library.Flags[flag], function(v) kb:Set(v) end)
		if default ~= nil then kb:Set({ Key = default, Mode = mode }) else kb.Mode = mode if not linked then kb.Toggled = mode == "Always" end update() end
		return kb
	end

	-- ================================================================ section methods ======================================
	local S = {}

	-- ---------------------------------------------------------------- Toggle / Checkbox
	local function makeBool(section, Data, look)
		local name = tostring(field(Data, "Name", "name") or look)
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local callback = field(Data, "Callback", "callback")
		local risky = field(Data, "Risky", "risky")
		local B = Build[look](section.Content)
		local root, label = part(B, "root"), part(B, "label")
		local el = newElement(section, root, name, look)
		local t = el
		t.Value, t.Flag = false, flag
		label.Text = name
		label.TextTruncate = Enum.TextTruncate.AtEnd
		local track, knob, box, check, optionsIcon, swatchPart
		if look == "Toggle" then
			track, knob = part(B, "track"), part(B, "knob")
			optionsIcon, swatchPart = part(B, "options"), part(B, "swatch")
			E.fit({ track, optionsIcon, swatchPart }, { label })
			if optionsIcon then optionsIcon.Visible = false end
			if swatchPart then swatchPart.Visible = false end
			knob.AnchorPoint = Vector2.new(0, 0.5)
		else
			box, check = part(B, "box"), part(B, "check")
			E.fit({ box }, { label })
		end
		local boxStroke = box and (E.stroke(box) or L.stroke(box, "Border"))
		local function paint(instant)
			local on, tt = t.Value, instant and 0 or 0.15
			if risky then E.paint(label, "TextColor3", "Risky", tt)
			else E.paint(label, "TextColor3", on and "Bright Text" or (t._hovering and "Text" or "Dim Text"), tt) end
			if look == "Toggle" then
				E.paint(track, "BackgroundColor3", on and "Accent" or (t._hovering and "Border Light" or "Active"), tt)
				E.paint(knob, "BackgroundColor3", on and "Background" or "Faint Text", tt)
				local kw = knob.Size.X.Offset
				local pos = on and UDim2.new(1, -(kw + 2), 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
				if tt > 0 then E.tween(knob, { Position = pos }, tt, Enum.EasingStyle.Quad) else knob.Position = pos end
				if optionsIcon then E.glyphColor(optionsIcon, on and "Accent" or "Faint Text", tt) end
			else
				E.paint(box, "BackgroundColor3", on and "Accent" or (t._hovering and "Element Hover" or "Element"), tt)
				if boxStroke then E.tween(boxStroke, { Transparency = on and 1 or 0 }, tt) end
				E.glyphColor(check, "Background")
				E.glyph(check, on, tt)
			end
		end
		local function set(v, silent)
			t.Value = v and true or false
			E.setFlag(flag, t.Value)
			paint()
			for _, l in t.Listeners do task.spawn(l, t.Value) end
			if not silent then E.call(callback, t.Value) end
		end
		function t:Set(v) set(v) end
		function t:Get() return t.Value end
		function t:Toggle() set(not t.Value) end
		E.flag(flag, false, function(v) set(v) end)
		rowButton(t)
		t._left = function() set(not t.Value) end
		t._hover = function() paint() end
		paint(true)

		-- add-ons left of the pill / box, right to left: options icon, swatches, key text
		local addons = {}
		local controlLeft = (track or box)
		local function layout()
			local inset = 0
			-- the control's right inset + its width
			local c = controlLeft
			if c.AnchorPoint.X == 1 and c.Position.X.Scale == 1 then inset = -c.Position.X.Offset + c.Size.X.Offset
			else inset = c.Size.X.Offset + 1 end
			inset += 8
			for _, a in addons do
				if a.Visible then
					a.AnchorPoint = Vector2.new(1, 0.5)
					a.Position = UDim2.new(1, -inset, 0.5, 0)
					inset += a.Size.X.Offset + 7
				end
			end
			label.Size = UDim2.new(1, -(label.Position.X.Offset + inset), label.Size.Y.Scale, label.Size.Y.Offset)
		end
		local function addAddon(inst, order)
			inst.LayoutOrder = order
			table.insert(addons, inst)
			table.sort(addons, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
			layout()
		end
		t._layoutAddons = layout

		local nSw = 0
		function t:Colorpicker(d)
			d = d or {}
			local sw
			if swatchPart and nSw == 0 then
				sw = swatchPart
			else
				sw = E.new("Frame", { Name = "Swatch", BackgroundTransparency = 1, Size = UDim2.fromOffset(12, 12), ZIndex = label.ZIndex }, root)
			end
			nSw += 1
			sw.Visible = true
			addAddon(sw, 10 + nSw)
			return E.colorpicker({ owner = t, swatch = sw, data = d, name = field(d, "Name", "name") or name, el = t })
		end
		local keyText
		function t:Keybind(d)
			d = d or {}
			-- with an options popup the key is a "Keybind" row inside it (as in the video), else key text left of the pill
			if t._options then
				return t._options:_ownerKeybind(d, t)
			end
			if not keyText then
				keyText = E.new("TextLabel", {
					Name = "Key", BackgroundTransparency = 1, Size = UDim2.fromOffset(46, 16), ZIndex = label.ZIndex,
					FontFace = E.font("Bold"), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Text = "NONE",
				}, root)
				addAddon(keyText, 30)
			end
			local kb = E.makeKeybind({ keyLabel = keyText, name = field(d, "Name", "name") or name, data = d, owner = t, el = t, anchor = keyText })
			t.Keybinds = t.Keybinds or {}
			table.insert(t.Keybinds, kb)
			return kb
		end
		function t:Options()
			if t._options then return t._options end
			if not optionsIcon then
				optionsIcon = E.new("ImageLabel", { Name = "Options", BackgroundTransparency = 1, Size = UDim2.fromOffset(11, 11), Image = E.icon("sliders"), ZIndex = label.ZIndex }, root)
			end
			optionsIcon.Visible = true
			addAddon(optionsIcon, 1)
			paint(true)
			local c = E.optionsPopup(t, optionsIcon)
			t._options = c
			E.addHot(t, optionsIcon, function() c:Open() end, nil)
			return c
		end
		t._close = function() if t._options and t._options.Close then t._options:Close() end end
		t.Items.Text = label
		dependency(t, Data)
		if field(Data, "Default", "default") then set(true) end
		return t
	end
	function S:Toggle(Data)
		Data = Data or {}
		local style = tostring(field(Data, "Style", "style") or ""):lower()
		return makeBool(self, Data, style == "checkbox" and "Checkbox" or "Toggle")
	end
	function S:Checkbox(Data) return makeBool(self, Data or {}, "Checkbox") end

	-- ---------------------------------------------------------------- Slider
	function S:Slider(Data)
		Data = Data or {}
		local section = self
		local name = tostring(field(Data, "Name", "name") or "Slider")
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local min, max = tonumber(field(Data, "Min", "min")) or 0, tonumber(field(Data, "Max", "max")) or 100
		local step = tonumber(field(Data, "Decimals", "decimals", "Step", "Increment")) or 1
		if step <= 0 then step = 1 end
		local suffix = tostring(field(Data, "Suffix", "suffix") or "")
		local callback = field(Data, "Callback", "callback")
		local range = field(Data, "Range", "range") and true or false
		local B = Build.Slider(section.Content)
		local root, label, value, track, fill, knob = part(B, "root"), part(B, "label"), part(B, "value"), part(B, "track"), part(B, "fill"), part(B, "knob")
		E.fit({ value }, { label, track })
		local el = newElement(section, root, name, "Slider")
		local s = el
		s.Flag, s.Range, s.Min, s.Max = flag, range, min, max
		label.Text = name
		local decimals = 0
		do local f = tostring(step):match("%.(%d+)") decimals = f and #f or 0 end
		local function fmt(v) return string.format("%." .. decimals .. "f", v) end
		local function snap(v)
			v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, math.min(min, max), math.max(min, max))
			return tonumber(fmt(v)) or v
		end
		local formatter = field(Data, "Format", "format")
		local function text(v)
			if type(formatter) == "function" then local ok, r = pcall(formatter, v) if ok and r then return tostring(r) end end
			return fmt(v) .. suffix
		end
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		fill.AnchorPoint = Vector2.new(0, 0)
		local knob2
		if range then
			knob2 = knob:Clone()
			knob2.Parent = knob.Parent
		end
		local function paint(t)
			local span = math.max(max - min, 1e-9)
			local props = {}
			if range then
				local a, b = (s.Value[1] - min) / span, (s.Value[2] - min) / span
				props[fill] = { Position = UDim2.new(a, 0, 0, 0), Size = UDim2.new(b - a, 0, 1, 0) }
				props[knob] = { Position = UDim2.new(a, 0, 0.5, 0) }
				props[knob2] = { Position = UDim2.new(b, 0, 0.5, 0) }
				value.Text = text(s.Value[1]) .. " - " .. text(s.Value[2])
			else
				local a = math.clamp((s.Value - min) / span, 0, 1)
				props[fill] = { Position = UDim2.new(0, 0, 0, 0), Size = UDim2.new(a, 0, 1, 0) }
				props[knob] = { Position = UDim2.new(a, 0, 0.5, 0) }
				value.Text = text(s.Value)
			end
			for inst, p in props do
				if t > 0 then E.tween(inst, p, t, Enum.EasingStyle.Quint) else for k, v in p do inst[k] = v end end
			end
		end
		local function set(v, t)
			if range then
				if type(v) ~= "table" then return end
				local a, b = tonumber(v[1]), tonumber(v[2])
				if not (a and b) then return end
				a, b = snap(a), snap(b)
				if a > b then a, b = b, a end
				if type(s.Value) == "table" and s.Value[1] == a and s.Value[2] == b and t == 0.06 then return end
				s.Value = { a, b }
			else
				v = tonumber(v)
				if not v then return end
				v = snap(v)
				if s.Value == v and t == 0.06 then return end
				s.Value = v
			end
			E.setFlag(flag, s.Value)
			paint(t or 0.25)
			for _, l in s.Listeners do task.spawn(l, s.Value) end
			E.call(callback, s.Value)
		end
		function s:Set(v) set(v, 0.3) end
		function s:Get() return s.Value end
		function s:SetMin(v) min = tonumber(v) or min s.Min = min set(s.Value, 0.2) end
		function s:SetMax(v) max = tonumber(v) or max s.Max = max set(s.Value, 0.2) end
		-- drag: anywhere on the bar (a taller hit area), released anywhere on screen
		local hit = E.new("TextButton", {
			Name = "Hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
			Size = UDim2.new(1, 10, 1, 14), Position = UDim2.fromOffset(-5, -7), ZIndex = E.topZ(root) + 1,
		}, track)
		local dragging, pick = false, nil
		local function fromX(x)
			local w = math.max(track.AbsoluteSize.X, 1)
			local v = min + (max - min) * math.clamp((x - track.AbsolutePosition.X) / w, 0, 1)
			if range then
				if not pick then pick = math.abs(v - s.Value[1]) <= math.abs(v - s.Value[2]) and 1 or 2 end
				if pick == 1 then set({ math.min(v, s.Value[2]), s.Value[2] }, 0.06) else set({ s.Value[1], math.max(v, s.Value[1]) }, 0.06) end
			else
				set(v, 0.06)
			end
		end
		local knobs = { knob, knob2 }
		local function grow(on)
			for _, k in knobs do
				local sc = k:FindFirstChildOfClass("UIScale") or E.new("UIScale", {}, k)
				E.tween(sc, { Scale = on and 1.15 or 1 }, 0.12)
			end
			E.paint(value, "TextColor3", on and "Text" or "Dim Text", 0.12)
		end
		E.conn(hit.InputBegan, function(i)
			if not E.isClick(i) or s.Disabled then return end
			dragging, pick = true, nil
			grow(true)
			E.drag(track, function(p) fromX(p.X) end, function() dragging, pick = false, nil grow(s._hovering) end)
		end)
		E.conn(hit.MouseEnter, function() s._hovering = true if not s.Disabled then grow(true) end end)
		E.conn(hit.MouseLeave, function() s._hovering = false if not dragging then grow(false) end end)
		s.Hit = hit
		s._close = function() end
		local default = field(Data, "Default", "default")
		if default == nil then default = range and { min, max } or min end
		s.Value = range and { min, max } or min
		paint(0)
		set(default, 0)
		E.flag(flag, s.Value, function(v) set(v, 0.3) end)
		dependency(s, Data)
		return s
	end

	-- ---------------------------------------------------------------- Dropdown (single / multi / search)
	-- option store shared by Dropdown and Listbox. Single: value = string or nil, clicking the chosen option clears it (old lib).
	local function optionStore(multi)
		local st = { multi = multi, order = {}, value = multi and {} or nil }
		function st.has(n) return table.find(st.order, n) ~= nil end
		function st.add(n) n = tostring(n) if not st.has(n) then st.order[#st.order + 1] = n end end
		function st.remove(n)
			n = tostring(n)
			local i = table.find(st.order, n)
			if i then table.remove(st.order, i) end
			if multi then local j = table.find(st.value, n) if j then table.remove(st.value, j) end
			elseif st.value == n then st.value = nil end
		end
		function st.selected(n)
			if multi then return table.find(st.value, n) ~= nil end
			return st.value == n
		end
		function st.click(n)
			if multi then
				local i = table.find(st.value, n)
				if i then table.remove(st.value, i) else st.value[#st.value + 1] = n end
			elseif st.value == n then st.value = nil
			else st.value = n end
		end
		function st.set(v)
			if multi then
				if type(v) ~= "table" then
					if v == nil then st.value = {} return true end
					return false
				end
				local out = {}
				for _, n in v do out[#out + 1] = tostring(n) end
				st.value = out
				return true
			end
			if v == nil then st.value = nil return true end
			v = tostring(v)
			if not st.has(v) then return false end
			st.value = v
			return true
		end
		function st.text()
			if multi then
				local shown = {}
				for _, n in st.order do if table.find(st.value, n) then shown[#shown + 1] = n end end
				for _, n in st.value do if not table.find(shown, n) then shown[#shown + 1] = n end end
				return #shown > 0 and table.concat(shown, ", ") or "None"
			end
			return st.value or "None"
		end
		return st
	end
	E.optionStore = optionStore

	function S:Dropdown(Data)
		Data = Data or {}
		local section = self
		local name = tostring(field(Data, "Name", "name") or "Dropdown")
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local multi = field(Data, "Multi", "multi") and true or false
		local callback = field(Data, "Callback", "callback")
		local B = Build.Dropdown(section.Content)
		local root, label, box, value, chevron = part(B, "root"), part(B, "label"), part(B, "box"), part(B, "value"), part(B, "chevron")
		E.fit({ chevron }, { label, box })
		E.fit(nil, { value })
		local el = newElement(section, root, name, "Dropdown")
		local dd = el
		dd.Flag, dd.Multi = flag, multi
		label.Text = name
		value.TextTruncate = Enum.TextTruncate.AtEnd
		local st = optionStore(multi)
		dd.Store = st
		for _, n in field(Data, "Items", "items", "Options", "Values") or {} do st.add(n) end
		dd.Items = st.order
		dd.Options = st.order
		local search = field(Data, "Search", "search")
		dd.MaxSize = tonumber(field(Data, "MaxSize", "maxSize", "maxsize")) or 160
		function dd:Searchable() return search == true or (search ~= false and #st.order > 10) end
		local boxStroke = E.stroke(box)
		local function show()
			value.Text = st.text()
			E.setFlag(flag, st.value)
		end
		local function fire()
			show()
			local v = st.value
			if multi then v = table.clone(st.value) end
			for _, l in dd.Listeners do task.spawn(l, v) end
			E.call(callback, v)
			if dd._list and dd._list.refresh then dd._list.refresh() end
		end
		dd.Open = false
		function dd:_setOpenLook(b)
			dd.Open = b
			E.tween(chevron, { Rotation = b and 180 or 0 }, 0.15)
			if boxStroke then E.paint(boxStroke, "Color", b and "Accent Dim" or (dd._hovering and "Border Light" or "Border"), 0.12) end
			E.paint(label, "TextColor3", b and "Bright Text" or "Dim Text", 0.12)
		end
		-- the list (popups.lua): pick(n) is called by an option click
		function dd:_pick(n)
			st.click(n)
			fire()
			if not multi and dd._list and dd._list.close then dd._list.close() end
		end
		function dd:_toggleList()
			if dd.Open and dd._list then dd._list.close() return end
			dd._list = E.dropdownList(dd, box)
		end
		rowButton(dd)
		E.addHot(dd, box, function() dd:_toggleList() end, nil)
		dd._left = function() end
		dd._hover = function(b)
			if dd.Open then return end
			if boxStroke then E.paint(boxStroke, "Color", b and "Border Light" or "Border", 0.12) end
			E.paint(box, "BackgroundColor3", b and "Element Hover" or "Element", 0.12)
		end
		dd._close = function() if dd.Open and dd._list then dd._list.close() end end

		function dd:Set(v)
			if st.set(v) then fire() end
		end
		function dd:Get()
			if multi then return table.clone(st.value) end
			return st.value
		end
		function dd:Add(n) st.add(n) show() if dd._list and dd._list.rebuild then dd._list.rebuild() end end
		function dd:Remove(n) st.remove(n) show() if dd._list and dd._list.rebuild then dd._list.rebuild() end end
		function dd:Clear() for _, n in table.clone(st.order) do st.remove(n) end show() if dd._list and dd._list.rebuild then dd._list.rebuild() end end
		function dd:Refresh(list, keep)
			table.clear(st.order)
			for _, n in list or {} do st.add(n) end
			-- the selection is kept when it still exists (flags / callback untouched, like the old lib)
			if multi then
				local kept = {}
				for _, n in st.value do if st.has(n) then kept[#kept + 1] = n end end
				st.value = kept
			elseif st.value and not st.has(st.value) then
				st.value = nil
			end
			show()
			if dd._list and dd._list.rebuild then dd._list.rebuild() end
		end
		function dd:SetText(t) value.Text = tostring(t) end
		E.flag(flag, st.value, function(v) dd:Set(v) end)
		show()
		local default = field(Data, "Default", "default")
		if default ~= nil then dd:Set(default) end
		dependency(dd, Data)
		return dd
	end

	-- ---------------------------------------------------------------- Listbox (an always-open list in the section)
	function S:Listbox(Data)
		Data = Data or {}
		local section = self
		local name = field(Data, "Name", "name")
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local multi = field(Data, "Multi", "multi") and true or false
		local callback = field(Data, "Callback", "callback")
		local items0 = field(Data, "Items", "items") or {}
		local H = tonumber(field(Data, "Size", "size")) or math.clamp(#items0 * 22 + 8, 52, 180)
		local top = (name and name ~= "") and 22 or 2
		local root = E.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, top + H + 5) }, section.Content)
		local lbl
		if top > 2 then
			lbl = E.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(1, 4), Size = UDim2.new(1, -2, 0, 18), FontFace = E.font("Medium"),
				TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Text = tostring(name) }, root)
			E.paint(lbl, "TextColor3", "Dim Text")
		end
		local boxF = E.new("ScrollingFrame", {
			BorderSizePixel = 0, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 0, H), ScrollBarThickness = 2,
			CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		}, root)
		E.paint(boxF, "BackgroundColor3", "Element")
		E.paint(boxF, "ScrollBarImageColor3", "Accent Dim")
		E.new("UICorner", { CornerRadius = UDim.new(0, 6) }, boxF)
		local bs = E.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, boxF)
		E.paint(bs, "Color", "Border")
		E.new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, boxF)
		E.new("UIPadding", { PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3), PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 5) }, boxF)
		local el = newElement(section, root, tostring(name or "Listbox"), "Listbox")
		root.Size = UDim2.new(1, 0, 0, top + H + 5)
		local lb = el
		lb.Flag = flag
		local st = optionStore(multi)
		for _, n in items0 do st.add(n) end
		local rows = {}
		local rebuild
		local function paintRows()
			for n, r in rows do
				local sel = st.selected(n)
				E.paint(part(r, "label"), "TextColor3", sel and "Accent" or "Dim Text", 0.12)
				E.glyph(part(r, "check"), sel, 0.12)
				E.paint(part(r, "root"), "BackgroundColor3", "Element")
				part(r, "root").BackgroundTransparency = 1
			end
		end
		local function fire()
			E.setFlag(flag, st.value)
			paintRows()
			local v = multi and table.clone(st.value) or st.value
			for _, l in lb.Listeners do task.spawn(l, v) end
			E.call(callback, v)
		end
		rebuild = function()
			for _, r in rows do part(r, "root"):Destroy() end
			table.clear(rows)
			for i, n in st.order do
				local O = Build.DropdownOption(boxF)
				local r = part(O, "root")
				r.LayoutOrder = i
				r.Size = UDim2.new(1, 0, 0, 22)
				part(O, "label").Text = n
				E.fit({ part(O, "check") }, { part(O, "label") })
				local b = E.hit(r)
				E.conn(b.MouseButton1Click, function() if lb.Disabled then return end st.click(n) fire() end)
				E.conn(b.MouseEnter, function() if not st.selected(n) then E.paint(part(O, "label"), "TextColor3", "Text", 0.1) end end)
				E.conn(b.MouseLeave, function() if not st.selected(n) then E.paint(part(O, "label"), "TextColor3", "Dim Text", 0.1) end end)
				rows[n] = O
			end
			paintRows()
		end
		rebuild()
		function lb:Set(v) if st.set(v) then fire() end end
		function lb:Get() return multi and table.clone(st.value) or st.value end
		function lb:Add(n) st.add(n) rebuild() end
		function lb:Remove(n) st.remove(n) rebuild() end
		function lb:Refresh(list)
			table.clear(st.order)
			for _, n in list or {} do st.add(n) end
			if not multi and st.value and not st.has(st.value) then st.value = nil end
			rebuild()
		end
		E.flag(flag, st.value, function(v) lb:Set(v) end)
		local default = field(Data, "Default", "default")
		if default ~= nil then lb:Set(default) end
		dependency(lb, Data)
		return lb
	end

	-- ---------------------------------------------------------------- Textbox
	function S:Textbox(Data)
		Data = Data or {}
		local section = self
		local name = tostring(field(Data, "Name", "name") or "Textbox")
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local callback = field(Data, "Callback", "callback")
		local B = Build.Textbox(section.Content)
		local root, label, box = part(B, "root"), part(B, "label"), part(B, "box")
		E.fit(nil, { label, box })
		E.fit(nil, { part(B, "input") })
		local input = E.toTextBox(part(B, "input"), "Text")
		local el = newElement(section, root, name, "Textbox")
		local tb = el
		tb.Flag, tb.Value = flag, ""
		label.Text = name
		input.PlaceholderText = tostring(field(Data, "Placeholder", "placeholder") or "Type here...")
		E.paint(input, "PlaceholderColor3", "Faint Text")
		local numeric = field(Data, "Numeric", "numeric")
		local finished = field(Data, "Finished", "finished")
		local boxStroke = E.stroke(box)
		local function set(v, silent)
			v = v == nil and "" or tostring(v)
			if numeric and v ~= "" and not tonumber(v) then v = tb.Value end
			tb.Value = v
			E.setFlag(flag, v)
			if input.Text ~= v then input.Text = v end
			for _, l in tb.Listeners do task.spawn(l, v) end
			if not silent then E.call(callback, v) end
		end
		E.conn(input.Focused, function()
			if tb.Disabled then input:ReleaseFocus() return end
			if boxStroke then E.paint(boxStroke, "Color", "Border Light", 0.12) end
			E.paint(box, "BackgroundColor3", "Element Hover", 0.12)
		end)
		E.conn(input.FocusLost, function(enter)
			if boxStroke then E.paint(boxStroke, "Color", "Border", 0.15) end
			E.paint(box, "BackgroundColor3", "Element", 0.15)
			if finished == true and not enter then input.Text = tb.Value return end
			set(input.Text)
		end)
		function tb:Set(v) set(v) end
		function tb:Get() return tb.Value end
		tb._close = function() if input:IsFocused() then input:ReleaseFocus() end end
		tb.Input = input
		E.flag(flag, "", function(v) set(v) end)
		set(field(Data, "Default", "default") or "")
		dependency(tb, Data)
		return tb
	end
	S.TextBox = S.Textbox

	-- ---------------------------------------------------------------- Button / Buttons / SubButton
	local function wireButton(el, root, label, risky, callback)
		local hit = E.hit(root)
		E.paint(label, "TextColor3", risky and "Risky" or "Text")
		local st = E.stroke(root)
		local down = false
		E.conn(hit.MouseEnter, function()
			if el.Disabled then return end
			E.paint(root, "BackgroundColor3", "Element Hover", 0.12)
			if st then E.paint(st, "Color", "Border Light", 0.12) end
			if not risky then E.paint(label, "TextColor3", "Bright Text", 0.12) end
		end)
		E.conn(hit.MouseLeave, function()
			down = false
			E.paint(root, "BackgroundColor3", "Element", 0.18)
			if st then E.paint(st, "Color", "Border", 0.18) end
			if not risky then E.paint(label, "TextColor3", "Text", 0.18) end
		end)
		E.conn(hit.MouseButton1Down, function()
			if el.Disabled then return end
			down = true
			E.paint(root, "BackgroundColor3", "Background", 0.06)
		end)
		E.conn(hit.MouseButton1Up, function()
			if down then E.paint(root, "BackgroundColor3", "Element Hover", 0.15) end
			down = false
		end)
		E.conn(hit.MouseButton1Click, function()
			if el.Disabled then return end
			E.call(callback)
		end)
		return hit
	end
	function S:Button(Data)
		if type(Data) == "string" then Data = { Name = Data } end
		Data = Data or {}
		local section = self
		local name = tostring(field(Data, "Name", "name", "Text") or "Button")
		-- a full-width button sits in a ButtonRow so its height / spacing matches the multi-button rows
		local R = Build.ButtonRow(section.Content)
		local row = part(R, "root")
		for _, c in row:GetChildren() do if c:IsA("GuiObject") then c:Destroy() end end
		local el = newElement(section, row, name, "Button")
		local function add(d, slot, n)
			local Bt = Build.Button(row)
			local r, l = part(Bt, "root"), part(Bt, "label")
			l.Text = tostring(field(d, "Name", "name", "Text") or "Button")
			return r, l, wireButton(el, r, l, field(d, "Risky", "risky"), field(d, "Callback", "callback"))
		end
		local lay = row:FindFirstChildOfClass("UIListLayout")
		local rootsList = {}
		local function relayout()
			local n = #rootsList
			for i, r in rootsList do
				if lay then
					r.Size = UDim2.new(1 / n, -(lay.Padding.Offset * (n - 1)) / n, 0, r.Size.Y.Offset)
					r.LayoutOrder = i
				else
					r.AnchorPoint = Vector2.new(0, 0)
					r.Size = UDim2.new(1 / n, -8 * (n - 1) / n, 0, 28)
					r.Position = UDim2.new((i - 1) / n, 8 * (i - 1) / n, 0, 3)
				end
			end
		end
		local r1, l1 = add(Data)
		rootsList[1] = r1
		relayout()
		el.Items.Text = l1
		function el:SetText(t) l1.Text = tostring(t) end
		function el:SubButton(d)
			d = d or {}
			local r = add(d)
			rootsList[#rootsList + 1] = r
			relayout()
			return { SetVisibility = function(_, b) r.Visible = b ~= false end, Instance = r }
		end
		el._row, el._add, el._relayout, el._roots = row, add, relayout, rootsList
		dependency(el, Data)
		return el
	end
	function S:Buttons(List)
		List = List or {}
		if #List == 0 then return self:Button({}) end
		local first = self:Button(List[1])
		local out = { first }
		for i = 2, #List do out[i] = first:SubButton(List[i]) end
		function out:SetVisibility(b) first:SetVisibility(b) end
		function out:SetDisabled(b) first:SetDisabled(b) end
		out.Row = first
		return out
	end

	-- ---------------------------------------------------------------- Label / Paragraph
	local function makeText(section, text, kind, Data)
		local P = Build.Paragraph(section.Content)
		local root, txt = part(P, "root"), part(P, "text")
		E.fit(nil, { txt })
		local el = newElement(section, root, tostring(text), kind)
		root.AutomaticSize = Enum.AutomaticSize.Y
		root.Size = UDim2.new(1, 0, 0, 0)
		txt.TextWrapped = true
		txt.RichText = true
		txt.AutomaticSize = Enum.AutomaticSize.Y
		txt.Size = UDim2.new(txt.Size.X.Scale, txt.Size.X.Offset, 0, 0)
		txt.TextYAlignment = Enum.TextYAlignment.Top
		txt.Text = tostring(text)
		local pad = root:FindFirstChildOfClass("UIPadding")
		if not pad and txt.Position.Y.Offset == 0 then txt.Position = UDim2.new(txt.Position.X.Scale, txt.Position.X.Offset, 0, 5) end
		if not pad then E.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, root) end
		local a = tostring(field(Data, "Alignment", "alignment") or (type(Data) == "string" and Data) or "Left"):lower()
		txt.TextXAlignment = a == "center" and Enum.TextXAlignment.Center or a == "right" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		local colorKey = field(Data, "Color", "color")
		if colorKey then E.paint(txt, "TextColor3", colorKey) end
		el.Items.Text = txt
		function el:SetText(t) txt.Text = tostring(t) el.Name = tostring(t) end
		function el:GetText() return txt.Text end
		function el:SetColor(key) E.paint(txt, "TextColor3", key, 0.12) end
		-- add-ons on the right (swatch / key): the text gets narrower and the row a minimum height
		local addX = 0
		local hitMade = false
		local function addon(inst)
			if not hitMade then
				hitMade = true
				rowButton(el)
				root.AutomaticSize = Enum.AutomaticSize.None
				root.Size = UDim2.new(1, 0, 0, 25.5)
				txt.AutomaticSize = Enum.AutomaticSize.None
				txt.TextWrapped = false
				txt.TextTruncate = Enum.TextTruncate.AtEnd
				txt.TextYAlignment = Enum.TextYAlignment.Center
				txt.Position = UDim2.new(0, 1, 0, 0)
				E.paint(txt, "TextColor3", colorKey or "Text")
				-- same type as a toggle row's label
				txt.TextSize = 10
				txt.FontFace = E.font("Medium")
			end
			inst.AnchorPoint = Vector2.new(1, 0.5)
			inst.Position = UDim2.new(1, -(1 + addX), 0.5, 0)
			addX += inst.Size.X.Offset + 7
			txt.Size = UDim2.new(1, -(addX + 2), 1, 0)
		end
		function el:Colorpicker(d)
			d = d or {}
			local sw = E.new("Frame", { Name = "Swatch", BackgroundTransparency = 1, Size = UDim2.fromOffset(12, 12), ZIndex = txt.ZIndex + 1 }, root)
			addon(sw)
			return E.colorpicker({ owner = el, swatch = sw, data = d, name = field(d, "Name", "name") or txt.Text, el = el })
		end
		function el:Keybind(d)
			d = d or {}
			local k = E.new("TextLabel", { Name = "Key", BackgroundTransparency = 1, Size = UDim2.fromOffset(70, 18), ZIndex = txt.ZIndex + 1,
				FontFace = E.font("Bold"), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Text = "NONE" }, root)
			addon(k)
			return E.makeKeybind({ keyLabel = k, name = field(d, "Name", "name") or txt.Text, data = d, owner = nil, el = el, anchor = k })
		end
		return el
	end
	function S:Label(Text, Alignment)
		local Data = type(Text) == "table" and Text or nil
		local text = Data and (field(Data, "Text", "text", "Name", "name") or "") or (Text or "Label")
		return makeText(self, text, "Label", Data or Alignment)
	end
	function S:Paragraph(Data)
		local text = type(Data) == "table" and (field(Data, "Text", "text", "Content", "Body") or field(Data, "Name", "name") or "") or tostring(Data or "")
		return makeText(self, text, "Paragraph", type(Data) == "table" and Data or nil)
	end

	-- ---------------------------------------------------------------- Keybind row
	function S:Keybind(Data)
		Data = Data or {}
		local section = self
		local name = tostring(field(Data, "Name", "name") or "Keybind")
		local K = Build.KeybindRow(section.Content)
		local root, label, key = part(K, "root"), part(K, "label"), part(K, "key")
		E.fit({ key }, { label })
		local el = newElement(section, root, name, "Keybind")
		label.Text = name
		local d = table.clone(Data)
		local isMenu = field(Data, "Menu", "menu")
		local kb
		if isMenu then
			local user = field(Data, "Callback", "callback")
			d.Passive = true
			d.Callback = function(...)
				if kb and kb.Key ~= "None" then Library.MenuKeybind = kb.Key end
				if user then user(...) end
			end
			if d.Default == nil and d.default == nil then d.Default = Library.MenuKeybind end
		end
		kb = E.makeKeybind({ keyLabel = key, name = name, data = d, owner = nil, el = el, anchor = key })
		rowButton(el)
		el._left = function() kb:Pick() end
		el._right = function() kb:OpenModeMenu() end
		local function paintLabel() E.paint(label, "TextColor3", kb.Toggled and "Bright Text" or "Text", 0.12) end
		table.insert(kb.Listeners, paintLabel)
		paintLabel()
		-- the row object is the keybind (Get / Set / SetMode ... ) plus the row methods
		for k, v in el do if kb[k] == nil then kb[k] = v end end
		kb.SetVisibility = function(_, b) el:SetVisibility(b) end
		kb.SetDisabled = function(_, b) el:SetDisabled(b) end
		kb.DependOn = function(_, t, inv) el:DependOn(t, inv) return kb end
		kb.Label = el
		E.swapElement(self, el, kb)
		dependency(el, Data)
		return kb
	end

	-- ---------------------------------------------------------------- Colorpicker row
	function S:Colorpicker(Data)
		Data = Data or {}
		local name = tostring(field(Data, "Name", "name") or "Colour")
		local K = Build.KeybindRow(self.Content)
		local root, label, key = part(K, "root"), part(K, "label"), part(K, "key")
		E.fit({ key }, { label })
		key.Visible = false
		local el = newElement(self, root, name, "Colorpicker")
		label.Text = name
		E.paint(label, "TextColor3", "Dim Text")
		rowButton(el)
		local sw = E.new("Frame", { Name = "Swatch", BackgroundTransparency = 1, Size = UDim2.fromOffset(12, 12), AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -1, 0.5, 0), ZIndex = label.ZIndex + 1 }, root)
		local cp = E.colorpicker({ owner = el, swatch = sw, data = Data, name = name, el = el })
		el._left = function() cp:Open() end
		el._hover = function(b) E.paint(label, "TextColor3", b and "Text" or "Dim Text", 0.12) end
		for k, v in el do if cp[k] == nil then cp[k] = v end end
		E.swapElement(self, el, cp)
		cp.SetVisibility = function(_, b) el:SetVisibility(b) end
		cp.SetDisabled = function(_, b) el:SetDisabled(b) end
		dependency(el, Data)
		return cp
	end
	S.ColorPicker = S.Colorpicker

	-- ================================================================ attach ===============================================
	E.SectionMethods = S
	function L.attachSectionMethods(section)
		section.Elements = section.Elements or {}
		section.Content = section.Content or (section.Items and section.Items.Content and (section.Items.Content.Instance or section.Items.Content))
		for k, fn in S do
			if rawget(section, k) == nil then section[k] = fn end
		end
		-- the content list sorts by creation order
		local lay = section.Content and section.Content:FindFirstChildOfClass("UIListLayout")
		if lay then lay.SortOrder = Enum.SortOrder.LayoutOrder end
		return section
	end
end


-- ===== runtime/popups.lua =====
-- otterhook lib runtime: the popups (one shared look, Build.Popup): toggle options, colour picker, keybind mode menu, dropdown list,
-- swatch copy / paste menu. Opened through core's L.popup:open (fade + 4 px slide, outside click / Escape closes, clamped on screen).
do
	local E = L.el
	local part, field = E.part, E.field

	-- ================================================================ generic small menu (Build.ModeMenu look) ============
	-- E.menu(anchor, items, opts): items = { { text, active (bool), fn }, ... }
	function E.menu(anchor, items, opts)
		opts = opts or {}
		return L.popup:open(anchor, function(host)
			local M = Build.ModeMenu(host)
			local root, list = part(M, "root"), part(M, "list")
			L.clearSamples(list)
			local lay = list:FindFirstChildOfClass("UIListLayout") or L.list(list, 0)
			lay.SortOrder = Enum.SortOrder.LayoutOrder
			local ROW = 20
			for i, it in items do
				local O = Build.DropdownOption(list)
				local r, lbl, chk = part(O, "root"), part(O, "label"), part(O, "check")
				r.LayoutOrder = i
				r.Size = UDim2.new(1, 0, 0, ROW)
				lbl.Text = tostring(it.text)
				lbl.Size = UDim2.new(1, -(lbl.Position.X.Offset + 4), 1, 0)
				if chk then chk.Visible = false end
				E.paint(lbl, "TextColor3", it.active and "Accent" or "Dim Text")
				E.paint(r, "BackgroundColor3", "Element")
				r.BackgroundTransparency = it.active and 0 or 1
				local b = E.hit(r)
				L.conn(b.MouseEnter, function()
					if not it.active then E.paint(lbl, "TextColor3", "Text", 0.08) end
					E.tween(r, { BackgroundTransparency = 0 }, 0.08)
				end)
				L.conn(b.MouseLeave, function()
					if not it.active then E.paint(lbl, "TextColor3", "Dim Text", 0.12) end
					E.tween(r, { BackgroundTransparency = it.active and 0 or 1 }, 0.12)
				end)
				L.conn(b.MouseButton1Click, function()
					L.popup:close(root)
					if it.fn then it.fn() end
				end)
			end
			-- (root and list size themselves: AutomaticSize Y in the design)
			root.AutomaticSize = Enum.AutomaticSize.Y
			list.AutomaticSize = Enum.AutomaticSize.Y
			root.Size = UDim2.fromOffset(math.max(root.Size.X.Offset, opts.width or 0), 0)
			return root
		end, { side = opts.side or "below", align = opts.align or "right", gap = opts.gap or 4 })
	end

	-- keybind mode menu: Hold / Toggle / Always, the current one in Accent
	function E.modeMenu(anchor, current, onPick)
		local items = {}
		for _, m in { "Hold", "Toggle", "Always" } do
			items[#items + 1] = { text = m, active = m == current, fn = function() onPick(m) end }
		end
		return E.menu(anchor, items)
	end

	-- a persistent Build.Popup (kept parked in L.store while closed): returns parts + fit()
	local function makePopup(iconName, title)
		local P = Build.Popup(E.layer())
		local root, content = part(P, "root"), part(P, "content")
		root.Visible = false
		if part(P, "title") then part(P, "title").Text = tostring(title) part(P, "title").TextTruncate = Enum.TextTruncate.AtEnd end
		local ic = part(P, "icon")
		if ic and iconName then local img = L.icon(iconName) if img and ic:IsA("ImageLabel") then ic.Image = img end end
		L.clearSamples(content)
		local lay = content:FindFirstChildOfClass("UIListLayout") or L.list(content, 0)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		local designH = root.Size.Y.Offset
		local padB = 8
		if content.Size.Y.Scale == 0 then padB = math.max(4, designH - (content.Position.Y.Offset + content.Size.Y.Offset)) end
		local auto = root.AutomaticSize ~= Enum.AutomaticSize.None
		local function fit()
			if auto then return end   -- the design's popup grows with its content by itself
			local h = math.ceil(lay.AbsoluteContentSize.Y / L.scaleOf(content))
			if h <= 0 and #content:GetChildren() > 1 then return end
			content.Size = UDim2.new(content.Size.X.Scale, content.Size.X.Offset, 0, h)
			root.Size = UDim2.new(root.Size.X.Scale, root.Size.X.Offset, 0, content.Position.Y.Offset + h + padB)
		end
		L.conn(lay:GetPropertyChangedSignal("AbsoluteContentSize"), fit)
		return P, root, content, fit
	end
	E.makePopup = makePopup

	-- ================================================================ toggle options popup ==================================
	-- toggle:Options() -> a section-like container (same element methods) shown in a popup opened by the sliders icon
	function E.optionsPopup(toggle, icon)
		local section = toggle.Section
		local P, root, content, fit = makePopup("sliders", tostring(toggle.Name) .. " Options")
		root.Name = "Options"
		local c = setmetatable({
			Name = tostring(toggle.Name) .. " Options", Page = section.Page, Window = section.Window, Frame = root, Content = content,
			Parts = P, IsPopup = true, Owner = toggle, Elements = {},
			Items = { Section = Library.Wrap(root), Content = Library.Wrap(content) }, Library = Library,
		}, { __index = Library })
		L.attachSectionMethods(c)
		function c:Open()
			if toggle.Disabled then return end
			fit()
			L.popup:open(icon, function() fit() return root end, { side = "right", gap = 10, offset = Vector2.new(0, -9), persist = true })
		end
		function c:Close() if L.popup:isOpen(root) then L.popup:close(root) end end
		function c:IsOpen() return L.popup:isOpen(root) end
		function c:SetTitle(t) local tl = part(P, "title") if tl then tl.Text = tostring(t) end end
		-- toggle:Keybind{} once the toggle has options: a "Keybind" row in here that switches the toggle (keybind list name = toggle name)
		function c:_ownerKeybind(d, owner)
			d = d or {}
			local K = Build.KeybindRow(content)
			local r, label, key = part(K, "root"), part(K, "label"), part(K, "key")
			E.fit({ key }, { label })
			local el = E.newElement(c, r, "Keybind", "Keybind")
			label.Text = tostring(field(d, "Label", "label") or "Keybind")
			local kb = E.makeKeybind({ keyLabel = key, name = field(d, "Name", "name") or owner.Name, data = d, owner = owner, el = el, anchor = key })
			E.rowButton(el)
			el._left = function() kb:Pick() end
			el._right = function() kb:OpenModeMenu() end
			local function paintLabel() E.paint(label, "TextColor3", kb.Toggled and "Bright Text" or "Text", 0.12) end
			table.insert(kb.Listeners, paintLabel)
			paintLabel()
			kb.Row = el
			owner.Keybinds = owner.Keybinds or {}
			table.insert(owner.Keybinds, kb)
			fit()
			return kb
		end
		fit()
		return c
	end

	-- ================================================================ colour picker ===========================================
	local HUE_SEQ = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)), ColorSequenceKeypoint.new(1 / 6, Color3.fromHSV(1 / 6, 1, 1)),
		ColorSequenceKeypoint.new(2 / 6, Color3.fromHSV(2 / 6, 1, 1)), ColorSequenceKeypoint.new(3 / 6, Color3.fromHSV(3 / 6, 1, 1)),
		ColorSequenceKeypoint.new(4 / 6, Color3.fromHSV(4 / 6, 1, 1)), ColorSequenceKeypoint.new(5 / 6, Color3.fromHSV(5 / 6, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
	})
	local animated = {}
	local animWired = false
	local function wireAnim()
		if animWired then return end
		animWired = true
		local last = 0
		L.conn(L.RunService.Heartbeat, function()
			local now = os.clock()
			if now - last < 1 / 30 then return end
			last = now
			for cp in animated do pcall(cp._step, now) end
		end)
	end
	local function clearGradients(f)
		for _, g in f:GetChildren() do if g:IsA("UIGradient") then g:Destroy() end end
	end
	local function cornerOf(f)
		local c = f:FindFirstChildOfClass("UICorner")
		return c and c.CornerRadius or UDim.new(0, 4)
	end

	-- E.colorpicker{ owner, swatch (Frame), data, name, el } -> cp: Set / Get / SetVisibility / Open / Close / SetAnimation
	function E.colorpicker(o)
		local Data = o.data or {}
		local flag = field(Data, "Flag", "flag") or E.nextFlag()
		local callback = field(Data, "Callback", "callback")
		local name = tostring(o.name or "Colour")
		local sw = o.swatch
		local fill = E.swatchFill(sw)
		local cp = { Flag = flag, Color = Color3.new(1, 1, 1), Alpha = 0, Hue = 0, Sat = 0, Val = 1, Swatch = sw, Items = { Swatch = sw }, Listeners = {} }
		local ui   -- built on first open
		if type(o.el) == "table" then   -- the owning row lists its pickers (el.Colorpickers[i])
			o.el.Colorpickers = o.el.Colorpickers or {}
			table.insert(o.el.Colorpickers, cp)
		end

		local function paintUI()
			if not ui then return end
			ui.sv.BackgroundColor3 = Color3.fromHSV(cp.Hue, 1, 1)
			ui.svCursor.Position = UDim2.new(cp.Sat, 0, 1 - cp.Val, 0)
			ui.hueCursor.Position = UDim2.new(0.5, 0, cp.Hue, 0)
			if not ui.hueCursorRing then ui.hueCursor.BackgroundColor3 = Color3.fromHSV(cp.Hue, 1, 1) end
			ui.alphaCursor.Position = UDim2.new(0.5, 0, cp.Alpha, 0)
			ui.alphaGrad.Color = ColorSequence.new(cp.Color, cp.Color:Lerp(E.color("Background"), 0.6))
			if not ui.hex:IsFocused() then
				ui.hex.Text = "#" .. cp.Color:ToHex():upper() .. (cp.Alpha > 0.004 and string.format("%02X", math.floor((1 - cp.Alpha) * 255 + 0.5)) or "")
			end
			local on = cp.Mode == "Rainbow"
			E.paint(ui.rainbow, "BackgroundColor3", on and "Accent" or "Active", 0.15)
			E.paint(ui.rainbowKnob, "BackgroundColor3", on and "Background" or "Faint Text", 0.15)
			local kw = ui.rainbowKnob.Size.X.Offset
			E.tween(ui.rainbowKnob, { Position = on and UDim2.new(1, -(kw + 2), 0.5, 0) or UDim2.new(0, 2, 0.5, 0) }, 0.15)
			E.paint(ui.rainbowLabel, "TextColor3", on and "Text" or "Dim Text", 0.15)
		end
		local function update(silent)
			cp.Color = Color3.fromHSV(cp.Hue, cp.Sat, cp.Val)
			fill.BackgroundColor3 = cp.Color
			fill.BackgroundTransparency = cp.Alpha * 0.8
			E.setFlag(flag, { HexValue = cp.Color:ToHex(), Color = cp.Color, Alpha = cp.Alpha, Flag = flag })
			paintUI()
			for _, l in cp.Listeners do task.spawn(l, cp.Color, cp.Alpha) end
			if not silent then E.call(callback, cp.Color, cp.Alpha) end
		end
		local function set(color, alpha, silent)
			if type(color) == "string" then
				local ok, c = pcall(Color3.fromHex, (color:gsub("#", ""):sub(1, 6)))
				if not ok then return end
				color = c
			end
			if typeof(color) ~= "Color3" then return end
			local h, s, v = color:ToHSV()
			-- a grey keeps the hue the picker had (the square keeps its colour)
			if s > 0.001 and v > 0.001 then cp.Hue = h end
			cp.Sat, cp.Val = s, v
			if alpha ~= nil then cp.Alpha = math.clamp(tonumber(alpha) or 0, 0, 1) end
			update(silent)
		end
		function cp:Set(c, a)
			if type(c) == "table" then set(c.Color or c.HexValue, c.Alpha) else set(c, a) end
		end
		function cp:Get() return cp.Color, cp.Alpha end
		function cp:SetVisibility(v) sw.Visible = v ~= false end
		function cp:SetDisabled(b) if o.el and o.el.SetDisabled then o.el:SetDisabled(b) end end

		-- Rainbow (old flag names kept: <flag>AnimationModeDropdown / AnimationSpeedSlider)
		local flagMode, flagSpeed = flag .. "AnimationModeDropdown", flag .. "AnimationSpeedSlider"
		cp.Speed = 0.2
		local before
		function cp._step(now)
			if cp.Mode == "Rainbow" then
				cp.Hue = (now * cp.Speed) % 1
				if cp.Sat < 0.05 then cp.Sat = 1 end
				if cp.Val < 0.05 then cp.Val = 1 end
				update(false)
			end
		end
		local function setMode(mode)
			if mode ~= "Rainbow" then mode = nil end
			if mode == cp.Mode then return end
			if mode then before = { cp.Hue, cp.Sat, cp.Val } end
			cp.Mode = mode
			E.setFlag(flagMode, mode)
			if mode then animated[cp] = true wireAnim() else
				animated[cp] = nil
				if before then cp.Hue, cp.Sat, cp.Val = before[1], before[2], before[3] update() end
			end
			paintUI()
		end
		function cp:SetAnimation(mode) setMode(mode) end
		function cp:SetRainbow(b) setMode(b and "Rainbow" or nil) end
		L.flag(flagMode, nil, setMode)
		L.flag(flagSpeed, cp.Speed, function(v) cp.Speed = math.clamp(tonumber(v) or 0.2, 0, 5) Library.Flags[flagSpeed] = cp.Speed end)

		-- the popup
		local root
		local function build()
			if ui then return root end
			local P, r, content, fit = makePopup("palette", name)
			root = r
			root.Name = "ColorPicker"
			local C = Build.ColorPicker(content)
			local u = {}
			for _, k in { "root", "sv", "svCursor", "hue", "hueCursor", "alpha", "alphaCursor", "hexLabel", "hex", "rainbowLabel", "rainbow", "rainbowKnob" } do
				u[k] = part(C, k)
			end
			u.root.LayoutOrder = 1
			-- square: hue colour + white (left) + black (bottom)
			local sv = u.sv
			clearGradients(sv)
			L.unbind(sv, "BackgroundColor3")
			for _, ch in sv:GetChildren() do if ch:IsA("GuiObject") and ch ~= u.svCursor then ch:Destroy() end end
			local white = L.new("Frame", { Name = "white", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), ZIndex = sv.ZIndex + 1 }, sv)
			L.new("UICorner", { CornerRadius = cornerOf(sv) }, white)
			L.new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, white)
			local black = L.new("Frame", { Name = "black", BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = sv.ZIndex + 2 }, sv)
			L.new("UICorner", { CornerRadius = cornerOf(sv) }, black)
			L.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, black)
			u.svCursor.AnchorPoint = Vector2.new(0.5, 0.5)
			u.svCursor.ZIndex = sv.ZIndex + 4
			u.svCursor.BackgroundTransparency = 1
			-- hue bar (top red, vertical)
			clearGradients(u.hue)
			L.unbind(u.hue, "BackgroundColor3")
			u.hue.BackgroundColor3 = Color3.new(1, 1, 1)
			u.hue.BackgroundTransparency = 0
			L.new("UIGradient", { Color = HUE_SEQ, Rotation = 90 }, u.hue)
			u.hueCursor.AnchorPoint = Vector2.new(0.5, 0.5)
			u.hueCursor.ZIndex = u.hue.ZIndex + 2
			L.unbind(u.hueCursor, "BackgroundColor3")
			-- alpha bar: the colour on top fading out downwards
			clearGradients(u.alpha)
			L.unbind(u.alpha, "BackgroundColor3")
			u.alpha.BackgroundColor3 = Color3.new(1, 1, 1)
			u.alpha.BackgroundTransparency = 0
			u.alphaGrad = L.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0, 0.55) }, u.alpha)
			u.alphaCursor.AnchorPoint = Vector2.new(0.5, 0.5)
			u.alphaCursor.ZIndex = u.alpha.ZIndex + 2
			-- hex: editable
			u.hex = E.toTextBox(u.hex, "Bright Text")
			u.hex.TextTruncate = Enum.TextTruncate.None
			L.conn(u.hex.FocusLost, function()
				local h = (u.hex.Text:gsub("[#%s]", ""))
				local a = cp.Alpha
				if #h == 8 then
					local n = tonumber(h:sub(7, 8), 16)
					if n then a = 1 - n / 255 end
					h = h:sub(1, 6)
				elseif #h == 3 then
					h = h:sub(1, 1):rep(2) .. h:sub(2, 2):rep(2) .. h:sub(3, 3):rep(2)
				end
				if #h == 6 and tonumber(h, 16) then setMode(nil) set(h, a) else paintUI() end
			end)
			-- rainbow toggle
			u.rainbowKnob.AnchorPoint = Vector2.new(0, 0.5)
			local rb = E.hit(u.rainbow)
			rb.Size = UDim2.new(1, 0, 1, 6)
			rb.Position = UDim2.fromOffset(0, -3)
			L.conn(rb.MouseButton1Click, function() setMode(cp.Mode ~= "Rainbow" and "Rainbow" or nil) end)
			-- drags (released anywhere)
			local function bindDrag(frame, apply)
				L.conn(frame.InputBegan, function(i)
					if not E.isClick(i) then return end
					E.drag(frame, apply, nil)
				end)
			end
			bindDrag(sv, function(p)
				cp.Sat = math.clamp((p.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1)
				cp.Val = 1 - math.clamp((p.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)
				if cp.Mode then setMode(nil) end
				update()
			end)
			bindDrag(u.hue, function(p)
				cp.Hue = math.clamp((p.Y - u.hue.AbsolutePosition.Y) / math.max(u.hue.AbsoluteSize.Y, 1), 0, 0.999)
				if cp.Mode then setMode(nil) end
				update()
			end)
			bindDrag(u.alpha, function(p)
				cp.Alpha = math.clamp((p.Y - u.alpha.AbsolutePosition.Y) / math.max(u.alpha.AbsoluteSize.Y, 1), 0, 1)
				update()
			end)
			ui = u
			paintUI()
			fit()
			return root
		end
		function cp:Open()
			if o.el and o.el.Disabled then return end
			L.popup:open(sw, function() return build() end, { side = "right", gap = 10, offset = Vector2.new(0, -9), persist = true })
		end
		function cp:Close() if root and L.popup:isOpen(root) then L.popup:close(root) end end
		-- right click: copy / paste (shared clipboard + the system clipboard as #RRGGBB)
		function cp:OpenMenu()
			E.menu(sw, {
				{ text = "Copy", fn = function()
					Library.ColorClipboard = { cp.Color, cp.Alpha }
					pcall(function() (setclipboard or toclipboard)("#" .. cp.Color:ToHex():upper()) end)
				end },
				{ text = "Paste", fn = function()
					local c = Library.ColorClipboard
					if c then setMode(nil) set(c[1], c[2]) end
				end },
			})
		end
		if o.el then E.addHot(o.el, sw, function() cp:Open() end, function() cp:OpenMenu() end) end
		E.onUnload(function() animated[cp] = nil end)

		local default = field(Data, "Default", "default", "Color", "color") or Color3.new(1, 1, 1)
		if type(default) == "table" then default = default.Color or default.HexValue end
		E.flag(flag, { HexValue = "ffffff", Color = Color3.new(1, 1, 1), Alpha = 0, Flag = flag }, function(v)
			if type(v) == "table" then set(v.Color or v.HexValue, v.Alpha) else set(v, nil) end
		end)
		set(default, field(Data, "Alpha", "alpha") or 0)
		return cp
	end

	-- ================================================================ dropdown list ===========================================
	-- E.dropdownList(dd, box) -> { close, refresh, rebuild } or nil (dd: Store, _pick, _setOpenLook, Searchable, MaxSize)
	function E.dropdownList(dd, box)
		local st = dd.Store
		local h = {}
		local rootRef
		local opened = L.popup:open(box, function(host)
			local P = Build.DropdownList(host)
			local root, list = part(P, "root"), part(P, "list")
			rootRef = root
			L.clearSamples(list)
			local lay = list:FindFirstChildOfClass("UIListLayout") or L.list(list, 2)
			lay.SortOrder = Enum.SortOrder.LayoutOrder
			-- the box's design width (the popup carries the same DPI scale as the menu)
			root.Size = UDim2.fromOffset(math.floor(box.AbsoluteSize.X / L.scaleOf(box) + 0.5), 0)
			root.AutomaticSize = Enum.AutomaticSize.Y
			list.AutomaticSize = Enum.AutomaticSize.Y
			list.Size = UDim2.new(1, list.Position.X.Offset * -2, 0, 0)
			local query = ""
			-- search field (Search = true, or a long list)
			if dd:Searchable() then
				local sf = L.new("Frame", { Name = "search", LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 22), Theme = { BackgroundColor3 = "Element" } }, list)
				L.corner(sf, 5)
				L.stroke(sf, "Border")
				local tb = L.new("TextBox", { BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), FontFace = E.font("Medium"),
					TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, PlaceholderText = "Search...", Text = "", ClearTextOnFocus = false,
					Theme = { TextColor3 = "Text", PlaceholderColor3 = "Faint Text" } }, sf)
				L.conn(tb:GetPropertyChangedSignal("Text"), function() query = tb.Text:lower() if h.filter then h.filter() end end)
				task.defer(function() pcall(function() tb:CaptureFocus() end) end)
			end
			local ROW, GAP = 22, 2
			local scroll = L.new("ScrollingFrame", {
				Name = "options", LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), ScrollBarThickness = 2,
				CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
				Theme = { ScrollBarImageColor3 = "Accent Dim" }, ScrollBarImageTransparency = 0.2,
			}, list)
			L.list(scroll, GAP)
			local rows = {}
			local function paint(t)
				for n, r in rows do
					local sel = st.selected(n)
					E.paint(r.label, "TextColor3", sel and "Accent" or (r.hover and "Text" or "Dim Text"), t)
					if r.check then E.glyph(r.check, sel, t) end
					E.tween(r.root, { BackgroundTransparency = (sel or r.hover) and 0 or 1 }, t or 0)
				end
			end
			local function size()
				local n = 0
				for _, r in rows do if r.root.Visible then n += 1 end end
				local hgt = math.max(n * (ROW + GAP) - GAP, 0)
				scroll.Size = UDim2.new(1, 0, 0, math.min(hgt, dd.MaxSize or 160))
				scroll.ScrollBarThickness = hgt > (dd.MaxSize or 160) and 3 or 0
			end
			h.filter = function()
				for n, r in rows do r.root.Visible = query == "" or n:lower():find(query, 1, true) ~= nil end
				size()
			end
			h.rebuild = function()
				for _, r in rows do r.root:Destroy() end
				table.clear(rows)
				for i, n in st.order do
					local O = Build.DropdownOption(scroll)
					local r = { root = part(O, "root"), label = part(O, "label"), check = part(O, "check") }
					r.root.LayoutOrder = i
					r.root.Size = UDim2.new(1, 0, 0, ROW)
					E.fit({ r.check }, { r.label })
					r.label.Text = n
					r.label.TextTruncate = Enum.TextTruncate.AtEnd
					E.paint(r.root, "BackgroundColor3", "Element")
					if r.check then E.glyphColor(r.check, "Accent") end
					local b = E.hit(r.root)
					L.conn(b.MouseEnter, function() r.hover = true paint(0.08) end)
					L.conn(b.MouseLeave, function() r.hover = false paint(0.12) end)
					L.conn(b.MouseButton1Click, function() dd:_pick(n) end)
					rows[n] = r
				end
				paint()
				h.filter()
			end
			h.refresh = function() paint(0.12) end
			h.rebuild()
			dd:_setOpenLook(true)
			return root, function()
				dd:_setOpenLook(false)
				if dd._list == h then dd._list = nil end
			end
		end, { side = "below", gap = 4 })
		if not opened then return nil end
		h.close = function() if rootRef then L.popup:close(rootRef) end end
		return h
	end
end


-- ===== runtime/window.lua =====
-- otterhook lib runtime: Window / Page / Section, sidebar + header sub-tabs, search, settings page.
-- Library:Window{Name, Size, AutoLoad, TagGame, Title} -> window
--   window:Page{Name, Icon, Category, SubName, Columns} -> page   (Category = sidebar entry, Page = sub-tab in the header)
--   page:Section{Name, Side, Icon, Collapsed} -> section (elements come from L.attachSectionMethods, runtime/elements.lua)
--   window:SettingsPage(name) -> page
L.bindBuild(Build or L.Build)

do
	local field = L.field
	local WindowClass = setmetatable({}, { __index = Library })
	WindowClass.__index = WindowClass
	local PageClass = setmetatable({}, { __index = Library })
	PageClass.__index = PageClass
	L.WindowClass, L.PageClass = WindowClass, PageClass

	local SECTION_GAP = 10

	-- a container whose design layout is replaced by ours: the design's UIListLayout is removed (its padding kept),
	-- an inner list frame gets the items so a highlight frame can sit in the container outside the layout
	local function innerList(container, dir, fallbackPad)
		local old = container:FindFirstChildOfClass("UIListLayout")
		local pad = old and old.Padding.Offset or fallbackPad
		if old then old:Destroy() end
		local oldPad = container:FindFirstChildOfClass("UIPadding")
		local list = L.new("Frame", { Name = "items", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = container.ZIndex + 2 }, container)
		if oldPad then oldPad.Parent = list end
		L.list(list, pad, dir, dir == Enum.FillDirection.Horizontal and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Center,
			dir == Enum.FillDirection.Horizontal and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top)
		return list
	end

	-- the highlight that slides to the active item (bg Active, r6)
	local function highlight(container, radius)
		local h = L.new("Frame", { Name = "highlight", ZIndex = container.ZIndex + 1, Visible = false, Theme = { BackgroundColor3 = "Active" } }, container)
		L.corner(h, radius or 6)
		local target
		local function place(instant)
			if not (target and target.Parent and target.Visible) then h.Visible = false return end
			local k = L.scaleOf(container)
			local pos = (target.AbsolutePosition - container.AbsolutePosition) / k
			local cp = container:FindFirstChildOfClass("UIPadding")
			if cp then pos = pos - Vector2.new(cp.PaddingLeft.Offset, cp.PaddingTop.Offset) end
			local size = target.AbsoluteSize / k
			local goal = { Position = UDim2.fromOffset(pos.X, pos.Y), Size = UDim2.fromOffset(size.X, size.Y) }
			if h.Visible and h.Position == goal.Position and h.Size == goal.Size then return end
			if instant or not h.Visible then
				h.Position, h.Size = goal.Position, goal.Size
				h.Visible = true
			else
				L.tween(h, goal, 0.2, Enum.EasingStyle.Quint)
			end
		end
		local conns = {}
		return {
			frame = h,
			set = function(inst, instant)
				for _, c in conns do c:Disconnect() end
				table.clear(conns)
				target = inst
				-- (not L.conn: these are swapped on every selection and die with the instance)
				if inst then
					table.insert(conns, inst:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() place(true) end))
					table.insert(conns, inst:GetPropertyChangedSignal("AbsolutePosition"):Connect(function() place(false) end))
				end
				place(instant)
				task.defer(place, instant)
			end,
			refresh = function() place(true) end,
		}
	end

	-- ===== Window =====
	function Library:Window(Data)
		Data = Data or {}
		local B = L.Build
		assert(B and B.Window, "otterhook lib: generated builders are missing")
		local W = B.Window(L.gui)
		local root = L.root(W)
		root.AnchorPoint = Vector2.new(0, 0)
		local size = field(Data, "Size")
		if typeof(size) == "UDim2" then root.Size = size elseif typeof(size) == "Vector2" then root.Size = UDim2.fromOffset(size.X, size.Y) end
		local window = setmetatable({
			Name = tostring(field(Data, "Name") or "Otterhook"), Pages = {}, Categories = {}, CategoryMap = {}, SearchItems = {}, Sections = {},
			IsOpen = Library.Open, Library = Library, _W = W, Root = root, Items = {}, FadeWith = {},
		}, WindowClass)
		window.Items.Outline = Library.Wrap(root)
		table.insert(Library.Windows, window)
		local nth = #Library.Windows

		-- title + subtitle
		local title = field(Data, "Title") or window.Name
		title = tostring(title):gsub("%.xyz$", ""):gsub("%.cc$", "")
		if W.title then W.title.Text = title end
		if W.logoIcon then local img = Library.Logo() if img then W.logoIcon.Image = img end end
		if W.subtitle then
			local given = field(Data, "TagGame") or Library.TagGame
			W.subtitle.Text = given and tostring(given) or (Library.GameName or "Roblox")
			W.subtitle.TextTruncate = Enum.TextTruncate.AtEnd
			if not given then L.gameName(function(n) if W.subtitle.Parent then W.subtitle.Text = n end end) end
		end
		if W.title then W.title.TextTruncate = Enum.TextTruncate.AtEnd end

		-- footer: avatar (headshot over the initial), display name, tier
		local lp = L.LocalPlayer
		if W.userName then W.userName.Text = lp and lp.DisplayName or "Player" W.userName.TextTruncate = Enum.TextTruncate.AtEnd end
		if W.userTier then W.userTier.Text = tostring(Library.Tier or "Lifetime") end
		window.SetTier = function(_, t) Library.Tier = t if W.userTier then W.userTier.Text = tostring(t or "Lifetime") end end
		if W.avatarText then W.avatarText.Text = string.upper(string.sub(lp and lp.DisplayName or "U", 1, 1)) end
		-- footer geometry from the video: avatar left on the nav card's edge, 19 px above the window bottom,
		-- name + tier as one block centred on the avatar, text starting under the nav labels
		if W.footer and W.avatar then
			local fh = W.footer.Size.Y.Offset
			local navX = W.nav and W.nav.Position.X.Offset or 10
			local ay = fh - 19 - 22
			W.avatar.Size = UDim2.fromOffset(22, 22)
			W.avatar.Position = UDim2.fromOffset(navX + 1, ay)
			local tx = navX + 1 + 22 + 12
			if W.userName then W.userName.Position = UDim2.fromOffset(tx, ay - 1) W.userName.Size = UDim2.fromOffset(152 - tx - 8, 12) end
			if W.userTier then W.userTier.Position = UDim2.fromOffset(tx, ay + 11) W.userTier.Size = UDim2.fromOffset(152 - tx - 8, 12) end
		end
		if W.avatar and lp then
			local img = L.new("ImageLabel", {
				Name = "headshot", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = W.avatar.ZIndex + 2,
				Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(math.max(lp.UserId, 1)),
			}, W.avatar)
			L.new("UICorner", { CornerRadius = UDim.new(1, 0) }, img)
		end

		-- sidebar nav
		L.clearSamples(W.nav)
		window._navList = innerList(W.nav, Enum.FillDirection.Vertical, 2)
		window._navHL = highlight(W.nav, 6)
		-- the nav card hugs its entries instead of running down to the footer
		do
			local navList, lay = window._navList, window._navList:FindFirstChildOfClass("UIListLayout")
			local pad = navList:FindFirstChildOfClass("UIPadding")
			local maxH = W.nav.Size.Y.Offset
			local function fitNav()
				local k = L.scaleOf(W.nav)
				local h = lay.AbsoluteContentSize.Y / k
				if pad then h += pad.PaddingTop.Offset + pad.PaddingBottom.Offset else h += 8 end
				h = math.clamp(math.ceil(h), 40, math.max(maxH, 40))
				W.nav.Size = UDim2.new(W.nav.Size.X.Scale, W.nav.Size.X.Offset, 0, h)
			end
			if lay then lay:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitNav) task.defer(fitNav) end
		end

		-- header sub-tabs: a segmented control that hugs its segments
		L.clearSamples(W.tabs)
		-- only one category row is visible at a time and the highlight must not be laid out as a segment
		do local lay = W.tabs:FindFirstChildOfClass("UIListLayout") if lay then lay:Destroy() end end
		W.tabs.AutomaticSize = Enum.AutomaticSize.X
		W.tabs.Size = UDim2.new(0, 0, W.tabs.Size.Y.Scale, W.tabs.Size.Y.Offset)
		window._tabsHL = highlight(W.tabs, 6)

		-- search: a real TextBox in place of the design's text
		do
			local host = W.search or W.searchBox
			local label = W.searchBox
			local box
			if label and label:IsA("TextBox") then
				box = label
			else
				box = L.new("TextBox", {
					Name = "query", BackgroundTransparency = 1, ClearTextOnFocus = false, Text = "", TextXAlignment = Enum.TextXAlignment.Left,
					FontFace = label and label.FontFace or Library.Font, TextSize = label and label.TextSize or 11,
					Position = label and label.Position or UDim2.fromOffset(10, 0), Size = label and label.Size or UDim2.new(1, -20, 1, 0),
					ZIndex = (label and label.ZIndex or host.ZIndex) + 1, ClipsDescendants = true,
					Theme = { TextColor3 = "Text", PlaceholderColor3 = "Faint Text" },
				}, label and label.Parent or host)
				if label then label.Visible = false end
			end
			box.ClearTextOnFocus = false
			box.PlaceholderText = "Search for 0 functions..."
			box.Text = ""
			L.theme(box, "PlaceholderColor3", "Faint Text")
			L.theme(box, "TextColor3", "Text")
			window._searchBox = box
			window.Items.SearchBox = Library.Wrap(box)
			local stroke = host and host:FindFirstChildOfClass("UIStroke")
			L.conn(box.Focused, function() if stroke then L.themeTween(stroke, "Color", "Border Light", 0.15) end end)
			L.conn(box.FocusLost, function() if stroke then L.themeTween(stroke, "Color", "Border", 0.2) end end)
			local typeScale = L.new("UIScale", { Scale = 1 }, host or box)
			L.conn(box.Focused, function() L.tween(typeScale, { Scale = 1.03 }, 0.18, Enum.EasingStyle.Back) end)
			L.conn(box.FocusLost, function() L.tween(typeScale, { Scale = 1 }, 0.2, Enum.EasingStyle.Quint) end)
			L.conn(box:GetPropertyChangedSignal("Text"), function()
				-- the new character settles in (text nudges 2 px and fades from 40 %), the results fold right after
				box.TextTransparency = 0.4
				L.tween(box, { TextTransparency = 0 }, 0.16)
				window:Search(box.Text)
			end)
		end

		-- gear -> settings page
		if W.gear then
			local b = L.click(W.gear, function() window:OpenSettings() end)
			L.hover(b, function() if W.gearIcon then L.themeTween(W.gearIcon, "ImageColor3", "Bright Text", 0.12) end end,
				function() if W.gearIcon then L.themeTween(W.gearIcon, "ImageColor3", "Dim Text", 0.18) end end)
		end

		-- the section columns: geometry from the design's left / right, then they are hidden (every page has its own columns)
		do
			local l, r = W.left, W.right
			local pad, top, gap = 11, 0, 12
			if l then
				pad, top = l.Position.X.Offset, l.Position.Y.Offset
				if r and r.Position.X.Scale == 0 and l.Size.X.Scale == 0 then gap = r.Position.X.Offset - (l.Position.X.Offset + l.Size.X.Offset) end
				l.Visible = false
				L.clearSamples(l)
			end
			if r then r.Visible = false L.clearSamples(r) end
			window._colGeom = { pad = math.max(pad, 0), top = math.max(top, 0), gap = (gap > 0 and gap < 60) and gap or 12 }
		end

		-- drag: sidebar, header and the window's own edges (not the sections)
		local function canStart() return not (W.columns and L.isMouseOver(W.columns)) end
		L.drag(root, root, { canStart = canStart })
		if W.sidebar then L.drag(W.sidebar, root) end
		if W.header then L.drag(W.header, root, { canStart = function() return not L.isMouseOver(W.tabs) and not (W.search and L.isMouseOver(W.search)) end }) end

		L.panel(root, { name = "window", menu = true })
		if L.placePanel then L.placePanel("window", root, nth) end
		-- side panels made before the first window (keybind list, watermark, music) move next to it
		if L.placePanel and (nth or 1) == 1 then
			for _, p in L.panels do
				if p.name ~= "window" and not p.moved then L.placePanel(p.name, p.frame) end
			end
		end
		root.Visible = Library.Open
		if nth == 1 then task.defer(function() if Library.Alive then L.reveal(0.6) end end) end

		-- auto load once (the script builds its elements in the same frame)
		if not L.autoQueued and field(Data, "AutoLoad") ~= false then
			L.autoQueued = true
			task.delay(0.75, function() if Library.Alive and Library.RunAutoload then Library:RunAutoload() end end)
		end
		return window
	end

	function WindowClass:SetOpen(b) L.setOpen(b) end
	function WindowClass:Refit() end
	function WindowClass:SetTitle(t) if self._W.title then self._W.title.Text = tostring(t) end end
	function WindowClass:SetSubtitle(t) if self._W.subtitle then self._W.subtitle.Text = tostring(t) end end

	-- ===== categories (sidebar entries) =====
	local function newCategory(window, name, icon)
		local B = L.Build
		local cat = { Name = name, Pages = {}, Window = window }
		local P = B.NavItem(window._navList)
		local root = L.root(P)
		root.LayoutOrder = #window.Categories + 1
		root.BackgroundTransparency = 1
		cat.Nav, cat.Root, cat.Label, cat.Icon = P, root, P.label, P.icon
		if P.label then P.label.Text = tostring(name) P.label.TextTruncate = Enum.TextTruncate.AtEnd end
		if P.icon then
			local img = L.icon(icon) or L.icon(name)
			if img then P.icon.Image = img end
		end
		-- the sub-tabs of this category live in their own row inside the header track
		cat.Tabs = L.new("Frame", { Name = "tabs", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), Visible = false, ZIndex = window._W.tabs.ZIndex + 2 }, window._W.tabs)
		L.list(cat.Tabs, 0, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		L.pad(cat.Tabs, 3, 3, 0, 0)
		local hit = L.click(root, function() window:SelectPage(cat.Last or cat.Pages[1]) end)
		L.hover(hit, function()
			if window.CurrentCategory ~= cat then
				if P.label then L.themeTween(P.label, "TextColor3", "Text", 0.12) end
				if P.icon then L.themeTween(P.icon, "ImageColor3", "Dim Text", 0.12) end
			end
		end, function()
			if window.CurrentCategory ~= cat then
				if P.label then L.themeTween(P.label, "TextColor3", "Dim Text", 0.18) end
				if P.icon then L.themeTween(P.icon, "ImageColor3", "Faint Text", 0.18) end
			end
		end)
		if P.label then L.theme(P.label, "TextColor3", "Dim Text") end
		if P.icon then L.theme(P.icon, "ImageColor3", "Faint Text") end
		table.insert(window.Categories, cat)
		window.CategoryMap[name] = cat
		return cat
	end

	-- ===== Page =====
	function WindowClass:Page(Data)
		Data = Data or {}
		local window = self
		local B = L.Build
		local W = window._W
		local name = tostring(field(Data, "Name") or "Page")
		local catName = field(Data, "Category")
		local columns = math.clamp(tonumber(field(Data, "Columns")) or 2, 1, 4)
		local cat
		if catName ~= nil then
			cat = window.CategoryMap[tostring(catName)] or newCategory(window, tostring(catName), field(Data, "Icon"))
			if field(Data, "Icon") and cat.Icon and not cat.IconSet then
				local img = L.icon(field(Data, "Icon")) if img then cat.Icon.Image = img cat.IconSet = true end
			end
		else
			cat = newCategory(window, name, field(Data, "Icon"))
		end

		local holder = L.new("Frame", { Name = "page", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = W.columns.ZIndex + 1 }, W.columns)
		local page = setmetatable({
			Name = name, Window = window, Category = cat, Columns = columns, ColumnsData = {}, ColumnFrames = {}, Sections = {}, Holder = holder,
			Items = { Page = Library.Wrap(holder) }, Library = Library, Subs = {},
		}, PageClass)

		local g = window._colGeom
		local total = 2 * g.pad + (columns - 1) * g.gap
		for i = 1, columns do
			local col = L.new("ScrollingFrame", {
				Name = "column" .. i, BackgroundTransparency = 1, ScrollBarThickness = 2, ScrollingDirection = Enum.ScrollingDirection.Y,
				AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ElasticBehavior = Enum.ElasticBehavior.Never,
				ScrollBarImageTransparency = 0.3, ZIndex = holder.ZIndex,
				Size = UDim2.new(1 / columns, -total / columns, 1, -g.top),
				Theme = { ScrollBarImageColor3 = "Accent Dim" },
			}, holder)
			-- x of column i = pad + (i-1) * (width + gap), width = 1/n - total/n  ->  the offsets above
			col.Position = UDim2.new((i - 1) / columns, g.pad + (i - 1) * (g.gap - total / columns), 0, g.top)
			L.list(col, SECTION_GAP)
			L.pad(col, 1, 1, 1, g.pad)
			page.ColumnFrames[i] = col
			page.ColumnsData[i] = Library.Wrap(col)
		end

		-- the sub-tab segment
		local S = B.SubTab(cat.Tabs)
		local sroot = L.root(S)
		local h = sroot.Size.Y.Offset
		local trackH = W.tabs.AbsoluteSize.Y / L.scaleOf(W.tabs)
		if trackH <= 0 then trackH = W.tabs.Size.Y.Offset end
		if h <= 0 or h > trackH - 4 then h = math.max(trackH - 6, 16) end
		sroot.BackgroundTransparency = 1
		sroot.AutomaticSize = Enum.AutomaticSize.X
		sroot.Size = UDim2.new(0, 0, 0, h)
		sroot.LayoutOrder = #cat.Pages + 1
		for _, c in sroot:GetChildren() do if c:IsA("UIPadding") then c:Destroy() end end
		L.pad(sroot, 12, 12, 0, 0)
		if S.label then
			S.label.Text = tostring(field(Data, "SubName") or name)
			S.label.AutomaticSize = Enum.AutomaticSize.X
			S.label.Size = UDim2.new(0, 0, 1, 0)
			S.label.Position = UDim2.new(0, 0, 0, 0)
			S.label.AnchorPoint = Vector2.new(0, 0)
			S.label.TextXAlignment = Enum.TextXAlignment.Center
			L.theme(S.label, "TextColor3", "Dim Text")
		end
		page.SubTab, page.SubRoot, page.SubLabel = S, sroot, S.label
		page.Items.Inactive = Library.Wrap(sroot)
		local hit = L.click(sroot, function() window:SelectPage(page) end)
		L.hover(hit, function() if window.Current ~= page and S.label then L.themeTween(S.label, "TextColor3", "Text", 0.12) end end,
			function() if window.Current ~= page and S.label then L.themeTween(S.label, "TextColor3", "Dim Text", 0.18) end end)

		table.insert(cat.Pages, page)
		table.insert(window.Pages, page)
		if not window.Current then window:SelectPage(page, true) end
		return page
	end

	-- shows a page: its category lights up in the sidebar, its row of sub-tabs shows, the page slides in
	function WindowClass:SelectPage(page, instant)
		if not page then return end
		local window = self
		local cat = page.Category
		local prevCat = window.CurrentCategory
		window.Current, window.CurrentCategory = page, cat
		cat.Last = page
		for _, c in window.Categories do
			local on = c == cat
			c.Tabs.Visible = on
			if c.Label then L.themeTween(c.Label, "TextColor3", on and "Bright Text" or "Dim Text", instant and 0 or 0.18) end
			if c.Icon then L.themeTween(c.Icon, "ImageColor3", on and "Bright Text" or "Faint Text", instant and 0 or 0.18) end
		end
		window._navHL.set(cat.Root, instant)
		for _, p in window.Pages do
			if p.Category == cat and p.SubLabel then L.themeTween(p.SubLabel, "TextColor3", p == page and "Bright Text" or "Dim Text", instant and 0 or 0.15) end
		end
		window._tabsHL.set(page.SubRoot, instant or prevCat ~= cat)
		for _, p in window.Pages do
			if p ~= page then p.Holder.Visible = false end
		end
		if not page.Holder.Visible then
			page.Holder.Visible = true
			if not instant and Library.Animations ~= false then
				page.Holder.Position = UDim2.fromOffset(0, 8)
				L.tween(page.Holder, { Position = UDim2.fromOffset(0, 0) }, 0.22, Enum.EasingStyle.Quint)
			else
				page.Holder.Position = UDim2.fromOffset(0, 0)
			end
		end
		if page.OnSelect then L.safe(page.OnSelect) end
	end

	function PageClass:Select() self.Window:SelectPage(self) end
	function PageClass:Turn(b) if b then self.Window:SelectPage(self, true) end end
	function PageClass:SubPage(Data)
		Data = table.clone(Data or {})
		Data.Category = self.Category.Name
		return self.Window:Page(Data)
	end

	-- ===== Section =====
	function PageClass:Section(Data)
		Data = Data or {}
		if type(Data) == "string" then Data = { Name = Data } end
		local page = self
		local B = L.Build
		local name = tostring(field(Data, "Name") or "Section")
		local side = math.clamp(tonumber(field(Data, "Side")) or 1, 1, page.Columns)
		local col = page.ColumnFrames[side]
		local P = B.Section(col)
		local root = L.root(P)
		root.Size = UDim2.new(1, 0, 0, root.Size.Y.Offset)
		root.LayoutOrder = #page.Sections + 1
		if P.title then P.title.Text = name end
		-- header: icon and title share one centre line, same inset as the rows below (video: 13 px from the top)
		if P.icon and P.title then
			local cy = 14
			P.icon.AnchorPoint = Vector2.new(0, 0.5)
			P.icon.Position = UDim2.new(0, 10, 0, cy)
			P.title.AnchorPoint = Vector2.new(0, 0.5)
			P.title.Size = UDim2.new(1, -66, 0, 14)
			P.title.Position = UDim2.new(0, 10 + P.icon.Size.X.Offset + 7, 0, cy)
		end
		local icon = field(Data, "Icon")
		if icon and P.icon then local img = L.icon(icon) if img then P.icon.Image = img end end
		local content = P.content
		L.clearSamples(content)
		local layout = content:FindFirstChildOfClass("UIListLayout") or L.list(content, 0)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		local designH = root.Size.Y.Offset
		local padB = 10
		if content.Size.Y.Scale == 0 then padB = math.max(6, designH - (content.Position.Y.Offset + content.Size.Y.Offset)) end
		content.Size = UDim2.new(content.Size.X.Scale, content.Size.X.Offset, 0, 0)

		local section = setmetatable({
			Name = name, Page = page, Window = page.Window, Frame = root, Content = content, Header = P.header, Parts = P, Collapsed = false,
			Items = { Section = Library.Wrap(root), Content = Library.Wrap(content) }, Library = Library, Side = side,
		}, { __index = Library })
		-- the card follows its rows (set by hand: AutomaticSize would also count things that stick out)
		local function fit()
			local k = L.scaleOf(content)
			local h = math.ceil(layout.AbsoluteContentSize.Y / k)
			content.Size = UDim2.new(content.Size.X.Scale, content.Size.X.Offset, 0, h)
			local headerBottom = P.header and (P.header.Position.Y.Offset + P.header.Size.Y.Offset) or content.Position.Y.Offset
			local sz
			if section.Collapsed then
				sz = UDim2.new(1, 0, 0, headerBottom + math.min(padB, 10))
			else
				sz = UDim2.new(1, 0, 0, content.Position.Y.Offset + h + (h > 0 and padB or math.min(padB, 6)))
			end
			if not (L.foldTarget and L.foldTarget(section, sz)) then root.Size = sz end
		end
		L.conn(layout:GetPropertyChangedSignal("AbsoluteContentSize"), fit)
		section.Fit = fit
		function section:SetCollapsed(b)
			section.Collapsed = b and true or false
			content.Visible = not section.Collapsed
			fit()
		end
		function section:SetName(t) section.Name = tostring(t) if P.title then P.title.Text = section.Name end end
		function section:SetVisibility(b) root.Visible = b and true or false end
		fit()
		if field(Data, "Collapsed") then section:SetCollapsed(true) end
		table.insert(page.Sections, section)
		table.insert(page.Window.Sections, section)
		if type(L.attachSectionMethods) == "function" then
			L.attachSectionMethods(section)
		else
			L.warn("L.attachSectionMethods is missing (runtime/elements.lua)")
		end
		return section
	end

	-- ===== search =====
	-- L.searchChanged(window): the placeholder counts the registered functions (deferred, once per frame)
	function L.searchChanged(window)
		if window._searchQueued then return end
		window._searchQueued = true
		task.defer(function()
			window._searchQueued = false
			local n = 0
			for _, it in window.SearchItems do if it.root.Parent then n += 1 end end
			if window._searchBox then window._searchBox.PlaceholderText = ("Search for %d functions..."):format(n) end
			if window._query and window._query ~= "" then window:Search(window._query) end
		end)
	end

	-- smooth show / hide for search: a row or section folds its height to 0 (clipped) and fades out, or unfolds back.
	-- Each call bumps a token so a late tween from an older keystroke never wins.
	local FOLD_T = 0.2
	local folding = {}
	local foldConn
	local function natural(obj, frame)
		local sv = obj._foldSaved
		if sv.auto == Enum.AutomaticSize.None or sv.auto == Enum.AutomaticSize.X then return sv.size.Y.Offset end
		return sv.measured or sv.size.Y.Offset
	end
	local function finish(obj, f)
		local frame, sv = f.frame, obj._foldSaved
		folding[obj] = nil
		if not f.show then frame.Visible = false end
		if sv then frame.AutomaticSize, frame.ClipsDescendants, frame.Size = sv.auto, sv.clip, sv.size end
		obj._foldSaved = nil
	end
	local function step()
		local now = os.clock()
		local any = false
		for obj, f in folding do
			any = true
			local p = math.clamp((now - f.t0) / FOLD_T, 0, 1)
			local e = 1 - (1 - p) ^ 4
			local to = f.show and natural(obj, f.frame) or 0
			local h = f.from + (to - f.from) * e
			local sv = obj._foldSaved
			f.frame.Size = UDim2.new(sv.size.X.Scale, sv.size.X.Offset, 0, h)
			if p >= 1 then finish(obj, f) end
		end
		if not any and foldConn then foldConn:Disconnect() foldConn = nil end
	end
	-- fold(obj, frame, show, instant): obj keeps the state (a search item or a section); frame is what folds
	local function fold(obj, frame, show, instant)
		local cur = folding[obj]
		local k = L.scaleOf(frame)
		local fromH = frame.Visible and frame.AbsoluteSize.Y / k or 0
		if not obj._foldSaved then
			obj._foldSaved = { auto = frame.AutomaticSize, clip = frame.ClipsDescendants, size = frame.Size }
			if show then obj._foldSaved.measured = obj._lastH end
		end
		if not show then obj._lastH = (cur and obj._lastH) or fromH end
		if show and not frame.Visible then fromH = 0 end
		if instant or Library.Animations == false then
			finish(obj, { frame = frame, show = show })
			frame.Visible = show and true or false
			return
		end
		frame.AutomaticSize = Enum.AutomaticSize.None
		frame.ClipsDescendants = true
		frame.Visible = true
		folding[obj] = { frame = frame, show = show, from = fromH, t0 = os.clock() }
		step()
		if not foldConn then foldConn = L.RunService.RenderStepped:Connect(step) end
	end
	-- a section whose rows change while it folds keeps folding toward its new height
	function L.foldTarget(obj, size)
		if obj._foldSaved then obj._foldSaved.size = size return true end
		return false
	end
	L.fold = fold

	function WindowClass:Search(query)
		local window = self
		query = string.lower(tostring(query or ""))
		local instant = window._query == nil
		window._query = query
		local searching = query ~= ""
		local secHas, secName, pageHas = {}, {}, {}
		for _, s in window.Sections do secName[s] = searching and string.find(string.lower(s.Name), query, 1, true) ~= nil end
		for i = #window.SearchItems, 1, -1 do
			local it = window.SearchItems[i]
			if not it.root.Parent then
				table.remove(window.SearchItems, i)
			else
				-- registered with the page only: find the section the row sits in
				if not it.section then
					for _, sec in window.Sections do
						if it.root:IsDescendantOf(sec.Frame) then it.section = sec it.page = sec.Page break end
					end
				end
				local match = (not searching) or (it.section and secName[it.section]) or string.find(string.lower(it.name), query, 1, true) ~= nil
				if searching and not match then
					if not it.hidden then it.hidden = true fold(it, it.root, false, instant) end
				elseif it.hidden then
					it.hidden = false
					fold(it, it.root, true, instant)
				end
				if searching and match then
					if it.section then secHas[it.section] = true end
					if it.page then pageHas[it.page] = true end
				end
			end
		end
		for _, s in window.Sections do
			local show = (not searching) or secHas[s] or secName[s]
			if not show and not s._searchHidden then s._searchHidden = true fold(s, s.Frame, false, instant)
			elseif show and s._searchHidden then s._searchHidden = false fold(s, s.Frame, true, instant) end
			if searching and show then pageHas[s.Page] = true end
		end
		-- pages and categories with nothing to show fade back; the open page moves to the first page with a match
		local catHas, first = {}, nil
		for _, p in window.Pages do
			local has = (not searching) or pageHas[p] == true
			if has then catHas[p.Category] = true if not first then first = p end end
			if p.SubLabel then L.tween(p.SubLabel, { TextTransparency = has and 0 or 0.6 }, 0.15) end
		end
		for _, c in window.Categories do
			local has = (not searching) or catHas[c] == true
			if c.Label then L.tween(c.Label, { TextTransparency = has and 0 or 0.6 }, 0.15) end
			if c.Icon then L.tween(c.Icon, { ImageTransparency = has and 0 or 0.6 }, 0.15) end
		end
		if searching and first and window.Current and not pageHas[window.Current] then window:SelectPage(first) end
	end
	Library.SearchWindow = function(window, q) return window:Search(q) end

	-- ===== settings page =====
	function WindowClass:OpenSettings()
		if not self.SettingsPageObj then self:SettingsPage() end
		if self.SettingsPageObj then self.SettingsPageObj:Select() end
	end

	function WindowClass:SettingsPage(Name)
		if self.SettingsPageObj then return self.SettingsPageObj end
		local window = self
		local catName = tostring(Name or "Settings")
		local page = window:Page({ Name = "Menu", Category = catName, Icon = "settings", Columns = 2 })
		window.SettingsPageObj = page
		local function hl(s) return ('<font color="#%s">%s</font>'):format(L.color("Accent"):ToHex(), L.escape(s)) end

		-- Menu
		local M = page:Section({ Name = "Menu", Side = 1, Icon = "settings" })
		page.Menu = M
		L.try("settings: menu bind", function()
			local kb
			local default = L.keyEnum(Library.MenuKeybind)
			local function apply()
				if not kb then return end
				local _, key = kb:Get()
				if L.keyName(key) then Library.MenuKeybind = tostring(key) end
			end
			kb = M:Keybind({ Name = "Menu bind", Flag = "_MenuKey", Default = default, Mode = "Toggle", Menu = true, Passive = true, Callback = apply })
			apply()
			L.watchFlag("_MenuKey", function(v) local n = L.keyName(v) if n then Library.MenuKeybind = n end end)
		end)
		L.try("settings: theme", function()
			M:Dropdown({ Name = "Theme", Items = Library.ThemeOrder, Default = Library.CurrentTheme or "Monochrome", Flag = "_Theme", Callback = function(v)
				if type(v) == "table" then v = v[1] end
				if v and Library.Themes[v] then Library:ChangeTheme(v) end
			end })
		end)
		L.try("settings: accent", function()
			local lab = M:Label("Accent")
			if lab and lab.Colorpicker then
				lab:Colorpicker({ Name = "Accent", Flag = "_Accent", Default = L.color("Accent"), Callback = function(c, a)
					if type(c) == "table" then c = c.Color end
					if typeof(c) == "Color3" then Library:ChangeTheme("Accent", c) end
				end })
			end
		end)
		L.try("settings: keybind list", function()
			page._keyListToggle = M:Toggle({ Name = "Keybind list", Flag = "_KeyList", Default = Library.KeyList ~= nil, Callback = function(v)
				if v then Library:KeybindList() elseif Library.KeyList then Library.KeyList:SetVisibility(false) end
			end })
		end)
		L.try("settings: watermark", function()
			page._wmToggle = M:Toggle({ Name = "Watermark", Flag = "_Watermark", Default = L.watermark ~= nil, Callback = function(v)
				if v then Library:Watermark() elseif L.watermark then L.watermark:SetVisibility(false) end
			end })
		end)
		L.try("settings: dpi", function()
			M:Dropdown({ Name = "DPI scale", Flag = "_DPIScale", Items = { "Auto", "50%", "75%", "90%", "100%", "110%", "125%", "150%", "175%", "200%" },
				Default = "Auto", Callback = function(v)
					if type(v) == "table" then v = v[1] end
					-- percentages multiply the auto size picked for this screen (100% = Auto)
					if v then Library:SetDPIScale(v == "Auto" and "Auto" or v) end
				end })
		end)
		L.try("settings: mobile button", function()
			M:Toggle({ Name = "Mobile button", Flag = "_MobileButton", Default = L.device and L.device() ~= "Desktop",
				Callback = function(v) Library:MobileButton(v) end })
		end)
		L.try("settings: animations", function()
			M:Toggle({ Name = "Animations", Flag = "_Anim", Default = Library.Animations ~= false, Callback = function(v) Library.Animations = v and true or false end })
		end)
		L.try("settings: snap", function()
			M:Toggle({ Name = "Snap panels", Flag = "_Snap", Default = Library.Snap ~= false, Callback = function(v) Library.Snap = v and true or false end })
		end)
		L.try("settings: unload", function()
			M:Button({ Name = "Unload", Risky = true, Callback = function() Library:Unload() end })
		end)

		-- the HUD switches follow what the script opened after this page was built
		page.OnSelect = function()
			local function sync(t, on) if t and t.Get and t:Get() ~= on then pcall(t.Set, t, on) end end
			local kl = Library.KeyList
			sync(page._keyListToggle, kl ~= nil and (kl.Visible ~= false) and (not kl.Instance or kl.Instance.Visible ~= false))
			sync(page._wmToggle, L.watermark ~= nil and (not L.watermark.Instance or L.watermark.Instance.Visible ~= false))
		end

		-- Configs
		local C = page:Section({ Name = "Configs", Side = math.min(2, page.Columns), Icon = "folder" })
		page.ConfigSection = C
		local nameBox, list, autoLabel
		local selected = ""
		local function current()
			local typed = nameBox and Library.Flags["_CfgName"]
			if type(typed) == "string" and typed ~= "" then return typed end
			return selected
		end
		local function refresh()
			local items = Library:ConfigList()
			if list then pcall(function() list:Refresh(items) end) end
			if autoLabel then
				local a = Library:GetAutoload()
				pcall(function() autoLabel:SetText("Autoload: " .. (a ~= "" and a or "none")) end)
			end
		end
		page.Configs = { Refresh = refresh }
		L.try("settings: config name", function()
			nameBox = C:Textbox({ Name = "Config name", Flag = "_CfgName", Placeholder = "Type here...", Default = "" })
		end)
		L.try("settings: config list", function()
			list = C:Dropdown({ Name = "Configs", Flag = "_CfgList", Items = Library:ConfigList(), Callback = function(v)
				if type(v) == "table" then v = v[1] end
				selected = v and tostring(v) or ""
			end })
		end)
		L.try("settings: config buttons", function()
			C:Buttons({
				{ Name = "Save", Callback = function()
					local n = current()
					if n == "" then Library:Notification("Type a config name first", 3) return end
					if Library:SaveConfig(n) then Library:Notification("Saved " .. hl(n), 3) else Library:Notification("Could not save " .. hl(n), 3) end
					refresh()
				end },
				{ Name = "Load", Callback = function()
					local n = current()
					if n == "" then return end
					if Library:LoadConfig(n) then Library:Notification("Loaded " .. hl(n), 3) else Library:Notification("Could not load " .. hl(n), 3) end
				end },
				{ Name = "Delete", Callback = function()
					local n = current()
					if n == "" then return end
					if Library:DeleteConfig(n) then Library:Notification("Deleted " .. hl(n), 3) end
					refresh()
				end },
			})
			C:Buttons({
				{ Name = "Set autoload", Callback = function()
					local n = current()
					if n == "" then return end
					Library:SetAutoload(n)
					Library:Notification("Autoload set to " .. hl(n), 3)
					refresh()
				end },
				{ Name = "Clear autoload", Callback = function() Library:SetAutoload("") refresh() end },
				{ Name = "Refresh", Callback = refresh },
			})
		end)
		L.try("settings: autoload label", function() autoLabel = C:Label("Autoload: none") end)
		refresh()

		-- Spotify sub-tab: the music panel (Library:SpotifyPlayer) - player controls on the left, account on the right.
		-- The player is made on first use, so a script that never opens this tab never creates it.
		L.try("settings: spotify", function()
			local sp = window:Page({ Name = "Spotify", Category = catName, Icon = "settings", Columns = 2 })
			page.SpotifyPage = sp
			local function player()
				if not Library.Spotify and Library.SpotifyPlayer then Library:SpotifyPlayer({}) end
				return Library.Spotify
			end
			local function with(fn) return function(...) local P = player() if P then fn(P, ...) end end end

			local Pl = sp:Section({ Name = "Player", Side = 1, Icon = "play" })
			local musicToggle
			musicToggle = Pl:Toggle({ Name = "Music player", Flag = "_SpotifyOn", Default = Library.Spotify ~= nil and Library.Spotify.Visible ~= false,
				Callback = function(v)
					if v then local P = player() if P then P:SetVisible(true) end
					elseif Library.Spotify then Library.Spotify:SetVisible(false) end
				end })
			Pl:Buttons({
				{ Name = "Previous", Callback = with(function(P) P:Previous() end) },
				{ Name = "Play / Pause", Callback = with(function(P) P:Toggle() end) },
				{ Name = "Next", Callback = with(function(P) P:Next() end) },
			})
			Pl:Toggle({ Name = "Show lyrics", Flag = "_SpotifyLyricsMenu", Default = true, Callback = function(v) if Library.Spotify then Library.Spotify:SetLyricsVisible(v) end end })
			Pl:Toggle({ Name = "Show visualizer", Flag = "_SpotifyVizMenu", Default = true, Callback = function(v) if Library.Spotify then Library.Spotify:SetVisualizerVisible(v) end end })
			Pl:Slider({ Name = "Lyrics offset", Flag = "_SpotifyOffsetMenu", Min = -5, Max = 5, Default = 0, Decimals = 0.1, Suffix = " s",
				Callback = function(v) if Library.Spotify then Library.Spotify:SetOffset(v) end end })
			Pl:Buttons({
				{ Name = "Shuffle", Callback = with(function(P) P.ShuffleOn = not P.ShuffleOn P:SetShuffle(P.ShuffleOn) end) },
				{ Name = "Repeat", Callback = with(function(P) P:CycleRepeat() end) },
				{ Name = "Like", Callback = with(function(P) P:Like() end) },
			})

			local Ac = sp:Section({ Name = "Account", Side = math.min(2, sp.Columns), Icon = "users" })
			local status = Ac:Label("Not logged in")
			local function refreshStatus()
				local P = Library.Spotify
				local on = P and P.IsLoggedIn and P:IsLoggedIn()
				pcall(function() status:SetText(on and "Logged in to Spotify" or "Not logged in") end)
			end
			local clientId = ""
			Ac:Textbox({ Name = "Client ID", Flag = "_SpotifyClientId", Placeholder = "your Spotify app's Client ID", Default = "",
				Callback = function(v) clientId = tostring(v or "") end })
			Ac:Button({ Name = "Login (copies link)", Callback = with(function(P) P:Login(clientId ~= "" and clientId or nil) end) })
			local codeBox
			codeBox = Ac:Textbox({ Name = "Paste redirect address", Flag = "_SpotifyCode", Placeholder = "http://127.0.0.1:8888/callback?code=...",
				Callback = with(function(P, v)
					if v and v ~= "" then P:SubmitCode(v) task.delay(1, refreshStatus) task.defer(function() pcall(codeBox.Set, codeBox, "") end) end
				end) })
			local tokBox
			tokBox = Ac:Textbox({ Name = "Or paste access token", Flag = "_SpotifyToken", Placeholder = "BQ... (lasts 1 hour)",
				Callback = with(function(P, v)
					if v and v ~= "" then P:SetToken(v) task.delay(1, refreshStatus) task.defer(function() pcall(tokBox.Set, tokBox, "") end) end
				end) })
			Ac:Button({ Name = "Logout Spotify", Risky = true, Callback = function() if Library.Spotify then Library.Spotify:Logout() end refreshStatus() end })
			sp.OnSelect = function()
				refreshStatus()
				-- the player may have been opened by the script after this tab was built
				local on = Library.Spotify ~= nil and Library.Spotify.Visible ~= false
				if musicToggle and musicToggle.Get and musicToggle:Get() ~= on then pcall(musicToggle.Set, musicToggle, on) end
			end
		end)
		return page
	end
end


-- ===== runtime/panels.lua =====
-- otterhook lib runtime: where the floating panels start (the video's scene at 1920x1080, kept relative to the screen centre),
-- keep-on-screen when the viewport changes, Library:ResetLayout().
-- Every panel is registered with L.panel(frame, { name, menu }) (core.lua) and dragged with L.drag (snap guides).
-- Scene (design px): window 613,325 725x448 | watermark 598,263 | music 357,325 245x280 | keybinds 1362,325 163 wide.
do
	-- offsets of each panel's top-left corner from the screen centre (960, 540)
	L.LAYOUT = {
		window = Vector2.new(613 - 960, 325 - 540),
		watermark = Vector2.new(598 - 960, 263 - 540),
		music = Vector2.new(357 - 960, 325 - 540),
		keybinds = Vector2.new(1362 - 960, 325 - 540),
	}
	-- the side panels follow the main window's real size (a script may pass another Size)
	local DESIGN_W, DESIGN_H = 725, 448

	local function mainWindow()
		local w = Library.Windows[1]
		return w and w.Root
	end

	-- L.placePanel(name, frame, nth): put a panel at its scene position (nth > 1: further windows cascade by 28 px)
	function L.placePanel(name, frame, nth)
		local off = L.LAYOUT[name]
		if not (off and frame) then return end
		frame.AnchorPoint = Vector2.new(0, 0)
		local main = mainWindow()
		-- design offsets are multiplied by the DPI scale (every panel carries the same UIScale)
		local S = (L.dpi and L.dpi()) or 1
		local x, y = off.X * S, off.Y * S
		if main and main ~= frame and name ~= "window" then
			-- relative to the main window: the window may be bigger / smaller than the design or already moved
			local wx, wy = main.Position.X.Offset, main.Position.Y.Offset
			local ww = main.Size.X.Offset > 0 and main.Size.X.Offset or DESIGN_W
			if main.Position.X.Scale == 0.5 and main.Position.Y.Scale == 0.5 then
				if name == "keybinds" then x = wx + S * (ww + (1362 - 613 - DESIGN_W))
				else x = wx + S * (off.X - L.LAYOUT.window.X) end
				y = wy + S * (off.Y - L.LAYOUT.window.Y)
			end
		elseif name == "window" then
			local w = frame.Size.X.Offset > 0 and frame.Size.X.Offset or DESIGN_W
			local h = frame.Size.Y.Offset > 0 and frame.Size.Y.Offset or DESIGN_H
			-- a window of another size keeps the design's centre; on a touch screen the window is centred
			x = off.X + (DESIGN_W - w) / 2
			y = off.Y + (DESIGN_H - h) / 2
			if L.device and L.device() ~= "Desktop" then x, y = -w / 2, -h / 2 end
			if nth and nth > 1 then x += (nth - 1) * 28 y += (nth - 1) * 28 end
			x, y = x * S, y * S
		end
		frame.Position = UDim2.new(0.5, math.floor(x + 0.5), 0.5, math.floor(y + 0.5))
		task.defer(function() if frame.Parent then L.keepOnScreen(frame) end end)
	end

	-- puts every registered panel back to its scene position
	function Library:ResetLayout()
		for _, p in L.panels do
			if p.name == "window" then
				local idx = 1
				for i, w in Library.Windows do if w.Root == p.frame then idx = i end end
				L.placePanel("window", p.frame, idx)
			end
		end
		for _, p in L.panels do if p.name ~= "window" then L.placePanel(p.name, p.frame) end end
	end

	-- a smaller screen (or a resized window) never loses a panel
	local cam = workspace.CurrentCamera
	if cam then
		L.conn(cam:GetPropertyChangedSignal("ViewportSize"), function()
			task.defer(function() for _, p in L.panels do if p.frame.Parent then L.keepOnScreen(p.frame) end end end)
		end)
	end
end


-- ===== runtime/music.lua =====
-- otterhook lib runtime: Library:SpotifyPlayer - the music panel of the reference video (Build.MusicPanel): album art, marquee title,
-- artist, prev / play-pause / next, progress + times, synced lyrics box, visualizer. Logic ported from ui-cadia/build/spotify.lua
-- (Spotify Web API with PKCE + the user's own Client ID, lrclib.net lyrics, manual tracks via P:SetTrack).
--
--   local P = Library:SpotifyPlayer({ ClientId = "...", RedirectUri = "http://127.0.0.1:8888/callback", Lyrics = true, PollRate = 3,
--     HideWhenIdle = false, Position = UDim2, Visualizer = true })
--   P:Login() -> url (copied)   P:SubmitCode(urlOrCode)   P:SetToken(accessToken)   P:Logout()   P:IsLoggedIn()
--   P:SetTrack({ Name, Artist, Album, Duration (s), Progress (s), Playing, Art (url or rbxasset), Lyrics = { kind = "synced", lines = { {t, text} } } })
--   P:Play() P:Pause() P:Toggle() P:Next() P:Previous() P:Seek(s) P:SetShuffle(b) P:CycleRepeat() P:Like()
--   P:SetVisible(b) P:SetLyricsVisible(b) P:SetVisualizerVisible(b) P:SetOffset(s) P:AddSettings(section) P:Destroy()
--   P.OnTrack = function(track) end   P.OnControl = function(action) end (manual source: what the buttons pressed)
-- The visualizer has no audio data: it is smoothed noise driven by the playback position, and only moves while playing.
do
	local E = L.el
	local part, field = E.part, E.field
	local HttpService = L.Http
	local SCOPES = "user-read-currently-playing user-read-playback-state user-modify-playback-state user-library-read user-library-modify"
	local API = "https://api.spotify.com/v1"
	local AUTH = "https://accounts.spotify.com"
	local UA = "Mozilla/5.0 (LyricsWidget/1.0)"
	local reqfn = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)

	local function httpReq(opt)
		if not reqfn then return nil, "this executor has no request()" end
		opt.Headers = opt.Headers or {}
		if not opt.Headers["User-Agent"] then opt.Headers["User-Agent"] = UA end
		local ok, res = pcall(reqfn, opt)
		if not ok then return nil, tostring(res) end
		if type(res) ~= "table" then return nil, "no response" end
		res.StatusCode = tonumber(res.StatusCode) or 0
		return res
	end
	local function decode(s) local ok, v = pcall(function() return HttpService:JSONDecode(s) end) return ok and v or nil end
	-- RFC 3986: unreserved characters stay (HttpService:UrlEncode encodes the dots and Spotify then rejects the redirect URI)
	local function enc(s) return (tostring(s):gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end)) end
	local function form(t)
		local out = {}
		for k, v in t do out[#out + 1] = enc(k) .. "=" .. enc(v) end
		return table.concat(out, "&")
	end
	local function clock(sec)
		sec = math.max(0, math.floor(tonumber(sec) or 0))
		return string.format("%d:%02d", sec // 60, sec % 60)
	end

	-- ---- SHA-256 + base64url (PKCE code challenge, pure Luau) ----
	local K = {
		0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
		0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
		0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
		0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
		0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
		0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
	}
	local function sha256(msg)
		local band, bxor, bnot, rr, rs = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift
		local H = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
		local ml = #msg
		msg = msg .. "\128" .. string.rep("\0", (55 - ml) % 64) .. string.pack(">I4I4", (ml * 8) // 0x100000000, (ml * 8) % 0x100000000)
		local w = {}
		for pos = 1, #msg, 64 do
			for i = 1, 16 do w[i] = string.unpack(">I4", msg, pos + (i - 1) * 4) end
			for i = 17, 64 do
				local a, b = w[i - 15], w[i - 2]
				local s0 = bxor(rr(a, 7), rr(a, 18), rs(a, 3))
				local s1 = bxor(rr(b, 17), rr(b, 19), rs(b, 10))
				w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 0x100000000
			end
			local a, b, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
			for i = 1, 64 do
				local S1 = bxor(rr(e, 6), rr(e, 11), rr(e, 25))
				local ch = bxor(band(e, f), band(bnot(e), g))
				local t1 = (h + S1 + ch + K[i] + w[i]) % 0x100000000
				local S0 = bxor(rr(a, 2), rr(a, 13), rr(a, 22))
				local maj = bxor(band(a, b), band(a, c), band(b, c))
				local t2 = (S0 + maj) % 0x100000000
				h, g, f, e, d, c, b, a = g, f, e, (d + t1) % 0x100000000, c, b, a, (t1 + t2) % 0x100000000
			end
			H[1], H[2], H[3], H[4] = (H[1] + a) % 0x100000000, (H[2] + b) % 0x100000000, (H[3] + c) % 0x100000000, (H[4] + d) % 0x100000000
			H[5], H[6], H[7], H[8] = (H[5] + e) % 0x100000000, (H[6] + f) % 0x100000000, (H[7] + g) % 0x100000000, (H[8] + h) % 0x100000000
		end
		return string.pack(">I4I4I4I4I4I4I4I4", table.unpack(H))
	end
	local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
	local function b64url(s)
		local out = {}
		for i = 1, #s, 3 do
			local a, b, c = s:byte(i, i + 2)
			local n = a * 65536 + (b or 0) * 256 + (c or 0)
			local chars = 2 + (b and 1 or 0) + (c and 1 or 0)
			for j = 1, chars do
				local v = (n // (64 ^ (4 - j))) % 64
				out[#out + 1] = B64:sub(v + 1, v + 1)
			end
		end
		return table.concat(out)
	end
	Library._sha256, Library._b64url = sha256, b64url
	local function randomString(n)
		local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
		local rng, t = Random.new(), {}
		for i = 1, n do local k = rng:NextInteger(1, #abc) t[i] = abc:sub(k, k) end
		return table.concat(t)
	end

	-- ---- lyrics: lrclib.net (public, no key). "[mm:ss.xx] line" -> { {t, text}, ... } ----
	local lyricCache = {}
	local function parseSynced(s)
		local out = {}
		for line in (s .. "\n"):gmatch("(.-)\r?\n") do
			local stamps, rest = {}, line
			while true do
				local m, sec, tail = rest:match("^%[(%d+):(%d+%.?%d*)%](.*)$")
				if not m then break end
				stamps[#stamps + 1] = tonumber(m) * 60 + (tonumber(sec) or 0)
				rest = tail
			end
			for _, t in stamps do out[#out + 1] = { t = t, text = (rest:gsub("^%s+", ""):gsub("%s+$", "")) } end
		end
		table.sort(out, function(a, b) return a.t < b.t end)
		return out
	end
	Library._parseSynced = parseSynced
	local function fetchLyrics(track)
		local key = (track.Name or "") .. "\0" .. (track.Artist or "") .. "\0" .. math.floor(tonumber(track.Duration) or 0)
		if lyricCache[key] then return lyricCache[key] end
		local function pick(d)
			if type(d) ~= "table" then return nil end
			if d.instrumental then return { kind = "instrumental", lines = {} } end
			if type(d.syncedLyrics) == "string" and d.syncedLyrics ~= "" then
				local l = parseSynced(d.syncedLyrics)
				if #l > 0 then return { kind = "synced", lines = l } end
			end
			if type(d.plainLyrics) == "string" and d.plainLyrics ~= "" then
				local l = {}
				for line in (d.plainLyrics .. "\n"):gmatch("(.-)\r?\n") do l[#l + 1] = { text = line } end
				return { kind = "plain", lines = l }
			end
			return nil
		end
		local artist = tostring(track.Artist or ""):match("^([^,]+)") or ""
		local q = "track_name=" .. enc(track.Name or "") .. "&artist_name=" .. enc(artist)
		if track.Album and track.Album ~= "" then q ..= "&album_name=" .. enc(track.Album) end
		if tonumber(track.Duration) and track.Duration > 0 then q ..= "&duration=" .. math.floor(track.Duration + 0.5) end
		local res, err = httpReq({ Url = "https://lrclib.net/api/get?" .. q, Method = "GET" })
		if not res then return { kind = "error", lines = {}, note = err } end
		local got = res.StatusCode == 200 and pick(decode(res.Body))
		if not got then
			local r2 = httpReq({ Url = "https://lrclib.net/api/search?track_name=" .. enc(track.Name or "") .. "&artist_name=" .. enc(artist), Method = "GET" })
			local list = r2 and r2.StatusCode == 200 and decode(r2.Body)
			if type(list) == "table" then
				local best, bestScore
				for _, d in list do
					local score = (type(d.syncedLyrics) == "string" and d.syncedLyrics ~= "" and 0 or 1000)
						+ math.abs((tonumber(d.duration) or 0) - (tonumber(track.Duration) or 0))
					if not bestScore or score < bestScore then best, bestScore = d, score end
				end
				got = pick(best)
			end
		end
		got = got or { kind = "none", lines = {} }
		lyricCache[key] = got
		return got
	end
	Library._fetchLyrics = fetchLyrics

	function Library:SpotifyPlayer(Data)
		Data = Data or {}
		if Library.Spotify and Library.Spotify.Destroy then pcall(Library.Spotify.Destroy, Library.Spotify) end
		local P = { Track = nil, Lyrics = { kind = "none", lines = {} }, Offset = 0, Source = "none", Visible = true,
			LyricsVisible = field(Data, "Lyrics", "lyrics") ~= false, VisualizerVisible = field(Data, "Visualizer", "visualizer") ~= false }
		local redirect = field(Data, "RedirectUri", "redirectUri") or "http://127.0.0.1:8888/callback"
		local pollRate = tonumber(field(Data, "PollRate", "pollRate")) or 3
		local hideIdle = field(Data, "HideWhenIdle", "hideWhenIdle") == true
		local savePath = Library.Folders.Directory .. "/spotify.json"
		local auth = { clientId = field(Data, "ClientId", "clientId"), access = nil, refresh = nil, expires = 0, pending = nil }
		local alive = true

		pcall(function()
			if isfile and isfile(savePath) then
				local d = decode(readfile(savePath))
				if type(d) == "table" then
					auth.clientId = auth.clientId or d.client_id
					auth.refresh = d.refresh_token
					P.Offset = tonumber(d.offset) or 0
				end
			end
		end)
		local function save()
			pcall(function()
				if writefile then
					if makefolder and isfolder and not isfolder(Library.Folders.Directory) then makefolder(Library.Folders.Directory) end
					writefile(savePath, HttpService:JSONEncode({ client_id = auth.clientId, refresh_token = auth.refresh, offset = P.Offset }))
				end
			end)
		end
		local function notify(text, color) if Library.Notification then pcall(Library.Notification, Library, text, 4, color) end end

		-- ================= the panel =================
		local M = Build.MusicPanel(L.gui)
		local u = {}
		for _, k in { "root", "art", "title", "artist", "prev", "play", "playIcon", "next", "timeNow", "timeEnd", "bar", "barFill", "barDot", "lyrics", "lyricsList", "viz" } do
			u[k] = part(M, k)
		end
		local root = u.root
		root.Name = "Music"
		root.Active = true
		local designH = root.Size.Y.Offset
		-- album art: a picture over the design's placeholder
		local artImg = L.new("ImageLabel", { Name = "Image", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop,
			Image = "", Visible = false, ZIndex = E.topZ(u.art) + 1 }, u.art)
		L.new("UICorner", { CornerRadius = (u.art:FindFirstChildOfClass("UICorner") or { CornerRadius = UDim.new(0, 4) }).CornerRadius }, artImg)
		u.art.ClipsDescendants = true

		-- marquee title: the design's clip frame holds it; a copy follows 30 px behind while it scrolls
		local title = u.title
		local clip = title.Parent
		if clip == root then
			clip = L.new("Frame", { Name = "TitleClip", BackgroundTransparency = 1, Position = title.Position, Size = title.Size, ClipsDescendants = true, ZIndex = title.ZIndex }, root)
			title.Parent = clip
			title.Position = UDim2.new()
		end
		clip.ClipsDescendants = true
		title.AutomaticSize = Enum.AutomaticSize.X
		title.Size = UDim2.new(0, 0, 1, 0)
		title.Position = UDim2.new(0, 0, title.Position.Y.Scale, title.Position.Y.Offset)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.None
		title.TextWrapped = false
		local title2 = title:Clone()
		title2.Name = "TitleCopy"
		title2.Visible = false
		title2.Parent = clip
		L.theme(title2, "TextColor3", "Bright Text")
		u.artist.TextTruncate = Enum.TextTruncate.AtEnd

		-- buttons
		local playImg = { pause = L.icon("pause"), play = L.icon("play") }
		local function btnHit(inst, pad)
			local b = L.new("TextButton", { Name = "hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
				Size = UDim2.new(1, pad * 2, 1, pad * 2), Position = UDim2.fromOffset(-pad, -pad), ZIndex = inst.ZIndex + 3 }, inst)
			return b
		end
		local hits = {}
		for _, k in { "prev", "next" } do
			local ic = u[k]
			local b = btnHit(ic, 6)
			hits[k] = b
			local sc = L.new("UIScale", {}, ic)
			L.conn(b.MouseEnter, function() E.glyphColor(ic, "Bright Text", 0.1) end)
			L.conn(b.MouseLeave, function() E.glyphColor(ic, "Text", 0.15) sc.Scale = 1 end)
			L.conn(b.MouseButton1Down, function() L.tween(sc, { Scale = 0.82 }, 0.06) end)
			L.conn(b.MouseButton1Up, function() L.tween(sc, { Scale = 1 }, 0.25, Enum.EasingStyle.Back) end)
		end
		do
			local b = btnHit(u.play, 2)
			hits.play = b
			local sc = L.new("UIScale", {}, u.play)
			L.conn(b.MouseEnter, function() L.tween(sc, { Scale = 1.06 }, 0.1) end)
			L.conn(b.MouseLeave, function() L.tween(sc, { Scale = 1 }, 0.15) end)
			L.conn(b.MouseButton1Down, function() L.tween(sc, { Scale = 0.88 }, 0.06) end)
			L.conn(b.MouseButton1Up, function() L.tween(sc, { Scale = 1.06 }, 0.25, Enum.EasingStyle.Back) end)
		end
		local playIconPos = u.playIcon.Position
		local function setPlayGlyph(playing)
			local img = playing and playImg.pause or playImg.play
			if img and u.playIcon:IsA("ImageLabel") then u.playIcon.Image = img end
			-- the triangle looks centred 1 px to the right
			u.playIcon.Position = playing and playIconPos or (playIconPos + UDim2.fromOffset(1, 0))
		end

		-- progress (click / drag to seek)
		u.barDot.AnchorPoint = Vector2.new(0.5, 0.5)
		u.barFill.AnchorPoint = Vector2.new(0, 0)
		local barHit = L.new("TextButton", { Name = "hit", BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
			Size = UDim2.new(1, 8, 1, 12), Position = UDim2.fromOffset(-4, -6), ZIndex = E.topZ(u.bar) + 1 }, u.bar)
		hits.bar = barHit
		local seeking

		-- lyrics box
		local LINE = 18
		local CUR_ROW = 3          -- the sung line sits on the 4th row (three lines of context above)
		local lyricsBox, list = u.lyrics, u.lyricsList
		L.clearSamples(list)
		for _, c in list:GetChildren() do if c:IsA("UIListLayout") then c:Destroy() end end   -- lines are placed by hand (smooth scroll)
		lyricsBox.ClipsDescendants = true
		local listY0 = list.Position.Y.Offset
		local lineSize = (u.artist and u.artist.TextSize) or 11
		local status = L.new("TextLabel", { Name = "Status", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), FontFace = E.font("Medium"),
			TextSize = lineSize, Text = "", Visible = false, ZIndex = E.topZ(lyricsBox) + 1, Theme = { TextColor3 = "Dim Text" } }, lyricsBox)
		local lineLabels, curIdx = {}, -1
		local function setStatus(t)
			status.Text = t or ""
			status.Visible = t ~= nil and t ~= ""
			list.Visible = not status.Visible
		end
		local function styleLine(l, d, t)
			local key, tr = "Faint Text", 0
			if d == 0 then key = "Bright Text"
			elseif d < 0 then key, tr = (d == -1) and "Dim Text" or "Faint Text", (d == -1) and 0.1 or math.clamp(0.25 + (-d - 2) * 0.25, 0, 0.9)
			elseif d <= 2 then key = "Text"
			elseif d == 3 then key = "Dim Text"
			else key, tr = "Faint Text", math.clamp((d - 4) * 0.3, 0, 0.9) end
			l.FontFace = d == 0 and E.font("SemiBold") or E.font("Medium")
			E.paint(l, "TextColor3", key, t)
			if t and t > 0 then L.tween(l, { TextTransparency = tr }, t) else l.TextTransparency = tr end
		end
		local function buildLines()
			for _, l in lineLabels do l:Destroy() end
			table.clear(lineLabels)
			curIdx = -1
			for i, ln in P.Lyrics.lines do
				local txt = ln.text
				if txt == nil or txt == "" then txt = "♪" end
				lineLabels[i] = L.new("TextLabel", {
					Name = "L" .. i, BackgroundTransparency = 1, Position = UDim2.fromOffset(8, (i - 1) * LINE), Size = UDim2.new(1, -16, 0, LINE),
					FontFace = E.font("Medium"), TextSize = lineSize, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
					Text = txt, ZIndex = list.ZIndex + 1,
				}, list)
				styleLine(lineLabels[i], i - 1 - CUR_ROW, 0)
			end
			list.Size = UDim2.new(list.Size.X.Scale, list.Size.X.Offset, 0, math.max(#lineLabels, 1) * LINE)
			list.Position = UDim2.new(list.Position.X.Scale, list.Position.X.Offset, 0, listY0)
			local k = P.Lyrics.kind
			if k == "synced" or k == "plain" then setStatus(nil)
			elseif k == "instrumental" then setStatus("Instrumental")
			elseif k == "loading" then setStatus("Looking for lyrics...")
			elseif k == "error" then setStatus("Lyrics unavailable")
			elseif P.Track then setStatus("No lyrics found")
			else setStatus("Nothing playing") end
		end
		local function focusLine(i, instant)
			if i == curIdx then return end
			curIdx = i
			for j, l in lineLabels do styleLine(l, j - i, instant and 0 or 0.25) end
			local y = listY0 + (CUR_ROW - (i - 1)) * LINE
			local target = UDim2.new(list.Position.X.Scale, list.Position.X.Offset, 0, y)
			if instant then list.Position = target else L.tween(list, { Position = target }, 0.4, Enum.EasingStyle.Quint) end
		end

		-- visualizer: bars along the bottom of the inset box
		local viz = u.viz
		L.clearSamples(viz)
		viz.ClipsDescendants = true
		local bars, heights = {}, {}
		local NB = tonumber(field(Data, "Bars", "bars")) or 42
		do
			local W = viz.Size.X.Offset > 0 and viz.Size.X.Offset - 2 or 225
			local step = math.floor((W - 12) / NB)
			local bw = math.max(step - 1, 1)
			local x0 = math.floor((W - (NB * step - 1)) / 2)
			for i = 1, NB do
				local b = L.new("Frame", { Name = "b" .. i, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, x0 + (i - 1) * step, 1, -7),
					Size = UDim2.fromOffset(bw, 2), BackgroundTransparency = 0.1, ZIndex = viz.ZIndex + 1, Theme = { BackgroundColor3 = "Accent" } }, viz)
				L.new("UICorner", { CornerRadius = UDim.new(0, 1) }, b)
				bars[i], heights[i] = b, 2
			end
		end
		local vizMax = math.max((viz.Size.Y.Offset > 0 and viz.Size.Y.Offset or 64) - 16, 8)

		-- layout when the lyrics / visualizer are hidden: the box below moves up, the panel shrinks
		local lyricsY, vizY = lyricsBox.Position.Y.Offset, viz.Position.Y.Offset
		local function relayout()
			local y = lyricsY
			lyricsBox.Visible = P.LyricsVisible
			if P.LyricsVisible then y = vizY end
			viz.Visible = P.VisualizerVisible
			viz.Position = UDim2.new(viz.Position.X.Scale, viz.Position.X.Offset, 0, y)
			local bottom = designH - (vizY + viz.Size.Y.Offset)
			local h = P.VisualizerVisible and (y + viz.Size.Y.Offset + bottom) or (P.LyricsVisible and (lyricsY + lyricsBox.Size.Y.Offset + bottom) or (lyricsY - 10 + bottom))
			root.Size = UDim2.new(root.Size.X.Scale, root.Size.X.Offset, 0, h)
		end

		-- placement + drag (snap guides) except on the buttons / bar
		local pos = field(Data, "Position", "position")
		if typeof(pos) == "UDim2" then root.Position = pos
		elseif L.placePanel then pcall(L.placePanel, "music", root)
		else root.Position = UDim2.new(0, 20, 1, -designH - 20) end
		L.panel(root, { name = "music", menu = field(Data, "HideWithMenu", "hideWithMenu") ~= false })
		L.drag(root, root, { canStart = function()
			for _, b in hits do if L.isMouseOver(b) then return false end end
			return true
		end })

		-- ================= state, rendering =================
		local function progressNow()
			local t = P.Track
			if not t then return 0 end
			local p = (tonumber(t.Progress) or 0) + ((t.Playing and t.Stamp) and (os.clock() - t.Stamp) or 0)
			return math.clamp(p, 0, math.max(tonumber(t.Duration) or 0, 0))
		end
		local artToken = 0
		local function loadArt(url)
			artToken += 1
			local my = artToken
			artImg.Image = ""
			artImg.Visible = false
			if type(url) ~= "string" or url == "" then return end
			if url:match("^rbx") then artImg.Image = url artImg.Visible = true return end
			task.spawn(function()
				local getasset = getcustomasset or getsynasset
				if not (writefile and getasset) then return end
				pcall(function() if makefolder and isfolder and not isfolder(Library.Folders.Assets) then makefolder(Library.Folders.Assets) end end)
				local path = Library.Folders.Assets .. "/spotify_art_" .. b64url(sha256(url)):sub(1, 22) .. ".jpg"
				local okFile = isfile and isfile(path)
				if not okFile then
					local res = httpReq({ Url = url, Method = "GET" })
					if not res or res.StatusCode ~= 200 or type(res.Body) ~= "string" or #res.Body < 100 then return end
					okFile = pcall(writefile, path, res.Body)
				end
				if okFile and my == artToken and alive then
					local ok, asset = pcall(getasset, path)
					if ok and asset then artImg.Image = asset artImg.Visible = true end
				end
			end)
		end
		local lastKey, lyricToken = false, 0
		local marqueeT, marqueeOn = 0, false
		local function applyTrack(t)
			local key = t and ((t.Id or "") .. "|" .. (t.Name or "") .. "|" .. (t.Artist or "")) or nil
			if t and (t ~= P.Track or not t.Stamp) then t.Stamp = os.clock() end
			P.Track = t
			setPlayGlyph(t and t.Playing)
			if key == lastKey then return end
			lastKey = key
			title.Text = t and (t.Name or "?") or "Nothing playing"
			title2.Text = title.Text
			marqueeT, marqueeOn = 0, false
			title.Position = UDim2.new(0, 0, title.Position.Y.Scale, title.Position.Y.Offset)
			title2.Visible = false
			u.artist.Text = t and (t.Artist or "") or ((auth.access or auth.refresh) and "Spotify is idle" or "Not connected")
			u.timeEnd.Text = clock(t and t.Duration or 0)
			loadArt(t and t.Art)
			if P.OnTrack then E.call(P.OnTrack, t) end
			lyricToken += 1
			local my = lyricToken
			if not t then P.Lyrics = { kind = "none", lines = {} } buildLines() return end
			if type(t.Lyrics) == "table" then P.Lyrics = t.Lyrics buildLines() return end
			P.Lyrics = { kind = "loading", lines = {} }
			buildLines()
			task.spawn(function()
				local got = fetchLyrics(t)
				if my ~= lyricToken or not alive then return end
				P.Lyrics = got
				buildLines()
			end)
		end
		local function refreshVisible()
			local idle = P.Track == nil
			root.Visible = P.Visible and not (hideIdle and idle)
			relayout()
		end

		local vizClock = 0
		L.conn(L.RunService.RenderStepped, function(dt)
			if not alive or not root.Visible then return end
			local t = P.Track
			local p = seeking or progressNow()
			local d = t and tonumber(t.Duration) or 0
			local frac = d > 0 and math.clamp(p / d, 0, 1) or 0
			u.barFill.Size = UDim2.new(frac, 0, u.barFill.Size.Y.Scale, u.barFill.Size.Y.Offset)
			u.barDot.Position = UDim2.new(frac, 0, 0.5, 0)
			u.timeNow.Text = clock(p)
			-- marquee: a title wider than its box scrolls left after a pause, a copy follows
			local wTitle, wBox = title.TextBounds.X, clip.AbsoluteSize.X / L.scaleOf(clip)
			if wTitle > wBox + 1 then
				if not marqueeOn then marqueeOn, marqueeT = true, 0 title2.Visible = true end
				local span = wTitle + 30
				marqueeT += dt
				local x = math.max(marqueeT - 2, 0) * 22
				if x >= span then marqueeT, x = 0, 0 end
				title.Position = UDim2.new(0, -math.floor(x), title.Position.Y.Scale, title.Position.Y.Offset)
				title2.Position = UDim2.new(0, math.floor(span - x), title.Position.Y.Scale, title.Position.Y.Offset)
			elseif marqueeOn then
				marqueeOn = false
				title2.Visible = false
				title.Position = UDim2.new(0, 0, title.Position.Y.Scale, title.Position.Y.Offset)
			end
			-- lyrics
			if P.LyricsVisible and #lineLabels > 0 then
				if P.Lyrics.kind == "synced" then
					local now = p + P.Offset
					local lines, idx = P.Lyrics.lines, 0
					local lo, hi = 1, #lines
					while lo <= hi do
						local mid = (lo + hi) // 2
						if lines[mid].t <= now then idx, lo = mid, mid + 1 else hi = mid - 1 end
					end
					focusLine(math.max(idx, 1), curIdx == -1)
				elseif P.Lyrics.kind == "plain" and d > 0 then
					focusLine(math.clamp(math.floor(p / d * #lineLabels) + 1, 1, #lineLabels), curIdx == -1)
				end
			end
			-- visualizer (~30 Hz): smoothed noise over the bars, a pulse from the playback clock, more energy on the left
			if P.VisualizerVisible then
				vizClock += dt
				if vizClock >= 1 / 30 then
					local step = vizClock
					vizClock = 0
					local playing = t and t.Playing
					local beat = playing and (math.max(0, math.sin(p * math.pi * 2 * 2.05)) ^ 6) or 0
					local k = math.min(1, step * 14)
					for i, b in bars do
						local target = 2
						if playing then
							local x = (i - 1) / (NB - 1)
							local n1 = math.noise(i * 0.17, p * 1.6) * 0.5 + 0.5
							local n2 = math.noise(i * 0.61 + 40, p * 4.3) * 0.5 + 0.5
							local env = 0.95 - 0.35 * x
							local v = math.clamp((0.18 + n1 * 0.65 + n2 * 0.22 + beat * 0.22 * (1 - x)) * env, 0.04, 1)
							target = 3 + v * vizMax
						end
						heights[i] += (target - heights[i]) * k
						b.Size = UDim2.fromOffset(b.Size.X.Offset, math.max(2, math.floor(heights[i] + 0.5)))
					end
				end
			end
		end)

		-- seek: click or drag on the bar
		L.conn(barHit.InputBegan, function(i)
			if not E.isClick(i) then return end
			local t = P.Track
			if not (t and t.Duration and t.Duration > 0) then return end
			local function at(x) return math.clamp((x - u.bar.AbsolutePosition.X) / math.max(u.bar.AbsoluteSize.X, 1), 0, 1) * t.Duration end
			seeking = at(i.Position.X)
			L.beginDrag(function(m) seeking = at(m.Position.X) end, function()
				local s = seeking
				seeking = nil
				if s then P:Seek(s) end
			end)
		end)
		L.conn(barHit.MouseEnter, function() L.tween(u.barDot, { Size = UDim2.fromOffset(8, 8) }, 0.1) end)
		L.conn(barHit.MouseLeave, function() L.tween(u.barDot, { Size = UDim2.fromOffset(6, 6) }, 0.12) end)

		-- ================= Spotify Web API =================
		local function tokenRequest(body)
			local res, err = httpReq({ Url = AUTH .. "/api/token", Method = "POST", Headers = { ["Content-Type"] = "application/x-www-form-urlencoded" }, Body = form(body) })
			if not res then return false, err end
			local d = decode(res.Body or "")
			if res.StatusCode ~= 200 or type(d) ~= "table" or not d.access_token then
				return false, (type(d) == "table" and (d.error_description or d.error)) or ("HTTP " .. res.StatusCode)
			end
			auth.access = d.access_token
			auth.expires = os.clock() + (tonumber(d.expires_in) or 3600)
			if d.refresh_token then auth.refresh = d.refresh_token end
			save()
			return true
		end
		local function refreshToken()
			if not (auth.refresh and auth.clientId) then return false, "not logged in" end
			local ok, err = tokenRequest({ grant_type = "refresh_token", refresh_token = auth.refresh, client_id = auth.clientId })
			if not ok and tostring(err):lower():find("invalid_grant") then auth.refresh = nil save() end
			return ok, err
		end
		local function api(method, path, body)
			if not auth.access or os.clock() > auth.expires - 30 then
				if auth.refresh then refreshToken() end
				if not auth.access then return nil, "not logged in" end
			end
			local function go()
				return httpReq({ Url = API .. path, Method = method, Headers = { Authorization = "Bearer " .. auth.access, ["Content-Type"] = "application/json" }, Body = body or (method ~= "GET" and "" or nil) })
			end
			local res, err = go()
			if res and res.StatusCode == 401 and auth.refresh then
				if refreshToken() then res, err = go() end
			end
			return res, err
		end
		local likedCache = {}
		local function pollOnce()
			local res = api("GET", "/me/player?additional_types=episode")
			-- a manual track set while the request was in flight wins over the reply
			if not res or P.Source == "manual" or not alive then return end
			if res.StatusCode == 204 or (res.StatusCode == 200 and (res.Body == nil or res.Body == "")) then
				P.Source = "spotify" applyTrack(nil) refreshVisible() return
			end
			if res.StatusCode == 429 then task.wait(tonumber(res.Headers and (res.Headers["Retry-After"] or res.Headers["retry-after"])) or 5) return end
			if res.StatusCode ~= 200 then return end
			local d = decode(res.Body)
			if type(d) ~= "table" or type(d.item) ~= "table" then P.Source = "spotify" applyTrack(nil) refreshVisible() return end
			local it = d.item
			local names = {}
			for _, a in (it.artists or {}) do names[#names + 1] = a.name end
			local images = (it.album and it.album.images) or it.images or {}
			local img = images[2] or images[1]
			if it.id and likedCache[it.id] == nil and it.type == "track" then
				likedCache[it.id] = false
				task.spawn(function()
					local r = api("GET", "/me/tracks/contains?ids=" .. it.id)
					local v = r and r.StatusCode == 200 and decode(r.Body)
					if type(v) == "table" then likedCache[it.id] = v[1] == true if P.Track and P.Track.Id == it.id then P.Track.Liked = likedCache[it.id] end end
				end)
			end
			P.Source = "spotify"
			applyTrack({
				Id = it.id, Name = it.name, Artist = (#names > 0 and table.concat(names, ", ")) or (it.show and it.show.name) or "",
				Album = it.album and it.album.name or (it.show and it.show.name) or "", Duration = (tonumber(it.duration_ms) or 0) / 1000,
				Progress = (tonumber(d.progress_ms) or 0) / 1000, Playing = d.is_playing == true, Art = img and img.url,
				Source = "Spotify" .. (type(d.device) == "table" and d.device.name and ("  ·  " .. d.device.name) or ""),
				Shuffle = d.shuffle_state == true, Repeat = d.repeat_state or "off", Liked = it.id and likedCache[it.id] or false,
			})
			refreshVisible()
		end
		local pollSoon = false
		local thread = L.thread(function()
			while alive and Library.Alive ~= false do
				if P.Source ~= "manual" and (auth.access or auth.refresh) then
					local ok, err = pcall(pollOnce)
					if not ok then L.warn("spotify poll: " .. tostring(err)) end
				end
				local waited = 0
				while waited < pollRate and not pollSoon and alive do waited += task.wait(0.25) end
				if pollSoon then pollSoon = false task.wait(0.4) end
			end
		end)

		local function control(action, method, path)
			if P.Source == "manual" then
				local t = P.Track
				if t and action == "play" then t.Progress, t.Playing, t.Stamp = progressNow(), true, os.clock() applyTrack(t)
				elseif t and action == "pause" then t.Progress, t.Playing, t.Stamp = progressNow(), false, os.clock() applyTrack(t) end
				if P.OnControl then E.call(P.OnControl, action) end
				return
			end
			if not (auth.access or auth.refresh) then notify("Spotify: not logged in (Settings)") return end
			task.spawn(function()
				local res = api(method, path)
				if res and res.StatusCode == 403 then notify("Spotify: playback control needs Spotify Premium", L.color("Risky"))
				elseif res and res.StatusCode == 404 then notify("Spotify: no active device")
				elseif res and res.StatusCode >= 400 then notify("Spotify: " .. action .. " failed (HTTP " .. res.StatusCode .. ")") end
				pollSoon = true
			end)
		end

		-- ================= public API =================
		function P:Play() control("play", "PUT", "/me/player/play") end
		function P:Pause() control("pause", "PUT", "/me/player/pause") end
		function P:Toggle() if P.Track and P.Track.Playing then P:Pause() else P:Play() end end
		function P:Next() control("next", "POST", "/me/player/next") end
		function P:Previous() control("previous", "POST", "/me/player/previous") end
		function P:SetShuffle(b)
			if P.Source == "manual" and P.Track then P.Track.Shuffle = b == true end
			control("shuffle", "PUT", "/me/player/shuffle?state=" .. tostring(b == true))
		end
		function P:CycleRepeat()
			local nextMode = ({ off = "context", context = "track", track = "off" })[P.Track and P.Track.Repeat or "off"] or "off"
			if P.Source == "manual" and P.Track then P.Track.Repeat = nextMode end
			control("repeat", "PUT", "/me/player/repeat?state=" .. nextMode)
		end
		function P:Seek(sec)
			sec = math.max(0, tonumber(sec) or 0)
			if P.Track then P.Track.Progress = sec P.Track.Stamp = os.clock() end
			control("seek", "PUT", "/me/player/seek?position_ms=" .. math.floor(sec * 1000))
		end
		function P:Like()
			local t = P.Track
			if not t then return end
			t.Liked = not t.Liked
			if P.Source ~= "manual" and t.Id then
				likedCache[t.Id] = t.Liked
				control("like", t.Liked and "PUT" or "DELETE", "/me/tracks?ids=" .. t.Id)
			elseif P.OnControl then E.call(P.OnControl, "like") end
		end
		function P:SetTrack(t)
			P.Source = t and "manual" or (auth.access or auth.refresh) and "spotify" or "none"
			if t then
				t.Artist = t.Artist or t.Artists
				t.Duration = tonumber(t.Duration) or 0
				t.Progress = tonumber(t.Progress) or 0
				if t.Playing == nil then t.Playing = true end
				if type(t.Lyrics) == "string" then t.Lyrics = { kind = "synced", lines = parseSynced(t.Lyrics) } end
			end
			lastKey = false
			if t then t.Stamp = os.clock() end
			applyTrack(t)
			refreshVisible()
		end
		function P:GetTrack() return P.Track, progressNow() end
		function P:Login(clientId)
			auth.clientId = (clientId and clientId ~= "") and clientId or auth.clientId
			if not auth.clientId or auth.clientId == "" then notify("Spotify: paste your app's Client ID first") return nil end
			local verifier = randomString(64)
			auth.pending = { verifier = verifier, state = randomString(16) }
			local url = AUTH .. "/authorize?" .. form({
				response_type = "code", client_id = auth.clientId, scope = SCOPES, redirect_uri = redirect,
				code_challenge_method = "S256", code_challenge = b64url(sha256(verifier)), state = auth.pending.state,
			})
			save()
			local copied = pcall(function() (setclipboard or toclipboard)(url) end)
			notify(copied and "Spotify login link copied - open it, then paste the address it lands on" or "Spotify: login link printed to the console (F9)")
			if not copied then print("[otterhook] Spotify login: " .. url) end
			return url
		end
		function P:SubmitCode(text)
			text = tostring(text or "")
			local code = text:match("[?&]code=([^&#%s]+)") or text:match("^%s*([%w%-_]+)%s*$")
			local state = text:match("[?&]state=([^&#%s]+)")
			local errp = text:match("[?&]error=([^&#%s]+)")
			if errp then notify("Spotify: login refused (" .. errp .. ")") return false end
			if not code then notify("Spotify: no code in that text") return false end
			if not auth.pending then notify("Spotify: press Login first") return false end
			if state and state ~= auth.pending.state then notify("Spotify: that link is from an older login, press Login again") return false end
			local verifier = auth.pending.verifier
			task.spawn(function()
				local ok, err = tokenRequest({ grant_type = "authorization_code", code = code, redirect_uri = redirect, client_id = auth.clientId, code_verifier = verifier })
				if ok then
					auth.pending = nil
					P.Source = "spotify"
					notify("Spotify: connected")
					pollSoon = true
				else notify("Spotify: login failed (" .. tostring(err) .. ")", L.color("Risky")) end
			end)
			return true
		end
		function P:SetToken(tok)
			tok = tostring(tok or ""):gsub("^%s*Bearer%s+", ""):gsub("%s", "")
			if tok == "" then return end
			auth.access, auth.expires = tok, os.clock() + 3600
			P.Source = "spotify"
			pollSoon = true
		end
		function P:Logout()
			auth.access, auth.refresh, auth.pending = nil, nil, nil
			save()
			P.Source = "none"
			applyTrack(nil)
			refreshVisible()
		end
		function P:IsLoggedIn() return auth.access ~= nil or auth.refresh ~= nil end
		function P:SetVisible(b) P.Visible = b ~= false refreshVisible() end
		function P:SetLyricsVisible(b) P.LyricsVisible = b ~= false curIdx = -1 refreshVisible() end
		function P:SetVisualizerVisible(b) P.VisualizerVisible = b ~= false refreshVisible() end
		function P:SetOffset(s)
			P.Offset = math.floor((tonumber(s) or 0) * 10 + 0.5) / 10
			curIdx = -1
			save()
		end
		function P:SetGlimmer() end   -- (the old panel's light edge; this look has none)
		function P:Destroy()
			if not alive then return end
			alive = false
			pcall(task.cancel, thread)
			L.unpanel(root)
			pcall(function() root:Destroy() end)
			if Library.Spotify == P then Library.Spotify = nil end
		end
		P.Instance, P.LyricsInstance, P.VisualizerInstance = root, lyricsBox, viz

		L.conn(hits.play.MouseButton1Click, function() P:Toggle() end)
		L.conn(hits.next.MouseButton1Click, function() P:Next() end)
		L.conn(hits.prev.MouseButton1Click, function()
			-- like most players: back to the start first, the previous track when already near it
			if P.Source == "manual" and P.Track and progressNow() > 3 then P:Seek(0) else P:Previous() end
		end)

		-- settings rows for a section: P:AddSettings(section)
		function P:AddSettings(section)
			section:Toggle({ Name = "Show Player", Default = P.Visible, Flag = "SpotifyShowPlayer", Callback = function(v) P:SetVisible(v) end })
			section:Toggle({ Name = "Show Lyrics", Default = P.LyricsVisible, Flag = "SpotifyShowLyrics", Callback = function(v) P:SetLyricsVisible(v) end })
			section:Toggle({ Name = "Show Visualizer", Default = P.VisualizerVisible, Flag = "SpotifyShowViz", Callback = function(v) P:SetVisualizerVisible(v) end })
			section:Slider({ Name = "Lyrics Offset", Min = -5, Max = 5, Default = P.Offset, Decimals = 0.1, Suffix = " s", Flag = "_SpotifyOffset", Callback = function(v) P:SetOffset(v) end })
			section:Textbox({ Name = "Client ID", Placeholder = "your Spotify app's Client ID", Default = auth.clientId or "", Flag = "_SpotifyClientId",
				Callback = function(v) if v ~= "" then auth.clientId = v save() end end })
			section:Button({ Name = "Login (copies link)", Callback = function() P:Login() end })
			local codeBox
			codeBox = section:Textbox({ Name = "Paste redirect address", Placeholder = "http://127.0.0.1:8888/callback?code=...", Flag = "_SpotifyCode",
				Callback = function(v) if v ~= "" then P:SubmitCode(v) task.defer(function() codeBox:Set("") end) end end })
			local tokBox
			tokBox = section:Textbox({ Name = "Or paste access token", Placeholder = "BQ... (lasts 1 hour)", Flag = "_SpotifyToken",
				Callback = function(v) if v ~= "" then P:SetToken(v) task.defer(function() tokBox:Set("") end) end end })
			section:Button({ Name = "Logout Spotify", Risky = true, Callback = function() P:Logout() end })
		end

		if auth.refresh then pollSoon = true P.Source = "spotify" end
		applyTrack(nil)
		refreshVisible()
		Library.Spotify = P
		return P
	end
	Library.MusicPlayer = Library.SpotifyPlayer
end


-- ===== runtime/config.lua =====
-- otterhook lib runtime: configs. Library:SaveConfig(name) / LoadConfig / DeleteConfig / ConfigList / SetAutoload / GetAutoload / RunAutoload.
-- Every flag that has a setter (Library.SetFlags) and does not start with "_" is written to <Folders.Configs>/<name>.otter as JSON.
-- Old .json configs of the previous lib (same folder, same format) are still listed and loaded.
-- Value encoding: boolean / number / string as is; Color3 and { Color, Alpha } -> { __t = "color", Color = hex, Alpha };
-- { Key, Mode } (keybinds) -> { __t = "key", Key = "Enum.KeyCode.X" | "None", Mode }; EnumItem -> { __t = "enum", v = "Enum.X.Y" };
-- arrays -> { __t = "list", v = {...} }; string-keyed tables of primitives -> { __t = "map", v = {...} }.
-- Loading hands the setters: colours as { Color = Color3, Alpha = number }, keybinds as { Key = string, Mode = string }, enums as EnumItem,
-- lists / maps as plain tables.
do
	local EXT = ".otter"
	local Http = L.Http

	local function fsReady() return type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function" end
	local function ensureFolders()
		pcall(function()
			for _, f in { Library.Folders.Directory, Library.Folders.Configs } do
				if type(makefolder) == "function" and not (type(isfolder) == "function" and isfolder(f)) then makefolder(f) end
			end
		end)
	end
	local function clean(name) return (tostring(name or ""):gsub("[\\/:%*%?\"<>|]", "")) end
	local function pathOf(name, ext) return Library.Folders.Configs .. "/" .. clean(name) .. (ext or EXT) end
	-- the file a config lives in: the .otter one, else an old .json
	local function existing(name)
		local p = pathOf(name)
		local ok, has = pcall(isfile, p)
		if ok and has then return p end
		p = pathOf(name, ".json")
		ok, has = pcall(isfile, p)
		if ok and has then return p end
		return nil
	end
	L.configPath = pathOf

	local function prim(x) local t = type(x) return t == "string" or t == "number" or t == "boolean" end
	local function pack(v)
		local t = typeof(v)
		if t == "boolean" or t == "string" then return v end
		if t == "number" then if v ~= v or v == math.huge or v == -math.huge then return nil end return v end
		if t == "Color3" then return { __t = "color", Color = v:ToHex(), Alpha = 0 } end
		if t == "EnumItem" then return { __t = "enum", v = tostring(v) } end
		if t ~= "table" then return nil end
		local c = v.HexValue or v.Color
		if c ~= nil and (typeof(c) == "Color3" or type(c) == "string") then
			return { __t = "color", Color = typeof(c) == "Color3" and c:ToHex() or tostring(c):gsub("^#", ""), Alpha = tonumber(v.Alpha or v.Transparency) or 0 }
		end
		if v.Mode ~= nil or v.Key ~= nil then
			local k = v.Key
			if typeof(k) == "EnumItem" then k = tostring(k) end
			return { __t = "key", Key = (L.keyName(k) and tostring(k)) or "None", Mode = tostring(v.Mode or "Toggle") }
		end
		if #v > 0 or next(v) == nil then
			local out = {}
			for i, x in ipairs(v) do
				if prim(x) then out[i] = x elseif typeof(x) == "Color3" then out[i] = x:ToHex() end
			end
			return { __t = "list", v = out }
		end
		local out = {}
		for k, x in v do if type(k) == "string" and prim(x) then out[k] = x end end
		return { __t = "map", v = out }
	end
	local function unpackValue(v)
		if type(v) ~= "table" then return v end
		if v.__t == "color" then
			local ok, c = pcall(Color3.fromHex, tostring(v.Color))
			return { Color = ok and c or Color3.new(1, 1, 1), Alpha = tonumber(v.Alpha) or 0 }
		elseif v.__t == "key" then
			return { Key = v.Key, Mode = v.Mode }
		elseif v.__t == "enum" then
			local a, b = tostring(v.v):match("^Enum%.(%w+)%.(%w+)$")
			local ok, e = pcall(function() return Enum[a][b] end)
			return ok and e or nil
		elseif v.__t == "list" or v.__t == "map" then
			return v.v or {}
		end
		return v
	end
	L.packValue, L.unpackValue = pack, unpackValue

	function Library:ConfigList()
		local out, seen = {}, {}
		if not (fsReady() and type(listfiles) == "function") then return out end
		ensureFolders()
		pcall(function()
			for _, f in listfiles(Library.Folders.Configs) do
				local n = tostring(f):match("([^/\\]+)%.otter$") or tostring(f):match("([^/\\]+)%.json$")
				if n and not seen[n] then seen[n] = true out[#out + 1] = n end
			end
		end)
		table.sort(out, function(a, b) return a:lower() < b:lower() end)
		return out
	end

	-- returns the encoded table of every saveable flag (also used for config export)
	function Library:ConfigData()
		local data = {}
		for flag, v in Library.Flags do
			if type(flag) == "string" and flag:sub(1, 1) ~= "_" and Library.SetFlags[flag] then
				local p = pack(v)
				if p ~= nil then data[flag] = p end
			end
		end
		return data
	end

	function Library:SaveConfig(name)
		name = clean(name)
		if name == "" or not fsReady() then return false end
		ensureFolders()
		local data = Library:ConfigData()
		if not Library.GameName then
			pcall(function() Library.GameName = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
		end
		data._meta = { Game = Library.GameName or tostring(game.PlaceId), GameId = game.GameId, PlaceId = game.PlaceId, Updated = os.time() }
		local ok, err = pcall(function() writefile(pathOf(name), Http:JSONEncode(data)) end)
		if not ok then L.warn("SaveConfig: " .. tostring(err)) end
		return ok
	end

	-- applies an already decoded config table (LoadConfig, imports)
	function Library:ApplyConfig(data)
		if type(data) ~= "table" then return false end
		-- keybinds first: one in "Always" mode switches its toggle on, and the toggle's saved value must win
		local order = {}
		for flag, v in data do
			if flag ~= "_meta" then order[#order + 1] = { flag, v, (type(v) == "table" and v.__t == "key") and 0 or 1 } end
		end
		table.sort(order, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return tostring(a[1]) < tostring(b[1]) end)
		for _, e in order do
			local set = Library.SetFlags[e[1]]
			if set then
				local v = unpackValue(e[2])
				if v ~= nil then pcall(set, v) end
			end
		end
		return true
	end

	function Library:LoadConfig(name)
		name = clean(name)
		if name == "" or not fsReady() then return false end
		local path = existing(name)
		if not path then return false end
		local ok, data = pcall(function() return Http:JSONDecode(readfile(path)) end)
		if not ok or type(data) ~= "table" then return false end
		return Library:ApplyConfig(data)
	end

	function Library:DeleteConfig(name)
		name = clean(name)
		if name == "" or type(delfile) ~= "function" then return false end
		local any = false
		for _, ext in { EXT, ".json" } do
			local p = pathOf(name, ext)
			local okf, has = pcall(isfile, p)
			if okf and has and pcall(delfile, p) then any = true end
		end
		if Library:GetAutoload() == name then Library:SetAutoload("") end
		return any
	end

	function Library:ConfigMeta(name)
		local path = fsReady() and existing(name)
		if not path then return nil end
		local ok, data = pcall(function() return Http:JSONDecode(readfile(path)) end)
		if ok and type(data) == "table" and type(data._meta) == "table" then return data._meta end
		return nil
	end

	local function autoPath() return Library.Folders.Directory .. "/autoload.txt" end
	function Library:GetAutoload()
		if not fsReady() then return "" end
		local ok, v = pcall(function() return isfile(autoPath()) and readfile(autoPath()) or "" end)
		return ok and tostring(v):gsub("%s+$", "") or ""
	end
	function Library:SetAutoload(name)
		if not fsReady() then return false end
		ensureFolders()
		return (pcall(function() writefile(autoPath(), clean(name)) end))
	end
	function Library:RunAutoload()
		local n = Library:GetAutoload()
		if n == "" then return false end
		if Library:LoadConfig(n) then
			Library:Notification(('Auto loaded <font color="#%s">%s</font>'):format(L.color("Accent"):ToHex(), L.escape(n)), 4)
			return true
		end
		return false
	end
end


-- ===== runtime/players.lua =====
-- otterhook lib runtime: the player list (same API as the old lib's).
--   local page, list = window:PlayerListPage({ Name = "Players", Icon, Category, Action = { Name/Tooltip, Callback(player) }, Callback(player|nil, statusLabel, teamLabel) })
--   page:PlayerList(Data) -> list      (any page; the actions go in column 2 when the page has one)
--   list.Player, list.Players[name] = rec { Root, Player, Set(), Update(), Show() }, list:Add(player), list:Remove(name), list:SetStatus(player, status)
--   Library:GetPlayerStatus(player | name) -> "Priority" | "Friendly" | "Neutral";   Library.OnPrioritize(name, status)
do
	Library.PlayerStatuses = Library.PlayerStatuses or {}
	local FRIEND = Color3.fromRGB(83, 220, 120)
	local STATUSES = { "Neutral", "Friendly", "Priority" }
	local function nameOf(p) return typeof(p) == "Instance" and p.Name or tostring(p) end
	function Library:GetPlayerStatus(p) return Library.PlayerStatuses[nameOf(p)] or "Neutral" end

	local count = 0
	function L.PageClass:PlayerList(Data)
		Data = Data or {}
		count += 1
		local id = count
		local page = self
		local Players = L.Players
		local me = L.LocalPlayer
		local field = L.field
		local action = type(field(Data, "Action")) == "table" and field(Data, "Action") or nil

		local listSec = page:Section({ Name = field(Data, "Title") or "Players", Side = 1, Icon = "users" })
		local infoSec = page:Section({ Name = "Selected", Side = math.min(2, page.Columns), Icon = "user" })
		local pl = { Window = page.Window, Page = page, Player = nil, Players = {}, Section = listSec, Info = infoSec }

		-- search field (an element, so it looks like the rest)
		local query = ""
		L.try("playerlist: search", function()
			listSec:Textbox({ Name = "Search", Flag = "_PlSearch" .. id, Placeholder = "Name or display name...", Callback = function(t)
				query = string.lower(tostring(t or ""))
				if pl.Filter then pl.Filter() end
			end })
		end)
		local counter
		L.try("playerlist: counter", function() counter = listSec:Label("0 players") end)

		-- the rows container inside the section
		local rows = L.new("Frame", { Name = "players", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 100000 }, listSec.Content)
		L.list(rows, 2)
		pl.Items = { Playerlist = Library.Wrap(rows) }

		-- the right side: who is selected, status, action
		local infoName, infoTeam, statusDd
		L.try("playerlist: info", function()
			infoName = infoSec:Label("No player selected")
			infoTeam = infoSec:Label("-")
		end)
		local function counts()
			local total, prio, friends = 0, 0, 0
			for name in pl.Players do
				total += 1
				local s = Library.PlayerStatuses[name]
				if s == "Priority" then prio += 1 elseif s == "Friendly" then friends += 1 end
			end
			if counter then pcall(function() counter:SetText(("%d players  /  %d priority  /  %d friendly"):format(total, prio, friends)) end) end
		end
		local function reorder()
			local order = {}
			for _, r in pl.Players do order[#order + 1] = r end
			local function rank(r)
				if r.Player == me then return 0 end
				local s = Library.PlayerStatuses[r.Name]
				return s == "Priority" and 1 or s == "Friendly" and 2 or 3
			end
			table.sort(order, function(a, b)
				local ra, rb = rank(a), rank(b)
				if ra ~= rb then return ra < rb end
				return a.Name:lower() < b.Name:lower()
			end)
			for i, r in order do r.Root.LayoutOrder = i end
		end
		function pl.Filter()
			for _, r in pl.Players do
				local p = r.Player
				r.Root.Visible = query == "" or p.Name:lower():find(query, 1, true) ~= nil or p.DisplayName:lower():find(query, 1, true) ~= nil
			end
		end
		local function showInfo()
			local p = pl.Player
			if not infoName then return end
			if not p then
				pcall(function() infoName:SetText("No player selected") infoTeam:SetText("-") end)
				return
			end
			local r = pl.Players[p.Name]
			if r then r:Update() end
			pcall(function()
				infoName:SetText(p.DisplayName .. "  (@" .. p.Name .. ")")
				infoTeam:SetText((p.Team and p.Team.Name or "No team") .. "  /  " .. (r and r.Distance or "-"))
			end)
		end

		L.try("playerlist: status", function()
			statusDd = infoSec:Dropdown({ Name = "Status", Flag = "_PlStatus" .. id, Items = STATUSES, Default = "Neutral", Callback = function(v)
				if type(v) == "table" then v = v[1] end
				if pl.Player and pl.Player ~= me and v and Library:GetPlayerStatus(pl.Player) ~= v then pl:SetStatus(pl.Player, v) end
			end })
		end)
		if action then
			L.try("playerlist: action", function()
				infoSec:Button({ Name = tostring(action.Name or action.Tooltip or "Action"), Risky = action.Risky, Callback = function()
					if pl.Player and action.Callback then task.spawn(L.safe, action.Callback, pl.Player) end
				end })
			end)
		end

		function pl:SetStatus(player, status)
			local name = nameOf(player)
			if me and name == me.Name then return end
			if status ~= "Priority" and status ~= "Friendly" then status = "Neutral" end
			Library.PlayerStatuses[name] = status ~= "Neutral" and status or nil
			Library.Flags.PlayerListPlayerStatus = status
			local r = pl.Players[name]
			if r then r:Show() end
			if pl.Player and pl.Player.Name == name and statusDd then pcall(function() statusDd:Set(status) end) end
			counts()
			reorder()
			if Library.OnPrioritize then pcall(Library.OnPrioritize, name, status) end
		end

		function pl:Add(player)
			if pl.Players[player.Name] then return pl.Players[player.Name] end
			local isMe = player == me
			local root = L.new("Frame", { Name = "player", Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Theme = { BackgroundColor3 = "Element Hover" } }, rows)
			L.corner(root, 6)
			local face = L.new("ImageLabel", {
				Name = "face", Position = UDim2.fromOffset(4, 5), Size = UDim2.fromOffset(20, 20), ZIndex = root.ZIndex + 1,
				Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(math.max(player.UserId, 1)), Theme = { BackgroundColor3 = "Element" },
			}, root)
			L.new("UICorner", { CornerRadius = UDim.new(1, 0) }, face)
			local display = L.new("TextLabel", {
				Name = "display", BackgroundTransparency = 1, Position = UDim2.fromOffset(31, 3), Size = UDim2.new(1, -100, 0, 14), ZIndex = root.ZIndex + 1,
				FontFace = Library.FontSemi, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
				Text = player.DisplayName, Theme = { TextColor3 = "Text" },
			}, root)
			local user = L.new("TextLabel", {
				Name = "user", BackgroundTransparency = 1, Position = UDim2.fromOffset(31, 16), Size = UDim2.new(1, -100, 0, 12), ZIndex = root.ZIndex + 1,
				FontFace = Library.Font, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
				Text = "@" .. player.Name, Theme = { TextColor3 = "Dim Text" },
			}, root)
			local tag = L.new("TextLabel", {
				Name = "tag", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(64, 14),
				ZIndex = root.ZIndex + 1, FontFace = Library.FontBold, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Right, Text = "",
			}, root)
			local hit = L.click(root)
			local rec = {
				Name = player.Name, Player = player, Root = root, Selected = false, Distance = "-",
				PlayerButton = Library.Wrap(root), PlayerName = Library.Wrap(display), PlayerTeam = Library.Wrap(user), PlayerStatus = Library.Wrap(tag),
			}
			local hovered = false
			function rec:Show()
				local s = Library.PlayerStatuses[player.Name]
				if isMe then tag.Text = "YOU" L.theme(tag, "TextColor3", "Accent")
				elseif s == "Priority" then tag.Text = "PRIORITY" L.theme(tag, "TextColor3", "Risky")
				elseif s == "Friendly" then tag.Text = "FRIENDLY" L.unbind(tag, "TextColor3") tag.TextColor3 = FRIEND
				else tag.Text = "" end
				local bg = rec.Selected and "Active" or "Element Hover"
				L.theme(root, "BackgroundColor3", bg)
				L.tween(root, { BackgroundTransparency = (rec.Selected or hovered) and 0 or 1 }, 0.12)
				L.themeTween(display, "TextColor3", rec.Selected and "Bright Text" or "Text", 0.12)
			end
			function rec:Toggle(mode) rec.Selected = mode == "Active" rec:Show() end
			function rec:Set()
				if rec.Selected then
					rec:Toggle("Inactive")
					pl.Player = nil
				else
					for _, o in pl.Players do if o.Selected then o:Toggle("Inactive") end end
					rec:Toggle("Active")
					pl.Player = player
					Library.Flags.PlayerListPlayerStatus = Library:GetPlayerStatus(player)
					if statusDd then pcall(function() statusDd:Set(Library:GetPlayerStatus(player)) end) end
				end
				showInfo()
				if Data.Callback then L.safe(Data.Callback, pl.Player, rec.PlayerStatus, rec.PlayerTeam) end
			end
			function rec:Update()
				if isMe then rec.Distance = "you" return end
				local mine, theirs = me and me.Character, player.Character
				local a = mine and mine:FindFirstChild("HumanoidRootPart")
				local b = theirs and theirs:FindFirstChild("HumanoidRootPart")
				rec.Distance = (a and b) and (math.floor((a.Position - b.Position).Magnitude + 0.5) .. " studs") or "not spawned"
			end
			L.hover(hit, function() hovered = true rec:Show() end, function() hovered = false rec:Show() end)
			L.conn(hit.MouseButton1Click, function() rec:Set() end)
			-- right click cycles the status (Neutral -> Friendly -> Priority)
			L.conn(hit.MouseButton2Click, function()
				if isMe then return end
				local cur = table.find(STATUSES, Library:GetPlayerStatus(player)) or 1
				pl:SetStatus(player, STATUSES[cur % #STATUSES + 1])
			end)
			pl.Players[player.Name] = rec
			rec:Show()
			counts()
			reorder()
			pl.Filter()
			return rec
		end

		function pl:Remove(name)
			name = nameOf(name)
			local r = pl.Players[name]
			if not r then return end
			pcall(function() r.Root:Destroy() end)
			pl.Players[name] = nil
			if pl.Player and pl.Player.Name == name then
				pl.Player = nil
				showInfo()
				if Data.Callback then L.safe(Data.Callback, nil) end
			end
			counts()
		end

		for _, p in Players:GetPlayers() do pl:Add(p) end
		L.conn(Players.PlayerAdded, function(p) pl:Add(p) end)
		L.conn(Players.PlayerRemoving, function(p) pl:Remove(p.Name) end)
		-- the selected player's team / distance while the page is on screen
		L.loop(0.5, function()
			if not rows.Parent then return false end
			if pl.Player and L.visible(rows) then showInfo() end
		end)
		page.PlayerListData = pl
		return pl
	end

	function L.WindowClass:PlayerListPage(Data)
		Data = Data or {}
		local name = L.field(Data, "Name") or "Players"
		local page = self:Page({ Name = L.field(Data, "SubName") or "List", Category = L.field(Data, "Category") or name, Icon = L.field(Data, "Icon") or "users", Columns = 2 })
		return page, page:PlayerList(Data)
	end
end

if L.genv then L.genv.Library = Library end


if getgenv then pcall(function() getgenv().Library = Library end) end
return Library
