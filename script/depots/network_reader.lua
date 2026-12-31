local network_reader = {}

network_reader.metatable = {__index = network_reader}
network_reader.corpse_offsets =
{
  [defines.direction.north] = {0, 1},
  [defines.direction.east] = {-1, 0},
  [defines.direction.south] = {0, -1},
  [defines.direction.west] = {1, 0},
}

local get_corpse_position = function(entity)

  local position = entity.position
  local direction = entity.direction
  local offset = network_reader.corpse_offsets[direction]
  return {position.x + offset[1], position.y + offset[2]}

end

function network_reader.new(entity)

  local force = entity.force
  local surface = entity.surface

  entity.rotatable = false

  local depot =
  {
    entity = entity,
    index = tostring(entity.unit_number)
  }
  setmetatable(depot, network_reader.metatable)
  depot:get_corpse()

  depot:update_sticker()

  return depot

end

function network_reader:update_sticker()
  if self.rendering and self.rendering.valid then return end
  local entity = self.entity
  local offset = network_reader.corpse_offsets[entity.direction]
  local target = {entity = entity, offset = {offset[1] / 2, offset[2] / 2}}
  -- Earlier saves did not keep the arrow object. Reuse it so loading the fix
  -- corrects existing readers without adding a second arrow.
  for _, object in pairs(rendering.get_all_objects()) do
    if object.type == "sprite" and object.sprite == "utility/fluid_indication_arrow" and object.target.entity == entity then
      self.rendering = object
      object.target = target
      return
    end
  end
  self.rendering = rendering.draw_sprite
  {
    sprite = "utility/fluid_indication_arrow",
    surface = entity.surface,
    only_in_alt_mode = true,
    target = target,
    orientation_target = entity
  }
end

function network_reader:get_corpse()
  if self.corpse and self.corpse.valid then
    return self.corpse
  end

  local corpse_position = get_corpse_position(self.entity)
  local corpse = self.entity.surface.create_entity{name = "transport-caution-corpse", position = corpse_position}
  corpse.corpse_expires = false
  self.corpse = corpse
  self.node_position = {math.floor(corpse_position[1]), math.floor(corpse_position[2])}
  return corpse
end


function network_reader:say(string)
  util.say(self.entity, string)
end

function network_reader:update()
  self:update_sticker()
  local behavior = self.entity.get_control_behavior()
  if not behavior then return end

  local signal = util.get_combinator_signal(behavior, 1)
  local name = signal.signal and signal.signal.name
  if not name then return end
  local quality = signal.signal.quality or util.normal_quality

  local supply = self.road_network.get_network_item_supply(self.network_id)
  if not supply then return end

  local sum = 0
  local by_quality = supply[quality]
  local counts = by_quality and by_quality[name]
  if counts then
    for depot, count in pairs (counts) do
      sum = sum + count
    end
  end

  signal.count = sum
  util.set_combinator_signal(behavior, 1, signal)

end

function network_reader:add_to_network()
  local node = self.road_network.get_node(self.entity.surface.index, self.node_position[1], self.node_position[2])
  self.network_id = node and node.id
end

function network_reader:remove_from_network()
  self.network_id = nil
end

function network_reader:on_removed()
  if self.corpse and self.corpse.valid then
    self.corpse.destroy()
  end
end

return network_reader