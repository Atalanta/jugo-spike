RSpec.describe Jugo::Slot do
  describe '.following' do
    it 'starts at the next 15 second boundary' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 22))

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    end

    it 'starts at the following boundary when the time is on a boundary' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 30))

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 45))
    end

    it 'starts on the next minute after the last slot of a minute' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 50))

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 2, 0))
    end

    it 'ignores the fraction of a second' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 29, 900_000))

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    end
  end
end
