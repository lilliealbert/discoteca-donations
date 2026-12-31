# One email a volunteer sent to a donor: number 1 is the first ask, 2-4 are the
# follow-ups. DonationRequest writes these when its status changes.
class OutreachEmail < ApplicationRecord
  belongs_to :donation_request
  belongs_to :volunteer

  validates :number, inclusion: { in: 1..4 }
  validates :sent_at, presence: true
end
