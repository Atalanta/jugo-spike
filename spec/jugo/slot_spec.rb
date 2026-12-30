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

  describe 'a slot of another duration' do
    let(:ft4_duration) { 7.5 }

    it 'lasts 15 seconds unless another duration is given' do
      expect(described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 30)).duration).to eq(15)
    end

    it 'keeps the duration it is given' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 30), duration: ft4_duration)

      expect(slot.duration).to eq(7.5)
    end

    it 'starts at the next 7.5 second boundary' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 22), duration: ft4_duration)

      expect([slot.start, slot.duration]).to eq([Time.utc(2019, 11, 11, 11, 1, 22, 500_000), 7.5])
    end

    it 'starts at the following boundary when the time is on a 7.5 second boundary' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 22, 500_000), duration: ft4_duration)

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    end

    it 'starts a fraction of a second before a boundary at that boundary' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 29, 900_000), duration: ft4_duration)

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    end

    {
      [0, 0] => :even,
      [7, 500_000] => :odd,
      [15, 0] => :even,
      [22, 500_000] => :odd,
      [30, 0] => :even,
      [52, 500_000] => :odd
    }.each do |(second, microsecond), parity|
      it "is #{parity} for the 7.5 second slot beginning at 11:01:#{second}.#{microsecond / 100_000}" do
        slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, second, microsecond), duration: ft4_duration)

        expect(slot.parity).to eq(parity)
      end
    end

    it 'is followed by a slot of the same duration starting 7.5 seconds later' do
      slot = described_class.new(start: Time.utc(2019, 11, 11, 11, 1, 52, 500_000), duration: ft4_duration)

      expect([slot.next.start, slot.next.duration, slot.next.parity]).to eq([Time.utc(2019, 11, 11, 11, 2, 0), 7.5, :even])
    end

    it 'starts at the first slot of the requested parity' do
      slot = described_class.following(Time.utc(2019, 11, 11, 11, 1, 22), parity: :even, duration: ft4_duration)

      expect(slot.start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    end
  end
end
