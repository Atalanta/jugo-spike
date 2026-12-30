RSpec.describe Jugo::Transcript do
  let(:slot) { Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 2, 0)) }
  let(:step) do
    Jugo::Schedule::Step.new(
      action: :receive,
      slot: slot,
      text: nil,
      texts: ['M0XXX G4ZZZ -05', '2E0IHM G4ABC -11']
    )
  end

  it 'prints the message that names us on its own line and marks our call' do
    lines = described_class.lines(step, our_call: '2E0IHM', their_call: 'G4ABC')

    expect(lines).to eq(['RX even 11:02:00.000 *2E0IHM* G4ABC -11'])
    expect(step.texts).to eq(['M0XXX G4ZZZ -05', '2E0IHM G4ABC -11'])
  end

  it 'names a missed slot' do
    missed = Jugo::Schedule::Step.new(action: :missed, slot: slot, text: nil, texts: nil)

    expect(described_class.lines(missed, our_call: '2E0IHM', their_call: 'G4ABC')).to eq(
      ['missed even 11:02:00.000']
    )
  end

  it 'prints our transmission' do
    sent = Jugo::Schedule::Step.new(
      action: :transmit,
      slot: Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 45)),
      text: 'G4ABC 2E0IHM IO90',
      texts: nil
    )

    expect(described_class.lines(sent, our_call: '2E0IHM', their_call: 'G4ABC')).to eq(
      ['TX odd 11:01:45.000 G4ABC *2E0IHM* IO90']
    )
  end

  it 'names a silent slot' do
    silent = Jugo::Schedule::Step.new(action: :receive, slot: slot, text: nil, texts: [])

    expect(described_class.lines(silent, our_call: '2E0IHM', their_call: 'G4ABC')).to eq(
      ['RX even 11:02:00.000 (silence)']
    )
  end

  it 'prints each relevant message on its own line' do
    busy = Jugo::Schedule::Step.new(
      action: :receive,
      slot: slot,
      text: nil,
      texts: ['CQ G4ABC IO91', '2E0IHM G4ABC -11', 'M0XXX G4ZZZ -05']
    )

    expect(described_class.lines(busy, our_call: '2E0IHM', their_call: 'G4ABC')).to eq([
      'RX even 11:02:00.000 CQ G4ABC IO91',
      'RX even 11:02:00.000 *2E0IHM* G4ABC -11'
    ])
  end
end
