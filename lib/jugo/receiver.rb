require 'jugo/clock'
require 'jugo/decoder'
require 'jugo/slot'

module Jugo
  class Receiver
    def initialize(audio_source:, clock: Clock.new, decoder: Decoder.new)
      @clock = clock
      @audio_source = audio_source
      @decoder = decoder
    end

    def listen
      slot = Slot.following(@clock.now)
      @clock.sleep_until(slot.start)
      @audio_source.capture(slot) do |recording|
        @decoder.decode(recording).map { |decode| decode.with(slot: slot) }
      end
    end
  end
end
