class DonorsController < ApplicationController
  before_action :set_donor, only: [:show, :edit, :update]

  def index
    @show_archived = params[:archived].present?
    @donors = (@show_archived ? Donor.archived : Donor.active).order(name: :asc)
    @archived_count = Donor.archived.count
  end

  def show
    @donation_requests = @donor.donation_requests.includes(:event, :volunteer)
    @donations = @donor.donations.includes(:event, :volunteer)
  end

  def edit
    authorize @donor
  end

  def update
    authorize @donor
    if @donor.update(donor_params)
      redirect_to @donor, notice: "Donor updated successfully."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private

  def set_donor
    @donor = Donor.find(params[:id])
  end

  def donor_params
    params.require(:donor).permit(:name, :donor_type, :email_address, :phone_number, :website, :primary_contact, :relationship_to_teca, :notes, :archived)
  end
end
