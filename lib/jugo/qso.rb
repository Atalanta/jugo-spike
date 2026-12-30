module Jugo
  class Qso
    def initialize(their_call:, our_call:, our_grid:)
      @their_call = their_call
      @our_call = our_call
      @our_grid = our_grid
      @listening = false
    end

    def message
      return "#{@their_call} #{@our_call} R#{format('%+03d', @report.round)}" if @report

      "#{@their_call} #{@our_call} #{@our_grid}"
    end

    def transmitting?
      !listening?
    end

    def listening?
      @listening
    end

    def sent
      @listening = true
    end

    def heard(copies)
      @report = copies.find { |copy| report_from_them?(copy) }&.snr
      @listening = false
    end

    private

    def report_from_them?(copy)
      to, from, payload = copy.text.split
      to == @our_call && from == @their_call && payload&.match?(/\A[+-]\d{2}\z/)
    end
  end
end
