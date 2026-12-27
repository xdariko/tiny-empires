require 'app/hex/hex.rb'
require 'app/hex/hex_map.rb'
require 'app/mapgen/map_generator.rb'
require 'app/mapgen/land_export.rb'

def generate_sample(options = {})
  map = HexMap.new(cols: 40, rows: 25, hex_size: 32)
  MapGenerator.generate(map, MapRecipe.new(options))
end

def test_noise_repeatability(args, assert)
  MapRecipe::KERNELS.keys.each do |kernel|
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
   { source: :missing }, { noise: :unknown }, { filters: [:bad] },
   { shape: :missing }, { contrast: :invalid }, { filters: [:relief, :smooth] }].each do |bad|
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
  MapRecipe::KERNELS.keys.each do |noise|
    edge = generate_sample(noise: noise, warp: 8, octaves: 5, scale: 4, profile: :archipelago)
    assert.equal! edge[:land], 400
    assert.equal! edge[:field].length, 1000
  end
end

def test_octave_shapes_and_contrast(args, assert)
  assert.equal! NoiseLand.shape(0.5, :ridge), 1.0
  assert.equal! NoiseLand.shape(0.0, :ridge), 0.0
  assert.equal! NoiseLand.shape(0.75, :ridge), 0.25
  assert.equal! NoiseLand.shape(0.75, :turbulence), 0.5
  assert.equal! NoiseLand.standardize([1.0, 1.0]), [0.5, 0.5]
  values = generate_sample(noise: :simplex, shape: :ridge, contrast: :fixed, mask: 0)[:field]
  mean = values.inject(0.0) { |s, x| s + x } / values.length
  var = values.inject(0.0) { |s, x| s + (x - mean)**2 } / values.length
  assert.true! (mean - 0.5).abs < 1e-6
  assert.true! (Math.sqrt(var) - 0.15).abs < 1e-6
end

def test_guided_respects_regions(args, assert)
  { continents: [200, 200], pangaea: [400], archipelago: [50] * 8 }.each do |profile, expected|
    settings = { noise: :simplex, profile: profile, contrast: :fixed }
    guided = generate_sample(settings.merge(source: :guided))
    assert.equal! guided[:areas][:sizes], expected
    assert.equal! guided[:field], generate_sample(settings)[:field]
    assert.equal! guided[:terrain], generate_sample(settings.merge(source: :guided))[:terrain]
    assert.true! guided[:terrain] != generate_sample(source: :regions, profile: profile)[:terrain]
  end
end

def test_new_noise_boundaries(args, assert)
  [SimplexNoise, WorleyNoise].each do |kernel|
    field = kernel.new(2.0, MapRandom.new(88, 2), 40, 25)
    [[-8, -8], [-8, 33], [48, -8], [48, 33], [0, 0], [1.5, 1.5]].each do |x, y|
      value = field.sample(x, y)
      assert.true! value >= 0 && value <= 1
      assert.true! (value - field.sample(x + 0.000001, y)).abs < 0.00001
    end
  end
  # With a site at the center of every square, the closest distance is known.
  rng = Object.new
  def rng.unit
    0.5
  end
  field = WorleyNoise.new(1, rng, 40, 25)
  assert.equal! field.sample(0.5, 0.5), 1.0
  assert.equal! field.sample(0, 0), 0.5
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

def test_common_relief(args, assert)
  noise = generate_sample(seed: 20, filters: [:relief])
  guided = generate_sample(seed: 20, source: :guided, noise: :worley, warp: 8, filters: [:relief])
  assert.equal! noise[:elevation], guided[:elevation]
  assert.true! noise[:elevation] != generate_sample(seed: 21, filters: [:relief])[:elevation]
  assert.equal! noise[:terrain].count(:mountain), 32
  assert.equal! noise[:terrain].count(:hills), 88
  assert.equal! noise[:terrain].count(:plain), 280
  assert.equal! noise[:terrain].count(:water), 600
  assert.equal! Relief.classify(Array.new(10, :plain), Array.new(10, 0.1)).first(4),
                [:mountain, :hills, :hills, :plain]
end

def test_relief_keeps_shore_after_smoothing(args, assert)
  map = HexMap.new(cols: 40, rows: 25, hex_size: 32)
  base = MapRecipe.new(source: :random, filters: [:smooth])
  raised = MapGenerator.generate(map, base.with(filters: [:smooth, :relief]))
  assert.equal! map.cells[10][:elevation], raised[:elevation][10]
  flat = MapGenerator.generate(map, base)
  assert.equal! map.cells[10][:elevation], nil
  assert.equal! raised[:areas], flat[:areas]
  assert.equal! raised[:coast], flat[:coast]
  assert.equal! raised[:terrain].count(:mountain), (flat[:land] * 0.08).round
  assert.equal! raised[:terrain].count(:hills), (flat[:land] * 0.22).round
end
