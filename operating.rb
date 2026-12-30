@call = '2E0IHM'
@grid = 'IO90'
@frequency = 1500
@parity = :even
@heard = {}

def listen
  decodes = @rx.listen
  decodes.each { |d| @heard[d.message.text.split[1]] = d }
  decodes
end

def snr(decode)
  decode.snr.round
end

def cqs
  @cqs = listen.select do |d|
    d.message.text.start_with?('CQ')
  end

  @cqs.each_with_index do |d, i|
    puts "#{i + 1} #{d.slot.parity} #{d.frequency.round} #{d.message.text}"
  end
  nil
end

def mine
  puts "RX requested: #{Time.now.utc}"

  decodes = listen

  puts "RX finished: #{Time.now.utc}"
  puts "RX slot: #{decodes.slot.inspect}"
  puts "RX count: #{decodes.size}"

  decodes.each { |d| puts d.message.text }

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

  decode = @cqs.fetch(number - 1)
  station = Jugo::Cq.station(decode.message.text)
  raise 'Select a CQ' unless station

  @station = station
  @parity = decode.slot.next.parity
  qso = Jugo::Qso.new(their_call: station, our_call: @call, our_grid: @grid)
  run_qso(qso, their_slot: decode.slot)
end

def seek
  run_qso(Jugo::Qso.calling(our_call: @call, our_grid: @grid), parity: @parity, duration: slot_length)
end

def run_qso(qso, their_slot: nil, parity: nil, duration: nil)
  @trace = []
  phase = qso.phase
  result = Jugo::Schedule.new(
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
    Jugo::Transcript.lines(step, our_call: @call, their_call: qso.their_call).each { |line| puts line }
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

def clock
  @clock ||= Jugo::Clock.new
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
