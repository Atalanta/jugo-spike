require 'jugo/slot'

module Jugo
  class Schedule
    Copy = Data.define(:text, :snr)
    Step = Data.define(:action, :slot, :text, :texts)

    def initialize(qso:, receiver:, transmitter:, clock:, frequency:, their_slot: nil, parity: nil, duration: nil)
      raise ArgumentError, 'pass a slot or a parity' if their_slot.nil? && parity.nil?

      @qso = qso
      @receiver = receiver
      @transmitter = transmitter
      @clock = clock
      @frequency = frequency
      if their_slot
        @their_parity = their_slot.parity
        @our_parity = their_slot.next.parity
        @duration = their_slot.duration
      else
        @our_parity = parity
        @their_parity = parity == :even ? :odd : :even
        @duration = duration
      end
    end

    def run(&reporter)
      @reporter = reporter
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
      slot = next_slot(@our_parity)
      text = @qso.message
      @transmitter.transmit(text, frequency: @frequency, slot: slot)
      @qso.sent
      report(action: :transmit, slot: slot, text: text)
    rescue Transmitter::MissedSlot
      report(action: :missed, slot: slot)
      @qso.missed
    end

    def receive
      slot = next_slot(@their_parity)
      reception = @receiver.listen(slot)
      copies = reception.decodes.map { |decode| Copy.new(text: decode.message.text, snr: decode.snr) }
      @qso.heard(copies)
      report(action: :receive, slot: slot, texts: copies.map(&:text))
    rescue Receiver::MissedSlot
      report(action: :missed, slot: slot)
      @qso.missed
    end

    def report(action:, slot:, text: nil, texts: nil)
      @reporter&.call(Step.new(action: action, slot: slot, text: text, texts: texts))
    end

    def next_slot(parity)
      Slot.following(@clock.now, parity: parity, duration: @duration)
    end
  end
end
