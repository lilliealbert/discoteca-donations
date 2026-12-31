require "csv"

class EventsController < ApplicationController
  def index
    @events = Event.newest_first
  end

  def new
    authorize Event
    previous = Event.current
    @event = Event.new(name: previous&.name, year: (previous&.year || Date.current.year - 1) + 1)
    load_donor_picker
    @selected_ids = @donors.ids.to_set
  end

  def create
    authorize Event
    @event = Event.new(event_params)
    donor_ids = Array(params[:donor_ids]).map(&:to_i)

    if StartAuction.new(@event, donor_ids).call
      redirect_to @event, notice: "#{@event.title} is now the current auction, with #{helpers.pluralize(@event.donation_requests.count, "donation request")}."
    else
      load_donor_picker
      @selected_ids = donor_ids.to_set
      render :new, status: :unprocessable_content
    end
  end

  def edit
    @event = Event.find(params[:id])
    authorize @event
  end

  def update
    @event = Event.find(params[:id])
    authorize @event
    if @event.update(event_params)
      redirect_to @event, notice: "Event updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def make_current
    @event = Event.find(params[:id])
    authorize @event
    @event.make_current!
    redirect_to @event, notice: "#{@event.title} is now the current auction."
  end

  def show
    @event = Event.find(params[:id])
    @unclaimed_requests = @event.donation_requests.where(volunteer_id: nil).where.not(request_status: [:yes, :no]).includes(:donor)
    @donation_requests = @event.donation_requests.where.not(volunteer_id: nil).where.not(request_status: [:yes, :no]).includes(:donor, :volunteer)
    @declined_requests = @event.donation_requests.no.includes(:donor, :volunteer)
    load_reclaimable_requests
  end

  def export_donation_requests
    @event = Event.find(params[:event_id])
    authorize @event, :export?

    donation_requests = @event.donation_requests.includes(:donor, :volunteer)

    csv_data = CSV.generate(headers: true) do |csv|
      csv << [
        "Donor Name", "Donor Type", "Donor Email", "Donor Phone", "Donor Website",
        "Primary Contact", "Relationship to TECA",
        "Volunteer Name", "Volunteer Email",
        "Request Status", "Notes"
      ]

      donation_requests.each do |request|
        csv << CsvSafe.row([
          request.donor.name,
          request.donor.donor_type&.humanize,
          request.donor.email_address,
          request.donor.phone_number,
          request.donor.website,
          request.donor.primary_contact,
          request.donor.relationship_to_teca,
          request.volunteer&.name,
          request.volunteer&.email,
          request.request_status&.humanize,
          request.notes
        ])
      end
    end

    send_data csv_data,
              filename: "donation_requests_#{@event.title.parameterize}_#{Date.current}.csv",
              type: "text/csv"
  end

  def export_donations
    @event = Event.find(params[:event_id])
    authorize @event, :export?

    donations = @event.donations.includes(:donor, :volunteer, :donation_request)

    csv_data = CSV.generate(headers: true) do |csv|
      csv << [
        "Donor Name", "Donor Type", "Donor Email", "Donor Phone",
        "Primary Contact", "Relationship to TECA",
        "Volunteer Name", "Volunteer Email",
        "Donation Type", "Short Description", "Quantity", "In Hand",
        "Notes", "Fine Print",
        "Request Status"
      ]

      donations.each do |donation|
        csv << CsvSafe.row([
          donation.donor.name,
          donation.donor.donor_type&.humanize,
          donation.donor.email_address,
          donation.donor.phone_number,
          donation.donor.primary_contact,
          donation.donor.relationship_to_teca,
          donation.volunteer.name,
          donation.volunteer.email,
          donation.donation_type&.humanize,
          donation.short_description,
          donation.quantity,
          donation.in_hand ? "Yes" : "No",
          donation.notes,
          donation.fine_print,
          donation.donation_request&.request_status&.humanize
        ])
      end
    end

    send_data csv_data,
              filename: "donations_#{@event.title.parameterize}_#{Date.current}.csv",
              type: "text/csv"
  end

  private

  def event_params
    params.require(:event).permit(:name, :year, :date, :venue, :start_time, :end_time)
  end

  # Unclaimed requests for donors this volunteer looked after the year before.
  def load_reclaimable_requests
    @last_year = @event.year - 1
    last_year_events = Event.where(year: @last_year)
    donor_ids = current_volunteer.donation_requests.where(event: last_year_events).select(:donor_id)
    @reclaimable_requests = @unclaimed_requests.where(donor_id: donor_ids).joins(:donor).order("donors.name").load
    @past_results = PastResults.new(@reclaimable_requests.map(&:donor), events: last_year_events)
  end

  def load_donor_picker
    @donors = Donor.active.order(:name)
    @past_results = PastResults.new(@donors)
  end
end
