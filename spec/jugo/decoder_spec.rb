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

  it 'returns decodes whose messages are Jugo::Message values' do
    expect(decodes.map(&:message)).to all(be_a(Jugo::Message))
  end
end
