require "rails_helper"

RSpec.describe "Events", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) { Volunteer.create!(email: "admin@example.com", password: "password123", name: "Admin", admin: true) }
  let(:volunteer) { Volunteer.create!(email: "vol@example.com", password: "password123", name: "Vera Volunteer") }
  let!(:last_year) { Event.create!(name: "DiscoTECA", year: 2026, date: Date.new(2026, 5, 8), current: true) }
  let!(:yes_donor) { Donor.create!(name: "Yes Yak", donor_type: :business_nonprofit) }
  let!(:no_donor) { Donor.create!(name: "No Newt", donor_type: :staff) }
  let!(:gone_donor) { Donor.create!(name: "Gone Goose") }

  before do
    2.times { DonationRequest.create!(donor: yes_donor, event: last_year, volunteer: volunteer, request_status: :asked_once, notes: "Loves the kids") }
    DonationRequest.where(donor: yes_donor).first.update!(request_status: :yes)
    Donation.last.update!(short_description: "Wine basket")
    DonationRequest.create!(donor: no_donor, event: last_year, volunteer: volunteer, request_status: :no)
    DonationRequest.create!(donor: gone_donor, event: last_year)
    gone_donor.update!(archived: true)
  end

  def start(name: "DiscoTECA", year: 2027, donors: [yes_donor, no_donor, gone_donor])
    post events_path, params: { event: { name: name, year: year, date: "" }, donor_ids: ["", *donors.map(&:id)] }
  end

  context "as an admin" do
    before { sign_in admin, scope: :volunteer }

    it "suggests next year and ticks every active donor, with their last result" do
      get new_event_path
      page = Nokogiri::HTML(response.body)
      expect(page.at("#event_name")["value"]).to eq("DiscoTECA")
      expect(page.at("#event_year")["value"]).to eq("2027")
      expect(page.css("tbody input[type=checkbox]").map { |box| box["checked"] }).to eq(%w[checked checked])
      expect(page.at("tbody").text).to include("2026: Said yes", "Wine basket", "2026: Said no")
      expect(page.text).not_to include("Gone Goose")
    end

    it "creates one unclaimed request per active donor and becomes current" do
      expect { start }.to change(DonationRequest, :count).by(2)

      event = Event.find_by!(year: 2027)
      expect(response).to redirect_to(event_path(event))
      expect(Event.current).to eq(event)
      expect(last_year.reload).not_to be_current
      expect(event.donation_requests.map(&:donor)).to contain_exactly(yes_donor, no_donor)
      expect(event.donation_requests).to all(have_attributes(request_status: "unasked", volunteer_id: nil, notes: nil))
      follow_redirect!
      expect(response.body).to include("DiscoTECA 2027 is now the current auction, with 2 donation requests.")
    end

    it "refuses a duplicate name and year, keeping the ticked donors" do
      expect { start(name: "discoteca ", year: 2026, donors: [no_donor]) }.not_to change(Event, :count)
      expect(response).to have_http_status(:unprocessable_content)
      page = Nokogiri::HTML(response.body)
      expect(page.text).to include("already exists")
      expect(page.css("tbody input[checked]").map { |box| box["value"] }).to eq([no_donor.id.to_s])
      expect(Event.current).to eq(last_year)
    end

    it "saves nothing if a request can't be created" do
      allow_any_instance_of(DonationRequest).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)
      allow_any_instance_of(DonationRequest).to receive(:valid?).and_return(false)
      expect { StartAuction.new(Event.new(name: "DiscoTECA", year: 2027), [yes_donor.id]).call }.to raise_error(ActiveRecord::RecordInvalid)
      expect(Event.pluck(:year)).to eq([2026])
      expect(Event.current).to eq(last_year)
    end

    it "can switch the current auction back" do
      start
      patch make_current_event_path(last_year)
      expect(Event.where(current: true)).to eq([last_year])
    end

    it "can add the date later, which the email templates then use" do
      start
      get templates_path
      expect(response.body).to include("will be held in 2027")

      patch event_path(Event.current), params: { event: { date: "2027-04-16" } }
      get templates_path
      expect(response.body).to include("will be held on April 16, 2027")
      expect(response.body).not_to include("April 17")

      staff_request = Event.current.donation_requests.find_by!(donor: no_donor)
      get donation_request_path(staff_request)
      expect(response.body).to include("coming up in April", "It will be on Friday, April 16 🪩")

      patch event_path(Event.current), params: { event: { venue: "the Verdi Club", start_time: "18:00", end_time: "22:00" } }
      get donation_request_path(staff_request)
      expect(response.body).to include("It will be on Friday, April 16 at the Verdi Club from 6-10pm 🪩")
      get event_path(Event.current)
      expect(response.body).to include("The Verdi Club, 6-10pm")
      get edit_event_path(Event.current)
      page = Nokogiri::HTML(response.body)
      expect(page.at("#event_start_time")["value"]).to eq("18:00")
      expect(page.at("#event_venue")["value"]).to eq("the Verdi Club")
    end

    it "accepts venue and times when starting an auction, but not an end time alone" do
      details = { name: "DiscoTECA", year: 2027, venue: "the gym", start_time: "", end_time: "14:30" }
      expect { post events_path, params: { event: details } }.not_to change(Event, :count)
      expect(response.body).to include("Start time is needed when there&#39;s an end time")

      post events_path, params: { event: details.merge(start_time: "11:00") }
      expect(Event.current).to have_attributes(year: 2027, venue: "the gym", hours: "11am-2:30pm")

      Event.current.update!(end_time: nil)
      get event_path(Event.current)
      expect(response.body).to include("The gym, 11am")
    end
  end

  context "as a volunteer" do
    before { sign_in volunteer, scope: :volunteer }

    it "can't start, edit or switch auctions" do
      get new_event_path
      expect(response).to redirect_to(root_path)
      expect { start }.not_to change(Event, :count)
      patch event_path(last_year), params: { event: { name: "Hacked" } }
      expect(last_year.reload.name).to eq("DiscoTECA")
      other = Event.create!(name: "Other", year: 2025)
      patch make_current_event_path(other)
      expect(Event.current).to eq(last_year)

      get events_path
      expect(response.body).not_to include("Start new auction")
      get event_path(other)
      expect(response.body).not_to include("Make current")
    end

    it "sees previous years on a new request, but not later ones on an old request" do
      event = Event.create!(name: "DiscoTECA", year: 2027)
      request = DonationRequest.create!(donor: yes_donor, event: event)

      get donation_request_path(request)
      expect(response.body).to include("Previous years", "DiscoTECA 2026", "Vera Volunteer", "Loves the kids", "Wine basket")

      get donation_request_path(DonationRequest.where(donor: yes_donor, event: last_year).first)
      expect(response.body).not_to include("Previous years")
    end

    describe "claiming last year's donors again" do
      let(:event) { Event.create!(name: "DiscoTECA", year: 2027) }
      let!(:yes_request) { DonationRequest.create!(donor: yes_donor, event: event) }
      let!(:no_request) { DonationRequest.create!(donor: no_donor, event: event) }

      def section(for_event = event)
        get event_path(for_event)
        expect(response).to have_http_status(:ok)
        Nokogiri::HTML(response.body).at("#reclaimable-requests")
      end

      it "lists their unclaimed donors with last year's result, until claimed" do
        new_donor = Donor.create!(name: "New Narwhal")
        DonationRequest.create!(donor: new_donor, event: event)

        expect(section.css("li").map { |li| li.text.squish }).to eq([
          "No Newt 2026: Said no Claim No Newt",
          "Yes Yak 2026: Said yes · Wine basket Claim Yes Yak"
        ])

        patch donation_request_path(yes_request), params: { donation_request: { volunteer_id: volunteer.id } }
        expect(yes_request.reload.volunteer).to eq(volunteer)
        expect(section.text).to include("No Newt")
        expect(section.text).not_to include("Yes Yak")

        no_request.update!(volunteer: admin)
        expect(section).to be_nil
      end

      it "is hidden from volunteers with no requests last year, and on last year's own page" do
        expect(section(last_year)).to be_nil
        sign_in admin, scope: :volunteer
        expect(section).to be_nil
      end

      it "only looks back one year" do
        later = Event.create!(name: "DiscoTECA", year: 2028)
        DonationRequest.create!(donor: yes_donor, event: later)
        expect(section(later)).to be_nil
      end
    end

    it "defaults new requests to the current auction and knows who has one already" do
      Event.create!(name: "DiscoTECA", year: 2027).make_current!
      get new_donation_request_path
      form = Nokogiri::HTML(response.body).at("[data-donation-request-form]")
      expect(form["data-selected-event-id"]).to eq(Event.current.id.to_s)
      expect(JSON.parse(form["data-requested-donors"])[last_year.id.to_s]).to include(yes_donor.id, no_donor.id)
    end
  end

  it "loads the main pages when no auction has been started yet" do
    Donation.destroy_all
    DonationRequest.destroy_all
    Event.destroy_all
    sign_in admin, scope: :volunteer
    [root_path, events_path, new_event_path, donors_path, templates_path, new_donation_request_path].each do |path|
      get path
      expect(response).to have_http_status(:ok), path
    end
  end

  it "files public offers under the current auction" do
    event = Event.create!(name: "DiscoTECA", year: 2027)
    event.make_current!
    post public_offers_path, params: { donor: { name: "New Narwhal" }, donation_request: { notes: "Cake" } }
    expect(DonationRequest.last.event).to eq(event)
  end
end
