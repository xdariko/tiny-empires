# Shared field for every land source. Sample the full rectangle, then rank land only.
module Relief
  STEPS = [16, 8, 4]
  MOUNTAIN_FRACTION = 0.08
  HILL_FRACTION = 0.22

  def self.transform(map, terrain, recipe)
    fields = STEPS.each_with_index.map do |step, i|
      ValueNoise.new(step, recipe.stream(24 + i), map.cols, map.rows)
    end
    elevation = map.cells.map do |cell|
      x, y = NoiseLand.point(cell)
      (fields[0].sample(x, y) + 0.5 * fields[1].sample(x, y) + 0.25 * fields[2].sample(x, y)) / 1.75
    end
    { terrain: classify(terrain, elevation), elevation: elevation }
  end

  def self.classify(terrain, elevation)
    land = terrain.each_index.select { |i| terrain[i] != :water }
    land.sort! do |a, b|
      elevation[a] == elevation[b] ? a <=> b : elevation[b] <=> elevation[a]
    end
    mountain_count = (land.length * MOUNTAIN_FRACTION).round
    hill_count = (land.length * HILL_FRACTION).round
    result = Array.new(terrain.length, :water)
    land.each_with_index do |i, rank|
      result[i] = if rank < mountain_count
                    :mountain
                  elsif rank < mountain_count + hill_count
                    :hills
                  else
                    :plain
                  end
    end
    result
  end
end
