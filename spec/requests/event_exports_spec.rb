require "rails_helper"
require "csv"

RSpec.describe "Event exports", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:volunteer) { Volunteer.create!(email: "vol@example.com", password: "password123", name: "Vol") }
  let(:admin) { Volunteer.create!(email: "admin@example.com", password: "password123", name: "Admin", admin: true) }
  let(:event) { Event.create!(name: "DiscoTECA", year: 2026, current: true, date: Date.tomorrow) }

  before do
    donor = Donor.create!(name: '=HYPERLINK("http://evil.example","x")', phone_number: "+1 415 555 0100")
    DonationRequest.create!(donor: donor, event: event, request_status: :offered, notes: "@SUM(1)")
    donation = Donation.create!(donor: donor, event: event, volunteer: volunteer, short_description: "-1+1", quantity: 1)
    AuctionListing.create!(donation: donation, title: "=1+1", category: "other", short_description: "ok", starting_bid: 5, status: :ready_for_export)
  end

  it "blocks volunteers from every export and hides the buttons" do
    sign_in volunteer, scope: :volunteer

    [event_export_donation_requests_path(event), event_export_donations_path(event), event_export_auction_listings_path(event)].each do |path|
      get path
      expect(response).to redirect_to(root_path)
    end
    expect(AuctionListing.last).to be_ready_for_export

    get event_path(event)
    expect(response.body).not_to include("Export Requests")
    get event_donations_path(event)
    expect(response.body).not_to include("auction_listings/export")
  end

  it "neutralises spreadsheet formulas in every export" do
    sign_in admin, scope: :volunteer

    get event_export_donation_requests_path(event)
    row = CSV.parse(response.body, headers: true).first
    expect(row["Donor Name"]).to start_with("'=HYPERLINK")
    expect(row["Donor Phone"]).to eq("'+1 415 555 0100")
    expect(row["Notes"]).to eq("'@SUM(1)")

    get event_export_donations_path(event)
    expect(CSV.parse(response.body, headers: true).first["Short Description"]).to eq("'-1+1")

    get event_export_auction_listings_path(event)
    expect(CSV.parse(response.body, headers: true).first["title"]).to eq("'=1+1")
  end
end
