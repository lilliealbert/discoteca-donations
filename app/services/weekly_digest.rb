# The weekly reminder of which donors a volunteer should email. Heroku Scheduler
# runs `rake weekly_digest:send` every day; this decides whether to send.
class WeeklyDigest
  # Tuesday catches anyone missed because Monday's run failed or never happened.
  SENDING_DAYS = [1, 2].freeze
  UNSTARTED_AFTER = 7.days

  Results = Data.define(:sent, :failed)

  def self.send_all
    today = DonationRequest.local_today
    event = Event.current
    results = Results.new(sent: [], failed: [])
    return results unless SENDING_DAYS.include?(today.wday) && event && !(event.date && event.date < today)

    Volunteer.where(access_revoked_at: nil, digest_opted_out_at: nil).find_each do |volunteer|
      checked_before = volunteer.digest_checked_on
      next unless claim(volunteer, today)

      digest = new(volunteer, event)
      next if digest.empty?

      VolunteerMailer.weekly_digest(digest).deliver_now
      results.sent << volunteer
    rescue StandardError => e
      # One bad address or a mail server hiccup shouldn't stop everyone else's.
      Rails.logger.error("Weekly digest failed for volunteer #{volunteer.id}: #{e.class}: #{e.message}")
      volunteer.update_columns(digest_checked_on: checked_before)
      results.failed << volunteer
    end
    results
  end

  # Marks this week as done before sending, so overlapping runs can't both send.
  def self.claim(volunteer, today)
    Volunteer.where(id: volunteer.id)
             .where("digest_checked_on IS NULL OR digest_checked_on < ?", today.beginning_of_week)
             .update_all(digest_checked_on: today) == 1
  end
  private_class_method :claim

  attr_reader :volunteer, :event

  def initialize(volunteer, event)
    @volunteer = volunteer
    @event = event
  end

  # Most overdue first.
  def follow_ups
    @follow_ups ||= requests.select { |request| request.next_step == :follow_up }
                            .sort_by { |request| [request.follow_up_on, request.donor.name.to_s.downcase] }
  end

  # Claimed a while ago, but never emailed.
  def unstarted
    @unstarted ||= requests.select { |request| request.next_step == :not_emailed && request.claimed_on <= DonationRequest.local_today - UNSTARTED_AFTER }
                           .sort_by { |request| [request.claimed_on, request.donor.name.to_s.downcase] }
  end

  def empty?
    follow_ups.empty? && unstarted.empty?
  end

  def subject
    count = follow_ups.size + unstarted.size
    donors = count == 1 ? "1 donor is" : "#{count} donors are"
    return "#{donors} ready for a follow-up" if unstarted.empty?
    return "#{donors} waiting for a first email" if follow_ups.empty?

    "#{donors} ready to hear from you"
  end

  private

  def requests
    @requests ||= volunteer.donation_requests.open.where(event: event).includes(:donor, :outreach_emails).to_a
  end
end
