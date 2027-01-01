require "rails_helper"

RSpec.describe WeeklyDigest do
  include ActiveSupport::Testing::TimeHelpers

  let!(:event) { Event.create!(name: "DiscoTECA", year: 2027, date: Date.new(2027, 4, 16), current: true) }
  let(:vera) { volunteer("Vera") }
  let(:monday) { Time.utc(2027, 1, 18, 16) }

  before do
    travel_to monday
    ActionMailer::Base.deliveries.clear
  end

  def volunteer(name)
    Volunteer.create!(email: "#{name.downcase}@example.com", password: "password123", name: name)
  end

  def claim(name, by: vera, days: 7, emails: 0, event: self.event)
    now = Time.current
    travel_to now - days.days
    request = DonationRequest.create!(donor: Donor.create!(name: name), event: event, volunteer: by)
    DonationRequest::ASKED_STATUSES.first(emails).each { |status| request.update!(request_status: status) }
    travel_to now
    request
  end

  def deliveries
    ActionMailer::Base.deliveries
  end

  def recipients
    deliveries.flat_map(&:to)
  end

  it "lists overdue follow-ups, then donors who were claimed but never emailed" do
    bakery = claim("Example Bakery & Co", emails: 1, days: 7)
    claim("Later Llama", emails: 2, days: 12)
    claim("Unstarted Urchin", days: 7)
    claim("Fresh Ferret", days: 6)
    claim("Waiting Walrus", emails: 1, days: 6)

    described_class.send_all
    mail = deliveries.sole
    expect(mail).to have_attributes(to: ["vera@example.com"], subject: "3 donors are ready to hear from you", reply_to: ["auction@tecapta.org"])
    expect(mail.from).to eq([Mail::Address.new(Devise.mailer_sender).address])

    html = Nokogiri::HTML(mail.html_part.body.decoded)
    expect(html.css("li a").map(&:text)).to eq(["Later Llama", "Example Bakery & Co", "Unstarted Urchin"])
    expect(html.css("li a")[1]["href"]).to eq("http://example.com/donation_requests/#{bakery.id}#next-step")
    expect(mail.text_part.body.decoded).to include("TIME TO FOLLOW UP (2)", "- Example Bakery & Co: Email 1 of 4 sent 7 days ago", "WAITING FOR A FIRST EMAIL (1)")
    expect(mail.text_part.body.decoded).not_to match(/Fresh Ferret|Waiting Walrus|&amp;/)
  end

  it "words the subject for one donor, or only one kind" do
    claim("A", emails: 1)
    expect(described_class.new(vera, event).subject).to eq("1 donor is ready for a follow-up")
    otto = volunteer("Otto")
    2.times { |i| claim("B#{i}", by: otto) }
    expect(described_class.new(otto, event).subject).to eq("2 donors are waiting for a first email")
  end

  it "shortens long lists" do
    12.times { |i| claim("Donor #{i}") }
    described_class.send_all
    expect(deliveries.sole.html_part.body.decoded).to include("See 2 more")
    expect(deliveries.sole.text_part.body.decoded).to include("And 2 more")
  end

  it "skips people with nothing due, no access, or who opted out" do
    claim("Fresh", by: volunteer("Nothing"), days: 1)
    claim("Old auction", by: volunteer("Lastyear"), event: Event.create!(name: "DiscoTECA", year: 2026))
    claim("Gone", by: volunteer("Revoked").tap { |v| v.update!(access_revoked_at: Time.current) })
    claim("Quiet", by: volunteer("Optedout").tap { |v| v.update!(weekly_digest: false) })
    described_class.send_all
    expect(recipients).to be_empty
  end

  it "sends once a week, on Monday in San Francisco" do
    claim("A", emails: 1, days: 30)
    travel_to Time.utc(2027, 1, 18, 7) # still Sunday night
    described_class.send_all
    expect(recipients).to be_empty

    travel_to monday
    2.times { described_class.send_all }
    6.times { travel(1.day) and described_class.send_all }
    expect(recipients).to eq(["vera@example.com"])

    travel 1.day
    described_class.send_all
    expect(recipients.size).to eq(2)
  end

  it "catches up on Tuesday if Monday was missed, but not later" do
    claim("A", emails: 1)
    travel_to monday + 2.days
    described_class.send_all
    expect(recipients).to be_empty
    travel_to monday + 1.day
    described_class.send_all
    expect(recipients.size).to eq(1)
  end

  it "keeps going when one fails, and tries that one again on Tuesday" do
    claim("A", emails: 1)
    claim("B", by: volunteer("Otto"), emails: 1)
    allow(VolunteerMailer).to receive(:weekly_digest).and_wrap_original do |original, digest|
      raise Net::SMTPFatalError.new(nil, message: "no") if digest.volunteer == vera

      original.call(digest)
    end
    results = described_class.send_all
    expect(results.failed).to eq([vera])
    expect(recipients).to eq(["otto@example.com"])

    allow(VolunteerMailer).to receive(:weekly_digest).and_call_original
    travel 1.day
    described_class.send_all
    expect(recipients).to eq(["otto@example.com", "vera@example.com"])
  end

  it "stops after the auction, but not before its date is set" do
    claim("A", emails: 1)
    event.update!(date: Date.new(2027, 1, 17))
    described_class.send_all
    expect(recipients).to be_empty
    event.update!(date: nil)
    described_class.send_all
    expect(recipients.size).to eq(1)
  end
end
