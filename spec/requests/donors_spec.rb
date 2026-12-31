require "rails_helper"

RSpec.describe "Archiving donors", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:volunteer) { Volunteer.create!(email: "vol@example.com", password: "password123", name: "Vol") }
  let!(:event) { Event.create!(name: "DiscoTECA", year: 2026, current: true, date: Date.tomorrow) }
  let!(:open_shop) { Donor.create!(name: "Open Otter Books") }
  let!(:closed_shop) { Donor.create!(name: "Closed Cat Cafe", archived: true) }

  before { sign_in volunteer, scope: :volunteer }

  it "archives and un-archives from the edit form" do
    get edit_donor_path(open_shop)
    expect(response.body).to include('name="donor[archived]"')

    patch donor_path(open_shop), params: { donor: { archived: "1" } }
    expect(open_shop.reload).to be_archived
    get donor_path(open_shop)
    expect(response.body).to include("Archived")

    patch donor_path(open_shop), params: { donor: { archived: "0" } }
    expect(open_shop.reload).not_to be_archived
  end

  it "keeps the original archive date when an archived donor is edited" do
    closed_shop.update_columns(archived_at: Time.zone.local(2026, 6, 1))
    patch donor_path(closed_shop), params: { donor: { notes: "Closed in June", archived: "1" } }
    expect(closed_shop.reload).to have_attributes(notes: "Closed in June", archived_at: Time.zone.local(2026, 6, 1))
  end

  it "lists archived donors separately" do
    get donors_path
    expect(response.body).to include("Open Otter Books", "Show archived (1)")
    expect(response.body).not_to include("Closed Cat Cafe")

    get donors_path(archived: 1)
    expect(response.body).to include("Closed Cat Cafe")
    expect(response.body).not_to include("Open Otter Books")
  end

  it "makes each column sortable" do
    get donors_path
    expect(response.body.scan(/data-column-key="(\w+)"/).flatten).to eq(%w[name type relationship])
  end

  it "keeps archived donors out of new requests, and says why" do
    get new_donation_request_path
    expect(response.body).to include("Open Otter Books")
    expect(response.body).not_to include("Closed Cat Cafe")

    expect {
      post donation_requests_path, params: { donation_request: { donor_id: closed_shop.id, event_id: event.id } }
    }.not_to change(DonationRequest, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Closed Cat Cafe is archived")
  end

  it "still lets existing requests be updated after their donor is archived" do
    request = DonationRequest.create!(donor: open_shop, event: event)
    open_shop.update!(archived: true)
    patch donation_request_path(request), params: { donation_request: { request_status: "no", volunteer_id: volunteer.id } }
    expect(request.reload).to be_no
  end

  it "stops a bulk import that includes an archived donor" do
    file = Tempfile.new(["import", ".csv"])
    file.write("Name\nOpen Otter Books\nClosed Cat Cafe\n")
    file.rewind
    expect { BulkDonationRequestImport.new(file, event.id, "").import }.to raise_error(/Row 3 \(Closed Cat Cafe\).*is archived/)
    expect(DonationRequest.count).to eq(0)
  end
end
