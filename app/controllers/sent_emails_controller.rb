# The "I sent email 2" button on a donation request, and its undo.
class SentEmailsController < ApplicationController
  before_action :set_donation_request

  def update
    if @donation_request.volunteer
      @donation_request.mark_email_sent(@number)
      flash[:email_just_sent] = @number if @donation_request.emails_sent == @number
    else
      flash[:alert] = "Claim this donor first."
    end
    redirect_to_next_step
  end

  def destroy
    @donation_request.undo_email_sent(@number)
    redirect_to_next_step
  end

  private

  def set_donation_request
    @donation_request = DonationRequest.find(params[:donation_request_id])
    authorize @donation_request, :update?
    @number = params[:number].to_i
  end

  def redirect_to_next_step
    redirect_to donation_request_path(@donation_request, anchor: "next-step"), status: :see_other
  end
end
