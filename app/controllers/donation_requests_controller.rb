class DonationRequestsController < ApplicationController
  before_action :set_donation_request, only: [:show, :edit, :update, :still_talking]

  def offered
    authorize DonationRequest
    @offered_requests = DonationRequest.offered
                                       .includes(:donor, :event)
                                       .order(created_at: :desc)
  end

  def show
    authorize @donation_request
    donor = @donation_request.donor
    earlier = Event.where(year: ...@donation_request.event.year)
    @past_requests = donor.donation_requests.where(event: earlier).includes(:event, :volunteer)
                          .group_by(&:event).sort_by { |event, _| [-event.year, -event.id] }
    @past_donations = donor.donations.where(event: earlier).group_by(&:event_id)
  end

  def new
    @donation_request = DonationRequest.new
    authorize @donation_request
    load_form_options
  end

  def create
    @donation_request = DonationRequest.new(donation_request_params)
    authorize @donation_request

    # Handle new donor creation
    if params[:create_new_donor] == "1" && params[:new_donor].present?
      donor = Donor.new(new_donor_params)
      if donor.save
        @donation_request.donor = donor
      else
        load_form_options
        @donation_request.errors.add(:base, "Could not create donor: #{donor.errors.full_messages.join(', ')}")
        return render :new, status: :unprocessable_content
      end
    end

    # volunteer_id comes from params if set, otherwise nil (unassigned)
    @donation_request.request_status = :unasked if @donation_request.request_status.blank?

    if @donation_request.save
      redirect_to @donation_request, notice: "Donation request created successfully."
    else
      load_form_options
      render :new, status: :unprocessable_content
    end
  end

  def edit
    authorize @donation_request
    @volunteers = Volunteer.order(:name)
  end

  def update
    authorize @donation_request
    was_unclaimed = @donation_request.volunteer_id.nil?
    became_yes = @donation_request.request_status != "yes" && donation_request_params[:request_status] == "yes"

    if @donation_request.update(donation_request_params)
      respond_to do |format|
        format.html do
          if became_yes && @donation_request.donation.present?
            redirect_to edit_donation_path(@donation_request.donation), notice: "That's awesome! Please add details about the donation below."
          elsif was_unclaimed && @donation_request.volunteer_id.present? && params[:stay].blank?
            redirect_to event_path(@donation_request.event), notice: "#{@donation_request.donor.name} claimed successfully."
          else
            redirect_to @donation_request, notice: "Donation request updated successfully."
          end
        end
        format.json do
          response_data = { status: @donation_request.request_status }
          if became_yes && @donation_request.donation.present?
            response_data[:redirect_to] = edit_donation_path(@donation_request.donation, notice: "That's awesome! Please add details about the donation below, and forward any gift certificates / paperwork to Kimia at auction@tecapta.org")
          end
          render json: response_data
        end
      end
    else
      respond_to do |format|
        format.html do
          @volunteers = Volunteer.order(:name)
          render :edit, status: :unprocessable_content
        end
        format.json { render json: { errors: @donation_request.errors }, status: :unprocessable_content }
      end
    end
  end

  # Pauses follow-ups while the donor and volunteer are in touch.
  def still_talking
    authorize @donation_request, :update?
    @donation_request.update!(in_conversation_at: Time.current) unless @donation_request.yes? || @donation_request.no?
    redirect_to donation_request_path(@donation_request, anchor: "next-step")
  end

  private

  def load_form_options
    @donors = Donor.active.order(:name)
    @events = Event.newest_first
    @selected_event_id = params[:event_id].presence || Event.current&.id
    # { event_id => [donor_ids] }, so the form can mention an existing request.
    @requested_donors = DonationRequest.distinct.pluck(:event_id, :donor_id).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
  end

  def set_donation_request
    @donation_request = DonationRequest.find(params[:id])
  end

  def donation_request_params
    params.require(:donation_request).permit(:request_status, :notes, :volunteer_id, :donor_id, :event_id)
  end

  def new_donor_params
    params.require(:new_donor).permit(:name, :donor_type, :email_address, :phone_number, :website, :primary_contact, :relationship_to_teca, :notes)
  end
end
