class FakeClock
  attr_reader :now, :waits

  def initialize(now)
    @now = now
    @waits = []
  end

  def sleep_until(time)
    @waits << time
    @now = time
  end
end
