module Jugo
  class Qso
    def initialize(their_call:, our_call:, our_grid:)
      @their_call = their_call
      @our_call = our_call
      @our_grid = our_grid
      @listening = false
      @report = nil
      @report_sent = false
      @signing = false
      @completed = false
    end

    def message
      return "#{@their_call} #{@our_call} 73" if @signing
      return "#{@their_call} #{@our_call} R#{format('%+03d', @report.round)}" if @report

      "#{@their_call} #{@our_call} #{@our_grid}"
    end

    def transmitting?
      !completed? && !listening?
    end

    def listening?
      @listening && !completed?
    end

    def completed?
      @completed
    end

    def sent
      @report_sent = true if @report && !@signing
      @completed = true if @signing
      @listening = !@completed
    end

    def heard(copies)
      return if completed?

      if @report_sent && copies.any? { |copy| acknowledgement_from_them?(copy) }
        @signing = true
      elsif (report = copies.find { |copy| report_from_them?(copy) })
        @report = report.snr
      end
      @listening = false
    end

    private

    def report_from_them?(copy)
      addressed?(copy) && payload_of(copy)&.match?(/\A[+-]\d{2}\z/)
    end

    def acknowledgement_from_them?(copy)
      addressed?(copy) && payload_of(copy) == 'RR73'
    end

    def addressed?(copy)
      to, from, = copy.text.split
      to == @our_call && from == @their_call
    end

    def payload_of(copy)
      copy.text.split[2]
    end
  end
end
