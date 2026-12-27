module LandProfile
  def self.measure(map, profile)
    areas = components(map)
    mountains = map.cells.any? { |cell| cell[:terrain] == :mountain }
    walkable = mountains ? components(map, true) : areas
    coast = 0
    map.neighbor_indices.each_with_index do |neighbors, i|
      next if map.cells[i][:terrain] == :water
      coast += neighbors.count { |j| map.cells[j][:terrain] == :water }
    end
    { land: areas[:sizes].inject(0) { |sum, n| sum + n }, coast: coast,
      areas: areas, walkable: walkable, matches: matches?(profile, areas[:sizes]) }
  end

  # Label by descending area; ties go to the lowest row-major cell index.
  def self.components(map, passable_only = false)
    land = map.cells.map do |c|
      c[:terrain] != :water && !(passable_only && c[:terrain] == :mountain)
    end
    neighbors = map.neighbor_indices
    labels = Array.new(land.length)
    groups = []
    land.each_index do |i|
      next unless land[i] && !labels[i]
      group = [i]
      labels[i] = true
      head = 0
      while head < group.length
        neighbors[group[head]].each do |j|
          next unless land[j] && !labels[j]
          labels[j] = true
          group << j
        end
        head += 1
      end
      groups << group
    end
    groups = groups.sort_by { |g| -g.length * land.length + g[0] }
    groups.each_with_index { |g, rank| g.each { |i| labels[i] = rank } }
    { sizes: groups.map { |g| g.length }, labels: labels }
  end

  def self.sizes(map, passable_only = false)
    components(map, passable_only)[:sizes]
  end

  # Areas must be sorted largest first. Thresholds belong to the 40 x 25 protocol.
  def self.matches?(profile, areas)
    total = areas.inject(0) { |sum, n| sum + n }
    return false unless (380..420).include?(total)

    case profile
    when :pangaea
      5 * areas[0] >= 4 * total
    when :continents
      areas.length >= 2 && 5 * areas[0] <= 3 * total && 5 * areas[1] >= 2 * total
    when :archipelago
      4 * areas[0] <= total && areas.count { |n| n >= 5 } >= 8
    else
      raise ArgumentError, "Unknown profile #{profile}"
    end
  end
end
