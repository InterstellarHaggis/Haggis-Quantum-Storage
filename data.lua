-- the hidden combinator anchors circuit wires at these offsets
local wire_anchor = {
	wire = {green = {0.3, -0.2}, red = {-0.2, 0.15}},
	shadow = {green = {0.3, -0.2}, red = {-0.2, 0.15}}
}
local wire_points = {wire_anchor, wire_anchor, wire_anchor, wire_anchor}

local nothing = {
	filename = "__haggis-quantum-storage__/graphics/entity/nothing.png",
	priority = "extra-high",
	size = 1
}

-- without Space Age there is no spoilage system, phased matter never decays,
-- and the converter description must not claim it does (see data-final-fixes.lua)
local converter_description = feature_flags.spoiling
	and "entity-description.ishfm-qs-quantum-converter"
	or "entity-description.ishfm-qs-quantum-converter-no-spoil"

-- phase converter: a furnace so it auto-selects the conversion recipe from its
-- input (like the Space Age recycler) - feed it items to phase, phased matter to restore
local converter = table.deepcopy(data.raw.furnace["electric-furnace"])
converter.name = "ishfm-qs-quantum-converter"
converter.minable = {mining_time = 0.2, result = "ishfm-qs-quantum-converter"}
converter.crafting_categories = {"ishfm-qs-phasing"}
converter.crafting_speed = 1
converter.energy_usage = "800kW" -- 1MW total while working, with drain
converter.energy_source.drain = "200kW"
converter.energy_source.emissions_per_minute = nil
converter.source_inventory_size = 1
converter.result_inventory_size = 1
-- no productivity or quality: a lossless two-way conversion would make them exploits
converter.allowed_effects = {"speed", "consumption", "pollution"}
converter.module_slots = 4
converter.next_upgrade = "ishfm-qs-quantum-converter-2"
converter.fast_replaceable_group = "ishfm-qs-quantum-converter"
converter.localised_name = nil
converter.localised_description = {converter_description}

-- custom rendered graphics: 16-frame working animation (rotating dome, pistons, glow)
converter.graphics_set = {
	animation = {
		layers = {
			{
				filename = "__haggis-quantum-storage__/graphics/entity/phase-converter/anim.png",
				priority = "high",
				width = 366,
				height = 366,
				frame_count = 16,
				line_length = 8,
				animation_speed = 0.45,
				scale = 0.5,
				shift = {0, -0.15}
			},
			{
				filename = "__haggis-quantum-storage__/graphics/entity/phase-converter/shadow.png",
				priority = "high",
				width = 512,
				height = 512,
				frame_count = 1,
				repeat_count = 16,
				animation_speed = 0.45,
				draw_as_shadow = true,
				scale = 0.5,
				shift = {0, -0.15}
			}
		}
	}
}
converter.water_reflection = nil
converter.icons = {{icon = "__haggis-quantum-storage__/graphics/icon/phase-converter.png", icon_size = 64}}
converter.icon = nil

local converter_item = table.deepcopy(data.raw.item["electric-furnace"])
converter_item.name = "ishfm-qs-quantum-converter"
converter_item.place_result = "ishfm-qs-quantum-converter"
converter_item.subgroup = "storage"
converter_item.order = "c[ishfm-qs-quantum-storages]-b[quantum-converter]"
converter_item.localised_name = nil
converter_item.localised_description = nil
converter_item.icons = {{icon = "__haggis-quantum-storage__/graphics/icon/phase-converter.png", icon_size = 64}}
converter_item.icon = nil

-- two faster tiers: 1.0 -> 1.5 -> 2.0 crafting speed, tinted variants of the
-- same art until each tier gets its own render
local function converter_tier(tier, speed, usage, drain, tint, next_upgrade)
	local name = "ishfm-qs-quantum-converter-" .. tier
	local entity = table.deepcopy(converter)
	entity.name = name
	entity.minable.result = name
	entity.crafting_speed = speed
	entity.energy_usage = usage
	entity.energy_source.drain = drain
	entity.next_upgrade = next_upgrade
	entity.localised_description = {converter_description}
	entity.graphics_set.animation.layers[1].tint = tint
	entity.icons = {{icon = "__haggis-quantum-storage__/graphics/icon/phase-converter.png", icon_size = 64, tint = tint}}

	local item = table.deepcopy(converter_item)
	item.name = name
	item.place_result = name
	item.order = "c[ishfm-qs-quantum-storages]-b[quantum-converter]-" .. tier
	item.icons = entity.icons
	return entity, item
end

local converter2, converter2_item = converter_tier(2, 1.5, "1.2MW", "300kW",
	{r = 0.82, g = 0.93, b = 1}, "ishfm-qs-quantum-converter-3")
local converter3, converter3_item = converter_tier(3, 2.0, "1.8MW", "450kW",
	{r = 1, g = 0.87, b = 0.72}, nil)

-- the storage unit is a container with native slot filters (the item lock) and
-- an inventory bar (the intake gate): the engine itself refuses wrong items,
-- and refuses everything while the containment field is below full strength.
-- The running animation is a script-drawn overlay, so no furnace machinery is
-- needed; the base picture is a static frame
local unit = {
	type = "container",
	name = "ishfm-qs-quantum-storage",
	icons = {{icon = "__haggis-quantum-storage__/graphics/icon/hqs-quantum-storage.png", icon_size = 64}},
	minable = {mining_time = 2, result = "ishfm-qs-quantum-storage"},
	max_health = 5000,
	corpse = "big-remnants",
	impact_category = "metal",
	inventory_size = 2,
	inventory_type = "with_filters_and_bar",
	selection_box = {{-3, -3}, {3, 3}},
	collision_box = {{-2.7, -2.7}, {2.7, 2.7}},
	flags = {"placeable-neutral", "player-creation", "not-rotatable", "no-copy-paste"},
	circuit_wire_max_distance = 0, -- signals come from the combinator only
	picture = {
		layers = {
			{
				filename = "__haggis-quantum-storage__/graphics/entity/hqs-quantum-storage/anim.png",
				priority = "high",
				width = 512,
				height = 512,
				frame_count = 1,
				line_length = 4,
				scale = 0.5,
				shift = {0, -0.5}
			},
			{
				filename = "__haggis-quantum-storage__/graphics/entity/hqs-quantum-storage/shadow.png",
				priority = "high",
				width = 704,
				height = 704,
				frame_count = 1,
				draw_as_shadow = true,
				scale = 0.5,
				shift = {0, -0.5}
			}
		}
	}
}

data:extend {
	{type = "recipe-category", name = "ishfm-qs-phasing"},
	{
		type = "animation",
		name = "ishfm-qs-vault-anim",
		filename = "__haggis-quantum-storage__/graphics/entity/hqs-quantum-storage/anim.png",
		width = 512,
		height = 512,
		frame_count = 16,
		line_length = 4,
		animation_speed = 0.6,
		scale = 0.5,
		shift = {0, -0.5}
	},
	unit,
	{type = "item-subgroup", name = "ishfm-qs-phased", group = "intermediate-products", order = "zzz"},
	converter,
	converter_item,
	converter2,
	converter2_item,
	converter3,
	converter3_item,
	{
		type = "recipe",
		name = "ishfm-qs-quantum-converter-2",
		ingredients = {
			{type = "item", amount = 1, name = "ishfm-qs-quantum-converter"},
			{type = "item", amount = 1, name = "assembling-machine-3"},
			{type = "item", amount = 10, name = "processing-unit"},
			{type = "item", amount = 4, name = "efficiency-module-2"}
		},
		results = {{type = "item", name = "ishfm-qs-quantum-converter-2", amount = 1}},
		enabled = false
	},
	{
		type = "recipe",
		name = "ishfm-qs-quantum-converter-3",
		ingredients = {
			{type = "item", amount = 1, name = "ishfm-qs-quantum-converter-2"},
			{type = "item", amount = 20, name = "processing-unit"},
			{type = "item", amount = 4, name = "efficiency-module-3"}
		},
		results = {{type = "item", name = "ishfm-qs-quantum-converter-3", amount = 1}},
		enabled = false
	},
	{
		type = "technology",
		name = "ishfm-qs-advanced-phasing",
		icon = "__haggis-quantum-storage__/graphics/technology/hqs-quantum-storage.png",
		icon_size = 128,
		effects = {{type = "unlock-recipe", recipe = "ishfm-qs-quantum-converter-2"}},
		prerequisites = {"ishfm-qs-quantum-storage", "automation-3", "efficiency-module-2"},
		unit = {
			count = 600,
			ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}, {"production-science-pack", 1}},
			time = 45
		}
	},
	{
		type = "technology",
		name = "ishfm-qs-advanced-phasing-2",
		icon = "__haggis-quantum-storage__/graphics/technology/hqs-quantum-storage.png",
		icon_size = 128,
		effects = {{type = "unlock-recipe", recipe = "ishfm-qs-quantum-converter-3"}},
		prerequisites = {"ishfm-qs-advanced-phasing", "efficiency-module-3"},
		unit = {
			count = 1000,
			ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}, {"production-science-pack", 1}, {"utility-science-pack", 1}},
			time = 60
		}
	},
	{
		type = "recipe",
		name = "ishfm-qs-quantum-converter",
		ingredients = {
			{type = "item", amount = 1, name = "assembling-machine-2"},
			{type = "item", amount = 10, name = "advanced-circuit"},
			{type = "item", amount = 10, name = "steel-plate"},
			{type = "item", amount = 4, name = "efficiency-module"}
		},
		results = {{type = "item", name = "ishfm-qs-quantum-converter", amount = 1}},
		enabled = false
	},
	{
		type = "item",
		name = "ishfm-qs-quantum-storage",
		icon = "__haggis-quantum-storage__/graphics/icon/hqs-quantum-storage.png",
		icon_size = 64,
		stack_size = 5,
		place_result = "ishfm-qs-quantum-storage",
		order = "c[ishfm-qs-quantum-storages]-a[ishfm-qs-quantum-storage]",
		subgroup = "storage",
		flags = {"primary-place-result"}
	},
	{
		type = "recipe",
		name = "ishfm-qs-quantum-storage",
		ingredients = {
			{type = "item", amount = 40, name = "steel-plate"},
			{type = "item", amount = 16, name = "accumulator"},
			{type = "item", amount = 10, name = "processing-unit"},
			{type = "item", amount = 2, name = "substation"}
		},
		results = {{type = "item", name = "ishfm-qs-quantum-storage", amount = 1}},
		enabled = false
	},
	{
		type = "technology",
		name = "ishfm-qs-quantum-storage",
		icon = "__haggis-quantum-storage__/graphics/technology/hqs-quantum-storage.png",
		icon_size = 128,
		effects = {
			{
				recipe = "ishfm-qs-quantum-storage",
				type = "unlock-recipe"
			},
			{
				recipe = "ishfm-qs-quantum-converter",
				type = "unlock-recipe"
			}
		},
		prerequisites = {"processing-unit", "electric-energy-accumulators", "electric-energy-distribution-2", "automation-2", "efficiency-module"},
		unit = {
			count = 400,
			ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}},
			time = 45
		}
	},
	{
		type = "electric-energy-interface",
		localised_name = {"entity-name.ishfm-qs-quantum-storage"},
		localised_description = {"entity-description.ishfm-qs-quantum-storage"},
		energy_source = {buffer_capacity = "1J", usage_priority = "secondary-input", type = "electric", render_no_power_icon = false, render_no_network_icon = false},
		energy_usage = "500kW",
		collision_box = {{-2.7, -2.7}, {2.7, 2.7}},
		icon = "__haggis-quantum-storage__/graphics/icon/hqs-quantum-storage.png",
		icon_size = 64,
		quality_indicator_scale = 0,
		collision_mask = {layers = {}},
		selectable_in_game = false,
		remove_decoratives = "false",
		name = "ishfm-qs-powersource",
		flags = {"not-selectable-in-game", "placeable-off-grid", "not-flammable", "placeable-neutral", "not-rotatable"},
		hidden = true,
	},
	{
		circuit_wire_connection_points = wire_points,
		circuit_wire_max_distance = 9,
		collision_box = {{-0.5, -0.5}, {0.5, 0.5}},
		selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
		flags = {"hide-alt-info", "placeable-off-grid", "not-deconstructable", "not-upgradable", "not-flammable", "placeable-neutral", "not-rotatable"},
		hidden = true,
		icon = "__haggis-quantum-storage__/graphics/icon/hqs-quantum-storage.png",
		icon_size = 64,
		quality_indicator_scale = 0,
		name = "ishfm-qs-combinator",
		type = "constant-combinator",
		remove_decoratives = "false",
		collision_mask = {layers = {}},
		sprites = nothing,
		activity_led_sprites = nothing,
		selection_priority = 51,
		activity_led_light_offsets = {{0, 0}, {0, 0}, {0, 0}, {0, 0}},
		placeable_by = {item = "ishfm-qs-quantum-storage", count = 0}
	},
}
