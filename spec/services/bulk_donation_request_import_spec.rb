require 'rails_helper'
require 'csv'

describe BulkDonationRequestImport do
  let(:file) { Tempfile.new(['import', '.csv']) }

  before do
    CSV.open(file.path, 'w') do |csv|
      csv << ["Name", "Primary Contact", "Email", "Phone", "Website", "Relationship to TECA", "Donor Notes", "Type", "Donation Notes", "Volunteer"]
      csv << ["Acrosports", nil, "info@acrosports.org", nil, nil, nil, nil, "Business/Non-profit", "Acro fun night $50 value", nil]
      csv << ["Abada Capoeira", "Tamara McDonald - office manager", "info@abada.org", nil, nil, nil, nil, "staff", "Two sets of 4 classes", "beep@boop.bop"]
      csv << ["Zed (Zombie)", nil, "zed@example.com", nil, nil, nil, nil, "staff", "Two sets of 4 classes", "beep@boop.bop"]
    end
    file.rewind
    Donor.create(name: "Abada Capoeira", primary_contact: 'Tamara McDonald')
    Volunteer.create!(email: "beep@boop.bop", password: "asdfasdfasdf", password_confirmation: "asdfasdfasdf", name: "Cool Dude")
  end

  after do
    file.close
    file.unlink
  end

  it "makes a new donation request and updates donor contact info" do
    expect { BulkDonationRequestImport.new(file, Event.create(name: "Cool Auction", year: 2026).id, "2025 Donation: ").import }.to change(DonationRequest, :count).by(3)
    acrosports = Donor.where(name: "Acrosports").first
    expect(acrosports.email_address).to eq('info@acrosports.org')
    expect(acrosports.donor_type).to eq('business_nonprofit')
    expect(acrosports.donation_requests.last.notes).to eq("2025 Donation: Acro fun night $50 value")
    abada = Donor.where(name: "Abada Capoeira").first
    expect(abada.primary_contact).to eq('Tamara McDonald - office manager')
  end

  it "skips blank rows" do
    File.write(file.path, "\n,,\n", mode: "a")
    file.rewind
    expect { described_class.new(file, Event.create(name: "Cool Auction", year: 2026).id, "").import }.to change(DonationRequest, :count).by(3)
  end

  it "imports nothing and names the row when one is invalid" do
    File.write(file.path, "Bad Badger,,,,N/A\n", mode: "a")
    file.rewind
    expect { described_class.new(file, Event.create(name: "Cool Auction", year: 2026).id, "").import }
      .to raise_error(/Row 5 \(Bad Badger\).*Nothing was imported/)
    expect(Donor.pluck(:name)).to eq(["Abada Capoeira"])
    expect(DonationRequest.count).to eq(0)
  end

  context "if a volunteer email is listed" do
    it "assigns that volunteer" do
      BulkDonationRequestImport.new(file, Event.create(name: "Cool Auction", year: 2026).id, "2025 Donation: ").import
      zombie = Donor.where(name: "Zed (Zombie)").first
      expect(zombie.donor_type).to eq("staff")
      expect(zombie.donation_requests.last.volunteer.email).to eq("beep@boop.bop")
    end
  end
end
