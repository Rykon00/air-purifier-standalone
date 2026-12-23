-- Functional test for air-purifier-standalone, run by tools/load_check.py --test-mod tests/functional-test.
-- Polluted chunks far apart, on lab tiles (no natural absorption) and with pollution diffusion off:
-- one with 10 powered purifiers with filters, one with 10 purifiers without filters, one with nothing.
-- Of these only the first may lose pollution (default absorption 50/min per purifier), and about exactly the
-- configured amount, whatever the number of purifiers on the map (issue #4): with the space-age mod enabled, 70 more
-- purifiers without filters stand on an unpolluted spot, so on_tick visits them at another rate than in plain.
-- Quality (issue #1): spots with legendary purifiers, legendary filters or both must remove about 2.5x, 2.5x and
-- 6.25x of the first spot (only where the quality mod is enabled: skipped in the plain mode), and a spot whose
-- purifiers stand next to beacons with speed modules exactly as much as the first (beacons do not reach them).
-- Restore recipe (issue #7): a chemical plant with the restore recipe at quality legendary, fed with legendary used
-- filters, water and sulfuric acid and nothing else, must turn all of them into legendary filters (needs the quality
-- mod as well: skipped in the plain mode).
-- Its description must carry the hint about the recipe quality with the quality mod only (issue #12).
-- Writes "[functional-test] PASS|FAIL ..." and ends with DONE.

local TAG = "[functional-test] "
local START = 10
local CHECK = START + 3000
local PURIFIERS = 10
local POLLUTION = 20000
local EXTRA = script.active_mods["space-age"] and 70 or 0

local RESTORE = "kr-restore-used-pollution-filter"
local RESTORE_X = 10240
local RESTORE_COUNT = 3 -- 10 s each, done well before CHECK

local s_expected = 0
local restore_plant

local function pass(msg) log(TAG .. "PASS " .. msg) end
local function fail(msg) log(TAG .. "FAIL " .. msg) end

local function skip(msg) log(TAG .. "SKIP " .. msg) end

local spots = {
  {label = "purifier with filter", x = 0, purifier = true, filter = true},
  {label = "purifier without filter", x = 2048, purifier = true, filter = false},
  {label = "no purifier", x = -2048, purifier = false},
  {label = "next to speed beacons", x = 8192, purifier = true, filter = true, beacons = true, ratio = 1},
}
-- spots compared with the first one; need the quality "legendary"
local quality_spots = {
  {label = "legendary purifier", x = 4096, purifier = true, filter = true, quality = "legendary", ratio = 2.5},
  {label = "legendary filter", x = -4096, purifier = true, filter = true, filter_quality = "legendary", ratio = 2.5},
  {label = "legendary purifier and filter", x = 6144, purifier = true, filter = true, quality = "legendary",
   filter_quality = "legendary", ratio = 6.25},
}

local function feed_fluids()
  restore_plant.insert_fluid{name = "water", amount = 100}
  restore_plant.insert_fluid{name = "sulfuric-acid", amount = 20}
end

local function setup_restore(surface, force)
  surface.request_to_generate_chunks({RESTORE_X + 16, 16}, 1)
  surface.force_generate_chunk_requests()
  for _, e in pairs(surface.find_entities_filtered{area = {{RESTORE_X, 0}, {RESTORE_X + 32, 32}}}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  local tiles = {}
  for x = RESTORE_X, RESTORE_X + 31 do
    for y = 0, 31 do tiles[#tiles + 1] = {name = "lab-dark-1", position = {x, y}} end
  end
  surface.set_tiles(tiles)
  local eei = surface.create_entity{name = "electric-energy-interface", position = {RESTORE_X + 16, 16}, force = force}
  eei.electric_buffer_size = 1e10
  eei.power_production = 1e9
  eei.energy = 1e10
  surface.create_entity{name = "substation", position = {RESTORE_X + 16, 19}, force = force}
  restore_plant = surface.create_entity{name = "chemical-plant", position = {RESTORE_X + 16.5, 23.5}, force = force}
  restore_plant.set_recipe(RESTORE, "legendary")
  restore_plant.insert{name = "kr-used-pollution-filter", count = RESTORE_COUNT, quality = "legendary"}
  feed_fluids()
end

local function check_restore()
  local out = restore_plant.get_output_inventory()
  local legendary = out.get_item_count{name = "kr-pollution-filter", quality = "legendary"}
  local total = 0
  for _, item in pairs(out.get_contents()) do total = total + item.count end
  local msg = string.format("restore recipe at quality legendary: %d legendary filter(s), %d item(s) in total (expected %d)",
                            legendary, total, RESTORE_COUNT)
  if legendary == RESTORE_COUNT and total == RESTORE_COUNT then pass(msg) else fail(msg) end
end

-- The hint about the recipe quality (issue #12) is there exactly when the quality mod is enabled.
local function check_hint()
  local key = prototypes.recipe[RESTORE].localised_description
  key = type(key) == "table" and key[1] or tostring(key)
  local shown = key == "recipe-description.aps-restore-quality"
  local expected = script.active_mods["quality"] ~= nil
  local msg = string.format("restore recipe: quality hint %s (expected %s)", tostring(shown), tostring(expected))
  if shown == expected then pass(msg) else fail(msg) end
end

local function setup()
  local surface = game.surfaces[1]
  local force = game.forces.player
  game.map_settings.pollution.enabled = true
  game.map_settings.pollution.diffusion_ratio = 0
  force.technologies["kr-air-purification"].researched = true
  local per_min = settings.global["aps-absorption"].value
  if prototypes.quality["legendary"] then
    for _, s in ipairs(quality_spots) do spots[#spots + 1] = s end
    setup_restore(surface, force)
  else
    skip("restore recipe at quality legendary: no quality \"legendary\" (quality mod not enabled)")
    skip("quality checks: no quality \"legendary\" (quality mod not enabled)")
  end

  for _, s in ipairs(spots) do
    surface.request_to_generate_chunks({s.x + 16, 16}, 3)
  end
  surface.force_generate_chunk_requests()

  for _, s in ipairs(spots) do
    local area = {{s.x, 0}, {s.x + 32, 32}}
    for _, e in pairs(surface.find_entities_filtered{area = area}) do
      if e.valid and e.type ~= "character" then e.destroy() end
    end
    local tiles = {}
    for x = s.x, s.x + 31 do for y = 0, 31 do tiles[#tiles + 1] = {name = "lab-dark-1", position = {x, y}} end end
    surface.set_tiles(tiles)
    local center = {s.x + 16, 16}
    if s.purifier then
      local eei = surface.create_entity{name = "electric-energy-interface", position = {s.x + 16, 16}, force = force}
      eei.electric_buffer_size = 1e10
      eei.power_production = 1e9
      eei.energy = 1e10
      surface.create_entity{name = "substation", position = {s.x + 16, 19}, force = force}
      for i = 1, PURIFIERS do
        -- two rows of 5, all inside the substation's supply area (x 7..25, y 10..28)
        local p = surface.create_entity{name = "kr-air-purifier",
                                        position = {s.x + 8 + (i - 1) % 5 * 4, i <= 5 and 22 or 25},
                                        force = force, quality = s.quality, raise_built = true}
        if s.filter then p.insert{name = "kr-pollution-filter", count = 5, quality = s.filter_quality} end
        s.list = s.list or {}
        s.list[#s.list + 1] = p
        s.entity = p
      end
      if s.beacons then
        -- in the substation's area, in reach of the lower row of purifiers (y 25)
        s.beacon_list = {}
        for bx = s.x + 8, s.x + 23, 3 do
          local b = surface.create_entity{name = "beacon", position = {bx, 27.5}, force = force}
          b.get_module_inventory().insert{name = "speed-module-3", count = 2}
          s.beacon_list[#s.beacon_list + 1] = b
        end
      end
    end
    surface.pollute(center, POLLUTION)
    s.before = surface.get_pollution(center)
  end
  if EXTRA > 0 then
    surface.request_to_generate_chunks({-8192 + 16, 16}, 3)
    surface.force_generate_chunk_requests()
    for i = 0, EXTRA - 1 do
      surface.create_entity{name = "kr-air-purifier", position = {-8192 + 1 + (i % 10) * 2, 1 + math.floor(i / 10) * 2},
                            force = force, raise_built = true}
    end
  end
  s_expected = PURIFIERS * per_min * (CHECK - START) / 3600
end

local function check()
  local surface = game.surfaces[1]
  for _, s in ipairs(spots) do
    s.drop = s.before - surface.get_pollution({s.x + 16, 16})
  end
  local bare = spots[3].drop
  for _, s in ipairs(spots) do
    if s.list then
      local working = 0
      for _, p in ipairs(s.list) do
        if p.status == defines.entity_status.working then working = working + 1 end
      end
      local expect = s.filter and #s.list or 0
      local msg = string.format("%s: %d of %d purifiers working (expected %d)", s.label, working, #s.list, expect)
      if working == expect then pass(msg) else fail(msg) end
    end
  end
  local with, without = spots[1], spots[2]
  -- expected: PURIFIERS * absorption per minute * minutes (all from the own chunk, nothing diffuses)
  local count = table_size(game.surfaces[1].find_entities_filtered{name = "kr-air-purifier"})
  local msg = string.format("%s: removed %.0f (bare spot %.0f, expected %.0f within 10%%, %d purifiers on the map)",
                            with.label, with.drop, bare, s_expected, count)
  if math.abs(with.drop - bare - s_expected) <= 0.1 * s_expected then pass(msg) else fail(msg) end
  if math.abs(without.drop - bare) < 0.05 * s_expected then
    pass(string.format("%s: no absorption (%.0f vs %.0f)", without.label, without.drop, bare))
  else
    fail(string.format("%s: absorbed although it has no filter (%.0f vs %.0f)", without.label, without.drop, bare))
  end
  local base = with.drop - bare
  for _, s in ipairs(spots) do
    if s.ratio then
      local ratio = (s.drop - bare) / base
      local msg = string.format("%s: removed %.0f = %.2fx the normal spot (expected %.2fx), crafting speed %.2f",
                                s.label, s.drop - bare, ratio, s.ratio, s.entity.crafting_speed)
      if math.abs(ratio - s.ratio) <= 0.1 * s.ratio then pass(msg) else fail(msg) end
    end
  end
  local working, reached = 0, 0
  for _, b in ipairs(spots[4].beacon_list) do
    if b.status == defines.entity_status.working then working = working + 1 end
    reached = reached + #b.get_beacon_effect_receivers()
  end
  local msg = string.format("speed beacons: %d of %d working, reaching %d purifier(s)", working,
                            #spots[4].beacon_list, reached)
  if working == #spots[4].beacon_list and reached == 0 then pass(msg) else fail(msg) end
  local speed = spots[4].entity.crafting_speed
  if math.abs(speed - 1) < 1e-6 then
    pass("purifier next to speed beacons keeps crafting speed 1")
  else
    fail(string.format("purifier next to speed beacons has crafting speed %.2f (beacons reach it)", speed))
  end
  if restore_plant then check_restore() end
  check_hint()
  log(TAG .. "DONE")
end

script.on_nth_tick(START, function(e) if e.tick == START then setup() end end)
script.on_nth_tick(CHECK, function(e) if e.tick == CHECK then check() end end)
script.on_nth_tick(60, function() if restore_plant then feed_fluids() end end)
