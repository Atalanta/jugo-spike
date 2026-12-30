class FakeClock
  attr_reader :now, :waits

  def initialize(now, wake_offsets: [])
    @now = now
    @waits = []
    @wake_offsets = wake_offsets.dup
  end

  def sleep_until(time)
    @waits << time
    @now = [@now, time + @wake_offsets.shift.to_f].max
  end

  def advance(seconds)
    @now += seconds
  end
end
