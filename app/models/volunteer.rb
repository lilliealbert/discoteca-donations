class Volunteer < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  # Deleting an account must never take auction records with it.
  has_many :donation_requests, dependent: :restrict_with_error
  has_many :donations, dependent: :restrict_with_error
  has_many :outreach_emails, dependent: :restrict_with_error
  has_many :email_templates, dependent: :destroy

  validates :name, presence: true

  # Devise checks this at login and on every request, so revoking access also
  # ends existing sessions.
  def active_for_authentication?
    super && !access_revoked?
  end

  def inactive_message
    access_revoked? ? :access_revoked : super
  end

  def access_revoked?
    access_revoked_at.present?
  end

  def last_activity
    [
      donation_requests.maximum(:updated_at),
      donations.maximum(:updated_at)
    ].compact.max
  end
end
