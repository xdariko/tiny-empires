require 'app/mapgen/map_recipe.rb'
require 'app/mapgen/land_profile.rb'

module MapGenerator
  def self.generate(map, recipe)
    raise ArgumentError, "Expected a 40 x 25 map" unless map.cols == 40 && map.rows == 25
    source = MapRecipe::SOURCES[recipe[:source]]
    output = source.build(map, recipe)
    raw = output[:terrain]
    check_terrain(raw, map.cells.length)
    terrain = raw.freeze
    elevation = nil
    recipe[:filters].each do |name|
      stage = MapRecipe::FILTERS[name].transform(map, terrain, recipe)
      elevation = stage[:elevation] if stage[:elevation]
      terrain = stage[:terrain]
      check_terrain(terrain, map.cells.length)
      terrain.freeze
    end
    map.cells.each_with_index do |cell, i|
      cell[:terrain] = terrain[i]
      cell[:elevation] = elevation && elevation[i]
    end
    LandProfile.measure(map, recipe[:profile]).merge(
      recipe: recipe, raw: raw, terrain: terrain, field: output[:field], elevation: elevation
    )
  end

  def self.check_terrain(terrain, length)
    unless terrain.is_a?(Array) && terrain.length == length &&
           (terrain - [:water, :plain, :hills, :mountain]).empty?
      raise ArgumentError, "Invalid terrain returned by generator stage"
    end
  end
end
