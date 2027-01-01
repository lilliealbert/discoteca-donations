# The "Stop these weekly reminders" link. The signed token stands in for logging
# in. Only the button (or a mail app's own unsubscribe) opts out, because email
# scanners open every link.
class DigestOptOutsController < ApplicationController
  skip_before_action :authenticate_volunteer!
  skip_forgery_protection only: :create # Mail apps post here directly
  before_action :set_volunteer

  def show
  end

  def create
    # Skips validation: some early accounts have no name.
    @volunteer.update_columns(digest_opted_out_at: Time.current) if @volunteer.weekly_digest?
    render :show
  end

  private

  def set_volunteer
    @volunteer = Volunteer.find_by_token_for(:digest_opt_out, params[:token])
    return if @volunteer

    redirect_to edit_volunteer_registration_path, alert: "That link didn't work. You can turn off weekly reminders on your account page."
  end
end
