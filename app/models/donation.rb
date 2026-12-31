class Donation < ApplicationRecord
  belongs_to :donor
  belongs_to :volunteer
  belongs_to :event
  belongs_to :donation_request, optional: true
  has_one :auction_listing, dependent: :destroy

  enum :donation_type, {
    digital: "digital",
    physical: "physical",
    other: "other"
  }

  # What was given, in words the donor would recognize. Listing titles are
  # "English • Spanish" sales copy, so they're only a fallback.
  def summary
    text = short_description.presence || auction_listing&.title.to_s.split(/ [•|] /).first
    text.to_s.squish.sub(/\ALIVE AUCTION: */i, "").delete_suffix(".").presence
  end
end
