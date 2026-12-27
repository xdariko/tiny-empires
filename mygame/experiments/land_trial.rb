# .\dragonruby.exe mygame --eval experiments/land_trial.rb --no-tick
require 'experiments/trial_runner.rb'

TrialRunner.run("land", [:continents], [
  [:value, {}],
  [:perlin, { noise: :perlin }],
  [:warp, { warp: 4 }],
  [:smooth, { filters: [:smooth] }],
  [:regions, { source: :regions }],
  [:random, { source: :random }],
  [:random_smooth, { source: :random, filters: [:smooth] }]
])
