require 'jugo/clock'
require 'jugo/decoder'
require 'jugo/mode'
require 'jugo/reception'
require 'jugo/slot'

module Jugo
  class Receiver
    def initialize(audio_source:, mode: :ft8, clock: Clock.new, decoder: Decoder.new(mode: mode))
      @mode = Mode.fetch(mode)
      @clock = clock
      @audio_source = audio_source
      @decoder = decoder
    end

    def listen(slot = nil)
      slot ||= Slot.following(@clock.now, duration: @mode.slot_duration)
      @clock.sleep_until(slot.start)
      @audio_source.capture(slot) do |recording|
        Reception.new(
          slot: slot,
          decodes: @decoder.decode(recording).map { |decode| decode.with(slot: slot) }
        )
      end
    end
  end
end
