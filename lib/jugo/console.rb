module Jugo
  module Console
    def boot(profile, clock: Clock.new, encoder: nil, audio_source: nil, audio_sink: nil)
      @call = profile.call
      @grid = profile.grid
      @frequency = profile.frequency
      @parity = :even
      @heard = {}
      @source = profile.source
      @sink = profile.sink
      @clock = clock
      @encoder = encoder
      @audio_source = audio_source || AlsaAudioSource.new(device: profile.source)
      @audio_sink = audio_sink || AlsaAudioSink.new(device: profile.sink)
      use_mode(profile.mode)
    end

    def ft4
      use_mode(:ft4)
      'FT4'
    end

    def ft8
      use_mode(:ft8)
      'FT8'
    end

    def freq(hertz)
      @frequency = hertz
    end

    def even
      @parity = :even
    end

    def odd
      @parity = :odd
    end

    def status
      lines = ["#{@call} #{@grid}", "#{@mode.to_s.upcase} #{@parity} #{@frequency} Hz"]
      lines << "RX #{@source}" if @source
      lines << "TX #{@sink}" if @sink
      lines.join("\n")
    end

    def heard
      @heard
    end

    def help
      <<~COMMANDS.chomp
        ft4      switch to FT4
        ft8      switch to FT8
        freq     set the transmit audio frequency
        even     transmit on even slots
        odd      transmit on odd slots
        status   show the station, mode, parity and audio frequency
        heard    stations from the last listen
        cqs      listen and list CQ calls
        answer   answer one numbered CQ
        seek     call CQ and work one reply
        cq       send one CQ
        report   send one signal report
        roger    send one roger report
        rr73     send RR73
        goodbye  send 73
        help     list these commands
      COMMANDS
    end

    def listen
      decodes = @rx.listen
      decodes.each { |decode| @heard[decode.message.text.split[1]] = decode }
      decodes
    end

    def snr(decode)
      decode.snr.round
    end

    def cqs
      @cqs = listen.select do |decode|
        decode.message.text.start_with?('CQ')
      end

      @cqs.each_with_index do |decode, index|
        puts "#{index + 1} #{decode.slot.parity} #{decode.frequency.round} #{decode.message.text}"
      end
      nil
    end

    def mine
      puts "RX requested: #{Time.now.utc}"

      decodes = listen

      puts "RX finished: #{Time.now.utc}"
      puts "RX slot: #{decodes.slot.inspect}"
      puts "RX count: #{decodes.size}"

      decodes.each { |decode| puts decode.message.text }

      nil
    end

    def say(text)
      puts "TX requested: #{Time.now.utc}"
      puts "TX parity: #{@parity}"
      puts "TX message: #{text}"

      slot = @tx.transmit(text, frequency: @frequency, parity: @parity)

      puts "TX slot: #{slot.inspect}"
      puts "TX finished: #{Time.now.utc}"

      mine
    end

    def cq
      say("CQ #{@call} #{@grid}")
    end

    def answer(number)
      raise ArgumentError unless number.is_a?(Integer) && number.positive?
      raise 'Select a CQ' unless @cqs

      decode = @cqs.fetch(number - 1)
      station = Cq.station(decode.message.text)
      raise 'Select a CQ' unless station

      @station = station
      @parity = decode.slot.next.parity
      qso = Qso.new(their_call: station, our_call: @call, our_grid: @grid)
      run_qso(qso, their_slot: decode.slot)
    end

    def seek
      run_qso(Qso.calling(our_call: @call, our_grid: @grid), parity: @parity, duration: slot_length)
    end

    def report(station)
      say("#{station} #{@call} #{format('%+03d', snr(@heard.fetch(station)))}")
    end

    def roger(station)
      say("#{station} #{@call} R#{format('%+03d', snr(@heard.fetch(station)))}")
    end

    def rr73(station)
      say("#{station} #{@call} RR73")
    end

    def goodbye(station)
      say("#{station} #{@call} 73")
    end

    def clock
      @clock ||= Clock.new
    end

    private

    def run_qso(qso, their_slot: nil, parity: nil, duration: nil)
      @trace = []
      phase = qso.phase
      result = Schedule.new(
        qso: qso,
        receiver: @rx,
        transmitter: @tx,
        clock: clock,
        frequency: @frequency,
        their_slot: their_slot,
        parity: parity,
        duration: duration
      ).run do |step|
        @trace << step
        Transcript.lines(step, our_call: @call, their_call: qso.their_call).each { |line| puts line }
        next if qso.phase == phase

        puts qso.phase
        phase = qso.phase
      end

      puts contact_line(result, qso.their_call)
      nil
    end

    def slot_length
      @rx.respond_to?(:slot_duration) ? @rx.slot_duration : 15
    end

    def contact_line(result, station)
      if result.completed?
        "Completed with #{station}"
      elsif result.abandoned?
        "Abandoned #{station}"
      else
        "Terminated #{station}"
      end
    end

    def use_mode(mode)
      @mode = mode
      @cqs = nil
      @rx = Receiver.new(audio_source: @audio_source, mode: mode, clock: clock)
      @tx = Transmitter.new(audio_sink: @audio_sink, mode: mode, clock: clock, encoder: encoder_for(mode))
    end

    def encoder_for(mode)
      @encoder || Encoder.new(mode: mode)
    end
  end
end
