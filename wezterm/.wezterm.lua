local wezterm = require("wezterm")
local constants = require("constants")
local config = {}

-- If using config_builder (recommended for newer versions)
if wezterm.config_builder then
	config = wezterm.config_builder()
end

-- Set WSL Debian as the default startup domain
config.default_domain = "WSL:Debian"

-- Hide the title bar and window frame borders completely
config.window_decorations = "RESIZE"

-- Change the window title to a custom text message
wezterm.on("format-window-title", function(tab, pane, tabs, panes, config)
	return "# Super Peace ✌️"
end)

-- Hide the tab bar unless you have more than 1 tab open
config.hide_tab_bar_if_only_one_tab = true

-- Make the window margins tight for a clean edge look
config.window_padding = {
	left = 0,
	right = 0,
	top = 0,
	bottom = 0,
}

-- Font setting
config.font_size = 10.5
config.line_height = 1.2
config.font = wezterm.font("CommitMono Nerd Font")

-- Color theme
config.color_scheme = "Square"
config.colors = {
	background = "#000000",
}

-- so nvim follow wezterm theme
config.term = "xterm-256color"

-- background (https://www.youtube.com/watch?v=l5c5ucQvKOA&t=438s)
config.window_background_image = constants.bg_image
config.background = {
	{
		source = { File = constants.bg_image },
		-- options: "Size", "Cover", or "Contain" ("Contain" keeps the aspect ratio without cropping)
		repeat_x = "NoRepeat",
		repeat_y = "NoRepeat",
		hsb = { brightness = 1.0 },
		-- Centering the image
		vertical_align = "Middle",
		horizontal_align = "Center",
	},
}

-- Tmux Prefix / Leader key (Ctrl+b)
config.leader = { key = "b", mods = "CTRL", timeout_milliseconds = 1000 }

config.keys = {
	-- 2. Vertical split: Leader + v
	{
		key = "_",
		mods = "LEADER|SHIFT",
		action = wezterm.action.SplitVertical({ domain = "CurrentPaneDomain" }),
	},
	-- 3. Horizontal split: Leader + h
	{
		key = "|",
		mods = "LEADER|SHIFT",
		action = wezterm.action.SplitHorizontal({ domain = "CurrentPaneDomain" }),
	},

	-- [Optional] Navigate panes using Leader + h/j/k/l (Vim-style)
	{ key = "h", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Left") },
	{ key = "j", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Down") },
	{ key = "k", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Up") },
	{ key = "l", mods = "LEADER", action = wezterm.action.ActivatePaneDirection("Right") },

	-- [Optional] Toggle Zoom (Max Screen) like Tmux Leader + z
	{ key = "z", mods = "LEADER", action = wezterm.action.TogglePaneZoomState },
}

return config
