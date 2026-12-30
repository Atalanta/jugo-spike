module Jugo
  class CaptureCards
    CODEC = 'usb audio codec'
    LINE = /^card (\d+): \S+ \[(.+)\], device (\d+):/

    def self.device(listing)
      cards = listing.each_line.filter_map do |line|
        match = LINE.match(line)
        next unless match

        { card: match[1], name: match[2], device: match[3] }
      end
      raise ArgumentError, 'no capture card' if cards.empty?

      codecs = cards.select { |card| card[:name].downcase == CODEC }
      chosen = if codecs.one?
                 codecs.first
               elsif codecs.any?
                 names = codecs.map { |card| plug(card) }.join(', ')
                 raise ArgumentError, "several USB Audio CODEC cards: #{names}"
               elsif cards.one?
                 cards.first
               else
                 names = cards.map { |card| card[:name] }.join(', ')
                 raise ArgumentError, "several capture cards, and none is a USB Audio CODEC: #{names}"
               end
      plug(chosen)
    end

    def self.plug(card)
      "plughw:#{card[:card]},#{card[:device]}"
    end
    private_class_method :plug
  end
end
