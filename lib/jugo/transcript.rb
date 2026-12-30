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
      return [] unless step.action == :receive
      return [heading(step, '(silence)')] if step.texts.empty?

      relevant(step).map { |text| heading(step, marked(text)) }
    end

    private

    def relevant(step)
      step.texts.select { |text| text.split.include?(@our_call) || text.split.include?(@their_call) }
    end

    def marked(text)
      text.sub(@our_call, "*#{@our_call}*")
    end

    def heading(step, body)
      "RX #{step.slot.parity} #{step.slot.start.utc.strftime('%H:%M:%S.%L')} #{body}"
    end
  end
end
