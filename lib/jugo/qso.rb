module Jugo
  class Qso
    def initialize(their_call:, our_call:, our_grid:)
      @their_call = their_call
      @our_call = our_call
      @our_grid = our_grid
      @listening = false
    end

    def message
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

    def heard(_copies)
      @listening = false
    end
  end
end
