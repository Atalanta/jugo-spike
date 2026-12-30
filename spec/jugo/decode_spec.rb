RSpec.describe Jugo::Decode do
  let(:message) { Jugo::Message.from_payload(['00000020e7009d0f8488'].pack('H*')) }
  let(:slot) { Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 30)) }

  it 'keeps the SNR it is given' do
    decode = described_class.new(message: message, frequency: 1500.0, time_offset: 0.5, snr: -10.0)

    expect(decode.snr).to eq(-10.0)
  end

  it 'has no slot unless it is given one' do
    decode = described_class.new(message: message, frequency: 1500.0, time_offset: 0.5, snr: -10.0)

    expect(decode.slot).to be_nil
  end

  it 'keeps the slot it is given' do
    decode = described_class.new(message: message, frequency: 1500.0, time_offset: 0.5, snr: -10.0, slot: slot)

    expect(decode.slot).to eq(slot)
  end

  it 'can be given a slot without changing the original' do
    decode = described_class.new(message: message, frequency: 1500.0, time_offset: 0.5, snr: -10.0)

    expect([decode.with(slot: slot).slot, decode.slot]).to eq([slot, nil])
  end
end
