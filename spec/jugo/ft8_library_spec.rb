RSpec.describe Jugo::Ft8Library do
  subject(:library) { described_class.new(ENV.fetch('JUGO_FT8_LIB')) }

  let(:text) { 'CQ 2E0IHM IO90' }
  let(:payload) { ['00000020e7009d0f8488'].pack('H*') }

  describe '#pack' do
    it 'returns the 10 byte payload for the text' do
      expect(library.pack(text)).to eq(payload)
    end

    it 'raises PackError for text too long for an FT8 message' do
      expect { library.pack('THIS TEXT IS FAR TOO LONG FOR FT8') }
        .to raise_error(Jugo::Ft8Library::PackError)
    end
  end

  describe '#unpack' do
    it 'returns the text for the payload' do
      expect(library.unpack(payload)).to eq(text)
    end
  end

  describe '#decode_wav' do
    let(:recording) { File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav') }
    let(:decodes) { library.decode_wav(recording) }
    let(:cq_r7iw) { decodes.find { |payload, _, _| library.unpack(payload) == 'CQ R7IW LN35' } }

    it 'returns the 10 byte payload of each decode' do
      expect(decodes.map(&:first)).to all(satisfy { |payload| payload.bytesize == 10 })
    end

    it 'returns the frequency in Hz of each decode' do
      expect(cq_r7iw[1]).to be_within(3).of(1291)
    end

    it 'returns the time offset in seconds of each decode as a float' do
      expect(cq_r7iw[2]).to be_a(Float)
    end

    it 'raises DecodeError for a recording that does not exist' do
      expect { library.decode_wav('/nonexistent.wav') }
        .to raise_error(Jugo::Ft8Library::DecodeError)
    end
  end
end
