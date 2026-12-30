RSpec.describe Jugo::Message do
  let(:text) { 'CQ 2E0IHM IO90' }
  let(:payload) { ['00000020e7009d0f8488'].pack('H*') }

  describe '.encode' do
    it 'packs the text into the 77 bit FT8 payload' do
      expect(described_class.encode(text).payload).to eq(payload)
    end

    it 'raises EncodeError for text too long for an FT8 message' do
      expect { described_class.encode('THIS TEXT IS FAR TOO LONG FOR FT8') }
        .to raise_error(Jugo::Message::EncodeError)
    end
  end

  describe '.from_payload' do
    it 'unpacks the text from a payload packed by another implementation' do
      expect(described_class.from_payload(payload).text).to eq(text)
    end
  end

  describe '#text' do
    it 'returns the text that was encoded' do
      expect(described_class.encode(text).text).to eq(text)
    end
  end

  describe '#payload' do
    it 'is frozen' do
      expect(described_class.from_payload(payload.dup).payload).to be_frozen
    end

    it 'is unaffected by later changes to the string it was built from' do
      source = payload.dup
      message = described_class.from_payload(source)
      source.setbyte(0, 255)
      expect(message.payload).to eq(payload)
    end
  end

  describe 'equality' do
    let(:same) { described_class.from_payload(payload.dup) }
    let(:other) { described_class.from_payload(payload.reverse) }
    let(:message) { described_class.from_payload(payload) }

    it 'treats messages with the same payload as equal' do
      expect(message).to eq(same)
    end

    it 'treats messages with different payloads as unequal' do
      expect(message).not_to eq(other)
    end

    it 'groups messages with the same payload together' do
      groups = [message, same, other].group_by(&:itself)
      expect(groups.values.map(&:size)).to contain_exactly(2, 1)
    end
  end

  describe '#inspect' do
    it 'shows the text of the message and not its library' do
      expect(described_class.from_payload(payload).inspect).to eq('#<Jugo::Message "CQ 2E0IHM IO90">')
    end
  end
end
