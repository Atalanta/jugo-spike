RSpec.describe Jugo::Qso do
  subject(:qso) { described_class.new(their_call: 'G4ABC', our_call: '2E0IHM', our_grid: 'IO90') }

  it 'calls the station with our grid' do
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
  end

  it 'listens for a reply after the call is sent' do
    qso.sent

    expect(qso).to be_listening
    expect(qso).not_to be_transmitting
  end

  it 'calls again when their slot has nothing from them' do
    qso.sent
    qso.heard([])

    expect(qso).to be_transmitting
    expect(qso.message).to eq('G4ABC 2E0IHM IO90')
  end
end
