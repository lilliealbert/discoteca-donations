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

  # For the link in weekly reminders. Doesn't expire, since people unsubscribe
  # from old emails too.
  generates_token_for :digest_opt_out

  # Devise checks this at login and on every request, so revoking access also
  # ends existing sessions.
  def active_for_authentication?
    super && !access_revoked?
  end

  def inactive_message
    access_revoked? ? :access_revoked : super
  end

  # Lets the account page use a checkbox.
  def weekly_digest
    digest_opted_out_at.nil?
  end
  alias_method :weekly_digest?, :weekly_digest

  def weekly_digest=(value)
    self.digest_opted_out_at = ActiveModel::Type::Boolean.new.cast(value) ? nil : (digest_opted_out_at || Time.current)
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
