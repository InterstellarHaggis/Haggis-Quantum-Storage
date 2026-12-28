require "storage-gui"

local quantum = require "quantum"
local TICK_PERIOD, TICK_SLOTS = quantum.update_rate, quantum.update_slots
local debug_log = quantum.debug_log

local UNIT = "ishfm-qs-quantum-storage"
local POWERSOURCE = "ishfm-qs-powersource"
local COMBINATOR = "ishfm-qs-combinator"

local function unit_tag(unit_data)
	local entity = unit_data.entity
	local position = entity.position
	return "unit #" .. entity.unit_number .. " (" .. position.x .. ", " .. position.y .. " on " .. entity.surface.name .. ")"
end

-- the combinator hangs off the unit's south-east quadrant
local function combinator_spot(position)
	return {position.x + 2.25, position.y + 1.75}
end

-- hidden sub-entities share creation rules: indestructible, combinator inoperable
local function spawn_hidden(surface, name, position, force, quality)
	local hidden = surface.create_entity {name = name, position = position, force = force, quality = quality}
	hidden.destructible = false
	if name == COMBINATOR then
		hidden.operable = false
	end
	return hidden
end

-- find a matching sub-entity at the spot, or make one
local function find_or_spawn(surface, name, position, force, quality)
	return surface.find_entities_filtered {position = position, name = name}[1]
		or spawn_hidden(surface, name, position, force, quality)
end

local function register(event_ids, handler)
	for _, id in pairs(event_ids) do
		script.on_event(id, handler)
	end
end

local function setup()
	storage.units = storage.units or {}
end

script.on_init(setup)

local function make_unit_data(entity, powersource, combinator)
	return {
		entity = entity,
		count = 0,
		powersource = powersource,
		combinator = combinator,
		quality = "normal",
		containment_field = 0,
		inventory = entity.get_inventory(defines.inventory.chest),
		lag_id = math.random(0, TICK_SLOTS - 1)
	}
end

-- adopt storage units that exist in the world but are unknown to the script
local function adopt_orphans()
	for _, surface in pairs(game.surfaces) do
		for _, entity in pairs(surface.find_entities_filtered {name = UNIT}) do
			if not storage.units[entity.unit_number] then
				local position = entity.position
				local powersource = find_or_spawn(surface, POWERSOURCE, position, entity.force, entity.quality)
				local combinator = find_or_spawn(surface, COMBINATOR, combinator_spot(position), entity.force, entity.quality)
				powersource.destructible = false
				combinator.destructible = false
				combinator.operable = false

				storage.units[entity.unit_number] = make_unit_data(entity, powersource, combinator)
				log("[HQS] adopted orphaned unit #" .. entity.unit_number .. " at (" .. position.x .. ", " .. position.y .. ") on " .. surface.name)
			end
		end
	end
end

script.on_configuration_changed(function()
	setup()

	-- status icons are short-lived draws now; sweep any persistent sprite an
	-- older build left in the save
	for _, object in pairs(rendering.get_all_objects("haggis-quantum-storage")) do
		if object.type == "sprite" then
			object.destroy()
		end
	end

	-- drop entries whose entity the engine removed; refresh handles on the rest
	for unit_number, unit_data in pairs(storage.units) do
		if not unit_data.entity.valid then
			if unit_data.powersource.valid then
				unit_data.powersource.destroy()
			end
			if unit_data.combinator.valid then
				unit_data.combinator.destroy()
			end
			storage.units[unit_number] = nil
		else
			unit_data.containment_field = unit_data.containment_field or 0
			unit_data.inventory = unit_data.entity.get_inventory(defines.inventory.chest)

			if unit_data.quality and not prototypes.quality[unit_data.quality] then
				-- the quality mod was removed; the engine migrated the items to normal
				unit_data.quality = "normal"
			end

			if unit_data.item then
				local prototype = prototypes.item[unit_data.item]
				if prototype then
					unit_data.stack_size = prototype.stack_size
				else
					-- the stored item's mod is gone; contents vanish like any chest
					log("[HQS] unit #" .. unit_number .. " lost its stored item to a mod removal, " .. unit_data.count .. " discarded")
					unit_data.item = nil
					unit_data.count = 0
					unit_data.quality = "normal"
					unit_data.stack_size = nil
					quantum.unlock_filters(unit_data)
				end
			end
		end
	end

	adopt_orphans()
end)

local function total_stored(unit_data)
	local total = unit_data.count
	if unit_data.item then
		total = total + unit_data.inventory.get_item_count {name = unit_data.item, quality = unit_data.quality}
	end
	return total
end

local function update_unit_exterior(unit_data, total)
	local entity = unit_data.entity

	local signal = {type = "item", name = unit_data.item, quality = unit_data.quality or "normal"}
	local power_usage = quantum.update_power_usage(unit_data, total)
	quantum.update_combinator(unit_data.combinator, signal, total, power_usage)
	quantum.update_display_text(unit_data, entity, quantum.compactify(total))
end

local function detect_item(unit_data)
	for _, itemstack in pairs(unit_data.inventory.get_contents()) do
		if quantum.is_phased_item(itemstack.name) then
			unit_data.item = itemstack.name
			unit_data.quality = itemstack.quality or "normal"
			unit_data.stack_size = prototypes.item[itemstack.name].stack_size
			quantum.lock_filters(unit_data)
			debug_log(unit_tag(unit_data) .. " locked to " .. itemstack.name .. " (" .. unit_data.quality .. ")")
			return true
		end
	end
	return false
end

local find_foreign = quantum.find_foreign

-- the chest bar is the intake gate: closed, the engine makes inserters wait
-- with the item in hand, exactly like a full chest. It only opens while the
-- containment field is at full strength, and the field moves slowly, so the
-- state is stable
local function intake_open(unit_data, containment)
	if containment ~= true then
		return false
	end
	return (unit_data.containment_field or 0) >= (unit_data.max_field or quantum.max_containment_field)
end

local function set_intake(unit_data, open)
	if open then
		unit_data.inventory.set_bar()
	else
		unit_data.inventory.set_bar(1)
	end
end

-- contents never decay inside a storage unit, powered or not: the containment
-- countdown is the threat, not quiet evaporation
local function stabilize(inventory)
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.spoil_percent > 0 then
			stack.spoil_percent = 0
		end
	end
end

local function spawn_nuke(surface, position)
	if prototypes.entity["atomic-rocket"] then
		surface.create_entity {
			name = "atomic-rocket",
			position = position,
			target = position,
			speed = 1
		}
	else
		surface.create_entity {name = "big-explosion", position = position}
	end
end

local function detonate(unit_number, unit_data)
	local entity = unit_data.entity
	local position = entity.position
	local surface = entity.surface

	log("[HQS] unit #" .. unit_number .. " DETONATED with " .. unit_data.count .. " " .. (unit_data.item or "nothing") .. " at (" .. position.x .. ", " .. position.y .. ") on " .. surface.name)
	game.print {"mod-messages.ishfm-qs-detonation", "[gps=" .. position.x .. "," .. position.y .. "," .. surface.name .. "]"}

	storage.units[unit_number] = nil
	if unit_data.powersource.valid then
		unit_data.powersource.destroy()
	end
	if unit_data.combinator.valid then
		unit_data.combinator.destroy()
	end
	entity.destroy()

	spawn_nuke(surface, position)
end

local function set_animation(unit_data, on)
	local anim = unit_data.anim
	if on then
		if not (anim and anim.valid) then
			unit_data.anim = rendering.draw_animation {
				animation = "ishfm-qs-vault-anim",
				target = unit_data.entity,
				surface = unit_data.entity.surface,
				render_layer = "higher-object-under"
			}
		end
	elseif anim and anim.valid then
		anim.destroy()
		unit_data.anim = nil
	end
end

-- the single status icon blinks like the engine's own warnings: drawn for
-- half of each one-second update, gone for the other half
local function blink_status_icon(unit_data, sprite)
	rendering.draw_sprite {
		sprite = sprite,
		surface = unit_data.entity.surface,
		target = unit_data.entity,
		time_to_live = 30,
		x_scale = 0.5,
		y_scale = 0.5,
	}
end

-- wrong item in the buffer: intake stays sealed and the alarm repeats until
-- somebody pulls it out (extraction is unaffected by the bar)
local function foreign_alarm(unit_data, name)
	blink_status_icon(unit_data, "utility/warning_icon")
	for _, player in pairs(unit_data.entity.force.players) do
		player.add_custom_alert(unit_data.entity, {type = "item", name = name}, {"alert.wrong-item"}, true)
	end
end

-- Containment field. Returns false if the unit should not transfer items this
-- update (unpowered), and "detonated" if the unit no longer exists.
local function update_containment(unit_data, unit_number, total)
	local entity = unit_data.entity

	local max_field = quantum.max_containment_field
	unit_data.max_field = max_field
	unit_data.containment_field = math.min(unit_data.containment_field or 0, max_field)

	if quantum.has_power(unit_data.powersource, entity) then
		unit_data.containment_field = math.min(unit_data.containment_field + 4, max_field)
		set_animation(unit_data, true)
		return true
	end

	set_animation(unit_data, false)

	-- marking for deconstruction is not a pause button: a powered marked unit
	-- holds its field but stops transfers; an unpowered one keeps draining
	local powersource = unit_data.powersource
	if entity.to_be_deconstructed() and powersource.energy >= powersource.electric_buffer_size * 0.9 then
		return false
	end

	-- the field drains whenever power is insufficient, contents or not;
	-- the alarms and the detonation only exist when something is contained
	if unit_data.containment_field > 0 then
		unit_data.containment_field = unit_data.containment_field - 1
		if total == 0 then
			blink_status_icon(unit_data, "utility/electricity_icon")
			return false
		end
		local field = unit_data.containment_field

		-- the alarm escalates as the field runs down: a plain warning while there
		-- is time, a countdown alert with an audible siren in the final minute
		local critical = field <= 60
		local icon
		local message
		if critical then
			icon = {type = "virtual", name = "signal-alert"}
			message = {"alert.power-outage-critical", field}
		else
			icon = {type = "item", name = "energy-shield-equipment"}
			message = {"alert.power-outage-warning"}
		end

		blink_status_icon(unit_data, critical and "utility/danger_icon" or "utility/warning_icon")
		for _, player in pairs(entity.force.players) do
			player.add_custom_alert(entity, icon, message, true)
			if critical and (field <= 10 or field % 10 == 0) then
				player.play_sound {path = "utility/alert_destroyed"}
			end
		end
		return false
	end

	if total == 0 then
		blink_status_icon(unit_data, "utility/electricity_icon")
		return false
	end

	-- containment failed with contents inside: immediate detonation
	debug_log(unit_tag(unit_data) .. " containment collapsed, detonating")
	detonate(unit_number, unit_data)
	return "detonated"
end

function update_unit(unit_data, unit_number, force)
	if quantum.validity_check(unit_number, unit_data) then
		return
	end

	local inventory = unit_data.inventory
	stabilize(inventory)

	if unit_data.item == nil then
		detect_item(unit_data)
	end

	-- wrong item inside: halt intake and alarm until it is removed
	local foreign = find_foreign(unit_data)
	if foreign then
		unit_data.foreign = {name = foreign.name, quality = foreign.quality.name}
		local total = unit_data.item and total_stored(unit_data) or 0
		if update_containment(unit_data, unit_number, total) == "detonated" then
			return
		end
		set_intake(unit_data, false)
		foreign_alarm(unit_data, unit_data.foreign.name)
		if unit_data.item then
			update_unit_exterior(unit_data, total)
		end
		return
	elseif unit_data.foreign then
		unit_data.foreign = nil
		-- a slot that held the intruder may have refused its filter at lock time
		if unit_data.item then
			quantum.lock_filters(unit_data)
		end
	end

	local item = unit_data.item
	if item == nil then
		local containment = update_containment(unit_data, unit_number, 0)
		set_intake(unit_data, intake_open(unit_data, containment))
		return
	end

	local quality = unit_data.quality
	local id = {name = item, quality = quality}
	local stock = inventory.get_item_count(id)

	-- fully empty: release the lock and filters so a new item can take the unit
	if unit_data.count == 0 and stock == 0 then
		update_unit_exterior(unit_data, 0)
		local previous = unit_data.item
		unit_data.item = nil
		unit_data.quality = "normal"
		unit_data.stack_size = nil
		quantum.unlock_filters(unit_data)
		local containment = update_containment(unit_data, unit_number, 0)
		set_intake(unit_data, intake_open(unit_data, containment))
		debug_log(unit_tag(unit_data) .. " emptied, lock released (was " .. previous .. ")")
		return
	end

	local contained = unit_data.count + stock
	local containment = update_containment(unit_data, unit_number, contained)
	if containment == "detonated" then
		return
	end
	local open = intake_open(unit_data, containment)
	set_intake(unit_data, open)

	if open or force then
		-- keep one stack on hand for outflow, absorb everything above it
		local keep = unit_data.stack_size or 1
		if stock > keep then
			unit_data.count = unit_data.count + inventory.remove {name = item, count = stock - keep, quality = quality}
		elseif stock < keep and unit_data.count > 0 then
			local to_add = math.min(keep - stock, unit_data.count)
			unit_data.count = unit_data.count - inventory.insert {name = item, count = to_add, quality = quality}
		end
	end

	update_unit_exterior(unit_data, total_stored(unit_data))
end

-- engine area clones can copy the hidden sub-entities after the clone handler
-- has already provided them; sweep any instance the unit does not reference.
-- The queue entry carries surface and position so the sweep still works when
-- the cloned unit itself died before the sweep ran (its duplicates outlive it)
local function sweep_clone_duplicates(entry)
	local surface = entry.surface
	if not surface.valid then
		return
	end
	-- compare entities with ==, never as table keys: every lookup returns a new
	-- handle, so a handle used as a key does not match the same entity later
	local data = storage.units[entry.unit_number]
	local alive = data and data.entity.valid
	local spots = {
		{name = POWERSOURCE, position = entry.position, keep = alive and data.powersource},
		{name = COMBINATOR, position = combinator_spot(entry.position), keep = alive and data.combinator},
	}
	for _, spot in pairs(spots) do
		for _, found in pairs(surface.find_entities_filtered {position = spot.position, name = spot.name}) do
			if found ~= spot.keep then
				found.destroy()
			end
		end
	end
end

script.on_nth_tick(TICK_PERIOD, function(event)
	if storage.clone_cleanup then
		for _, entry in pairs(storage.clone_cleanup) do
			sweep_clone_duplicates(entry)
		end
		storage.clone_cleanup = nil
	end

	local slot = event.tick % TICK_SLOTS
	for number, data in pairs(storage.units) do
		if data.lag_id == slot then
			update_unit(data, number)
		end
	end

	-- a wrong item must stall the line fast: the buffer is two slots, so every
	-- unit gets this cheap check every period instead of waiting out its
	-- 60-tick update slot. The full handling still happens in update_unit
	for _, data in pairs(storage.units) do
		if not data.foreign and data.lag_id ~= slot and data.entity.valid and data.inventory.valid then
			local foreign = find_foreign(data)
			if foreign then
				data.foreign = {name = foreign.name, quality = foreign.quality.name}
				set_intake(data, false)
				foreign_alarm(data, foreign.name)
			end
		end
	end
end)

local function on_created(event)
	local entity = event.entity
	if entity.name ~= UNIT then
		return
	end

	local surface = entity.surface
	local combinator = spawn_hidden(surface, COMBINATOR, combinator_spot(entity.position), entity.force, entity.quality)
	local powersource = spawn_hidden(surface, POWERSOURCE, entity.position, entity.force, entity.quality)

	local unit_data = make_unit_data(entity, powersource, combinator)
	storage.units[entity.unit_number] = unit_data
	-- ghosts placed before capture-stripping existed may still carry slot
	-- filters; a fresh unit starts unlocked no matter what built it
	quantum.unlock_filters(unit_data)
	-- sealed until the field first reaches full strength
	set_intake(unit_data, false)
	quantum.update_power_usage(unit_data, 0)
	debug_log("unit #" .. entity.unit_number .. " built")
end

register({
	defines.events.on_built_entity,
	defines.events.on_robot_built_entity,
	defines.events.script_raised_built,
	defines.events.script_raised_revive,
	defines.events.on_space_platform_built_entity,
}, on_created)

script.on_event(defines.events.on_entity_cloned, function(event)
	local original = event.source
	if original.name ~= UNIT then
		return
	end
	local destination = event.destination
	local unit_data = storage.units[original.unit_number]
	local surface = destination.surface
	local position = destination.position

	-- area clones copy the hidden sub-entities too; re-use them, clone the
	-- originals if not, and spawn fresh ones as a last resort
	local powersource = surface.find_entities_filtered {position = position, name = POWERSOURCE}[1]
	if not powersource and unit_data and unit_data.powersource.valid then
		powersource = unit_data.powersource.clone {position = position, surface = surface}
	end
	powersource = powersource or spawn_hidden(surface, POWERSOURCE, position, destination.force, destination.quality)
	powersource.destructible = false

	local spot = combinator_spot(position)
	local combinator = surface.find_entities_filtered {position = spot, name = COMBINATOR}[1]
	if not combinator and unit_data and unit_data.combinator.valid then
		combinator = unit_data.combinator.clone {position = spot, surface = surface}
	end
	combinator = combinator or spawn_hidden(surface, COMBINATOR, spot, destination.force, destination.quality)
	combinator.destructible = false
	combinator.operable = false

	local new_data = make_unit_data(destination, powersource, combinator)
	if unit_data then
		new_data.item = unit_data.item
		new_data.quality = unit_data.quality
		new_data.count = unit_data.count
		new_data.stack_size = unit_data.stack_size
		new_data.containment_field = unit_data.containment_field or 0
	else
		-- the source is an untracked orphan (script-built without events); the
		-- copy still becomes a working, empty unit rather than a dead chest
		quantum.unlock_filters(new_data)
		set_intake(new_data, false)
		debug_log("clone of untracked unit #" .. original.unit_number .. " adopted fresh")
	end
	storage.units[destination.unit_number] = new_data

	storage.clone_cleanup = storage.clone_cleanup or {}
	table.insert(storage.clone_cleanup, {
		unit_number = destination.unit_number,
		surface = surface,
		position = position,
	})

	debug_log("unit #" .. original.unit_number .. " cloned to " .. unit_tag(new_data))

	if new_data.item then
		update_unit(new_data, destination.unit_number, true)
	end
end)

local function on_destroyed(event)
	local entity = event.entity
	if entity.name ~= UNIT then
		return
	end
	local unit_data = storage.units[entity.unit_number]
	if not unit_data then
		return
	end
	storage.units[entity.unit_number] = nil

	local total = unit_data.count + (unit_data.forfeited_buffer or 0)
	if unit_data.inventory.valid then
		total = total + unit_data.inventory.get_item_count()
	end

	if unit_data.powersource.valid then
		unit_data.powersource.destroy()
	end
	if unit_data.combinator.valid then
		unit_data.combinator.destroy()
	end

	-- contents do not survive removal; the only way out is through a phase converter
	debug_log("unit #" .. entity.unit_number .. " removed, " .. total .. " " .. (unit_data.item or "nothing") .. " lost")

	-- violent destruction of a loaded unit is a containment breach
	if event.name == defines.events.on_entity_died and total > 0 then
		local position = entity.position
		local surface = entity.surface
		log("[HQS] unit #" .. entity.unit_number .. " destroyed in combat with " .. total .. " " .. (unit_data.item or "items") .. ", detonating")
		game.print {"mod-messages.ishfm-qs-detonation", "[gps=" .. position.x .. "," .. position.y .. "," .. surface.name .. "]"}
		spawn_nuke(surface, position)
	end
end

register({
	defines.events.on_player_mined_entity,
	defines.events.on_robot_mined_entity,
	defines.events.on_entity_died,
	defines.events.script_raised_destroy,
	defines.events.on_space_platform_mined_entity,
}, on_destroyed)

local function pre_mined(event)
	local entity = event.entity
	if entity.name ~= UNIT then
		return
	end

	-- the buffer would otherwise end up in the miner's hands; removing a unit
	-- forfeits its phased contents. Foreign items are not contents: they stay
	-- put, and the engine hands them to the miner like any chest remainder
	local unit_data = storage.units[entity.unit_number]
	if not unit_data then
		return
	end
	local forfeited = 0
	local inventory = unit_data.inventory
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and unit_data.item
			and stack.name == unit_data.item and stack.quality.name == (unit_data.quality or "normal") then
			forfeited = forfeited + stack.count
			stack.clear()
		end
	end
	-- remember what the buffer held so the removal log counts it
	unit_data.forfeited_buffer = forfeited
end

register({
	defines.events.on_pre_player_mined_item,
	defines.events.on_robot_pre_mined,
	defines.events.on_space_platform_pre_mined,
}, pre_mined)

-- the slot filters and bar are working parts, not player settings; copies and
-- blueprints must not carry them (fires for Ctrl+C as well as blueprints)
script.on_event(defines.events.on_player_setup_blueprint, function(event)
	-- "select new contents" on a blueprint stored in the blueprint library
	-- delivers a LuaRecord instead of an item stack
	local blueprint = event.record
	if not (blueprint and blueprint.valid and blueprint.type == "blueprint") then
		blueprint = event.stack
		if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then
			local player = game.get_player(event.player_index)
			blueprint = player and player.blueprint_to_setup
			if not (blueprint and blueprint.valid_for_read and blueprint.is_blueprint) then
				return
			end
		end
	end

	local entities = blueprint.get_blueprint_entities()
	if not entities then
		return
	end

	local changed = false
	for _, captured in pairs(entities) do
		if captured.name == UNIT and (captured.filters or captured.bar or captured.inventory) then
			captured.filters = nil
			captured.bar = nil
			captured.inventory = nil
			changed = true
		end
	end
	if changed then
		blueprint.set_blueprint_entities(entities)
	end
end)
