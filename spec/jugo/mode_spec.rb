RSpec.describe Jugo::Mode do
  describe '.fetch' do
    it 'returns the FT8 mode with 15 second slots' do
      mode = described_class.fetch(:ft8)

      expect([mode.name, mode.slot_duration]).to eq([:ft8, 15])
    end

    it 'returns the FT4 mode with 7.5 second slots' do
      mode = described_class.fetch(:ft4)

      expect([mode.name, mode.slot_duration]).to eq([:ft4, 7.5])
    end

    it 'returns a mode it is given' do
      expect(described_class.fetch(described_class::FT4)).to equal(described_class::FT4)
    end

    it 'rejects a name that is neither ft8 nor ft4' do
      expect { described_class.fetch(:ft2) }.to raise_error(ArgumentError, /ft8, ft4/)
    end
  end
end
