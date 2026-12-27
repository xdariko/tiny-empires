# .\dragonruby.exe mygame --eval experiments/coast_trial.rb --no-tick
require 'experiments/trial_runner.rb'

# Pin the factors even when new options are added to the interactive lab.
variants = []
[:value, :perlin, :simplex, :worley].each do |kernel|
  variants << [kernel, { noise: kernel }]
  variants << ["#{kernel}_fixed", { noise: kernel, contrast: :fixed }]
end
common = { noise: :simplex, contrast: :fixed }
variants << [:ridge, common.merge(shape: :ridge)]
variants << [:turbulence, common.merge(shape: :turbulence)]
variants << [:regions, { source: :regions }]
variants << [:guided, common.merge(source: :guided)]

TrialRunner.run("coast", [:continents, :pangaea, :archipelago], variants)
