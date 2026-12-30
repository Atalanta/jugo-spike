require 'jugo'

module NoisyRecording
  SAMPLE_RATE = 12_000
  NOISE_SIGMA = 0.1
  SIGNAL_START = 0.5
  SIGNAL_DURATION = 12.64
  REFERENCE_BANDWIDTH = 2500.0
  FULL_BANDWIDTH = SAMPLE_RATE / 2.0

  def self.write(text:, frequency:, snr:, path:, seed:)
    clean = "#{path}.clean"
    Jugo::Encoder.new.encode(Jugo::Message.encode(text), frequency: frequency, path: clean, level: 0.5)
    bytes = File.binread(clean)
    File.delete(clean)
    start = bytes.index('data') + 8
    samples = bytes[start..].unpack('s<*').map { |sample| sample / 32_768.0 }
    gain = Math.sqrt(signal_power(snr) / mean_square(active(samples)))
    random = Random.new(seed)
    noisy = samples.map { |sample| (sample * gain) + (NOISE_SIGMA * gaussian(random)) }
    File.binwrite(path, bytes[0, start] + noisy.map { |value| (value.clamp(-1.0, 1.0) * 32_767).round }.pack('s<*'))
  end

  def self.signal_power(snr)
    NOISE_SIGMA**2 * (10**(snr / 10.0)) * REFERENCE_BANDWIDTH / FULL_BANDWIDTH
  end

  def self.active(samples)
    samples[(SIGNAL_START * SAMPLE_RATE).to_i, (SIGNAL_DURATION * SAMPLE_RATE).to_i]
  end

  def self.mean_square(samples)
    samples.sum { |sample| sample * sample } / samples.size
  end

  def self.gaussian(random)
    Math.sqrt(-2 * Math.log(1 - random.rand)) * Math.cos(2 * Math::PI * random.rand)
  end
end
