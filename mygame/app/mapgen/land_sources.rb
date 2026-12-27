# All sources return a terrain array in row-major order. They do not edit the map.
module RandomLand
  def self.build(map, recipe)
    rng = recipe.stream(0)
    indices = Array.new(map.cells.length) { |i| i }
    terrain = Array.new(indices.length, :water)
    recipe[:land].times do
      j = rng.index(indices.length)
      terrain[indices[j]] = :plain
      indices[j] = indices[-1]
      indices.pop
    end
    { terrain: terrain }
  end
end

module NoiseLand
  def self.build(map, recipe)
    field = heights(map, recipe)
    ranked = Array.new(field.length) { |i| i }.sort do |a, b|
      field[a] == field[b] ? a <=> b : field[b] <=> field[a]
    end
    terrain = Array.new(field.length, :water)
    recipe[:land].times { |i| terrain[ranked[i]] = :plain }
    { terrain: terrain, field: field }
  end

  def self.heights(map, recipe)
    kernel = MapRecipe::KERNELS[recipe[:noise]]
    layers = Array.new(recipe[:octaves]) do |i|
      step = recipe[:scale].fdiv(2**i)
      kernel.new(step, recipe.stream(1 + i), map.cols, map.rows)
    end
    warp = recipe[:warp]
    if warp > 0
      dx = ValueNoise.new(8, recipe.stream(10), map.cols, map.rows)
      dy = ValueNoise.new(8, recipe.stream(11), map.cols, map.rows)
    end
    centers = recipe.profile[:centers].map { |col, row| point(map.cell_at(col, row)) }
    divisor = 2.0 * recipe.profile[:sigma]**2

    mask = []
    noise = map.cells.map do |cell|
      x, y = point(cell)
      if warp > 0
        x, y = x + warp * (2 * dx.sample(x, y) - 1), y + warp * (2 * dy.sample(x, y) - 1)
      end
      sum = 0.0
      weight = 1.0
      total = 0.0
      layers.each do |layer|
        sum += weight * shape(layer.sample(x, y), recipe[:shape])
        total += weight
        weight *= recipe[:gain]
      end
      distance2 = centers.map { |cx, cy| (cx - x)**2 + (cy - y)**2 }.min
      mask << recipe[:mask] * Math.exp(-distance2 / divisor)
      sum / total
    end
    noise = standardize(noise) if recipe[:contrast] == :fixed
    Array.new(noise.length) { |i| noise[i] + mask[i] }
  end

  def self.shape(value, mode)
    case mode
    when :ridge then (1 - (2 * value - 1).abs)**2
    when :turbulence then (2 * value - 1).abs
    else value
    end
  end

  # Match spatial variance before adding the profile, without clipping peaks.
  def self.standardize(values)
    mean = values.inject(0.0) { |sum, x| sum + x } / values.length
    variance = values.inject(0.0) { |sum, x| sum + (x - mean)**2 } / values.length
    return Array.new(values.length, 0.5) if variance < 1e-12
    factor = 0.15 / Math.sqrt(variance)
    values.map { |value| 0.5 + (value - mean) * factor }
  end

  def self.point(cell)
    [cell[:q] + 0.5 * cell[:r], cell[:r] * Hex::SQRT3 * 0.5]
  end
end

module RegionLand
  def self.build(map, recipe)
    grow(map, recipe, nil)
  end

  def self.grow(map, recipe, priority)
    profile = recipe.profile
    terrain = Array.new(map.cells.length, :water)
    blocked = terrain.each_index.map do |i|
      profile[:sea_cols].include?(i % map.cols) || profile[:sea_rows].include?(i.idiv(map.cols))
    end
    centers = profile[:centers]
    centers.each_with_index do |center, region|
      quota = recipe[:land].idiv(centers.length)
      quota += 1 if region < recipe[:land] % centers.length
      frontier = [map.cell_at(*center)[:index]]
      rng = recipe.stream(16 + region)
      quota.times do
        raise "Region #{region} exhausted" if frontier.empty?
        # Sorted frontier makes ties deterministic, including flat fields.
        index = if priority
                  frontier.delete(frontier.max_by { |j| priority[j] })
                else
                  frontier.delete_at(rng.index(frontier.length))
                end
        terrain[index] = :plain
        map.neighbor_indices[index].each do |j|
          next if blocked[j] || terrain[j] == :plain
          frontier << j
          blocked[j] = true
        end
        frontier.sort!
      end
    end
    { terrain: terrain }
  end
end

module GuidedLand
  def self.build(map, recipe)
    field = NoiseLand.heights(map, recipe)
    RegionLand.grow(map, recipe, field).merge(field: field)
  end
end

# Hand-built control. The two islands contain 200 hexes each before the transfer.
module PassageLand
  WIDTHS = [4, 8, 11, 12, 14, 15, 14, 16, 17, 15, 15, 14, 13, 12, 10, 7, 3]
  WEST = [7, 6, 5, 4, 3, 2, 3, 3, 2, 4, 3, 3, 2, 4, 5, 6, 7]
  EAST = [28, 27, 25, 24, 23, 23, 23, 21, 20, 21, 22, 22, 23, 23, 26, 27, 29]

  def self.build(map, recipe)
    terrain = Array.new(map.cells.length, :water)
    WIDTHS.each_index do |i|
      row = (i + 4) * map.cols
      WIDTHS[i].times { |j| terrain[row + WEST[i] + j] = :plain }
      WIDTHS[-1 - i].times { |j| terrain[row + EAST[i] + j] = :plain }
    end
    if recipe[:passage] != :water
      terrain[4 * map.cols + 7] = :water
      terrain[12 * map.cols + 19] = recipe[:passage]
    end
    { terrain: terrain }
  end
end

module CellularSmoothing
  def self.transform(map, terrain, recipe)
    { terrain: apply(map, terrain) }
  end

  def self.apply(map, terrain)
    map.neighbor_indices.each_with_index.map do |neighbors, i|
      count = neighbors.count { |j| terrain[j] != :water }
      count == 3 ? terrain[i] : (count > 3 ? :plain : :water)
    end
  end
end
