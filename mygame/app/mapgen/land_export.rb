# One row per explicit save, including both masks for auditing a filter.
module LandExport
  PATH = "tmp/land-v#{MapRecipe::VERSION}.csv"
  CODES = { water: 'w', plain: 'p', mountain: 'm', hills: 'h' }

  def self.header
    ([:version, :cols, :rows] + MapRecipe::DEFAULTS.keys +
      [:actual_land, :components, :largest, :second, :coast, :profile_ok,
       :areas, :walkable, :raw_map, :final_map]).join(',')
  end

  def self.row(result)
    recipe = result[:recipe]
    settings = MapRecipe::DEFAULTS.keys.map do |key|
      key == :filters ? recipe[key].join('+') : recipe[key]
    end
    areas = result[:areas][:sizes]
    masks = [result[:raw], result[:terrain]].map { |cells| cells.map { |t| CODES[t] }.join }
    ([MapRecipe::VERSION, 40, 25] + settings +
      [result[:land], areas.length, areas[0] || 0, areas[1] || 0, result[:coast],
       result[:matches] ? 1 : 0, areas.join('|'), result[:walkable][:sizes].join('|')] + masks).join(',')
  end

  def self.save(result, path = PATH)
    line = row(result) + "\n"
    if DR.stat_file(path)
      DR.append_file(path, line)
    else
      DR.write_file(path, header + "\n" + line)
    end
  end
end
