class DonationRequest < ApplicationRecord
  # In order: the first ask, then each follow-up.
  ASKED_STATUSES = %w[asked_once asked_twice asked_thrice asked_four_times].freeze

  FOLLOW_UP_AFTER = 7.days
  CHECK_IN_AFTER = 14.days

  # The app runs in UTC, where an evening email would count as the next day.
  LOCAL_ZONE = "America/Los_Angeles"

  belongs_to :donor
  belongs_to :volunteer, optional: true
  belongs_to :event
  has_one :donation
  has_many :outreach_emails, dependent: :destroy

  before_save :record_claim, if: :volunteer_id_changed?
  before_save :end_conversation, if: :request_status_changed?
  after_save :create_donation, if: :became_accepted?
  after_save :update_outreach_emails, if: :saved_change_to_request_status?

  enum :request_status, {
    unasked: "unasked",
    asked_once: "asked_once",
    asked_twice: "asked_twice",
    asked_thrice: "asked_thrice",
    asked_four_times: "asked_four_times",
    no: "no",
    yes: "yes",
    offered: "offered"
  }

  scope :open, -> { where.not(request_status: %w[yes no]) }

  validates :volunteer, presence: true, unless: -> { unasked? || offered? }
  validates :notes, presence: true, if: :offered?
  validate :donor_not_archived, if: :donor_id_changed?

  # What the donor gave to the auction the year before this one.
  def last_years_donations
    donor.donations.joins(:event).where(events: { year: event.year - 1 }).order(:id)
  end

  def returning_donor?
    last_years_donations.exists?
  end

  def self.local_today
    Time.current.in_time_zone(LOCAL_ZONE).to_date
  end

  # How many emails the donor has been sent, even after they said yes or no.
  def emails_sent
    asked_number(request_status) || outreach_emails.map(&:number).max || 0
  end

  # Requests from before emails were recorded fall back to their last update.
  def last_emailed_at
    return if emails_sent.zero?

    last_recorded_email&.sent_at || updated_at
  end

  # Nil for older requests, where all we know is when they were last updated.
  def last_emailed_on
    local_date(last_recorded_email.sent_at) if last_recorded_email
  end

  # Requests claimed before this was recorded fall back to their last update.
  def claimed_on
    local_date(claimed_at || updated_at)
  end

  def in_conversation_on
    local_date(in_conversation_at) if in_conversation_at
  end

  # Which email comes next, or nil if there's nothing left to send.
  def next_email_kind
    return if yes? || no? || offered?

    case emails_sent
    when 0
      if donor.staff? then "staff_letter"
      else returning_donor? ? "returning_donor_letter" : "request_letter"
      end
    when 1 then "first_followup"
    when 2 then "second_followup"
    when 3 then "third_followup"
    end
  end

  # Moves on to the given email's status. Does nothing if that email was
  # already marked as sent, so tapping twice can't skip a step.
  def mark_email_sent(number)
    with_lock do
      next if next_email_kind.nil? || number != emails_sent + 1

      update!(request_status: ASKED_STATUSES.fetch(number - 1))
    end
  end

  # Takes back the given email, if it's still the latest one.
  def undo_email_sent(number)
    with_lock do
      next if yes? || no? || offered? || number < 1 || number != emails_sent

      update!(request_status: number == 1 ? "unasked" : ASKED_STATUSES.fetch(number - 2))
    end
  end

  # The day to get back in touch if nothing changes, or nil if there isn't one.
  # Counted in whole days, so the time of day an email was sent doesn't matter.
  def follow_up_on
    return if yes? || no? || offered?
    return local_date(in_conversation_at) + CHECK_IN_AFTER if in_conversation_at
    return if emails_sent.zero? || emails_sent == ASKED_STATUSES.size

    local_date(last_emailed_at) + FOLLOW_UP_AFTER
  end

  # What the volunteer should do next, or nil once the donor has answered.
  def next_step
    return if yes? || no?
    return :in_conversation if offered?
    return :follow_up if follow_up_on&.<= self.class.local_today
    return :in_conversation if in_conversation_at
    return :not_emailed if emails_sent.zero?
    return :no_reply if emails_sent == ASKED_STATUSES.size && local_date(last_emailed_at) + FOLLOW_UP_AFTER <= self.class.local_today

    :waiting
  end

  private

  def last_recorded_email
    outreach_emails.find { |email| email.number == emails_sent }
  end

  def local_date(time)
    time.in_time_zone(LOCAL_ZONE).to_date
  end

  # 1 for "asked_once" and so on; nil for statuses that aren't about asking.
  def asked_number(status)
    ASKED_STATUSES.index(status)&.next
  end

  def record_claim
    self.claimed_at = volunteer_id && Time.current
  end

  # Any new status means the conversation led somewhere.
  def end_conversation
    self.in_conversation_at = nil unless in_conversation_at_changed?
  end

  # Moving forward means an email was just sent. Moving back undoes a mistake.
  # "Yes" and "no" keep the history.
  def update_outreach_emails
    return if yes? || no? || offered?

    number = asked_number(request_status) || 0
    outreach_emails.where("number > ?", number).destroy_all
    outreach_emails.reset
    record_email(number) if number.positive? && email_just_sent?(number)
  end

  def email_just_sent?(number)
    previous = request_status_before_last_save
    return number > (asked_number(previous) || 0) unless %w[yes no].include?(previous)

    # Reopening an answered request. With nothing recorded, we can't tell a
    # new email from a correction, so don't make one up.
    recorded = outreach_emails.maximum(:number)
    recorded.present? && number > recorded
  end

  # A double tap can save the same step twice; the unique index keeps one.
  def record_email(number)
    outreach_emails.create_or_find_by!(number: number) do |email|
      email.volunteer = volunteer
      email.sent_at = Time.current
    end
    outreach_emails.reset
  end

  # Only when a donor is being set, so existing requests can still be updated.
  def donor_not_archived
    errors.add(:base, "#{donor.name} is archived. Un-archive them before creating a request") if donor&.archived?
  end

  def became_accepted?
    saved_change_to_request_status? && yes?
  end

  def create_donation
    Donation.create!(
      donation_request: self,
      donor: donor,
      volunteer: volunteer,
      event: event,
      in_hand: false
    )
  end
end
