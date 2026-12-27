require 'app/hex/hex.rb'
require 'app/hex/hex_map.rb'
require 'app/mapgen/map_generator.rb'
require 'app/mapgen/land_export.rb'

# Engineering trials only. Keep the pilot and final study on separate seeds.
module TrialRunner
  def self.run(name, profiles, variants)
    map = HexMap.new(cols: 40, rows: 25, hex_size: 32)
    rows = ["variant," + LandExport.header]
    summary = ["profile,variant,n,profile_hits,median_land,median_components,median_coast,diversity"]
    profiles.each do |profile|
      groups = {}
      (2001..2020).each do |seed|
        base = MapRecipe.new(seed: seed, profile: profile)
        variants.each do |variant, settings|
          result = MapGenerator.generate(map, base.with(settings))
          rows << "#{variant}," + LandExport.row(result)
          groups[variant] ||= []
          groups[variant] << [result[:land], result[:areas][:sizes].length, result[:coast],
                              result[:matches] ? result[:terrain] : nil]
        end
      end
      groups.each do |variant, samples|
        masks = samples.map { |s| s[3] }.compact
        medians = [0, 1, 2].map { |i| median(samples.map { |s| s[i] }) }
        summary << ([profile, variant, samples.length, masks.length] + medians + [diversity(masks)]).join(',')
      end
    end
    path = "tmp/#{name}-trial-v#{MapRecipe::VERSION}.csv"
    raise "Cannot write trial" unless DR.write_file(path, rows.join("\n") + "\n")
    summary_path = "tmp/#{name}-summary-v#{MapRecipe::VERSION}.csv"
    raise "Cannot write summary" unless DR.write_file(summary_path, summary.join("\n") + "\n")
    puts "Saved #{rows.length - 1} maps to #{path}"
  end

  def self.median(values)
    sorted = values.sort
    (sorted[(values.length - 1).idiv(2)] + sorted[values.length.idiv(2)]) * 0.5
  end

  # At each hex, k land masks disagree with the other n-k masks.
  def self.diversity(masks)
    n = masks.length
    return "" if n < 2
    differences = 0
    masks.first.each_index do |i|
      k = masks.count { |mask| mask[i] != :water }
      differences += k * (n - k)
    end
    (2 * differences).fdiv(masks.first.length * n * (n - 1)).round(6)
  end
end
