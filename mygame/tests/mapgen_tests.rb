require 'app/hex/hex.rb'
require 'app/hex/hex_map.rb'
require 'app/mapgen/map_generator.rb'
require 'app/mapgen/land_export.rb'

def generate_sample(options = {})
  map = HexMap.new(cols: 40, rows: 25, hex_size: 32)
  MapGenerator.generate(map, MapRecipe.new(options))
end

def test_noise_repeatability(args, assert)
  [:value, :perlin].each do |kernel|
    first = generate_sample(noise: kernel, seed: 7)
    assert.equal! first[:land], 400
    assert.true! first[:terrain] != generate_sample(noise: kernel, seed: 8)[:terrain]
    assert.equal! first[:terrain], generate_sample(noise: kernel, seed: 7)[:terrain]
  end
end

def test_regions(args, assert)
  { pangaea: [400], continents: [200, 200], archipelago: [50] * 8 }.each do |profile, expected|
    result = generate_sample(source: :regions, profile: profile)
    assert.equal! result[:areas][:sizes], expected
    assert.true! result[:matches]
  end
end

def test_passage(args, assert)
  strait = generate_sample(source: :demo)
  bridge = generate_sample(source: :demo, passage: :plain)
  peak = generate_sample(source: :demo, passage: :mountain)
  assert.equal! strait[:areas][:sizes], [200, 200]
  assert.equal! bridge[:walkable][:sizes], [400]
  assert.equal! peak[:areas][:sizes], [400]
  assert.equal! peak[:walkable][:sizes], [200, 199]
end

def test_smoothing_keeps_snapshot(args, assert)
  control = generate_sample(source: :random)
  smooth = generate_sample(source: :random, filters: [:smooth])
  assert.equal! control[:terrain], smooth[:raw]
  assert.true! smooth[:terrain] != control[:terrain]
end

def test_profiles_at_boundaries(args, assert)
  assert.true! LandProfile.matches?(:continents, [220, 179, 1])
  assert.true! LandProfile.matches?(:continents, [240, 160])
  assert.true! !LandProfile.matches?(:continents, [390, 10])
  assert.true! !LandProfile.matches?(:continents, [190, 189])
  assert.true! LandProfile.matches?(:pangaea, [320, 80])
  assert.true! !LandProfile.matches?(:pangaea, [])
  assert.true! !LandProfile.matches?(:archipelago, [100] + [50] * 6)
end

def test_deterministic_streams(args, assert)
  base = MapRecipe.new(seed: 123)
  before = base.stream(2).next_int
  other = base.stream(1)
  100.times { other.next_int }
  assert.equal! before, base.stream(2).next_int
  assert.true! before != base.stream(1).next_int
  assert.true! before != base.with(attempt: 2).stream(2).next_int
end

def test_recipe_validation(args, assert)
  filters = [:smooth]
  base = MapRecipe.new(filters: filters)
  filters.clear
  assert.equal! base[:filters], [:smooth]
  assert.equal! base.with(seed: 2)[:seed], 2
  assert.equal! base[:seed], 1
  [{ seed: -1 }, { seed: 1.5 }, { gain: -0.5 }, { warp: 9 }, { octave: 3 },
   { source: :missing }, { noise: :unknown }, { filters: [:bad] }].each do |bad|
    rejected = false
    begin
      MapRecipe.new(bad)
    rescue ArgumentError
      rejected = true
    end
    assert.true! rejected
  end
end

def test_noise_and_warp_independent_options(args, assert)
  base = generate_sample
  assert.true! base[:field] != generate_sample(noise: :perlin)[:field]
  assert.true! base[:field] != generate_sample(warp: 4)[:field]
  assert.equal! base[:field], generate_sample(filters: [:smooth])[:field]
  [:value, :perlin].each do |noise|
    edge = generate_sample(noise: noise, warp: 8, octaves: 5, scale: 4, profile: :archipelago)
    assert.equal! edge[:land], 400
    assert.equal! edge[:field].length, 1000
  end
end

def test_reuse_map_and_export(args, assert)
  map = HexMap.new(cols: 40, rows: 25, hex_size: 10)
  recipe = MapRecipe.new(seed: 14, filters: [:smooth])
  first = MapGenerator.generate(map, recipe)
  row = LandExport.row(first)
  MapGenerator.generate(map, MapRecipe.new(source: :demo, passage: :mountain))
  assert.equal! row, LandExport.row(first)
  assert.equal! row, LandExport.row(MapGenerator.generate(map, recipe))
  assert.equal! row, LandExport.row(generate_sample(seed: 14, filters: [:smooth]))
  assert.equal! row.split(',').length, LandExport.header.split(',').length
  assert.equal! row.split(',')[-1].length, 1000
end

def test_filter_and_coast_on_small_grid(args, assert)
  map = HexMap.new(cols: 3, rows: 3, hex_size: 4)
  map.cells.each { |cell| cell[:terrain] = :water }
  map.cell_at(0, 0)[:terrain] = :plain
  assert.equal! LandProfile.measure(map, :continents)[:coast], 2
  # With three land neighbors a cell retains its own old state.
  terrain = Array.new(9, :water)
  map.neighbor_indices[4].first(3).each { |i| terrain[i] = :plain }
  assert.equal! CellularSmoothing.apply(map, terrain)[4], :water
  terrain[4] = :plain
  assert.equal! CellularSmoothing.apply(map, terrain)[4], :plain
  terrain[4] = :water
  terrain[map.neighbor_indices[4][3]] = :plain
  assert.equal! CellularSmoothing.apply(map, terrain)[4], :plain
end
