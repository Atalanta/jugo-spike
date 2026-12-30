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
end
