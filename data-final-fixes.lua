-- Generate a phased variant of every storable item, plus phase/dephase recipes.
-- Runs in data-final-fixes so items added by other mods are included.

-- every item prototype type: everything converts. Conversion yields a fresh item,
-- so per-stack state (grids, magazines, labels, spoilage) is intentionally discarded.
local all_item_types = {
	"item", "ammo", "capsule", "gun", "item-with-entity-data", "item-with-label",
	"item-with-inventory", "item-with-tags", "selection-tool", "module", "rail-planner",
	"space-platform-starter-pack", "tool", "armor", "repair-tool", "blueprint",
	"blueprint-book", "copy-paste-tool", "deconstruction-item", "upgrade-item",
	"spidertron-remote",
}

-- spoilage only exists with Space Age; without it phased matter cannot decay,
-- so the items must not spoil and the descriptions must not promise that they do
local SPOILING = feature_flags.spoiling
local phased_description = SPOILING and "item-description.ishfm-qs-phased" or "item-description.ishfm-qs-phased-no-spoil"
local matter_description = SPOILING and "item-description.ishfm-qs-quantum-matter" or "item-description.ishfm-qs-quantum-matter-no-spoil"

local phased_tint = {r = 0.45, g = 0.75, b = 1, a = 1}

local function phased_icons(proto)
	if proto.icons then
		local icons = table.deepcopy(proto.icons)
		for _, layer in pairs(icons) do
			layer.tint = phased_tint
		end
		return icons
	end
	return {{
		icon = proto.icon,
		icon_size = proto.icon_size or 64,
		tint = phased_tint
	}}
end

local function localised(proto)
	-- best-effort localised name of the source item
	return proto.localised_name or {"?", {"item-name." .. proto.name}, {"entity-name." .. proto.name}, proto.name}
end

-- Estimate item complexity from the recipe graph: raw items (nothing crafts them)
-- are worth 1; crafted items are worth the cheapest producing recipe's ingredient
-- values plus crafting time. Conversion time scales with that value.
local function expected_amount(result)
	local amount = result.amount or ((result.amount_min or 1) + (result.amount_max or 1)) / 2
	local shared = result.shared_probability
	local shared_range = shared and (shared.max - shared.min) or 1
	return amount * (result.independent_probability or 1) * shared_range
end

-- true for the recycler's generated recipes. Scrap recycling can also be done by
-- hand, so it lists a second category and still counts as a real source
local function recycling_only(recipe)
	local categories = recipe.categories
	return categories ~= nil and #categories == 1 and categories[1] == "recycling"
end

local FLUID_VALUE = 0.05

local producers = {} -- item name -> array of {ingredients, energy, out_count}
for recipe_name, recipe in pairs(data.raw.recipe) do
	local usable = not recipe.parameter
		and not recycling_only(recipe)
		and recipe_name:sub(1, 9) ~= "ishfm-qs-"
		and recipe.results

	if usable then
		for _, result in pairs(recipe.results) do
			local out = expected_amount(result)
			if result.type == "item" and out > 0 then
				producers[result.name] = producers[result.name] or {}
				table.insert(producers[result.name], {
					ingredients = recipe.ingredients or {},
					energy = recipe.energy_required or 0.5,
					out_count = out,
				})
			end
		end
	end
end

local item_value = {}
for _, type_name in pairs(all_item_types) do
	for name in pairs(data.raw[type_name] or {}) do
		if not producers[name] then
			item_value[name] = 1
		end
	end
end

for _ = 1, 20 do
	for name, recipes in pairs(producers) do
		for _, recipe in pairs(recipes) do
			local total = recipe.energy * 0.5
			local known = true
			for _, ingredient in pairs(recipe.ingredients) do
				if ingredient.type == "fluid" then
					total = total + (ingredient.amount or 1) * FLUID_VALUE
				else
					local value = item_value[ingredient.name]
					if not value then
						known = false break
					end
					total = total + (ingredient.amount or 1) * value
				end
			end
			if known then
				local candidate = total / recipe.out_count
				if not item_value[name] or candidate < item_value[name] then
					item_value[name] = candidate
				end
			end
		end
	end
end

-- seconds to phase one item: ore ~0.5s, circuits ~1s, blue chips ~4s, endgame gear up to 60s
local function conversion_time(name)
	local value = item_value[name] or 10
	local time = 0.4 * value ^ 0.45
	return math.min(math.max(time, 0.5), 60)
end

local new_prototypes = {}

-- a single stand-in Factoriopedia entry explains phased matter; every phased
-- variant redirects to it instead of flooding the encyclopedia
table.insert(new_prototypes, {
	type = "item",
	name = "ishfm-qs-quantum-matter",
	localised_name = {"item-name.ishfm-qs-quantum-matter"},
	localised_description = {matter_description},
	icons = {{icon = "__base__/graphics/icons/iron-plate.png", icon_size = 64, tint = phased_tint}},
	subgroup = "ishfm-qs-phased",
	order = "a",
	stack_size = 1,
	hidden = true,
	hidden_in_factoriopedia = false
})

for _, type_name in pairs(all_item_types) do
	for name, proto in pairs(data.raw[type_name] or {}) do
		-- hand-authored names must stay out of the ishfm-qs-phased-/ishfm-qs-phase-/
		-- ishfm-qs-dephase- patterns: this loop manufactures those names from
		-- arbitrary item names. Hand-authored items that must never be
		-- generated from are excluded here by name
		local storable = not proto.parameter
			and name:sub(1, 16) ~= "ishfm-qs-phased-"
			and name ~= "ishfm-qs-quantum-matter"
			and name ~= "blank-gui-item"

		if storable then
			local loc = localised(proto)
			local icons = phased_icons(proto)
			local craft_time = conversion_time(name)

			table.insert(new_prototypes, {
				type = "item",
				name = "ishfm-qs-phased-" .. name,
				localised_name = {"item-name.ishfm-qs-phased", loc},
				localised_description = {phased_description, loc},
				icons = icons,
				subgroup = "ishfm-qs-phased",
				order = proto.order or "z",
				stack_size = proto.stack_size,
				weight = proto.weight,
				hidden = proto.hidden,
				factoriopedia_alternative = "ishfm-qs-quantum-matter",
				spoil_ticks = SPOILING and 18000 or nil -- superposition fades to nothing after 5 minutes
			})

			table.insert(new_prototypes, {
				type = "recipe",
				name = "ishfm-qs-phase-" .. name,
				localised_name = {"recipe-name.ishfm-qs-phase", loc},
				icons = icons,
				categories = {"ishfm-qs-phasing"},
				subgroup = "ishfm-qs-phased",
				order = (proto.order or "z") .. "-a",
				energy_required = craft_time,
				enabled = true,
				hide_from_player_crafting = true,
				hidden_in_factoriopedia = true,
				allow_decomposition = false,
				allow_as_intermediate = false,
				allow_intermediates = false,
				auto_recycle = false,
				ingredients = {{type = "item", name = name, amount = 1}},
				results = {{type = "item", name = "ishfm-qs-phased-" .. name, amount = 1}}
			})

			table.insert(new_prototypes, {
				type = "recipe",
				name = "ishfm-qs-dephase-" .. name,
				localised_name = {"recipe-name.ishfm-qs-dephase", loc},
				icons = icons,
				categories = {"ishfm-qs-phasing"},
				subgroup = "ishfm-qs-phased",
				order = (proto.order or "z") .. "-b",
				energy_required = craft_time,
				enabled = true,
				hide_from_player_crafting = true,
				hidden_in_factoriopedia = true,
				allow_decomposition = false,
				allow_as_intermediate = false,
				allow_intermediates = false,
				auto_recycle = false,
				ingredients = {{type = "item", name = "ishfm-qs-phased-" .. name, amount = 1}},
				results = {{type = "item", name = name, amount = 1}}
			})
		end
	end
end

data:extend(new_prototypes)
log("[HQS] generated " .. ((#new_prototypes - 1) / 3) .. " phased item variants")
