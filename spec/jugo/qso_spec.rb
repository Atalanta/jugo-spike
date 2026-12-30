Copy = Struct.new(:text, :snr)

RSpec.describe Jugo::Qso do
  subject(:qso) { described_class.new(their_call: 'G4ABC', our_call: '2E0IHM', our_grid: 'IO90') }

  it 'calls the station with our grid' do
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
  end

  it 'calls CQ with our grid' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')

    expect(calling.message).to eq('CQ 2E0IHM IO90')
  end

  it 'answers the first station that calls, with the SNR of that copy' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([
      Copy.new('M0XXX G4ZZZ IO91', -4.0),
      Copy.new('2E0IHM G4ABC IO91', -8.2)
    ])

    expect(calling.message).to eq('G4ABC 2E0IHM -08')
    expect(calling).to be_transmitting
  end

  it 'completes a CQ contact when they send 73, without sending 73' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC IO91', -8.2)])
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC R-05', -7.0)])
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC 73', -6.0)])

    expect(calling).to be_completed
    expect(calling).not_to be_transmitting
    expect(calling.message).not_to eq('G4ABC 2E0IHM 73')
  end

  it 'completes a CQ contact after RR73 when they send nothing' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC IO91', -8.2)])
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC R-05', -7.0)])
    calling.sent
    calling.heard([])

    expect(calling).to be_completed
    expect(calling).not_to be_transmitting
  end

  it 'sends RR73 when they roger our report' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC IO91', -8.2)])
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC R-05', -7.0)])

    expect(calling.message).to eq('G4ABC 2E0IHM RR73')
  end

  it 'answers a station that sends no locator' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([Copy.new('2E0IHM SP6SOZ', -9.4)])

    expect(calling.message).to eq('SP6SOZ 2E0IHM -09')
  end

  it 'stays with the first station when another station calls' do
    calling = described_class.calling(our_call: '2E0IHM', our_grid: 'IO90')
    calling.sent
    calling.heard([Copy.new('2E0IHM G4ABC IO91', -8.2)])
    calling.sent
    calling.heard([Copy.new('2E0IHM M0XXX IO92', -3.0)])

    expect(calling.message).to eq('G4ABC 2E0IHM -08')
  end

  it 'names calling until their report, then reporting' do
    expect(qso.phase).to eq(:calling)
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])

    expect(qso.phase).to eq(:reporting)
  end

  it 'names an abandoned attempt' do
    qso.sent
    qso.heard([Copy.new('M0XXX G4ABC -11', -8.0)])

    expect(qso.phase).to eq(:abandoned)
  end

  it 'names signing after their acknowledgement, then completed after 73' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC RR73', -6.0)])

    expect(qso.phase).to eq(:signing)

    qso.sent

    expect(qso.phase).to eq(:completed)
  end

  it 'listens for a reply after the call is sent' do
    qso.sent

    expect(qso).to be_listening
    expect(qso).not_to be_transmitting
  end

  it 'keeps calling when they repeat CQ' do
    qso.sent
    qso.heard([Copy.new('CQ G4ABC IO91', -10.0)])

    expect(qso).to be_transmitting
    expect(qso).not_to be_terminated
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
  end

  it 'abandons when the station is working someone else' do
    qso.sent
    qso.heard([Copy.new('M0XXX G4ABC -11', -8.0)])

    expect(qso).to be_abandoned
    expect(qso).not_to be_completed
    expect(qso).not_to be_transmitting
  end

  it 'keeps the same call across a missed boundary' do
    qso.missed

    expect(qso).to be_transmitting
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
    expect(qso).not_to be_abandoned
  end

  it 'does not abandon when a transmission breaks the run of misses' do
    3.times { qso.missed }
    qso.sent
    qso.missed

    expect(qso).not_to be_abandoned
    expect(qso).to be_listening
  end

  it 'abandons after eight missed boundaries even when they are not consecutive' do
    2.times do
      3.times { qso.missed }
      qso.sent
      qso.heard([])
    end
    qso.missed

    expect(qso).not_to be_abandoned

    qso.missed

    expect(qso).to be_abandoned
    expect(qso).not_to be_completed
  end

  it 'abandons after four missed boundaries in a row' do
    4.times { qso.missed }

    expect(qso).to be_abandoned
    expect(qso).not_to be_transmitting
    expect(qso).not_to be_completed
  end

  it 'abandons after four calls with no report' do
    4.times do
      qso.sent
      qso.heard([])
    end

    expect(qso).to be_abandoned
    expect(qso).not_to be_completed
    expect(qso).not_to be_transmitting
  end

  it 'allows four rogers after a report, then abandons' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])
    4.times do
      qso.sent
      qso.heard([])
    end

    expect(qso).to be_abandoned
    expect(qso).not_to be_completed
  end

  it 'still takes a report heard after the fourth call' do
    3.times { qso.sent; qso.heard([]) }
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])

    expect(qso).not_to be_abandoned
    expect(qso.message).to eq('G4ABC 2E0IHM R-08')
  end

  it 'calls again when their slot has nothing from them' do
    qso.sent
    qso.heard([])

    expect(qso).to be_transmitting
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
  end

  it 'rogers their report with the signal to noise ratio of the copy' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])

    expect(qso).to be_transmitting
    expect(qso.message).to eq('G4ABC 2E0IHM R-08')
  end

  %w[RR73 73].each do |payload|
    it "finishes without completing when they send #{payload} before we have sent a report" do
      qso.sent
      qso.heard([Copy.new("2E0IHM G4ABC #{payload}", -6.0)])

      expect(qso).not_to be_completed
      expect(qso).to be_terminated
      expect(qso).not_to be_transmitting
    end
  end

  it 'abandons an established exchange when they call CQ again' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])
    qso.sent
    qso.heard([Copy.new('CQ G4ABC IO91', -10.0)])

    expect(qso).to be_abandoned
    expect(qso).not_to be_completed
    expect(qso).not_to be_transmitting
  end

  it 'stops when the operator aborts, without completing the contact' do
    qso.halt

    expect(qso).to be_terminated
    expect(qso).not_to be_completed
    expect(qso).not_to be_abandoned
    expect(qso).not_to be_transmitting
  end

  it 'sends 73 when they acknowledge the report with RRR' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC RRR', -6.0)])

    expect(qso.message).to eq('G4ABC 2E0IHM 73')
  end

  it 'sends 73 once when they acknowledge the report, and the contact is complete' do
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC -19', -8.2)])
    qso.sent
    qso.heard([Copy.new('2E0IHM G4ABC RR73', -6.0)])

    expect(qso.message).to eq('G4ABC 2E0IHM 73')

    qso.sent

    expect(qso).to be_completed
    expect(qso).not_to be_transmitting
  end
end
