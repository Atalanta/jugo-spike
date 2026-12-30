class DecodingAudioSink
  attr_reader :played

  def initialize(clock:, decoder:)
    @clock = clock
    @decoder = decoder
    @played = []
  end

  def play(path)
    @played << { at: @clock.now, decodes: @decoder.decode(path) }
  end
end
