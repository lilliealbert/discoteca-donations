class VolunteersController < ApplicationController
  before_action :set_volunteer, only: [:show, :revoke_access, :restore_access]

  def index
    authorize Volunteer
    @volunteers = Volunteer.order(name: :asc, email: :asc)
  end

  def show
    authorize @volunteer
    @donation_requests = @volunteer.donation_requests.includes(:donor, :event)
    @donations = @volunteer.donations.includes(:donor, :event)
  end

  def restore_access
    authorize @volunteer
    set_access_revoked_at(nil)
    redirect_to volunteers_path, notice: "#{@volunteer.name.presence || @volunteer.email} can log in again."
  end

  def revoke_access
    authorize @volunteer
    set_access_revoked_at(Time.current)
    redirect_to volunteers_path, notice: "#{@volunteer.name.presence || @volunteer.email} can no longer log in."
  end

  def dashboard
    @volunteer = current_volunteer
    @donation_requests = @volunteer.donation_requests.joins(:event).open.where(events: { name: Event::CURRENT_AUCTION_NAME }).includes(:donor, :event)
    @donations = @volunteer.donations.joins(:event).where(events: { name: Event::CURRENT_AUCTION_NAME }).includes(:donor, :event)
  end

  private

  # Skips validation: some early accounts have no name, and must still be revocable.
  def set_access_revoked_at(time)
    @volunteer.access_revoked_at = time
    @volunteer.save!(validate: false)
  end

  def set_volunteer
    @volunteer = Volunteer.find(params[:id])
  end
end
