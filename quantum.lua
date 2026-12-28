-- Haggis Quantum Storage: shared runtime helpers.

local update_rate = 15
local update_slots = 4

-- 1.23k / 45.6M / 789G style count formatting
local suffixes = {"k", "M", "G", "T", "P", "E", "Z", "Y"}
local function compactify(n)
	n = math.floor(n)
	if n < 1000 then
		return tostring(n)
	end
	local v = n
	local i = 0
	while v >= 1000 and i < #suffixes do
		v = v / 1000
		i = i + 1
	end
	if v >= 100 then
		return string.format("%.0f%s", v, suffixes[i])
	elseif v >= 10 then
		return string.format("%.1f%s", v, suffixes[i])
	end
	return string.format("%.2f%s", v, suffixes[i])
end

-- floating count display above a storage unit (alt-mode only)
local function update_display_text(unit_data, entity, text)
	local existing = unit_data.text and rendering.get_object_by_id(unit_data.text)
	if existing then
		existing.text = text
		return
	end

	unit_data.text = rendering.draw_text {
		surface = entity.surface,
		target = entity,
		text = text,
		alignment = "center",
		scale = 1.5,
		only_in_alt_mode = true,
		color = {r = 1, g = 1, b = 1}
	}.id
end

-- stored count on the item's own signal, power draw in MW on signal-E
local INT32_MAX = 2147483647
local function update_combinator(combinator, signal, count, power_usage)
	local behavior = combinator.get_or_create_control_behavior()
	local section = behavior.get_section(1)
	count = math.min(count, INT32_MAX)

	section.set_slot(1, {
		value = signal,
		min = count,
		max = count,
		count = count
	})

	if power_usage then
		local mw = math.floor(power_usage * 60 / 1000000 + 0.5)
		section.set_slot(2, {
			value = {type = "virtual", name = "signal-E", quality = "normal"},
			min = mw
		})
	end
end

-- power scaling: 500kW flat, first stack free,
-- then 100kW * sqrt(stacks beyond the first), in joules per tick
local BASE_USAGE = 500000 / 60
local MULTIPLIER = math.floor(100000 / 60 + 0.5)

local function update_power_usage(unit_data, count)
	local powersource = unit_data.powersource
	local stacks_beyond_first = math.max(math.ceil(count / (unit_data.stack_size or 1000)) - 1, 0)
	local power_usage = BASE_USAGE + math.sqrt(stacks_beyond_first) * MULTIPLIER

	powersource.power_usage = power_usage
	powersource.electric_buffer_size = power_usage
	return power_usage
end

-- powered means the buffer is nearly full
local function has_power(powersource, entity)
	if powersource.energy < powersource.electric_buffer_size * 0.9 then
		return false
	end
	return not entity.to_be_deconstructed()
end

-- the chest slots only accept the locked item; the engine enforces the lock
local function lock_filters(unit_data)
	local inventory = unit_data.inventory
	local filter = {name = unit_data.item, quality = unit_data.quality or "normal"}
	for slot = 1, #inventory do
		inventory.set_filter(slot, filter)
	end
end

local function unlock_filters(unit_data)
	local inventory = unit_data.inventory
	for slot = 1, #inventory do
		inventory.set_filter(slot, nil)
	end
end

-- only phased matter may enter the containment field
local function is_phased_item(item)
	return item:sub(1, 16) == "ishfm-qs-phased-"
end

-- anything the unit cannot store: a non-phased item while unlocked, or any
-- name/quality mismatch against the lock (including a stack that slipped into
-- a slot whose filter failed to apply)
local function find_foreign(unit_data)
	local inventory = unit_data.inventory
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read then
			if unit_data.item then
				if stack.name ~= unit_data.item or stack.quality.name ~= (unit_data.quality or "normal") then
					return stack
				end
			elseif not is_phased_item(stack.name) then
				return stack
			end
		end
	end
end

-- opt-in debug logging to factorio-current.log, toggled by the "Debug logging" map setting
local function debug_log(message)
	if settings.global["ishfm-qs-debug"].value then
		log("[HQS] " .. message)
	end
end

-- a unit that lost its hidden sub-entities cannot function; dismantle it and
-- tell the player what happened. If the whole unit is already gone (deleted
-- surface, destroyed platform, external script), clean up quietly instead
local function dismantle_broken_unit(unit_number, unit_data)
	local whole_unit_gone = not unit_data.entity.valid
	if unit_data.entity.valid then
		unit_data.entity.destroy()
	end
	if unit_data.powersource.valid then
		unit_data.powersource.destroy()
	end
	if unit_data.combinator.valid then
		unit_data.combinator.destroy()
	end

	if whole_unit_gone then
		log("[HQS] unit #" .. unit_number .. " vanished with its surface, removed. Contained " .. unit_data.count .. " " .. (unit_data.item or "nothing"))
	else
		local prototype = unit_data.item and prototypes.item[unit_data.item]
		if prototype then
			game.print {"ishfm-qs-quantum-storage-broken", unit_data.count, prototype.localised_name}
		else
			game.print {"ishfm-qs-quantum-storage-broken-empty"}
		end
		log("[HQS] unit #" .. unit_number .. " lost a hidden sub-entity (usually another mod removing it) and was dismantled. Contained " .. unit_data.count .. " " .. (unit_data.item or "nothing"))
	end
	storage.units[unit_number] = nil
end

local function validity_check(unit_number, unit_data)
	if not (unit_data.entity.valid and unit_data.powersource.valid and unit_data.combinator.valid) then
		dismantle_broken_unit(unit_number, unit_data)
		return true
	end
	return false
end

local quantum = {}
quantum.max_containment_field = 600 -- flat 10 minutes; only power scales with contents
quantum.update_rate = update_rate
quantum.update_slots = update_slots
quantum.compactify = compactify
quantum.update_display_text = update_display_text
quantum.update_combinator = update_combinator
quantum.update_power_usage = update_power_usage
quantum.has_power = has_power
quantum.is_phased_item = is_phased_item
quantum.find_foreign = find_foreign
quantum.lock_filters = lock_filters
quantum.unlock_filters = unlock_filters
quantum.debug_log = debug_log
quantum.dismantle_broken_unit = dismantle_broken_unit
quantum.validity_check = validity_check
return quantum
