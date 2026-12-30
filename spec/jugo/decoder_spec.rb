require 'open3'
require 'rbconfig'
require 'tempfile'

RSpec.describe Jugo::Decoder do
  subject(:decodes) { described_class.new.decode(recording) }

  let(:recording) { File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav') }
  let(:wsjtx_frequencies) do
    {
      'CQ TA6CQ KN70' => 683,
      'OH3NIV ZS6S -03' => 989,
      'CQ R7IW LN35' => 1291,
      'CQ DX R6WA LN32' => 2096
    }
  end

  it 'decodes the messages that WSJT-X decoded from the recording' do
    expect(decodes.map { |decode| decode.message.text }).to contain_exactly(*wsjtx_frequencies.keys)
  end

  it 'places each message within 3 Hz of the frequency WSJT-X listed' do
    decodes.each do |decode|
      expect(decode.frequency).to be_within(3).of(wsjtx_frequencies.fetch(decode.message.text))
    end
  end

  it 'returns the SNR of each decode in dB as a float' do
    expect(decodes.map(&:snr)).to all(be_a(Float))
  end

  it 'leaves the slot of each decode unknown' do
    expect(decodes.map(&:slot)).to all(be_nil)
  end

  it 'returns decodes whose messages are Jugo::Message values' do
    expect(decodes.map(&:message)).to all(be_a(Jugo::Message))
  end

  describe 'in FT4 mode' do
    subject(:decodes) { described_class.new(mode: :ft4).decode(recording) }

    let(:recording) { File.expand_path('../fixtures/ft4/reply_800hz_snr-14.wav', __dir__) }

    it 'decodes the message that WSJT-X decoded from the FT4 recording' do
      expect(decodes.map { |decode| decode.message.text }).to eq(['G4ABC 2E0IHM -12'])
    end

    it 'places the message within 3 Hz of the frequency WSJT-X reported' do
      expect(decodes.first.frequency).to be_within(3).of(800)
    end

    it 'estimates an SNR as a float' do
      expect(decodes.first.snr).to be_a(Float)
    end

    it 'leaves the slot of the decode unknown' do
      expect(decodes.map(&:slot)).to all(be_nil)
    end

    it 'raises DecodeError for a 15 second FT8 recording, which is longer than a slot' do
      ft8_recording = File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav')

      expect { described_class.new(mode: :ft4).decode(ft8_recording) }.to raise_error(Jugo::Decoder::DecodeError)
    end

    it 'rejects a mode that is neither ft8 nor ft4' do
      expect { described_class.new(mode: :ft2) }.to raise_error(ArgumentError, /ft8, ft4/)
    end
  end

  describe 'a recording without signals' do
    let(:silence) do
      rate = 12_000
      samples = "\0\0" * (rate * 15)
      header = ['RIFF', 36 + samples.bytesize, 'WAVE', 'fmt ', 16, 1, 1, rate, rate * 2, 2, 16, 'data', samples.bytesize]
               .pack('A4VA4A4VvvVVvvA4V')
      Tempfile.new(['silence', '.wav'], binmode: true).tap do |file|
        file.write(header + samples)
        file.flush
      end
    end

    it 'returns no decodes' do
      expect(described_class.new.decode(silence.path)).to eq([])
    end
  end

  describe 'a recording that does not exist' do
    it 'raises DecodeError' do
      expect { described_class.new.decode('/nonexistent.wav') }
        .to raise_error(Jugo::Decoder::DecodeError)
    end
  end

  describe 'a decode in a fresh process' do
    it 'writes nothing to standard output or standard error' do
      library_path = File.expand_path('../../lib', __dir__)
      script = 'Jugo::Decoder.new.decode(ARGV.fetch(0))'

      stdout, stderr, status = Open3.capture3(RbConfig.ruby, '-I', library_path, '-rjugo', '-e', script, recording)

      expect([stdout, stderr, status.success?]).to eq(['', '', true])
    end
  end
end
