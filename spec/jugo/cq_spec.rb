RSpec.describe Jugo::Cq do
  it 'reads the station from a CQ with a locator' do
    expect(described_class.station('CQ G4ABC IO91')).to eq('G4ABC')
  end

  it 'reads the station from a CQ with no locator' do
    expect(described_class.station('CQ 9A60CBM')).to eq('9A60CBM')
  end

  it 'reads the station from a directed CQ' do
    expect(described_class.station('CQ DX G4ABC IO91')).to eq('G4ABC')
  end

  it 'returns nothing for a message that is not a CQ' do
    expect(described_class.station('G4ABC 2E0IHM -11')).to be_nil
  end
end
