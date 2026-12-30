module Jugo
  class Qso
    TRANSMISSIONS_WITHOUT_PROGRESS = 4
    CONSECUTIVE_MISSES = 4
    MISSED_BOUNDARIES = 8

    attr_reader :their_call

    def self.calling(our_call:, our_grid:)
      new(their_call: nil, our_call: our_call, our_grid: our_grid)
    end

    def initialize(their_call:, our_call:, our_grid:)
      @their_call = their_call
      @our_call = our_call
      @our_grid = our_grid
      @listening = false
      @report = nil
      @signal = nil
      @report_sent = false
      @signing = false
      @confirming = false
      @signal_sent = false
      @rr73_sent = false
      @completed = false
      @terminated = false
      @abandoned = false
      @transmissions = 0
      @consecutive_misses = 0
      @misses = 0
    end

    def message
      return "#{@their_call} #{@our_call} 73" if @signing
      return "#{@their_call} #{@our_call} RR73" if @confirming
      return "#{@their_call} #{@our_call} R#{format('%+03d', @report.round)}" if @report
      return "#{@their_call} #{@our_call} #{format('%+03d', @signal.round)}" if @signal
      return "CQ #{@our_call} #{@our_grid}" if @their_call.nil?

      "#{@their_call} #{@our_call} #{@our_grid}"
    end

    def transmitting?
      !finished? && !listening?
    end

    def listening?
      @listening && !finished?
    end

    def completed?
      @completed
    end

    def terminated?
      @terminated
    end

    def abandoned?
      @abandoned
    end

    def phase
      return :completed if completed?
      return :abandoned if abandoned?
      return :terminated if terminated?
      return :signing if @signing || @confirming
      return :reporting if @report || @signal

      :calling
    end

    def sent
      @consecutive_misses = 0
      @transmissions += 1 unless @signing
      @report_sent = true if @report && !@signing
      @signal_sent = true if @signal && !@confirming && !@signing
      @rr73_sent = true if @confirming
      @completed = true if @signing
      @listening = !@completed
    end

    def halt
      @terminated = true unless finished?
    end

    def missed
      return if finished?

      @consecutive_misses += 1
      @misses += 1
      @abandoned = true if @consecutive_misses >= CONSECUTIVE_MISSES || @misses >= MISSED_BOUNDARIES
    end

    def heard(copies)
      @consecutive_misses = 0
      return if finished?

      if @rr73_sent
        @completed = true
      elsif @their_call.nil? && (caller = first_caller(copies))
        @their_call = caller.text.split[1]
        @signal = caller.snr
        @transmissions = 0
      elsif copies.any? { |copy| working_someone_else?(copy) }
        @abandoned = true
      elsif established? && copies.any? { |copy| their_cq?(copy) }
        @abandoned = true
      elsif @signal_sent && copies.any? { |copy| roger_from_them?(copy) }
        @confirming = true
        @transmissions = 0
      elsif copies.any? { |copy| acknowledgement_from_them?(copy) }
        if @report_sent || @signal_sent
          @signing = true
          @confirming = false
        else
          @terminated = true
        end
      elsif (report = copies.find { |copy| report_from_them?(copy) })
        @report = report.snr
        @transmissions = 0
      elsif @transmissions >= TRANSMISSIONS_WITHOUT_PROGRESS
        @abandoned = true
      end
      @listening = false
    end

    private

    def report_from_them?(copy)
      addressed?(copy) && payload_of(copy)&.match?(/\A[+-]\d{2}\z/)
    end

    def roger_from_them?(copy)
      addressed?(copy) && payload_of(copy)&.match?(/\AR[+-]\d{2}\z/)
    end

    def acknowledgement_from_them?(copy)
      addressed?(copy) && %w[RR73 RRR 73].include?(payload_of(copy))
    end

    def finished?
      completed? || terminated? || abandoned?
    end

    def established?
      @report || @report_sent
    end

    def their_cq?(copy)
      fields = copy.text.split
      fields.first == 'CQ' && fields.include?(@their_call)
    end

    def first_caller(copies)
      copies.find do |copy|
        to, from, = copy.text.split
        to == @our_call && from && from != @our_call
      end
    end

    def working_someone_else?(copy)
      to, from, payload = copy.text.split
      from == @their_call && to != @our_call && to != 'CQ' && !payload.nil?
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
