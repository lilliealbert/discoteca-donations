require "rails_helper"

RSpec.describe "Emailing a donor", type: :request do
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers

  let(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "password123", name: "Vera") }
  let(:other) { Volunteer.create!(email: "otto@example.com", password: "password123", name: "Otto") }
  let(:event) { Event.create!(name: "DiscoTECA", year: 2027, date: Date.new(2027, 4, 16), current: true) }
  let(:donor) { Donor.create!(name: "Example Bakery", donor_type: :business_nonprofit, email_address: " hello+pta@example.com ") }
  let(:donation_request) { DonationRequest.create!(donor: donor, event: event, volunteer: volunteer) }

  before do
    travel_to Time.utc(2027, 1, 4, 20)
    sign_in volunteer, scope: :volunteer
  end

  def page
    get donation_request_path(donation_request)
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body)
  end

  def panel
    page.at("#next-step")
  end

  def link(text)
    panel.css("a").find { |a| a.text == text }&.[]("href")
  end

  def params_in(url)
    URI.decode_www_form(url.split("?", 2).last.gsub("+", "%2B")).to_h
  end

  def send_email(number)
    patch donation_request_sent_email_path(donation_request, number)
  end

  def status
    donation_request.reload.request_status
  end

  describe "opening it" do
    it "fills in the address, subject and the same words as the page, as plain text" do
      gmail = params_in(link("Open in Gmail"))
      expect(gmail).to include("to" => "hello+pta@example.com", "su" => "Donation request from Thomas Edison Charter Academy")
      expect(gmail["body"]).to start_with("Greetings from Thomas Edison Charter Academy!\n\nI'm the proud parent")
      expect(gmail["body"]).to include("held on April 16.", "Sincerely,\nVera\nTECA PTA member\nvera@example.com\n\nTECA's mission", "90-1190780")
      expect(gmail["body"]).not_to match(/[<\[]|&amp;/)

      mailto = link("Open in mail app")
      expect(mailto).to start_with("mailto:hello%2Bpta%40example.com?subject=Donation%20request")
      expect(params_in(mailto)["body"]).to eq(gmail["body"].gsub("\n", "\r\n"))
      expect(link("Find my last email")).to be_nil
    end

    it "uses the volunteer's own version for follow-ups" do
      EmailTemplate.create!(volunteer: volunteer, kind: "first_followup", body: "Tea & <scones>?\n\n[your name]")
      donation_request.update!(request_status: :asked_once)
      expect(params_in(link("Open in Gmail"))["body"]).to eq("Tea & <scones>?\n\nVera")
      expect(link("Find my last email")).to end_with("#search/to%3Ahello%2Bpta%40example.com")
    end

    it "has a plain-text staff letter" do
      donor.update!(donor_type: :staff, primary_contact: "Ms. Lee")
      email = params_in(link("Open in Gmail"))
      expect(email["su"]).to eq("Would you like to be part of our PTA auction?")
      expect(email["body"]).to start_with("Dear Ms. Lee,\n\n").and end_with("Sincerely,\nVera\nTECA PTA member\nvera@example.com")
    end

    it "fits every standard email in a link, and leaves out one that's too long" do
      %w[unasked asked_once asked_twice asked_thrice].each do |status|
        donation_request.update!(request_status: status)
        expect(params_in(link("Open in Gmail"))).to have_key("body")
      end

      EmailTemplate.create!(volunteer: volunteer, kind: "third_followup", body: "word " * 1_500)
      expect(params_in(link("Open in Gmail"))).not_to have_key("body")
      expect(panel.text).to include("too long to fill in")
    end

    it "suggests other ways without an email address" do
      donor.update!(email_address: " ", phone_number: "555-0100")
      expect(link("Open in Gmail")).to be_nil
      expect(panel.text).to include("no email address", "555-0100", "I sent email 1")
    end
  end

  describe "marking it sent" do
    it "records it, says when to follow up, and can be undone right away" do
      send_email(1)
      expect(response).to redirect_to(donation_request_path(donation_request, anchor: "next-step"))
      expect(status).to eq("asked_once")

      sent = panel
      expect(sent.text).to include("Email 1 of 4 was sent on January 4. Follow up on January 11", "Undo", "Send email 2 early")
      expect(sent.at("details")["open"]).to be_nil
      expect(panel.text).not_to include("Undo")

      delete donation_request_sent_email_path(donation_request, 1)
      expect(status).to eq("unasked")
      expect(donation_request.outreach_emails).to be_empty
    end

    it "ignores a second tap, a skipped step, and an old undo" do
      2.times { send_email(1) }
      send_email(3)
      expect(status).to eq("asked_once")

      send_email(2)
      delete donation_request_sent_email_path(donation_request, 1)
      expect(status).to eq("asked_twice")
      delete donation_request_sent_email_path(donation_request, 2)
      expect(status).to eq("asked_once")
      expect(donation_request.outreach_emails.pluck(:number)).to eq([1])
    end

    it "doesn't reopen a request that's been answered" do
      donation_request.update!(request_status: :asked_once)
      donation_request.update!(request_status: :no)
      send_email(2)
      delete donation_request_sent_email_path(donation_request, 1)
      expect(status).to eq("no")
    end

    it "opens the next email when it's due, and stops after four" do
      send_email(1)
      travel 7.days
      expect(panel.at("details")["open"]).not_to be_nil
      expect(panel.text).to include("time to follow up!", "I sent email 2")

      (2..4).each { |number| send_email(number) }
      expect(panel.text).to include("sent all four emails", "Heard back?")
      expect(panel.at("details")).to be_nil
    end
  end

  describe "hearing back" do
    it "pauses follow-ups while they're talking, then suggests checking in" do
      send_email(1)
      patch still_talking_donation_request_path(donation_request)
      expect(status).to eq("asked_once")
      expect(panel.text).to include("Check in by January 18")
      travel 14.days
      expect(panel.text).to include("Time to check in!")
    end

    it "has yes and no buttons, which finish the request" do
      buttons = panel.css("form").to_h { |f| [f.at("button").text, f] }
      expect(buttons.keys).to include("They said yes 🎉", "They said no", "Still talking")

      patch donation_request_path(donation_request), params: { donation_request: { request_status: "yes" } }
      expect(response).to redirect_to(edit_donation_path(Donation.sole))
      expect(panel).to be_nil
      patch still_talking_donation_request_path(donation_request)
      expect(donation_request.reload.in_conversation_at).to be_nil
    end
  end

  describe "who can do it" do
    it "asks a volunteer to claim the donor first, and stays on the page" do
      donation_request.update!(volunteer: nil)
      expect(panel.text).to include("Claim Example Bakery")
      expect(panel.text).not_to include("I sent email")

      send_email(1)
      expect(status).to eq("unasked")
      expect(flash[:alert]).to eq("Claim this donor first.")

      patch donation_request_path(donation_request), params: { donation_request: { volunteer_id: volunteer.id }, stay: 1 }
      expect(response).to redirect_to(donation_request_path(donation_request))
    end

    it "keeps out other volunteers" do
      donation_request.update!(volunteer: other)
      expect(panel).to be_nil
      send_email(1)
      patch still_talking_donation_request_path(donation_request)
      delete donation_request_sent_email_path(donation_request, 1)
      expect(donation_request.reload).to have_attributes(request_status: "unasked", in_conversation_at: nil)
    end
  end
end
