require 'jugo/slot'

module Jugo
  class Receiver
    def initialize(clock:, audio_source:, decoder:)
      @clock = clock
      @audio_source = audio_source
      @decoder = decoder
    end

    def listen
      slot = Slot.following(@clock.now)
      @clock.sleep_until(slot.start)
      @decoder.decode(@audio_source.capture(slot))
    end
  end
end
