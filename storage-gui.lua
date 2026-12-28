-- Haggis Quantum Storage: standalone unit window, built declaratively.
local shared = require "quantum"

local WINDOW = "ishfm_qs_gui"
local GHOST_WINDOW = "ishfm_qs_ghost_gui"
local CLOSE_BUTTON = "ishfm_qs_gui_close"

-- kW/MW/GW... formatter for the power readout
local POWER_UNITS = {"kW", "MW", "GW", "TW", "PW", "EW"}
local function format_power(joules_per_tick)
	local value = joules_per_tick * 60 / 1e3
	local tier = 1
	while value >= 1000 and tier < #POWER_UNITS do
		value = value / 1000
		tier = tier + 1
	end
	if tier == 1 then
		return string.format("%.0f%s", value, POWER_UNITS[tier])
	end
	return string.format("%.2f%s", value, POWER_UNITS[tier])
end

-- declarative element construction: {type, name, style, props..., children = {...}}
local function construct(parent, spec)
	local children = spec.children
	local style_mods = spec.style_mods
	local elem_mods = spec.elem_mods
	spec.children, spec.style_mods, spec.elem_mods = nil, nil, nil

	local element = parent.add(spec)
	if elem_mods then
		for key, value in pairs(elem_mods) do
			element[key] = value
		end
	end
	if style_mods then
		for key, value in pairs(style_mods) do
			element.style[key] = value
		end
	end
	for _, child in pairs(children or {}) do
		construct(element, child)
	end
	return element
end

local function window_definition(entity)
	local tags = {unit_number = entity.unit_number}
	return {
		type = "frame", name = WINDOW, direction = "vertical", tags = tags,
		style_mods = {width = 448},
		children = {
			{
				type = "flow", name = "titlebar", direction = "horizontal",
				children = {
					{type = "label", caption = {"entity-name.ishfm-qs-quantum-storage"}, style = "frame_title"},
					{type = "empty-widget", name = "drag", style = "draggable_space_header",
						style_mods = {horizontally_stretchable = true, height = 24, right_margin = 4}},
					{type = "sprite-button", name = CLOSE_BUTTON, style = "frame_action_button",
						sprite = "utility/close", mouse_button_filter = {"left"}, tags = tags},
				},
			},
			{
				type = "frame", name = "body", direction = "vertical", style = "inside_shallow_frame_with_padding",
				children = {
					{
						type = "flow", name = "column", direction = "vertical",
						style_mods = {vertical_spacing = 8, vertical_align = "center", margin = {-4, 0, -4, 0}},
						children = {
							{
								type = "flow", name = "power_row", direction = "horizontal",
								style_mods = {vertical_align = "center", horizontal_align = "right", width = 400},
								children = {
									{type = "label", name = "readout", style_mods = {right_margin = 4}},
									{type = "progressbar", name = "charge", style = "electric_satisfaction_progressbar",
										style_mods = {width = 150}},
								},
							},
							{
								type = "flow", name = "status_row", direction = "horizontal",
								style_mods = {vertical_align = "center"},
								children = {
									{type = "sprite", name = "lamp", elem_mods = {resize_to_sprite = false},
										style_mods = {width = 16, height = 16}},
									{type = "label", name = "state_label"},
								},
							},
							-- the status text right above is the bar's caption
							{
								type = "flow", name = "field_row", direction = "horizontal",
								style_mods = {horizontally_stretchable = true},
								children = {
									{type = "progressbar", name = "field_bar", style = "electric_satisfaction_progressbar",
										tooltip = {"mod-gui.containment-field-tooltip"},
										style_mods = {horizontally_stretchable = true}},
								},
							},
							{type = "entity-preview", name = "preview", style = "wide_entity_button",
								elem_mods = {entity = entity, visible = true},
								style_mods = {height = 155, horizontally_stretchable = true}},
							{
								type = "flow", name = "stock_row", direction = "horizontal",
								style_mods = {vertical_align = "center"},
								children = {
									{type = "sprite-button", name = "stock_icon", mouse_button_filter = {"left"},
										tags = tags, style_mods = {width = 32, height = 32}},
									{type = "label", name = "stock_label"},
								},
							},
							{type = "line", name = "divider"},
							{type = "sprite-button", name = "prime_slot", style = "inventory_slot",
								tooltip = {"mod-gui.no-input-item"}, tags = tags},
						},
					},
				},
			},
		},
	}
end

-- a ghost gets the same window family as the real unit: title, status lamp,
-- preview. No live rows, nothing exists yet to report on
local function ghost_window_definition(entity)
	return {
		type = "frame", name = GHOST_WINDOW, direction = "vertical",
		style_mods = {width = 448},
		children = {
			{
				type = "flow", name = "titlebar", direction = "horizontal",
				children = {
					{type = "label", caption = {"entity-name.ishfm-qs-quantum-storage"}, style = "frame_title"},
					{type = "empty-widget", name = "drag", style = "draggable_space_header",
						style_mods = {horizontally_stretchable = true, height = 24, right_margin = 4}},
					{type = "sprite-button", name = CLOSE_BUTTON, style = "frame_action_button",
						sprite = "utility/close", mouse_button_filter = {"left"}},
				},
			},
			{
				type = "frame", name = "body", direction = "vertical", style = "inside_shallow_frame_with_padding",
				children = {
					{
						type = "flow", name = "column", direction = "vertical",
						style_mods = {vertical_spacing = 8, vertical_align = "center", margin = {-4, 0, -4, 0}},
						children = {
							{
								type = "flow", name = "status_row", direction = "horizontal",
								style_mods = {vertical_align = "center"},
								children = {
									{type = "sprite", name = "lamp", sprite = "utility/status_yellow",
										elem_mods = {resize_to_sprite = false},
										style_mods = {width = 16, height = 16}},
									{type = "label", name = "state_label", caption = {"entity-status.ishfm-qs-ghost"}},
								},
							},
							{type = "entity-preview", name = "preview", style = "wide_entity_button",
								elem_mods = {entity = entity, visible = true},
								style_mods = {height = 155, horizontally_stretchable = true}},
						},
					},
				},
			},
		},
	}
end

local function stock_caption(item, quality, total)
	local pieces = {"", "[font=default-semibold]"}
	local q = prototypes.quality[quality]
	if q.level ~= 0 then
		pieces[#pieces + 1] = string.format("[color=%s,%s,%s]", q.color.r, q.color.g, q.color.b)
	else
		pieces[#pieces + 1] = "[color=255,230,192]"
	end
	pieces[#pieces + 1] = prototypes.item[item].localised_name
	if q.level ~= 0 then
		pieces[#pieces + 1] = {"", " (", q.localised_name, ")"}
	end
	pieces[#pieces + 1] = ":[/color][/font] " .. shared.compactify(total)
	return pieces
end

local function refresh(window, first_draw)
	local unit_data = storage.units[window.tags.unit_number]
	if not unit_data then
		window.destroy()
		return
	end

	local entity = unit_data.entity
	local powersource = unit_data.powersource
	-- a unit can be invalidated without a destroy event (script destroy, deleted
	-- surface); a window left open on it would keep feeding clicks to dead objects
	if not (entity.valid and powersource.valid) then
		window.destroy()
		return
	end

	local column = window.body.column
	local field_max = unit_data.max_field or shared.max_containment_field
	local field = unit_data.containment_field or 0
	local marked = entity.to_be_deconstructed()

	local buffered = 0
	if unit_data.item then
		local id = {name = unit_data.item, quality = unit_data.quality or "normal"}
		buffered = unit_data.inventory.get_item_count(id)

		if first_draw or not marked then
			local icon = column.stock_row.stock_icon
			icon.sprite = "item/" .. unit_data.item
			icon.elem_tooltip = {type = "item-with-quality", name = unit_data.item, quality = unit_data.quality or "normal"}
			column.stock_row.stock_label.caption = stock_caption(unit_data.item, unit_data.quality or "normal", unit_data.count + buffered)
		end
		shared.update_power_usage(unit_data, unit_data.count + buffered)
	end

	local locked = unit_data.item ~= nil
	column.stock_row.visible = locked
	column.divider.visible = locked

	-- the slot doubles as the eviction control: a stray item shows in it and a
	-- click moves it to the player
	local slot = column.prime_slot
	local foreign = unit_data.foreign
	if foreign then
		slot.visible = true
		slot.sprite = "item/" .. foreign.name
		slot.number = unit_data.inventory.get_item_count {name = foreign.name, quality = foreign.quality}
		slot.tooltip = {"mod-gui.remove-stray"}
	else
		slot.visible = not locked
		slot.sprite = nil
		slot.number = nil
		slot.tooltip = {"mod-gui.no-input-item"}
	end

	column.power_row.charge.value = powersource.energy / powersource.electric_buffer_size
	column.power_row.readout.caption = format_power(powersource.energy) .. "/" .. format_power(powersource.electric_buffer_size)
	column.field_row.field_bar.value = field_max > 0 and field / field_max or 0

	local starving = powersource.energy < powersource.electric_buffer_size * 0.9
	local lamp, state
	if marked then
		lamp, state = "utility/status_not_working", {"entity-status.marked-for-deconstruction"}
		column.power_row.readout.caption = ""
	elseif unit_data.foreign then
		lamp, state = "utility/status_not_working", {"entity-status.ishfm-qs-wrong-item"}
	elseif starving then
		if field > 0 then
			lamp, state = "utility/status_yellow", {"entity-status.ishfm-qs-discharging"}
		else
			lamp, state = "utility/status_not_working", {"entity-status.ishfm-qs-critical"}
		end
	elseif field < field_max then
		lamp, state = "utility/status_yellow", {"entity-status.ishfm-qs-charging"}
	else
		lamp, state = "utility/status_working", {"entity-status.ishfm-qs-stable"}
	end
	column.status_row.lamp.sprite = lamp
	column.status_row.state_label.caption = state
end

script.on_nth_tick(2, function()
	for _, player in pairs(game.connected_players) do
		for _, element in pairs(player.gui.screen.children) do
			if element.get_mod() == "haggis-quantum-storage" then
				if element.name == WINDOW and player.opened == element then
					-- standard chest behavior: walking out of reach closes the window.
					-- Remote view and editor are not walking, so they keep it open
					local unit_data = storage.units[element.tags.unit_number]
					if unit_data and unit_data.entity.valid
						and player.controller_type == defines.controllers.character
						and not player.can_reach_entity(unit_data.entity) then
						element.destroy()
					else
						refresh(element)
					end
				elseif element.name == GHOST_WINDOW and player.opened == element then
					-- the ghost was revived, mined, or otherwise gone
					local preview = element.body.column.preview
					if not (preview.entity and preview.entity.valid) then
						element.destroy()
					end
				else
					-- the engine serializes screen elements into the save but drops
					-- player.opened, so any mod window not currently player.opened
					-- was restored by a load (or left by an older build under an
					-- old name): destroy it, matching vanilla, which never keeps
					-- entity windows open across a load
					element.destroy()
				end
			end
		end
	end
end)

local function close_window(player)
	for _, name in pairs {WINDOW, GHOST_WINDOW} do
		local window = player.gui.screen[name]
		if window then
			window.destroy()
		end
	end
end

script.on_event(defines.events.on_player_changed_surface, function(event)
	close_window(game.get_player(event.player_index))
end)

-- fires in the server sim on disconnect (including crashes), so a departed
-- player never leaves a window behind
script.on_event(defines.events.on_player_left_game, function(event)
	close_window(game.get_player(event.player_index))
end)

script.on_event(defines.events.on_gui_opened, function(event)
	local entity = event.entity
	if event.gui_type ~= defines.gui_type.entity or not entity then
		return
	end
	local is_unit = entity.name == "ishfm-qs-quantum-storage"
	local is_ghost = entity.name == "entity-ghost" and entity.ghost_name == "ishfm-qs-quantum-storage"
	if not (is_unit or is_ghost) then
		return
	end

	local player = game.get_player(event.player_index)
	close_window(player)

	local definition = is_unit and window_definition(entity) or ghost_window_definition(entity)
	local window = construct(player.gui.screen, definition)
	window.auto_center = true
	window.titlebar.drag.drag_target = window
	player.opened = window
	if is_unit then
		refresh(window, true)
	end
end)

script.on_event(defines.events.on_gui_closed, function(event)
	local element = event.element
	if event.gui_type == defines.gui_type.custom and element and element.valid
		and (element.name == WINDOW or element.name == GHOST_WINDOW) then
		element.destroy()
	end
end)

-- priming: drop phased matter from the cursor straight into digital storage
local function prime(player, unit_data, unit_number)
	if not unit_data then
		return
	end
	-- the unit may have died since the last refresh tick
	if not (unit_data.entity.valid and unit_data.inventory.valid) then
		return
	end
	-- priming is a physical act; standard reach rules apply
	if player.controller_type == defines.controllers.character
		and not player.can_reach_entity(unit_data.entity) then
		player.create_local_flying_text {create_at_cursor = true, text = {"cant-reach"}}
		return
	end
	-- the unit may have locked between GUI refreshes (inserter fed it, or another
	-- player primed it first); priming a locked unit would overwrite its identity
	if unit_data.item ~= nil then
		return
	end
	-- nothing enters unless the containment field is at full strength
	if (unit_data.containment_field or 0) < (unit_data.max_field or shared.max_containment_field) then
		player.create_local_flying_text {
			create_at_cursor = true,
			text = {"entity-status.ishfm-qs-field-low"}
		}
		return
	end
	local stack = player.cursor_stack
	if not (stack and stack.valid_for_read) then
		return
	end

	if not shared.is_phased_item(stack.name) then
		player.create_local_flying_text {
			create_at_cursor = true,
			text = {"entity-status.cannot-store", prototypes.item[stack.name].localised_name},
		}
		return
	end

	-- consume the cursor only after everything that can fail has succeeded
	unit_data.item, unit_data.quality = stack.name, stack.quality.name
	unit_data.stack_size = stack.prototype.stack_size
	unit_data.count = unit_data.count + stack.count
	shared.lock_filters(unit_data)
	stack.clear()

	update_unit(unit_data, unit_number, true)
	refresh(player.gui.screen[WINDOW])
end

-- click on the slot while it shows a stray item: hand it to the player
local function collect_stray(player, unit_data)
	if not (unit_data.entity.valid and unit_data.inventory.valid) then
		return
	end
	if player.controller_type == defines.controllers.character
		and not player.can_reach_entity(unit_data.entity) then
		player.create_local_flying_text {create_at_cursor = true, text = {"cant-reach"}}
		return
	end
	local stray = shared.find_foreign(unit_data)
	if not stray then
		return
	end
	local inserted = player.insert {name = stray.name, count = stray.count, quality = stray.quality.name}
	if inserted == 0 then
		player.create_local_flying_text {
			create_at_cursor = true,
			text = {"mod-gui.ishfm-qs-inventory-full"}
		}
		return
	end
	stray.count = stray.count - inserted
end

script.on_event(defines.events.on_gui_click, function(event)
	local element = event.element
	if element.name == CLOSE_BUTTON then
		close_window(game.get_player(event.player_index))
		return
	end

	local tags = element.tags
	if not (tags and tags.unit_number) then
		return
	end

	local player = game.get_player(event.player_index)
	if element.name == "prime_slot" then
		local unit_data = storage.units[tags.unit_number]
		if unit_data and unit_data.foreign then
			collect_stray(player, unit_data)
		else
			prime(player, unit_data, tags.unit_number)
		end
	elseif element.name == "stock_icon" then
		local unit_data = storage.units[tags.unit_number]
		if unit_data and unit_data.item then
			player.open_factoriopedia_gui(prototypes.item[unit_data.item])
		end
	end
end)
