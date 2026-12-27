require 'app/mapgen/map_random.rb'
require 'app/mapgen/noise_field.rb'
require 'app/mapgen/land_sources.rb'
require 'app/mapgen/relief.rb'

class MapRecipe
  VERSION = 2
  SOURCES = { noise: NoiseLand, regions: RegionLand, guided: GuidedLand, random: RandomLand, demo: PassageLand }
  KERNELS = { value: ValueNoise, perlin: PerlinNoise, simplex: SimplexNoise, worley: WorleyNoise }
  SHAPES = [:normal, :ridge, :turbulence]
  CONTRASTS = [:native, :fixed]
  FILTERS = { smooth: CellularSmoothing, relief: Relief }

  # These centers, sea lanes and thresholds are for the 40 x 25 research grid.
  PROFILES = {
    continents: { centers: [[10, 12], [29, 12]], sigma: 6, sea_cols: [19, 20], sea_rows: [] },
    pangaea: { centers: [[19, 12]], sigma: 9, sea_cols: [], sea_rows: [] },
    archipelago: { centers: [[4, 6], [14, 6], [24, 6], [34, 6],
                             [4, 18], [14, 18], [24, 18], [34, 18]],
                   sigma: 3, sea_cols: [9, 19, 29], sea_rows: [12] }
  }

  DEFAULTS = {
    seed: 1, attempt: 1, profile: :continents, source: :noise, land: 400,
    noise: :value, scale: 16, octaves: 3, gain: 0.5, mask: 1.0, warp: 0,
    filters: [], passage: :water, shape: :normal, contrast: :native
  }

  def initialize(options = {})
    unknown = options.keys - DEFAULTS.keys
    raise ArgumentError, "Unknown settings #{unknown}" unless unknown.empty?
    @values = DEFAULTS.merge(options)
    validate
    @values[:filters] = @values[:filters].dup.freeze
    @values.freeze
  end

  def [](key)
    @values[key]
  end

  def with(options)
    MapRecipe.new(@values.merge(options))
  end

  def profile
    PROFILES[self[:profile]]
  end

  def stream(id)
    MapRandom.new(self[:seed], id, self[:attempt])
  end

  private

  def validate
    { source: SOURCES.keys, noise: KERNELS.keys, profile: PROFILES.keys,
      shape: SHAPES, contrast: CONTRASTS, passage: [:water, :plain, :mountain] }.each do |key, choices|
      raise ArgumentError, "Invalid #{key}" unless choices.include?(self[key])
    end
    filters = self[:filters]
    unless filters.is_a?(Array) && (filters - FILTERS.keys).empty?
      raise ArgumentError, "Invalid filters"
    end
    if filters.include?(:relief) && filters.index(:relief) != filters.length - 1
      raise ArgumentError, "Relief must run once, after coastline filters"
    end
    { seed: 0..999999, attempt: 1..32, land: 8..800, octaves: 1..5, scale: 4..32 }.each do |key, range|
      raise ArgumentError, "Invalid #{key}" unless self[key].is_a?(Integer) && range.include?(self[key])
    end
    { gain: 0..1, mask: 0..3, warp: 0..8 }.each do |key, range|
      value = self[key]
      unless value.is_a?(Numeric) && value >= range.begin && value <= range.end
        raise ArgumentError, "Invalid #{key}"
      end
    end
    if self[:source] == :demo && (!filters.empty? || self[:land] != 400)
      raise ArgumentError, "Demo requires 400 land tiles and no filters"
    end
  end
end
