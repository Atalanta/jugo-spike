require 'jugo/slot'

module Jugo
  class Schedule
    Copy = Data.define(:text, :snr)

    def initialize(qso:, receiver:, transmitter:, clock:, frequency:, their_slot:)
      @qso = qso
      @receiver = receiver
      @transmitter = transmitter
      @clock = clock
      @frequency = frequency
      @their_parity = their_slot.parity
      @our_parity = their_slot.next.parity
      @duration = their_slot.duration
    end

    def run
      step until finished?
      @qso
    rescue Interrupt
      @qso.halt
      @qso
    end

    private

    def finished?
      !@qso.transmitting? && !@qso.listening?
    end

    def step
      @qso.transmitting? ? transmit : receive
    end

    def transmit
      @transmitter.transmit(@qso.message, frequency: @frequency, slot: next_slot(@our_parity))
      @qso.sent
    rescue Transmitter::MissedSlot
      @qso.missed
    end

    def receive
      reception = @receiver.listen(next_slot(@their_parity))
      @qso.heard(reception.decodes.map { |decode| Copy.new(text: decode.message.text, snr: decode.snr) })
    rescue Receiver::MissedSlot
      @qso.missed
    end

    def next_slot(parity)
      Slot.following(@clock.now, parity: parity, duration: @duration)
    end
  end
end
