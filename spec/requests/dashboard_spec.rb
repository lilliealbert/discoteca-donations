require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers

  let(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "password123", name: "Vera") }
  let!(:event) { Event.create!(name: "DiscoTECA", year: 2027, current: true) }
  let(:today) { Time.utc(2027, 1, 20, 20) }

  before do
    travel_to today
    sign_in volunteer, scope: :volunteer
  end

  # Asked `emails` times, the last one `days` ago.
  def request_for(name, emails: 0, days: 0, event: self.event, **attributes)
    travel_to today - days.days
    donor = Donor.create!(name: name)
    request = DonationRequest.create!(donor: donor, event: event, volunteer: volunteer)
    DonationRequest::ASKED_STATUSES.first(emails).each { |status| request.update!(request_status: status) }
    request.update!(attributes) if attributes.any?
    travel_to today
    request
  end

  def page
    get root_path
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body)
  end

  # { "follow-up" => [["Donor", "Button"], ...] }, in the order shown
  def sections
    page.css("section section[id]").to_h do |section|
      [section["id"], section.css("li").map { |row| row.css("a").map { |a| a.text.squish } }]
    end
  end

  it "groups donors by what's next, most overdue first" do
    request_for("Waiting Walrus", emails: 1, days: 2)
    request_for("Late Lemur", emails: 1, days: 9)
    request_for("Later Llama", emails: 2, days: 12)
    request_for("New Newt")
    request_for("Chatty Cheetah", emails: 1, days: 3, in_conversation_at: today - 3.days)
    request_for("Quiet Quail", emails: 1, days: 14, in_conversation_at: today - 14.days)
    request_for("Silent Swan", emails: 4, days: 8)

    expect(sections.to_a).to eq([
      ["follow-up", [["Later Llama", "Send email 3: Later Llama"], ["Late Lemur", "Send email 2: Late Lemur"], ["Quiet Quail", "Check in: Quiet Quail"]]],
      ["not-emailed", [["New Newt", "Send first email: New Newt"]]],
      ["in-conversation", [["Chatty Cheetah", "Update: Chatty Cheetah"]]],
      ["no-reply", [["Silent Swan", "Update: Silent Swan"]]],
      ["waiting", [["Waiting Walrus", "View: Waiting Walrus"]]]
    ])
    text = page.text.squish
    expect(text).to include("Email 2 of 4 sent 12 days ago", "Email 1 of 4 sent 2 days ago · Follow up on January 25", "Last talked 3 days ago · Email 1 of 4 sent 3 days ago · Check in on January 31")
    expect(text).not_to include("all caught up")
  end

  it "leaves out answered requests, other auctions and other people's donors" do
    request_for("Yes Yak", emails: 1, request_status: :yes)
    request_for("No Numbat", emails: 1, request_status: :no)
    request_for("Old Otter", event: Event.create!(name: "DiscoTECA", year: 2026))
    request_for("Otto's Ostrich", volunteer: Volunteer.create!(email: "otto@example.com", password: "password123", name: "Otto"))

    expect(sections).to be_empty
    expect(page.text).to include("No open donation requests")
  end

  it "says so when nobody needs an email, and shows notes and offers" do
    request_for("Waiting Walrus", emails: 1, notes: "<b>Ask Sam</b>")
    request_for("Offering Ocelot", request_status: :offered, notes: "Free lessons")
    text = page.text
    expect(text).to include("all caught up", "sent today", "<b>Ask Sam</b>", "Offered to donate")
  end

  it "doesn't invent a date for requests from before emails were recorded" do
    request_for("Older Oryx", emails: 1, days: 8).outreach_emails.delete_all
    row = page.at("#follow-up li").text.squish
    expect(row).to include("Email 1 of 4 sent").and exclude_ago
  end

  it "doesn't run more queries for more donors" do
    count = lambda do
      queries = 0
      counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { page }
      queries
    end
    request_for("One Orca", emails: 1)
    page
    before = count.call
    5.times { |i| request_for("Donor #{i}", emails: 2, days: i * 3) }
    expect(count.call).to eq(before)
  end

  def exclude_ago
    satisfy("not mention how long ago") { |text| !text.include?("ago") }
  end
end
