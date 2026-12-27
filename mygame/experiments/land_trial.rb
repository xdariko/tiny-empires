# .\dragonruby.exe mygame --eval experiments/land_trial.rb --no-tick
require 'app/hex/hex.rb'
require 'app/hex/hex_map.rb'
require 'app/mapgen/map_generator.rb'
require 'app/mapgen/land_export.rb'

# Engineering trial only. Do not mix this set with the main study.
module LandTrial
  VARIANTS = [
    [:value, {}],
    [:perlin, { noise: :perlin }],
    [:warp, { warp: 4 }],
    [:smooth, { filters: [:smooth] }],
    [:regions, { source: :regions }],
    [:random, { source: :random }],
    [:random_smooth, { source: :random, filters: [:smooth] }]
  ]

  def self.run
    map = HexMap.new(cols: 40, rows: 25, hex_size: 32)
    rows = ["variant," + LandExport.header]
    groups = {}
    (2001..2020).each do |seed|
      base = MapRecipe.new(seed: seed, profile: :continents)
      VARIANTS.each do |name, settings|
        result = MapGenerator.generate(map, base.with(settings))
        rows << "#{name}," + LandExport.row(result)
        groups[name] ||= []
        groups[name] << [result[:matches], result[:land], result[:areas][:sizes].length, result[:coast]]
      end
    end
    path = "tmp/land-trial-v#{MapRecipe::VERSION}.csv"
    summary = ["variant,n,profile_hits,median_land,median_components,median_coast"]
    groups.each do |name, samples|
      medians = [1, 2, 3].map do |i|
        values = samples.map { |sample| sample[i] }.sort
        (values[(values.length - 1).idiv(2)] + values[values.length.idiv(2)]) * 0.5
      end
      summary << ([name, samples.length, samples.count { |s| s[0] }] + medians).join(',')
    end
    raise "Cannot write trial" unless DR.write_file(path, rows.join("\n") + "\n")
    summary_path = "tmp/land-summary-v#{MapRecipe::VERSION}.csv"
    raise "Cannot write summary" unless DR.write_file(summary_path, summary.join("\n") + "\n")
    puts "Saved #{rows.length - 1} maps to #{path}"
  end
end

LandTrial.run
