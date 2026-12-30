class FixtureAudioSource
  attr_reader :slots, :captured_at

  def initialize(path, clock:)
    @path = path
    @clock = clock
    @slots = []
    @captured_at = []
  end

  def capture(slot)
    @slots << slot
    @captured_at << @clock.now
    yield @path
  end
end
