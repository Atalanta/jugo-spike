require 'fileutils'
require 'jugo'

work = ARGV.fetch(0)
clean = File.join(work, 'clean')
FileUtils.mkdir_p(clean)

messages = [
  'CQ 2E0IHM IO90', 'CQ DX K1ABC FN42', 'G4ABC 2E0IHM -10', '2E0IHM G4ABC R-12',
  'G4ABC 2E0IHM RR73', 'CQ OH2IS KP20', 'JA1XYZ 2E0IHM +03', 'DL5XX F6ABC JN18'
]
encoder = Jugo::Encoder.new

messages.each_with_index do |text, index|
  encoder.encode(Jugo::Message.encode(text), frequency: 500 + (index * 250), path: File.join(clean, "grid#{index}.wav"), level: 0.5)
end

random = Random.new(77)
40.times do |index|
  frequency = (300 + (random.rand * 2400)).round(2)
  path = File.join(clean, format('random%02d_%.2f.wav', index, frequency))
  encoder.encode(Jugo::Message.encode(messages[index % messages.size]), frequency: frequency, path: path, level: 0.5)
end

encoder.encode(Jugo::Message.encode('CQ 2E0IHM IO90'), frequency: 1500, path: File.join(clean, 'target.wav'), level: 0.5)
[-200, -100, -50, -25, -12.5, 12.5, 25, 50, 100, 200].each do |offset|
  encoder.encode(Jugo::Message.encode('DL5XX F6ABC JN18'), frequency: 1500 + offset, path: File.join(clean, "interferer#{offset}.wav"), level: 0.5)
end

INJECTION_FREQUENCIES = [600, 1100, 1650, 2200, 2700].freeze
INJECTION_FREQUENCIES.each_with_index do |frequency, index|
  encoder.encode(Jugo::Message.encode(messages[index]), frequency: frequency, path: File.join(clean, "inject#{frequency}.wav"), level: 0.5)
end
