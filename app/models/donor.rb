class Donor < ApplicationRecord
  has_many :donation_requests, dependent: :destroy
  has_many :donations, dependent: :destroy

  enum :donor_type, {
    staff: "TECA Staff",
    family: "TECA Family",
    business_nonprofit: "Business/Non-profit"
  }

  HTTP_URL = %r{\Ahttps?://[^\s/]+\S*\z}i
  BARE_DOMAIN = %r{\A[[:alnum:]-]+(\.[[:alnum:]-]+)+(:\d+)?([/?#]\S*)?\z}i

  # Accept "example.com" by adding https://. Anything else that isn't a web
  # address (such as a javascript: link) is left alone for validation to reject.
  normalizes :website, with: ->(url) {
    url = url.strip
    url.match?(BARE_DOMAIN) ? "https://#{url}" : url.presence
  }

  # Only checked when it changes, so older records with odd values stay editable.
  validates :website, format: { with: HTTP_URL, message: "must be a web address like https://example.com" },
                      allow_nil: true, if: :website_changed?

  validates :name, presence: { message: "is required" },
                   uniqueness: { message: "already exists - whoops, we already have a donor with this name! Please email your donation offer to flourishdonations@gmail.com." }

  # Archived donors (closed businesses, teachers who left) keep their history
  # but can't be asked for anything new.
  scope :active, -> { where(archived_at: nil) }
  scope :archived, -> { where.not(archived_at: nil) }

  def archived?
    archived_at.present?
  end
  alias_method :archived, :archived?

  # Lets the edit form use a checkbox; keeps the original date if already archived.
  def archived=(value)
    self.archived_at = ActiveModel::Type::Boolean.new.cast(value) ? (archived_at || Time.current) : nil
  end
end
