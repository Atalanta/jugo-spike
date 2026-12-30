require 'jugo/clock'
require 'jugo/decoder'
require 'jugo/mode'
require 'jugo/reception'
require 'jugo/slot'

module Jugo
  class Receiver
    class MissedSlot < StandardError; end

    TOLERANCE = 0.25

    def initialize(audio_source:, mode: :ft8, clock: Clock.new, decoder: Decoder.new(mode: mode))
      @mode = Mode.fetch(mode)
      @clock = clock
      @audio_source = audio_source
      @decoder = decoder
    end

    def slot_duration
      @mode.slot_duration
    end

    def listen(slot = nil)
      slot ||= Slot.following(@clock.now, duration: @mode.slot_duration)
      wait_for(slot)
      @audio_source.capture(slot) do |recording|
        Reception.new(
          slot: slot,
          decodes: @decoder.decode(recording).map { |decode| decode.with(slot: slot) }
        )
      end
    end

    private

    def wait_for(slot)
      @clock.sleep_until(slot.start) while @clock.now < slot.start

      lateness = @clock.now - slot.start
      return unless lateness > TOLERANCE

      raise MissedSlot, "slot at #{slot.start.iso8601(3)} missed by #{lateness.round(3)} s, tolerance #{TOLERANCE} s"
    end
  end
end
