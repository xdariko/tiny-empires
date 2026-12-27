# A fixed lattice per octave keeps the samples stable when coordinates are warped.
class NoiseField
  def initialize(step, random, cols, rows)
    @step = step.to_f
    # Reserve eight cells on all sides for coordinate displacement.
    @width = ((cols + 16) / @step).ceil + 2
    height = ((rows + 16) / @step).ceil + 2
    @origin = (8 / @step).ceil
    @nodes = Array.new(@width * height) { node(random) }
  end

  def sample(x, y)
    u = x / @step
    v = y / @step
    i = u.floor
    j = v.floor
    n = (j + @origin) * @width + i + @origin
    interpolate(@nodes[n], @nodes[n + 1], @nodes[n + @width], @nodes[n + @width + 1], u - i, v - j)
  end
end

class ValueNoise < NoiseField
  def node(random)
    random.unit
  end

  def interpolate(a, b, c, d, x, y)
    low = a + (b - a) * x
    high = c + (d - c) * x
    low + (high - low) * y
  end
end

# 2D gradient noise with a quintic fade and eight unit directions.
class PerlinNoise < NoiseField
  DIRECTIONS = 8.times.map { |i| [Math.cos(i * Math::PI / 4), Math.sin(i * Math::PI / 4)] }

  def node(random)
    DIRECTIONS[random.index(8)]
  end

  def fade(t)
    t * t * t * (t * (t * 6 - 15) + 10)
  end

  def dot(g, x, y)
    g[0] * x + g[1] * y
  end

  def interpolate(a, b, c, d, x, y)
    u = fade(x)
    low = (1 - u) * dot(a, x, y) + u * dot(b, x - 1, y)
    high = (1 - u) * dot(c, x, y - 1) + u * dot(d, x - 1, y - 1)
    0.5 + (low + (high - low) * fade(y)) / Math.sqrt(2.0)
  end
end

# Triangular lattice. The skew maps the two possible triangles to a unit square.
class SimplexNoise
  SKEW = (Math.sqrt(3.0) - 1) / 2.0
  UNSKEW = (3 - Math.sqrt(3.0)) / 6.0

  def initialize(step, random, cols, rows)
    @step = step.to_f
    # Project the whole sampling rectangle including the maximum warp of +/-8.
    @origin = ((8 + 16 * SKEW) / @step).ceil
    extra = (cols + rows + 16) * SKEW
    @width = @origin + ((cols + 8 + extra) / @step).ceil + 2
    height = @origin + ((rows + 8 + extra) / @step).ceil + 2
    @gradients = Array.new(@width * height) { PerlinNoise::DIRECTIONS[random.index(8)] }
  end

  def sample(x, y)
    u = x / @step
    v = y / @step
    shift = (u + v) * SKEW
    i = (u + shift).floor
    j = (v + shift).floor
    index = (j + @origin) * @width + i + @origin
    offset = (i + j) * UNSKEW
    a = u - i + offset
    b = v - j + offset
    dx, dy = a > b ? [1, 0] : [0, 1]
    sum = corner(index, a, b)
    sum += corner(index + dx + dy * @width, a - dx + UNSKEW, b - dy + UNSKEW)
    sum += corner(index + 1 + @width, a - 1 + 2 * UNSKEW, b - 1 + 2 * UNSKEW)
    (0.5 + 35 * sum).clamp(0.0, 1.0)
  end

  def corner(index, x, y)
    t = 0.5 - x * x - y * y
    return 0.0 if t <= 0
    gradient = @gradients[index]
    t * t * t * t * (x * gradient[0] + y * gradient[1])
  end
end

# One jittered site per square. F1 is the distance to the nearest site.
class WorleyNoise
  def initialize(step, random, cols, rows)
    @step = step.to_f
    @origin = (8 / @step).ceil + 2
    @width = ((cols + 16) / @step).ceil + 6
    height = ((rows + 16) / @step).ceil + 6
    @sites = Array.new(@width * height) { [random.unit, random.unit] }
  end

  def sample(x, y)
    u = x / @step
    v = y / @step
    i = u.floor
    j = v.floor
    a = u - i
    b = v - j
    center = (j + @origin) * @width + i + @origin
    # The containing square gives d <= sqrt(2). Beyond two squares d >= 2.
    best = 2.0
    (-2..2).each do |dy|
      row = center + dy * @width
      (-2..2).each do |dx|
        point = @sites[row + dx]
        px = dx + point[0] - a
        py = dy + point[1] - b
        distance = px * px + py * py
        best = distance if distance < best
      end
    end
    1.0 - Math.sqrt(best * 0.5)
  end
end
