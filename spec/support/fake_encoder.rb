class FakeEncoder
  attr_reader :encoded, :waits_when_encoding

  def initialize(clock:, duration: 0)
    @clock = clock
    @duration = duration
    @encoded = []
    @waits_when_encoding = []
  end

  def encode(message, frequency:, path:)
    @encoded << [message, frequency, path]
    @waits_when_encoding << @clock.waits.size
    File.write(path, 'wav')
    @clock.advance(@duration)
  end
end
