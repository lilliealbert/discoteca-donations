class Volunteers::PasswordsController < Devise::PasswordsController
  include RateLimited

  limit_requests to: 10, within: 1.hour, back_to: :new_volunteer_session_path, only: :create

  rescue_from Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, with: :email_failed

  private

  def email_failed(error)
    Rails.logger.error("Password reset email failed: #{error.class}: #{error.message}")
    redirect_to new_volunteer_password_path, alert: "We couldn't send the email. Please try again later, or ask an auction admin for help."
  end
end
