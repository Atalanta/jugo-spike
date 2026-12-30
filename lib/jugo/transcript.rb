require 'jugo/schedule'

module Jugo
  class Transcript
    def self.lines(step, our_call:, their_call:)
      new(our_call, their_call).lines(step)
    end

    def initialize(our_call, their_call)
      @our_call = our_call
      @their_call = their_call
    end

    def lines(step)
      case step.action
      when :transmit
        [line(step, 'TX', marked(step.text))]
      when :missed
        [line(step, 'missed')]
      when :receive
        return [line(step, 'RX', '(silence)')] if step.texts.empty?

        relevant(step).map { |text| line(step, 'RX', marked(text)) }
      else
        []
      end
    end

    private

    def relevant(step)
      step.texts.select { |text| text.split.include?(@our_call) || text.split.include?(@their_call) }
    end

    def marked(text)
      text.sub(@our_call, "*#{@our_call}*")
    end

    def line(step, label, body = nil)
      clock = step.slot.start.utc.strftime('%H:%M:%S.%L')
      [label, step.slot.parity, clock, body].compact.join(' ')
    end
  end
end
