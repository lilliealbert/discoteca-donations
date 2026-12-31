require "rails_helper"

RSpec.describe "Public offers", type: :request do
  include Devise::Test::IntegrationHelpers

  before { Event.create!(name: "DiscoTECA", year: 2026, current: true, date: Date.tomorrow) }

  def offer(website: nil, name: "Kind Koala")
    post public_offers_path, params: { donor: { name: name, website: website }, donation_request: { notes: "A basket" } }
  end

  it "accepts an offer, adding https:// when it's missing" do
    offer(website: "example.com/shop")
    expect(response).to redirect_to(thank_you_public_offers_path)
    expect(Donor.last.website).to eq("https://example.com/shop")
  end

  it "accepts a blank website" do
    offer(website: "")
    expect(response).to redirect_to(thank_you_public_offers_path)
    expect(Donor.last.website).to be_nil
  end

  ["javascript:alert(1)", "javascript:alert(1)//\nhttps://example.com", "data:text/html,x"].each do |bad|
    it "rejects #{bad.inspect}" do
      expect { offer(website: bad) }.not_to change(Donor, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "keeps donors with an odd older website editable" do
    donor = Donor.create!(name: "Old Owl")
    donor.update_columns(website: "N/A")
    expect(donor.reload.update(phone_number: "415", website: "N/A")).to be(true)
  end

  it "never links an unsafe website already in the database" do
    offer
    Donor.last.update_columns(website: "javascript:alert(1)")
    sign_in Volunteer.create!(email: "a@example.com", password: "password123", name: "A", admin: true), scope: :volunteer

    [donor_path(Donor.last), donation_request_path(DonationRequest.last)].each do |path|
      get path
      expect(response.body).to include("javascript:alert(1)")
      expect(response.body).not_to include('href="javascript:')
    end
  end

  it "limits repeated submissions" do
    20.times { |i| offer(name: "Donor #{i}") }
    expect { offer(name: "One too many") }.not_to change(Donor, :count)
    expect(response).to redirect_to(new_public_offer_path)
  end
end
