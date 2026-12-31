# Saves a new event, makes it the current auction, and gives each chosen donor
# one unasked, unclaimed request. Either all of it happens or none of it.
class StartAuction
  def initialize(event, donor_ids)
    @event = event
    @donor_ids = donor_ids
  end

  def call
    return false unless @event.valid?

    Event.transaction do
      @event.save!
      @event.make_current!
      Donor.active.where(id: @donor_ids).find_each do |donor|
        @event.donation_requests.create!(donor: donor, request_status: :unasked)
      end
    end
    true
  end
end
