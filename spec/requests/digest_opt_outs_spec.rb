require "rails_helper"

RSpec.describe "Stopping weekly reminders", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "password123", name: "Vera") }
  let(:event) { Event.create!(name: "DiscoTECA", year: 2027, current: true) }
  let(:mail) do
    request = DonationRequest.create!(donor: Donor.create!(name: "A"), event: event, volunteer: volunteer)
    request.update_columns(claimed_at: 8.days.ago)
    VolunteerMailer.weekly_digest(WeeklyDigest.new(volunteer, event)).message
  end
  let(:link) { mail.header["List-Unsubscribe"].value[/<(.+)>/, 1] }

  def on?
    volunteer.reload.weekly_digest?
  end

  it "takes a button press, without logging in" do
    expect(Nokogiri::HTML(mail.html_part.body.decoded).css("a").last["href"]).to eq(link)
    get link
    expect(response.body).to include("Stop weekly reminders?", "vera@example.com")
    expect(on?).to be(true)

    volunteer.update_columns(name: nil)
    post Nokogiri::HTML(response.body).at("form[action*=digest_opt_out]")["action"]
    expect(response.body).to include("Weekly reminders are off")
    expect(on?).to be(false)
  end

  it "works from a mail app's unsubscribe button, which has no CSRF token" do
    ActionController::Base.allow_forgery_protection = true
    post link, params: { "List-Unsubscribe" => "One-Click" }
    expect(response).to have_http_status(:ok)
    expect(on?).to be(false)
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  it "refuses a bad link" do
    [digest_opt_out_path, digest_opt_out_path(token: "nope"), digest_opt_out_path(token: volunteer.id)].each do |path|
      post path
      expect(response).to redirect_to(edit_volunteer_registration_path)
    end
    expect(on?).to be(true)
  end

  it "can be changed on the account page, without a password" do
    sign_in volunteer, scope: :volunteer
    put volunteer_registration_path, params: { volunteer: { name: "Vera", email: volunteer.email, weekly_digest: "0" } }
    expect(on?).to be(false)
    get edit_volunteer_registration_path
    expect(Nokogiri::HTML(response.body).at("input[type=checkbox][name='volunteer[weekly_digest]']")["checked"]).to be_nil
    put volunteer_registration_path, params: { volunteer: { name: "Vera", email: volunteer.email, weekly_digest: "1" } }
    expect(on?).to be(true)
  end
end
