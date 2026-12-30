class FakeAudioSink
  attr_reader :played

  def initialize(clock:)
    @clock = clock
    @played = []
  end

  def play(path)
    @played << { path: path, at: @clock.now, existed: File.exist?(path) }
  end
end
