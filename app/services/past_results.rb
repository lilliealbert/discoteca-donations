# How each donor responded at the most recent auction they had a request for.
# Pass events to only consider some auctions.
class PastResults
  LABELS = {
    "yes" => "Said yes",
    "no" => "Said no",
    "no_answer" => "Asked, no answer",
    "offered" => "Offered a donation",
    "unasked" => "Never asked",
    "none" => "No past request"
  }.freeze

  Result = Data.define(:key, :year, :donated) do
    def label
      LABELS.fetch(key)
    end
  end

  def initialize(donors, events: Event.all)
    @requests = DonationRequest.where(donor: donors, event: events).includes(:event).group_by(&:donor_id)
    @donations = Donation.where(donor: donors).group_by { |donation| [donation.donor_id, donation.event_id] }
  end

  def for(donor)
    requests = @requests[donor.id]
    return Result.new(key: "none", year: nil, donated: nil) if requests.blank?

    event = requests.map(&:event).max_by { |e| [e.year, e.id] }
    statuses = requests.select { |request| request.event_id == event.id }.map(&:request_status)
    donated = @donations.fetch([donor.id, event.id], []).filter_map { |d| d.short_description.presence }.join("; ")

    Result.new(key: summarize(statuses), year: event.year, donated: donated.presence)
  end

  private

  # A donor can have several requests at one auction; report the best outcome.
  def summarize(statuses)
    return "yes" if statuses.include?("yes")
    return "offered" if statuses.include?("offered")
    return "no_answer" if statuses.any? { |status| status&.start_with?("asked_") }
    return "no" if statuses.include?("no")

    "unasked"
  end
end
