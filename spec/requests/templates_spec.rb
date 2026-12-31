require "rails_helper"

RSpec.describe "Email templates", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "password123", name: "Vera") }
  let(:other) { Volunteer.create!(email: "otto@example.com", password: "password123", name: "Otto") }
  let!(:event) { Event.create!(name: "DiscoTECA", year: 2027, date: Date.new(2027, 4, 16), current: true) }
  let(:donor) { Donor.create!(name: "Yes Yak", donor_type: :business_nonprofit) }
  let(:donation_request) { DonationRequest.create!(donor: donor, event: event, volunteer: volunteer) }

  before { sign_in volunteer, scope: :volunteer }

  def save(kind, body, **extra)
    patch template_path(kind), params: { email_template: { body: body }, **extra }
  end

  def shown(kind, path = templates_path)
    get path
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).at("#template-#{kind.dasherize}")
  end

  it "shows the shared wording, filled in, until a volunteer customizes it" do
    EmailTemplate::KINDS.each_key do |kind|
      text = shown(kind).text
      expect(text).to include("on April 16", "Vera", "vera@example.com")
      expect(text.sub("[last year's donation]", "")).not_to match(/\[|on on/)
    end
    %w[request_letter returning_donor_letter].each { |kind| expect(shown(kind).text).to include("90-1190780") }
    expect(response.body).not_to include("Your version")
  end

  it "saves each email separately and uses it at the matching stage of a request" do
    stages = { "request_letter" => :unasked, "first_followup" => :asked_once, "second_followup" => :asked_twice, "third_followup" => :asked_thrice }
    stages.each_key { |kind| save(kind, "My #{kind}\r\n\r\nSee you on [Auction Date]!\r\n[your name]") }

    stages.each do |kind, status|
      donation_request.update!(request_status: status)
      html = shown(kind, donation_request_path(donation_request))
      expect(html.css("> p").map { |p| p.text.squish }).to match(["My #{kind}", /\ASee you on April 16(, 2027)?! Vera\z/])
    end
    expect(shown("request_letter").text).to include("My request_letter", "90-1190780")
  end

  describe "a donor who gave last year" do
    let(:last_year) { Event.create!(name: "DiscoTECA", year: 2026) }

    def past_request(event, status)
      DonationRequest.create!(donor: donor, event: event, volunteer: other, request_status: :asked_once).update!(request_status: status)
    end

    def letters
      get donation_request_path(donation_request)
      Nokogiri::HTML(response.body).css("[id^=template-]").map { |el| el["id"] }
    end

    it "gets the returning donor letter, customizable on its own, then the usual follow-ups" do
      past_request(last_year, :yes)
      expect(letters).to eq(["template-returning-donor-letter"])
      expect(response.body).to include("Thank you so much for donating")

      save("returning_donor_letter", "Welcome back!")
      expect(shown("returning_donor_letter", donation_request_path(donation_request)).text).to include("Welcome back!", "90-1190780")

      donation_request.update!(request_status: :asked_once)
      expect(letters).to eq(["template-first-followup"])
    end

    it "is reminded what they gave, or not at all if that wasn't recorded" do
      letter = -> { shown("returning_donor_letter", donation_request_path(donation_request)).text }
      past_request(last_year, :yes)
      expect(letter.call).to include("so would something new!")
      expect(letter.call).not_to match(/been a minute|\[/)

      donation = donor.donations.sole
      donation.create_auction_listing!(title: "Cozy Wine Night • Noche de Vino", category: :food)
      expect(letter.call).to include("something new! Since it's been a minute, last year you donated: Cozy Wine Night.")

      donation.update!(short_description: " LIVE AUCTION: $50 gift card. ")
      past_request(last_year, :yes)
      donor.donations.last.update!(short_description: "Tea & scones")
      expect(letter.call).to include("last year you donated: $50 gift card and Tea & scones.")
    end

    it "leaves the reminder out of other customized emails when they didn't give" do
      save("first_followup", "Hello! You gave [last year’s donation] before. Will you give again?")
      donation_request.update!(request_status: :asked_once)
      expect(shown("first_followup", donation_request_path(donation_request)).text.squish).to eq("Hello! Will you give again?")
    end

    it "gets the usual letter if they said no, or last gave longer ago" do
      past_request(last_year, :no)
      past_request(Event.create!(name: "DiscoTECA", year: 2025), :yes)
      expect(letters).to eq(["template-request-letter"])
    end
  end

  it "keeps the date right when the auction has none yet" do
    save("first_followup", "Join us on [auction date].")
    event.update!(date: nil)
    expect(shown("first_followup").text).to include("Join us in 2027.")
  end

  it "keeps one volunteer's version from everyone else" do
    save("first_followup", "Vera's own words")
    sign_in other, scope: :volunteer
    expect(shown("first_followup").text).to include("I wanted to follow up", "Otto")
    get edit_template_path("first_followup")
    expect(response.body).not_to include("own words")
    delete template_path("first_followup")
    expect(volunteer.email_templates.sole.body).to eq("Vera's own words")
  end

  it "leaves the staff letter alone" do
    save("request_letter", "Dear business")
    donor.update!(donor_type: :staff)
    get donation_request_path(donation_request)
    expect(response.body).to include("Generic Staff Donation Request Letter")
    expect(response.body).not_to include("Dear business")
  end

  it "goes back to the original, by button or by restoring the text" do
    save("first_followup", "Mine")
    get edit_template_path("first_followup")
    expect(response.body).to include("Go back to the original")
    delete template_path("first_followup")
    expect(EmailTemplate.count).to eq(0)

    save("first_followup", "Mine")
    save("first_followup", EmailTemplate::KINDS["first_followup"].default_body.gsub("\n", "\r\n"))
    expect(EmailTemplate.count).to eq(0)
  end

  it "returns to the donor the volunteer came from" do
    get edit_template_path("request_letter", donation_request_id: donation_request.id)
    expect(Nokogiri::HTML(response.body).at("form input[name=donation_request_id]")["value"]).to eq(donation_request.id.to_s)
    save("request_letter", "Mine", donation_request_id: donation_request.id)
    expect(response).to redirect_to(donation_request_path(donation_request))
  end

  it "refuses a blank email and unknown kinds, and escapes HTML" do
    save("first_followup", "  ")
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Body can&#39;t be blank")
    get edit_template_path("nonsense")
    expect(response).to have_http_status(:not_found)

    save("first_followup", "<img src=x onerror=alert(1)>")
    expect(shown("first_followup").at("img")).to be_nil
    expect(shown("first_followup").text).to include("<img src=x")
  end

  it "doesn't stop an account from being deleted" do
    save("first_followup", "Mine")
    expect(volunteer.reload.destroy).to be_truthy
  end
end
