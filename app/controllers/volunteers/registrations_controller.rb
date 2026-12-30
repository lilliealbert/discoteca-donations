class Volunteers::RegistrationsController < Devise::RegistrationsController
  include RateLimited

  limit_requests to: 30, within: 1.hour, back_to: :new_volunteer_session_path, only: :create

  def destroy
    if resource.donation_requests.exists? || resource.donations.exists?
      redirect_to edit_volunteer_registration_path,
                  alert: "Your account has donation requests or donations attached, so it can't be deleted. Please contact an auction organizer."
    else
      super
    end
  end

  protected

  # Changing the login email or password requires the current password;
  # changing just the name doesn't.
  def update_resource(resource, params)
    if changes_credentials?(resource, params)
      resource.update_with_password(params)
    else
      resource.update(params.except(:password, :password_confirmation, :current_password))
    end
  end

  private

  def changes_credentials?(resource, params)
    return true if params[:password].present? || params[:password_confirmation].present?

    params.key?(:email) && params[:email].to_s.strip.downcase != resource.email
  end
end
