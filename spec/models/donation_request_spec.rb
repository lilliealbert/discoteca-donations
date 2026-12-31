require "rails_helper"

RSpec.describe DonationRequest do
  include ActiveSupport::Testing::TimeHelpers

  let(:volunteer) { Volunteer.create!(email: "vera@example.com", password: "password123", name: "Vera") }
  let(:other) { Volunteer.create!(email: "otto@example.com", password: "password123", name: "Otto") }
  let(:event) { Event.create!(name: "DiscoTECA", year: 2027, current: true) }
  let(:donor) { Donor.create!(name: "Example Bakery") }
  let(:request) { described_class.create!(donor: donor, event: event, volunteer: volunteer) }
  let(:noon) { Time.utc(2027, 1, 4, 20) } # Monday noon in San Francisco

  before { travel_to noon }

  def move_to(*statuses)
    statuses.each { |status| request.update!(request_status: status) }
  end

  def recorded
    request.outreach_emails.reload.order(:number).pluck(:number)
  end

  # As if it was asked before emails were recorded.
  def make_older_request(status)
    request.update_columns(request_status: status, updated_at: Time.current)
    request.reload
  end

  describe "recording emails" do
    it "records each step with who sent it and when, and keeps them after a yes" do
      move_to(:asked_once)
      travel 8.days
      request.update!(volunteer: other, request_status: :asked_twice)
      move_to(:yes)

      expect(request.outreach_emails.reload.order(:number).pluck(:number, :volunteer_id, :sent_at))
        .to eq([[1, volunteer.id, noon], [2, other.id, noon + 8.days]])
      expect(request.emails_sent).to eq(2)
    end

    it "records the fourth email" do
      move_to(:asked_once, :asked_twice, :asked_thrice, :asked_four_times)
      expect(recorded).to eq([1, 2, 3, 4])
    end

    it "ignores edits that don't change the status" do
      move_to(:asked_once)
      request.update!(notes: "Ask for Sam")
      expect(recorded).to eq([1])
    end

    it "removes emails when the status moves back" do
      move_to(:asked_once, :asked_twice, :asked_thrice, :asked_once)
      expect(recorded).to eq([1])
      move_to(:unasked)
      expect(recorded).to eq([])
      expect(request.emails_sent).to eq(0)
    end

    it "keeps the original date when a mistaken answer is undone" do
      move_to(:asked_once)
      travel 3.days
      move_to(:no, :asked_once)
      expect(request.outreach_emails.reload.sole.sent_at).to eq(noon)

      move_to(:no, :asked_twice)
      expect(recorded).to eq([1, 2])
    end

    it "doesn't make up emails for older requests" do
      make_older_request("asked_twice")
      move_to(:no, :asked_twice)
      expect(recorded).to eq([])
      move_to(:asked_thrice)
      expect(recorded).to eq([3])
    end

    it "records one email when the same step is saved twice at once" do
      stale = described_class.find(request.id)
      move_to(:asked_once)
      stale.update!(request_status: :asked_once)
      expect(recorded).to eq([1])
    end

    it "goes away with the request, but blocks deleting the sender" do
      move_to(:asked_once)
      request.update!(volunteer: other)
      expect(volunteer.destroy).to be(false)
      expect { request.destroy! }.to change(OutreachEmail, :count).by(-1)
    end
  end

  describe "#claimed_at" do
    it "follows the assigned volunteer" do
      expect(request.claimed_at).to eq(noon)
      travel 1.day
      request.update!(notes: "Hi")
      expect(request.claimed_at).to eq(noon)
      request.update!(volunteer: other)
      expect(request.claimed_at).to eq(noon + 1.day)
      request.update!(volunteer: nil)
      expect(request.claimed_at).to be_nil
    end
  end

  describe "#next_step" do
    it "starts at not emailed, and ends with an answer" do
      expect(request.next_step).to eq(:not_emailed)
      move_to(:yes)
      expect(request).to have_attributes(next_step: nil, follow_up_on: nil)
      move_to(:no)
      expect(request.next_step).to be_nil
    end

    it "asks for a follow-up on the seventh day" do
      move_to(:asked_once)
      expect(request.follow_up_on).to eq(Date.new(2027, 1, 11))
      travel_to Time.utc(2027, 1, 11, 7, 59) # still Sunday night in San Francisco
      expect(request.next_step).to eq(:waiting)
      travel_to Time.utc(2027, 1, 11, 8)
      expect(request.next_step).to eq(:follow_up)
    end

    it "stops after four emails" do
      move_to(:asked_once, :asked_twice, :asked_thrice, :asked_four_times)
      expect(request).to have_attributes(next_step: :waiting, follow_up_on: nil)
      travel 7.days
      expect(request.next_step).to eq(:no_reply)
    end

    it "pauses for a conversation, then checks in on the fourteenth day" do
      move_to(:asked_once, :asked_twice, :asked_thrice, :asked_four_times)
      request.update!(in_conversation_at: Time.current)
      travel 13.days
      expect(request.next_step).to eq(:in_conversation)
      travel 1.day
      expect(request.next_step).to eq(:follow_up)
    end

    it "ends the conversation when the status changes" do
      move_to(:asked_once)
      request.update!(in_conversation_at: Time.current)
      move_to(:asked_twice)
      expect(request).to have_attributes(in_conversation_at: nil, next_step: :waiting)
    end

    it "treats an offer as a conversation" do
      request.update!(request_status: :offered, notes: "Free lessons")
      travel 30.days
      expect(request.next_step).to eq(:in_conversation)
    end

    it "uses the last update for older requests" do
      make_older_request("asked_once")
      expect(request.next_step).to eq(:waiting)
      travel 7.days
      expect(request.next_step).to eq(:follow_up)
    end
  end
end
