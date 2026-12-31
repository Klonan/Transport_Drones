local affected_by_tiles = true

local util = require "__Transport_Drones__/data/tf_util/tf_util"

local fuel = settings.startup["fuel-fluid"].value
if not data.raw.fluid[fuel] then
  log("Bad name for fuel fluid. reverting to something else...")

  fuel = "petroleum-gas"
  if not data.raw.fluid[fuel] then
    fuel = nil
    for k, fluid in pairs (data.raw.fluid) do
      if fluid.fuel_value then
        fuel = fluid.name
        break
      end
    end
  end

  if not fuel then
    local index, fluid = next(data.raw.fluid)
    if fluid then
      fuel = fluid.name
    end
  end
end

local shared = require("shared")

local name = "transport-drone"
-- Keep the existing category available to saves and integrations.
util.ammo_category("transport-drone")


local transport_drone_flags = {"placeable-off-grid", "not-in-kill-statistics"}

local sprite_base = util.copy(data.raw.car.tank)
local drone_working_sound = util.copy(sprite_base.working_sound.main_sounds[1].sound)
drone_working_sound.audible_distance_modifier = 0.7
drone_working_sound.volume = (drone_working_sound.volume or 1) * 0.5

local tank_graphics = function (tint)
  local head_scale = 0.25 * (0.5 / 0.33)
  local head_shift = { 0, -0.35 }
  local tank_scale = 0.33 * (0.5 / 0.33)

  ---@diagnostic disable-next-line: undefined-global
  local spidertron = spidertron_torso_graphics_set(head_scale)
  local tank = util.copy(data.raw.car.tank)

  local layers = {}
  for _, layer in pairs(tank.animation.layers) do
    layer.scale = layer.scale * tank_scale
    if layer.shift then
      layer.shift = { layer.shift[1] * tank_scale, layer.shift[2] * tank_scale }
    end
    layer.frame_count = 2
    layer.max_advance = nil
    if tint and not layer.draw_as_shadow then
      layer.tint = tint
    end
    table.insert(layers, layer)
  end
  for _, layer in pairs(spidertron.animation.layers) do
    layer.repeat_count = 2
    if layer.shift then
      layer.shift = { layer.shift[1] + head_shift[1], layer.shift[2] + head_shift[2] }
    end
    table.insert(layers, layer)
  end
  local shadow = spidertron.shadow_animation
  shadow.repeat_count = 2
  if shadow.shift then
    shadow.shift = { shadow.shift[1] + head_shift[1], shadow.shift[2] + head_shift[2] }
  end
  shadow.draw_as_shadow = true
  table.insert(layers, shadow)

  return { layers = layers }
end

local drone_steering =
{
  move = {radius = 0.5, separation_force = 0.1, separation_factor = 0.5},
  stay = {radius = 0.5, separation_force = 0.1, separation_factor = 0.5},
  force_unit_fuzzy_goto_behavior = true
}

-- There used to be `shared.variation_count` (50) of these, identical apart from a random shift of
-- up to ~0.33 tiles applied to the body animation, sticker_box, selection_box and light. The point
-- wasn't 50 different-looking drones - it was to stop drones being drawn exactly on top of each
-- other when several converge on the same depot. That scatter now comes from the drones physically
-- stopping at different spots instead (see the arrival radius in transport_drone:go_to_depot), so
-- one prototype is enough and the body, selection box and cargo overlay all line up honestly with
-- where the drone actually is.
--
-- Deliberately still named "transport-drone-1" rather than plain "transport-drone": the name is
-- what pollution and kill statistics are recorded against (script/transport_drone.lua references
-- it by string), so renaming it would orphan the stats history already in players' saves.
local unit_name = name.."-1"

local make_unit = function()

  local selection_box = {{-0.3, -0.3}, {0.3, 0.3}}

  local darkness = 0.4

  local unit =
  {
    type = "unit",
    name = unit_name,
    localised_name = {name},
    icon = util.path("data/entities/transport_drone/transport-drone-icon.png"),
    icon_size = 112,
    flags = transport_drone_flags,
    map_color = {b = 0.5, g = 1},
    enemy_map_color = {r = 1},
    max_health = 50,
    radar_range = 1,
    order="i-d",
    subgroup = "transport",
    resistances =
    {
      {
        type = "acid",
        decrease = 0,
        percent = 90
      }
    },
    healing_per_tick = 0.1,
    collision_box = {{-0.01, -0.01}, {0.01, 0.01}},
    selection_box = selection_box,
    -- Zero-sized box at the drone's own position. transport_drone:update_sticker reads
    -- prototype.sticker_box.left_top as the offset to hang the cargo indicator (and the planned
    -- tray overlay) off, which used to be how it found this variation's random body shift - with
    -- one unshifted prototype that's simply {0, 0}, and the overlay sits on the body.
    sticker_box = {{0, 0}, {0, 0}},
    collision_mask = shared.drone_collision_mask,
    max_pursue_distance = 64,
    min_pursue_time = (60 * 15),
    distraction_cooldown = (15),
    move_while_shooting = true,
    can_open_gates = true,
    ai_settings =
    {
      do_separation = true
    },
    steering = drone_steering,
    attack_parameters =
    {
      type = "projectile",
      ammo_category = "bullet",
      warmup = 0,
      cooldown = 2 ^ 30,
      range = 0.5,
      ammo_type =
      {
        target_type = "entity",
        action =
        {
          type = "direct",
          action_delivery =
          {
            {
              type = "instant",
              target_effects =
              {
                {
                  type = "damage",
                  damage = {amount = 10 , type = util.damage_type("physical")}
                }
              }
            }
          }
        }
      },
      animation = tank_graphics()
    },
    vision_distance = 40,
    has_belt_immunity = true,
    movement_speed = 0.15,
    distance_per_frame = 0.15,
    absorptions_to_join_attack = {pollution = 1000},
    rotation_speed = 1 / 30,
    dying_explosion = "explosion",
    light =
    {
      {
        minimum_darkness = darkness,
        intensity = 0.4,
        size = 10,
        color = {r=1.0, g=1.0, b=1.0}
      },
      {
        type = "oriented",
        minimum_darkness = darkness,
        picture =
        {
          filename = "__core__/graphics/light-cone.png",
          priority = "extra-high",
          flags = { "light" },
          scale = 2,
          width = 200,
          height = 200
        },
        shift = {0, -3.5},
        size = 0.5,
        intensity = 0.6,
        color = {r=1.0, g=1.0, b=1.0}
      }
    },
    working_sound =
    {
      sound = drone_working_sound,
      max_sounds_per_prototype = 5
    },
    run_animation = tank_graphics(),
    affected_by_tiles = affected_by_tiles,
    emissions_per_second = {pollution = shared.drone_pollution_per_second}
  }
  data:extend{unit}
end

make_unit()

local slow_sticker =
{
  type = "sticker",
  name = "drone-slowdown-sticker",
  flags = {},
  animation =
  {
    filename = "__base__/graphics/entity/slowdown-sticker/slowdown-sticker.png",
    priority = "extra-high",
    width = 1,
    height = 1,
    frame_count = 1,
    animation_speed = 1
  },
  duration_in_ticks = 1 * 60,
  target_movement_modifier = 1,
  target_movement_modifier_from = -0.1,
  target_movement_modifier_to = 1
}

data:extend
{
  slow_sticker
}

local sprite_switch_hack_proxy =
{
  type = "simple-entity",
  name = "sprite-switch-proxy",
  picture = util.empty_sprite(),
  flags = {"placeable-off-grid", "not-in-kill-statistics"},
  selectable_in_game = false,
  collision_mask = {layers = {}},
  max_health = 1
}

data:extend{sprite_switch_hack_proxy}
