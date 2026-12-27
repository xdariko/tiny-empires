# A fixed lattice per octave keeps the samples stable when coordinates are warped.
class NoiseField
  def initialize(kernel, step, random, cols, rows)
    @kernel = kernel
    @step = step.to_f
    # Reserve eight cells on all sides for coordinate displacement.
    @width = ((cols + 16) / @step).ceil + 2
    height = ((rows + 16) / @step).ceil + 2
    @origin = (8 / @step).ceil
    @nodes = Array.new(@width * height) { kernel.node(random) }
  end

  def sample(x, y)
    u = x / @step
    v = y / @step
    i = u.floor
    j = v.floor
    n = (j + @origin) * @width + i + @origin
    @kernel.sample(@nodes[n], @nodes[n + 1], @nodes[n + @width], @nodes[n + @width + 1], u - i, v - j)
  end
end

module ValueNoise
  def self.node(random)
    random.unit
  end

  def self.sample(a, b, c, d, x, y)
    low = a + (b - a) * x
    high = c + (d - c) * x
    low + (high - low) * y
  end
end

# 2D gradient noise with a quintic fade and eight unit directions.
module PerlinNoise
  DIRECTIONS = 8.times.map { |i| [Math.cos(i * Math::PI / 4), Math.sin(i * Math::PI / 4)] }

  def self.node(random)
    DIRECTIONS[random.index(8)]
  end

  def self.fade(t)
    t * t * t * (t * (t * 6 - 15) + 10)
  end

  def self.dot(g, x, y)
    g[0] * x + g[1] * y
  end

  def self.sample(a, b, c, d, x, y)
    u = fade(x)
    low = (1 - u) * dot(a, x, y) + u * dot(b, x - 1, y)
    high = (1 - u) * dot(c, x, y - 1) + u * dot(d, x - 1, y - 1)
    0.5 + (low + (high - low) * fade(y)) / Math.sqrt(2.0)
  end
end
