RSpec.describe Jugo::Clock do
  subject(:clock) { described_class.new }

  describe '#now' do
    it 'returns the current time' do
      expect(clock.now).to be_within(1).of(Time.now)
    end
  end

  describe '#sleep_until' do
    it 'returns when the time is reached' do
      target = Time.now + 0.2

      clock.sleep_until(target)

      expect(Time.now).to be_within(0.1).of(target)
    end

    it 'returns at once for a time that has passed' do
      started = Time.now

      clock.sleep_until(started - 60)

      expect(Time.now - started).to be < 0.1
    end
  end
end
