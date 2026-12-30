require 'stringio'
require 'support/fake_clock'

RSpec.describe 'answering from the operator' do
  let(:operator) do
    Object.new.tap do |object|
      object.instance_eval(File.read(File.expand_path('../../operating.rb', __dir__)), 'operating.rb')
    end
  end
  let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22)) }
  let(:their_slot) { Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 0)) }
  let(:receiver) { OperatorReceiver.new(clock: clock, receptions: receptions) }
  let(:transmitter) { OperatorTransmitter.new(clock: clock) }
  let(:receptions) do
    [
      [operator_copy('2E0IHM 9A60CBM -12', -8.2)],
      [operator_copy('2E0IHM 9A60CBM RR73', -6.0)]
    ]
  end

  def operator_copy(text, snr)
    Struct.new(:message, :snr).new(Struct.new(:text).new(text), snr)
  end

  before do
    operator.instance_variable_set(:@clock, clock)
    operator.instance_variable_set(:@rx, receiver)
    operator.instance_variable_set(:@tx, transmitter)
    operator.instance_variable_set(:@cqs, [
      Struct.new(:message, :slot).new(Struct.new(:text).new('CQ 9A60CBM'), their_slot)
    ])
  end

  it 'runs one CQ contact on the selected parity and returns' do
    operator.instance_variable_set(:@parity, :even)
    operator.instance_variable_set(:@rx, OperatorReceiver.new(clock: clock, receptions: [
      [operator_copy('2E0IHM G4ABC IO91', -8.2)],
      [operator_copy('2E0IHM G4ABC R-05', -7.0)],
      [operator_copy('2E0IHM G4ABC RR73', -6.0)]
    ]))

    operator.seek

    expect(transmitter.sent.map { |sent| sent[:text] }).to eq([
      'CQ 2E0IHM IO90',
      'G4ABC 2E0IHM -08',
      'G4ABC 2E0IHM RR73',
      'G4ABC 2E0IHM 73'
    ])
    expect(transmitter.sent.map { |sent| sent[:slot].parity }.uniq).to eq([:even])
  end

  it 'still sends a CQ by hand' do
    operator.instance_variable_set(:@parity, :even)

    operator.cq

    expect(transmitter.sent.first).to include(text: 'CQ 2E0IHM IO90', parity: :even)
  end

  it 'rejects a message that is not a CQ' do
    operator.instance_variable_set(:@cqs, [
      Struct.new(:message, :slot).new(Struct.new(:text).new('G4ABC 2E0IHM -11'), their_slot)
    ])

    expect { operator.answer(1) }.to raise_error('Select a CQ')
  end

  it 'prints the reply on its own line and keeps other stations out of that transcript' do
    operator.instance_variable_set(:@rx, OperatorReceiver.new(clock: clock, receptions: [
      [operator_copy('M0XXX G4ZZZ -05', -4.0), operator_copy('2E0IHM 9A60CBM -12', -8.2)],
      [operator_copy('2E0IHM 9A60CBM RR73', -6.0)]
    ]))
    output = StringIO.new
    original = $stdout
    $stdout = output
    operator.answer(1)
    text = output.string

    expect(text).to include('RX even 11:02:00.000 *2E0IHM* 9A60CBM -12')
    expect(text).not_to include('M0XXX G4ZZZ')
    expect(text).to include('reporting')
    expect(text).to include('Completed with 9A60CBM')
    expect(operator.instance_variable_get(:@trace).flat_map { |step| step.texts || [] }).to include('M0XXX G4ZZZ -05')
  ensure
    $stdout = original
  end

  it 'runs the contact for a CQ with no locator' do
    operator.answer(1)

    expect(transmitter.sent.map { |sent| sent[:text] }).to eq([
      '9A60CBM 2E0IHM IO90',
      '9A60CBM 2E0IHM R-08',
      '9A60CBM 2E0IHM 73'
    ])
    expect(transmitter.sent.map { |sent| sent[:slot].parity }).to eq([:odd, :odd, :odd])
    expect(operator.instance_variable_get(:@station)).to eq('9A60CBM')
    expect(operator.instance_variable_get(:@parity)).to eq(:odd)
  end
end

class OperatorReceiver
  def initialize(clock:, receptions:)
    @clock = clock
    @receptions = receptions.dup
  end

  def listen(slot = nil)
    slot ||= Jugo::Slot.following(@clock.now)
    @clock.advance(slot.start - @clock.now) if slot
    Jugo::Reception.new(slot: slot, decodes: @receptions.shift || [])
  end
end

class OperatorTransmitter
  attr_reader :sent

  def initialize(clock:)
    @clock = clock
    @sent = []
  end

  def transmit(text, frequency:, slot: nil, parity: nil)
    slot ||= Jugo::Slot.following(@clock.now, parity: parity)
    @sent << { text: text, frequency: frequency, slot: slot, parity: parity }
    @clock.advance(slot.start - @clock.now)
    slot
  end
end
