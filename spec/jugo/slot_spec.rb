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

  describe 'parity' do
    {
      0 => [true, false],
      15 => [false, true],
      30 => [true, false],
      45 => [false, true]
    }.each do |second, (even, odd)|
      it "is #{even ? 'even' : 'odd'} for the slot beginning at 11:01:#{format('%02d', second)}" do
        slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, second))

        expect([slot.even?, slot.odd?]).to eq([even, odd])
      end
    end

    it 'is even for the slot beginning at the start of a minute after an odd slot' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 2, 0))

      expect(slot).to be_even
    end

    it 'is named by parity' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 15))

      expect(slot.parity).to eq(:odd)
    end
  end

  describe '#next' do
    it 'is the following slot, with the opposite parity' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 30))

      expect([slot.next.start, slot.next.parity]).to eq([Time.utc(2019, 11, 11, 11, 1, 45), :odd])
    end

    it 'rolls over into the next minute' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 45))

      expect([slot.next.start, slot.next.parity]).to eq([Time.utc(2019, 11, 11, 11, 2, 0), :even])
    end
  end

  describe '.following with a parity' do
    {
      [22, :even] => [1, 30],
      [22, :odd] => [1, 45],
      [30, :even] => [2, 0],
      [50, :odd] => [2, 15]
    }.each do |(second, parity), (minute, start_second)|
      it "starts at 11:0#{minute}:#{format('%02d', start_second)} for a #{parity} slot after 11:01:#{second}" do
        slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, second), parity: parity)

        expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, minute, start_second))
      end
    end

    it 'rejects a parity that is neither even nor odd' do
      expect { described_class.following(Time.utc(2019, 11, 11, 11, 1, 22), parity: :evn) }
        .to raise_error(ArgumentError)
    end
  end
end
