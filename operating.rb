@call = '2E0IHM'
@grid = 'IO90'
@frequency = 1500
@parity = :even

def cqs
  @cqs = @rx.listen.select do |d|
    d.message.text.start_with?('CQ')
  end

  @cqs.each_with_index do |d, i|
    puts "#{i + 1} #{d.slot.parity} #{d.frequency.round} #{d.message.text}"
  end
  nil
end

def mine
  @replies = @rx.listen.select do |d|
    d.message.text.split.first == @call
  end

  @replies.each { |d| puts d.message.text }
  nil
end

def say(text)
  puts "TX: #{text}"
  @tx.transmit(text, frequency: @frequency, parity: @parity)
  mine
end

def cq
  say("CQ #{@call} #{@grid}")
end

def answer(number)
  raise ArgumentError unless number.is_a?(Integer) && number.positive?
  decode = @cqs.fetch(number - 1)
  fields = decode.message.text.split

  raise "Select a standard CQ with locator" unless
    fields.size == 3 && fields.last.match?(/\A[A-R]{2}\d{2}\z/)

  @station = fields[1]
  @parity = decode.slot.next.parity
  say("#{@station} #{@call} #{@grid}")
end

def report(station)
  say("#{station} #{@call} #{format('%+03d', rand(-22..-5))}")
end

def roger(station)
  say("#{station} #{@call} R#{format('%+03d', rand(-22..-5))}")
end

def rr73(station)
  say("#{station} #{@call} RR73")
end

def goodbye(station)
  say("#{station} #{@call} 73")
end
