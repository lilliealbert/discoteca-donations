class TemplatesController < ApplicationController
  before_action :set_template, only: [:edit, :update, :destroy]

  def index
    @templates = EmailTemplate::KINDS.keys.map { |kind| EmailTemplate.for(current_volunteer, kind) }
  end

  def edit
  end

  def update
    @template.body = params.require(:email_template).permit(:body)[:body]
    return reset if @template.default_wording?

    if @template.save
      redirect_to return_path, notice: "Your version of the #{@template.title} is saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    reset
  end

  private

  # Only ever the signed-in volunteer's own version.
  def set_template
    raise ActiveRecord::RecordNotFound unless EmailTemplate::KINDS.key?(params[:id])

    @template = EmailTemplate.for(current_volunteer, params[:id])
    @donation_request = DonationRequest.find_by(id: params[:donation_request_id])
  end

  def reset
    @template.destroy! if @template.persisted?
    redirect_to return_path, notice: "You're using the original #{@template.title}."
  end

  # Back to the donor they were about to email, if that's where they came from.
  def return_path
    @donation_request ? donation_request_path(@donation_request) : templates_path
  end
end
