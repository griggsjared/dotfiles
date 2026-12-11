rex.bind("shift+cmd+k", "com.superlogical.terminal.clear")

-- Starts name_session.lua, the background watcher. A reload keeps the one
-- already running, even if its file changed.
local home = os.getenv("HOME")
local watcher = home .. "/.config/rex/name_session.lua"
local found = rex.exec({ "pgrep", "-f", 'name_session.lua"? --all' })
if not (found and found.code == 0) then
	rex.exec.start({
		"sh",
		"-c",
		string.format(
			"until env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT %q do --autostart=false %q --all >/dev/null 2>&1; do sleep 2; done",
			require("rex-bin"),
			watcher
		),
	}, { detach = true })
end

require("rex-tm")

-- Appearance and interface settings, which have no config-file settings in this Rex version.
rex.action({
	name = "apply_settings",
	title = "Apply My Settings",
	description = "Applies my font, spacing, theme, cursor trail, pane, animation and notification preferences.",
	run = function(ctx)
		-- Shared with Ghostty; needs the ghostty package stowed.
		local theme = home .. "/.config/ghostty/themes/rpg"
		-- ios marks the settings Rex for iOS has, from its actions reference.
		local settings = {
			{ "client.theme.import", { path = theme } },
			{ "client.setting.themes.dark.palette", { value = "rpg" } },
			{ "client.setting.terminal.typography.font", { value = "UbuntuMono Nerd Font" }, ios = true },
			{ "client.setting.terminal.typography.size", { value = 18 }, ios = true },
			{ "client.setting.terminal.typography.line_height", { value = 16 }, ios = true },
			{ "client.setting.terminal.selection.corners", { value = false } },
			{ "client.setting.terminal.colors.contrast", { value = false }, ios = true },
			{ "client.setting.interface.pane_padding.horizontal", { value = 8 } },
			{ "client.setting.interface.pane_padding.vertical", { value = 4 } },
			{ "client.setting.terminal.cursor.shaders", { value = true }, ios = true },
			{ "client.setting.terminal.cursor.shader", { value = "warp" }, ios = true },
			{ "client.setting.interface.toolbar.auto_hide_toolbar", { value = "always_show" } },
			{ "client.setting.interface.panes.headers", { value = "hidden" } },
			{ "client.setting.interface.panes.density", { value = "comfortable" } },
			{ "client.setting.interface.tab_behavior.fill", { value = false } },
			{ "client.setting.interface.tabs.count", { value = 0 } },
			{ "client.setting.interface.tabs.shell_icon_theme", { value = "theme" } },
			{ "client.setting.interface.app_icon.show_app_icon", { value = "dock_only" } },
			{ "client.setting.interface.animation.style", { value = "snappy" }, ios = true },
			{ "client.setting.interface.splits_focus.autobalance", { value = true }, ios = true },
			{ "client.setting.interface.pane_padding.program_background", { value = true } },
			{ "client.setting.interface.active_panes.active_border", { value = true }, ios = true },
			{
				"client.setting.interface.active_panes.active_border_color",
				{ value = "green" },
				ios = true,
			},
			{ "client.setting.interface.active_panes.active_border_opacity", { value = 50 }, ios = true },
			{
				"client.setting.interface.active_panes.active_border_animation",
				{ value = "fade" },
				ios = true,
			},
			{ "client.setting.interface.inactive_panes.content_opacity", { value = 100 } },
			{ "client.setting.interface.inactive_panes.surface_opacity", { value = 100 } },
			{ "client.setting.terminal.advanced_fonts.smoothing", { value = false } },
			{
				"client.setting.notifications.activity.status_done",
				{
					dock_badge = true,
					notifications = true,
					sound = true,
					sound_name = "ready",
					tabs = true,
				},
			},
		}
		local inspected = rex.call("client.inspect", { client_id = ctx.client_id })
		local ios = inspected and inspected.client.info.platform == "ios"
		for _, setting in ipairs(settings) do
			if setting.ios or not ios then
				rex.client.queue(setting[1], setting[2])
			end
		end
	end,
})
