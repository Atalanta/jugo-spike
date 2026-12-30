require 'support/fake_clock'

RSpec.describe Jugo::Schedule do
  subject(:schedule) do
    described_class.new(
      qso: qso,
      receiver: receiver,
      transmitter: transmitter,
      clock: clock,
      frequency: 1500,
      their_slot: their_slot
    )
  end

  let(:qso) { Jugo::Qso.new(their_call: 'G4ABC', our_call: '2E0IHM', our_grid: 'IO90') }
  let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22)) }
  let(:their_slot) { Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 0)) }
  let(:receiver) { ScriptedReceiver.new(clock: clock, receptions: receptions) }
  let(:transmitter) { ScriptedTransmitter.new(clock: clock) }
  let(:receptions) do
    [
      [copy('2E0IHM G4ABC -19', -8.2)],
      [copy('2E0IHM G4ABC RR73', -6.0)]
    ]
  end

  def copy(text, snr)
    Struct.new(:message, :snr).new(Struct.new(:text).new(text), snr)
  end

  it 'completes one CQ contact and does not call CQ again' do
    cq_clock = FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22))
    sending = ScriptedTransmitter.new(clock: cq_clock)
    described_class.new(
      qso: Jugo::Qso.calling(our_call: '2E0IHM', our_grid: 'IO90'),
      receiver: ScriptedReceiver.new(clock: cq_clock, receptions: [
        [copy('2E0IHM G4ABC IO91', -8.2)],
        [copy('2E0IHM G4ABC R-05', -7.0)],
        [copy('2E0IHM G4ABC RR73', -6.0)]
      ]),
      transmitter: sending,
      clock: cq_clock,
      frequency: 1500,
      parity: :even,
      duration: 15
    ).run

    expect(sending.sent.map { |sent| sent[:text] }).to eq([
      'CQ 2E0IHM IO90',
      'G4ABC 2E0IHM -08',
      'G4ABC 2E0IHM RR73',
      'G4ABC 2E0IHM 73'
    ])
    expect(sending.sent.count { |sent| sent[:text].start_with?('CQ ') }).to eq(1)
    expect(sending.sent.map { |sent| sent[:slot].parity }.uniq).to eq([:even])
  end

  it 'transmits CQ on the selected even parity' do
    cq_clock = FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22))
    sending = ScriptedTransmitter.new(clock: cq_clock)
    described_class.new(
      qso: Jugo::Qso.calling(our_call: '2E0IHM', our_grid: 'IO90'),
      receiver: ScriptedReceiver.new(clock: cq_clock, receptions: []),
      transmitter: sending,
      clock: cq_clock,
      frequency: 1500,
      parity: :even,
      duration: 15
    ).run

    expect(sending.sent.first).to include(text: 'CQ 2E0IHM IO90')
    expect(sending.sent.first[:slot].start).to eq(Time.utc(2019, 11, 11, 11, 1, 30))
    expect(sending.sent.first[:slot].parity).to eq(:even)
  end

  it 'repeats CQ four times when nobody answers, then stops' do
    cq_clock = FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22))
    sending = ScriptedTransmitter.new(clock: cq_clock)
    hearing = ScriptedReceiver.new(clock: cq_clock, receptions: [])
    result = described_class.new(
      qso: Jugo::Qso.calling(our_call: '2E0IHM', our_grid: 'IO90'),
      receiver: hearing,
      transmitter: sending,
      clock: cq_clock,
      frequency: 1500,
      parity: :odd,
      duration: 15
    ).run

    expect(sending.sent.map { |sent| sent[:text] }).to eq(['CQ 2E0IHM IO90'] * 4)
    expect(sending.sent.map { |sent| sent[:slot].parity }.uniq).to eq([:odd])
    expect(hearing.slots.map(&:parity).uniq).to eq([:even])
    expect(result).to be_abandoned
    expect(result).not_to be_completed
  end

  it 'reports each slot, including a reply in which the station was not heard' do
    reported = []
    quiet_clock = FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22))
    quiet = ScriptedReceiver.new(clock: quiet_clock, receptions: [])
    described_class.new(
      qso: Jugo::Qso.new(their_call: 'G4ABC', our_call: '2E0IHM', our_grid: 'IO90'),
      receiver: quiet,
      transmitter: ScriptedTransmitter.new(clock: quiet_clock),
      clock: quiet_clock,
      frequency: 1500,
      their_slot: their_slot
    ).run { |step| reported << step }

    expect(reported.first.action).to eq(:transmit)
    expect(reported.first.text).to eq('G4ABC 2E0IHM IO90')
    expect(reported.first.slot.parity).to eq(:odd)

    silence = reported.find { |step| step.action == :receive }
    expect(silence.slot).to eq(quiet.slots.first)
    expect(silence.texts).to eq([])
  end

  it 'follows a 7.5 second CQ onto 7.5 second slots' do
    ft4_clock = FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22))
    raising = RaisingTransmitter.new(clock: ft4_clock)
    ft4 = described_class.new(
      qso: qso,
      receiver: receiver,
      transmitter: raising,
      clock: ft4_clock,
      frequency: 1500,
      their_slot: Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 0), duration: 7.5)
    )

    ft4.run

    expect(raising.slots.map(&:duration).uniq).to eq([7.5])
    expect(raising.slots.first.start).to eq(Time.utc(2019, 11, 11, 11, 1, 22, 500_000))
  end

  it 'stops the contact when the operator interrupts' do
    interrupting = InterruptingTransmitter.new
    running = described_class.new(
      qso: qso,
      receiver: receiver,
      transmitter: interrupting,
      clock: clock,
      frequency: 1500,
      their_slot: their_slot
    )

    result = running.run

    expect(result).to be_terminated
    expect(result).not_to be_completed
    expect(result).not_to be_abandoned
    expect(interrupting.calls).to eq(1)
    expect(receiver.slots).to be_empty
  end

  it 'keeps transmitting on our parity when a slot is missed' do
    raising = RaisingTransmitter.new(clock: clock)
    missed = described_class.new(
      qso: qso,
      receiver: receiver,
      transmitter: raising,
      clock: clock,
      frequency: 1500,
      their_slot: their_slot
    )

    reported = []
    result = missed.run { |step| reported << step }

    expect(result).to be_abandoned
    expect(result).not_to be_completed
    expect(raising.slots.map(&:parity)).to eq([:odd, :odd, :odd, :odd])
    expect(receiver.slots).to be_empty
    expect(reported.map(&:action)).to eq([:missed, :missed, :missed, :missed])
  end

  it 'abandons missed receptions without listening on our parity' do
    raising = RaisingReceiver.new(clock: clock)
    missed = described_class.new(
      qso: qso,
      receiver: raising,
      transmitter: transmitter,
      clock: clock,
      frequency: 1500,
      their_slot: their_slot
    )

    result = missed.run

    expect(result).to be_abandoned
    expect(result).not_to be_completed
    expect(raising.slots.map(&:parity)).to eq([:even, :even, :even, :even])
    expect(transmitter.sent.map { |sent| sent[:slot].parity }).to eq([:odd])
  end

  it 'completes the contact on the parity opposite the CQ' do
    result = schedule.run

    expect(result).to be_completed
    expect(transmitter.sent.map { |sent| sent[:text] }).to eq([
      'G4ABC 2E0IHM IO90',
      'G4ABC 2E0IHM R-08',
      'G4ABC 2E0IHM 73'
    ])
    expect(transmitter.sent.map { |sent| sent[:frequency] }).to eq([1500, 1500, 1500])
    expect(transmitter.sent.map { |sent| sent[:slot].start }).to eq([
      Time.utc(2019, 11, 11, 11, 1, 45),
      Time.utc(2019, 11, 11, 11, 2, 15),
      Time.utc(2019, 11, 11, 11, 2, 45)
    ])
    expect(receiver.slots.map(&:start)).to eq([
      Time.utc(2019, 11, 11, 11, 2, 0),
      Time.utc(2019, 11, 11, 11, 2, 30)
    ])
  end
end

class InterruptingTransmitter
  attr_reader :calls

  def initialize
    @calls = 0
  end

  def transmit(...)
    @calls += 1
    raise Interrupt
  end
end

class RaisingTransmitter
  attr_reader :slots

  def initialize(clock:)
    @clock = clock
    @slots = []
  end

  def transmit(_text, frequency:, slot:)
    @slots << slot
    @clock.advance(slot.start - @clock.now)
    raise Jugo::Transmitter::MissedSlot
  end
end

class RaisingReceiver
  attr_reader :slots

  def initialize(clock:)
    @clock = clock
    @slots = []
  end

  def listen(slot)
    @slots << slot
    @clock.advance(slot.start - @clock.now)
    raise Jugo::Receiver::MissedSlot
  end
end

class ScriptedReceiver
  attr_reader :slots

  def initialize(clock:, receptions:)
    @clock = clock
    @receptions = receptions.dup
    @slots = []
  end

  def listen(slot)
    @slots << slot
    @clock.advance(slot.start - @clock.now)
    Jugo::Reception.new(slot: slot, decodes: @receptions.shift || [])
  end
end

class ScriptedTransmitter
  attr_reader :sent

  def initialize(clock:)
    @clock = clock
    @sent = []
  end

  def transmit(text, frequency:, slot:)
    @sent << { text: text, frequency: frequency, slot: slot }
    @clock.advance(slot.start - @clock.now)
    slot
  end
end
