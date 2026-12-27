# Independent Park-Miller sequences. Drawing from one layer never advances another.
class MapRandom
  MOD = 2_147_483_647

  def initialize(seed, stream, attempt = 1)
    @state = seed + 1 + (stream + 64 * (attempt - 1)) * 1_000_000
    4.times { next_int }
  end

  def next_int
    @state = @state * 48_271 % MOD
  end

  def unit
    next_int.fdiv(MOD)
  end

  def index(size)
    (unit * size).floor
  end
end
