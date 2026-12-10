-- cmd+k keeps Rex's session picker; ctrl+a>o opens the tm-style picker in rex-tm.lua.
rex.bind("shift+cmd+k", "com.superlogical.terminal.clear")
rex.bind("ctrl+a>o", "tm")
rex.bind("ctrl+a>m", "client.palette.toggle")

-- Renames the session Rex creates for itself to "home".
-- A reload keeps the watcher that is already listening.
local home = os.getenv("HOME")
local watcher = home .. "/.config/rex/name_session.lua"
local cli = home
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
local found = rex.exec({ "pgrep", "-f", 'name_session.lua"? --all' })
if not (found and found.code == 0) then
	rex.exec.start({
		"sh",
		"-c",
		string.format(
			'cli=%q; [ -x "$cli" ] || cli=rex; until env -u REX_BLOCK -u REX_SESSION -u REX_CLIENT "$cli" do --autostart=false %q --all >/dev/null 2>&1; do sleep 2; done',
			cli,
			watcher
		),
	}, { detach = true })
end

-- tmux (~/.tmux.conf)
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>t", "client.tab.new")
rex.bind("ctrl+a>c", "client.tab.close")
rex.bind("ctrl+a>n", "client.tab.next")
rex.bind("ctrl+a>p", "client.tab.previous")
rex.bind("ctrl+a>1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+a>2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+a>3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+a>4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+a>5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+a>6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+a>7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+a>8", "client.tab.goto", { index = 8 })
rex.bind("ctrl+a>9", "client.tab.goto", { index = 9 })
rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
rex.bind("ctrl+a>s", "pane.split", { direction = "down" })
rex.bind("ctrl+a>shift+s", "tm_split_full", { direction = "down" })
rex.bind("ctrl+a>shift+v", "tm_split_full", { direction = "right" })
rex.bind("ctrl+a>x", "tm_kill_pane")
rex.bind("ctrl+a>d", "tm_default_session") -- Tmux's detach: go to the previous session, leaving this one running
rex.bind("ctrl+a>left", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>right", "pane.focus", { direction = "right" })
rex.bind("ctrl+a>up", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>down", "pane.focus", { direction = "down" })
rex.bind("ctrl+a>a", "tm_focus_next_pane")
rex.bind("ctrl+a>shift+left", "pane.move.left")
rex.bind("ctrl+a>shift+right", "pane.move.right")
rex.bind("ctrl+a>shift+up", "pane.move.up")
rex.bind("ctrl+a>shift+down", "pane.move.down")
rex.bind("ctrl+a>shift+[", "tm_swap_previous_pane")
rex.bind("ctrl+a>[", "tm_swap_previous_pane")
rex.bind("ctrl+a>shift+]", "tm_swap_next_pane")
rex.bind("ctrl+a>]", "tm_swap_next_pane")
rex.bind("ctrl+a>z", "pane.zoom")
rex.bind("ctrl+a>=", "pane.balance")
rex.bind("ctrl+a>alt+left", "tm_resize_and_repeat", { direction = "left" })
rex.bind("ctrl+a>alt+right", "tm_resize_and_repeat", { direction = "right" })
rex.bind("ctrl+a>alt+up", "tm_resize_and_repeat", { direction = "up" })
rex.bind("ctrl+a>alt+down", "tm_resize_and_repeat", { direction = "down" })
rex.bind("ctrl+a>r", "client.config.reload")

rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/alt+left", "pane.resize", { amount = 1, direction = "left" })
rex.bind("repeat/alt+right", "pane.resize", { amount = 1, direction = "right" })
rex.bind("repeat/alt+up", "pane.resize", { amount = 1, direction = "up" })
rex.bind("repeat/alt+down", "pane.resize", { amount = 1, direction = "down" })

require("rex-tm")

-- pane.close refuses the last pane in a tab. This follows tmux's kill-pane, and
-- lands on the previous session, where tmux would detach.
rex.action({
	name = "tm_kill_pane",
	title = "tm: Kill Pane",
	description = "Closes the focused pane, its tab if it was the last pane, and its session if it was the last tab, landing on the previous session, or a new home session if there is none.",
	run = function(ctx)
		-- The app closes panes and tabs itself; closing them from here leaves it
		-- reporting that the session is gone. A session is only destroyed here once
		-- the app has left it for another session.
		local view = rex.call("session.view", { session_id = ctx.session_id })
		local windows = view.windows or {}
		for _, window in ipairs(windows) do
			local count, mine = 0, false
			for _, layer in ipairs(window.layers or {}) do
				for _, block in ipairs(layer.blocks or {}) do
					count = count + 1
					mine = mine or block.block_id == ctx.block_id
				end
			end
			if mine and count == 1 then
				if #windows > 1 then
					rex.client.queue("client.tab.close")
					return
				end
				-- Closing home itself gets a fresh home rather than landing back on this one.
				if (view.label or ""):lower() == "home" then
					rex.call("session.set_label", { session_id = ctx.session_id, label = "closing" })
				end
				local _, err = rex.invoke("tm_default_session")
				if err ~= nil then
					error(err, 0)
				end
				rex.call("session.destroy", { session_id = ctx.session_id })
				return
			end
		end
		rex.client.queue("pane.close")
	end,
})

-- pane.focus only takes a direction; this follows tmux's select-pane -t :.+
rex.action({
	name = "tm_focus_next_pane",
	title = "tm: Focus Next Pane",
	description = "Moves focus to the next pane in the tab, wrapping from the last to the first.",
	run = function(ctx)
		rex.call("session.focus_next_pane", { session_id = ctx.session_id, wrap = true })
	end,
})

-- tmux's swap-pane -t '{previous}'; session.swap_blocks keeps focus on the
-- focused pane as it follows it to its new place.
rex.action({
	name = "tm_swap_previous_pane",
	title = "tm: Swap Pane With Previous",
	description = "Swaps the focused pane with the previous pane in layout order in its tab, wrapping from the first pane to the last.",
	run = function(ctx)
		if not ctx.block_id then
			return
		end
		local view = rex.call("session.view", { session_id = ctx.session_id })
		for _, window in ipairs(view.windows or {}) do
			local blocks = {}
			for _, layer in ipairs(window.layers or {}) do
				for _, block in ipairs(layer.blocks or {}) do
					table.insert(blocks, block.block_id)
				end
			end
			for i, block_id in ipairs(blocks) do
				if block_id == ctx.block_id and #blocks > 1 then
					local previous = blocks[i - 1] or blocks[#blocks]
					rex.call("session.swap_blocks", {
						session_id = ctx.session_id,
						block_id = ctx.block_id,
						other_block_id = previous,
					})
					return
				end
			end
		end
	end,
})

-- tmux's swap-pane -t '{next}'; the counterpart of tm_swap_previous_pane.
rex.action({
	name = "tm_swap_next_pane",
	title = "tm: Swap Pane With Next",
	description = "Swaps the focused pane with the next pane in layout order in its tab, wrapping from the last pane to the first.",
	run = function(ctx)
		if not ctx.block_id then
			return
		end
		local view = rex.call("session.view", { session_id = ctx.session_id })
		for _, window in ipairs(view.windows or {}) do
			local blocks = {}
			for _, layer in ipairs(window.layers or {}) do
				for _, block in ipairs(layer.blocks or {}) do
					table.insert(blocks, block.block_id)
				end
			end
			for i, block_id in ipairs(blocks) do
				if block_id == ctx.block_id and #blocks > 1 then
					local following = blocks[i + 1] or blocks[1]
					rex.call("session.swap_blocks", {
						session_id = ctx.session_id,
						block_id = ctx.block_id,
						other_block_id = following,
					})
					return
				end
			end
		end
	end,
})

-- pane.split only splits the focused pane; this follows tmux's split-window -f.
-- Anchoring the layer's top split puts the old layout on one side and the new
-- pane on the other, spanning the whole tab.
rex.action({
	name = "tm_split_full",
	title = "tm: Split Full Width or Height",
	description = "Opens a pane below or to the right of every pane in the tab, in the focused pane's directory.",
	args = { direction = "string" },
	run = function(ctx, args)
		local view = rex.call("session.view", { session_id = ctx.session_id })
		local layer
		for _, window in ipairs(view.windows or {}) do
			for _, candidate in ipairs(window.layers or {}) do
				for _, block in ipairs(candidate.blocks or {}) do
					if block.block_id == ctx.block_id then
						layer = candidate
					end
				end
			end
		end
		local top = layer and layer.layout and layer.layout.split
		-- pwd is empty until the shell reports it, so fall back to the running program's.
		local terminal = "com.superlogical.terminal"
		local cwd = (rex.block.call(terminal, "pwd", { block_id = ctx.block_id }) or {}).pwd
		if not cwd or cwd == "" then
			local process = rex.block.call(terminal, "process", { block_id = ctx.block_id }) or {}
			cwd = process.foreground and process.foreground.cwd
		end
		rex.call("session.new_split", {
			session_id = ctx.session_id,
			anchor_id = top and top.split_id or ctx.block_id,
			direction = args.direction == "right" and "horizontal" or "vertical",
			side = "after",
			focus = true,
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell",
				options = { cwd = cwd },
			}),
		})
	end,
})

-- tmux's bind -r keeps the key live without the prefix; Rex ends a key sequence
-- after its last key. So this resizes once and stays in repeat mode, where
-- alt+arrows keep resizing until Esc or Enter.
rex.action({
	name = "tm_resize_and_repeat",
	title = "tm: Resize Pane and Keep Resizing",
	description = "Resizes the focused pane; alt+arrows keep resizing until Esc or Enter.",
	args = { direction = "string" },
	run = function(_, args)
		rex.client.queue("pane.resize", { amount = 1, direction = args.direction })
		rex.client.queue("client.mode.enter", { name = "repeat" })
	end,
})

-- Appearance and interface settings, which have no config-file settings in this Rex version.
rex.action({
	name = "apply_settings",
	title = "Apply My Settings",
	description = "Applies my font, spacing, theme, cursor trail, pane, animation and notification preferences.",
	run = function()
		-- Shared with Ghostty; needs the ghostty package stowed.
		local theme = home .. "/.config/ghostty/themes/rpg"
		rex.client.queue("client.theme.import", { path = theme })
		rex.client.queue("client.setting.themes.dark.palette", { value = "rpg" })
		rex.client.queue("client.setting.terminal.typography.font", { value = "UbuntuMono Nerd Font" })
		rex.client.queue("client.setting.terminal.typography.size", { value = 18 })
		rex.client.queue("client.setting.terminal.typography.line_height", { value = 16 })
		rex.client.queue("client.setting.terminal.selection.corners", { value = false })
		rex.client.queue("client.setting.terminal.colors.contrast", { value = false })
		rex.client.queue("client.setting.interface.pane_padding.horizontal", { value = 8 })
		rex.client.queue("client.setting.interface.pane_padding.vertical", { value = 4 })
		rex.client.queue("client.setting.terminal.cursor.shaders", { value = true })
		rex.client.queue("client.setting.terminal.cursor.shader", { value = "warp" })
		rex.client.queue(
			"client.setting.interface.toolbar.auto_hide_toolbar",
			{ value = "always_show" }
		)
		rex.client.queue("client.setting.interface.panes.headers", { value = "hidden" })
		rex.client.queue("client.setting.interface.panes.density", { value = "comfortable" })
		rex.client.queue("client.setting.interface.tab_behavior.fill", { value = false })
		rex.client.queue("client.setting.interface.tabs.count", { value = 0 })
		rex.client.queue("client.setting.interface.tabs.shell_icon_theme", { value = "theme" })
		rex.client.queue("client.setting.interface.app_icon.show_app_icon", { value = "dock_only" })
		rex.client.queue("client.setting.interface.animation.style", { value = "snappy" })
		rex.client.queue("client.setting.interface.splits_focus.autobalance", { value = true })
		rex.client.queue("client.setting.interface.pane_padding.program_background", { value = true })
		rex.client.queue("client.setting.interface.active_panes.active_border", { value = true })
		rex.client.queue(
			"client.setting.interface.active_panes.active_border_color",
			{ value = "green" }
		)
		rex.client.queue("client.setting.interface.active_panes.active_border_opacity", { value = 50 })
		rex.client.queue(
			"client.setting.interface.active_panes.active_border_animation",
			{ value = "fade" }
		)
		rex.client.queue("client.setting.interface.inactive_panes.content_opacity", { value = 100 })
		rex.client.queue("client.setting.interface.inactive_panes.surface_opacity", { value = 100 })
		rex.client.queue("client.setting.terminal.advanced_fonts.smoothing", { value = false })
		rex.client.queue("client.setting.notifications.activity.status_done", {
			dock_badge = true,
			notifications = true,
			sound = true,
			sound_name = "ready",
			tabs = true,
		})
	end,
})
