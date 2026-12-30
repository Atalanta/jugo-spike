RSpec.describe Jugo::CaptureCards do
  it 'chooses the USB Audio CODEC when the machine has another card' do
    listing = <<~LISTING
      **** List of CAPTURE Hardware Devices ****
      card 0: PCH [HDA Intel PCH], device 0: ALC255 Analog [ALC255 Analog]
        Subdevices: 1/1
        Subdevice #0: subdevice #0
      card 1: CODEC [USB Audio CODEC], device 0: USB Audio [USB Audio]
        Subdevices: 1/1
        Subdevice #0: subdevice #0
    LISTING

    expect(described_class.device(listing)).to eq('plughw:1,0')
  end

  it 'chooses the only capture card' do
    listing = <<~LISTING
      card 2: Device [USB PnP Sound Device], device 1: USB Audio [USB Audio]
    LISTING

    expect(described_class.device(listing)).to eq('plughw:2,1')
  end

  it 'stops when the listing has no capture card' do
    expect { described_class.device("**** List of CAPTURE Hardware Devices ****\n") }
      .to raise_error(ArgumentError, 'no capture card')
  end

  it 'stops when several cards include no USB Audio CODEC' do
    listing = <<~LISTING
      card 0: PCH [HDA Intel PCH], device 0: ALC255 Analog [ALC255 Analog]
      card 2: Device [USB PnP Sound Device], device 0: USB Audio [USB Audio]
    LISTING

    expect { described_class.device(listing) }
      .to raise_error(ArgumentError, 'several capture cards, and none is a USB Audio CODEC: HDA Intel PCH, USB PnP Sound Device')
  end

  it 'stops when more than one USB Audio CODEC is listed' do
    listing = <<~LISTING
      card 1: CODEC [USB Audio CODEC], device 0: USB Audio [USB Audio]
      card 2: CODEC_1 [USB Audio CODEC], device 0: USB Audio [USB Audio]
    LISTING

    expect { described_class.device(listing) }
      .to raise_error(ArgumentError, 'several USB Audio CODEC cards: plughw:1,0, plughw:2,0')
  end
end
