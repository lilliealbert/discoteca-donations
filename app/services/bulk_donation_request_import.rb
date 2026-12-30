require "csv"
class BulkDonationRequestImport
  def initialize(file, event_id, note_prefix)
    @file = file
    @event_id = event_id
    @note_prefix = note_prefix
  end

  def import
    raise "No event provided" unless @event_id

    # Uploads arrive as raw bytes; Excel also adds a byte order mark.
    text = @file.read.dup.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF")
    raise "The file isn't UTF-8. In Excel, save it as \"CSV UTF-8\"" unless text.valid_encoding?

    contents = CSV.parse(text)
    headers = contents.shift

    # 0: Name
    # 1: Primary Contact
    # 2: Email
    # 3: Phone
    # 4: Website
    # 5: Relationship to TECA
    # 6: Donor Notes
    # 7: Donor Type
    # 8: Donation Notes
    # 9: Assigned Volunteer

    # All or nothing, so a bad row can be fixed and the file imported again.
    ActiveRecord::Base.transaction do
      contents.each.with_index(2) do |row, row_number|
        next if row.all?(&:blank?)

        import_row(row)
      rescue ActiveRecord::RecordInvalid => e
        raise "Row #{row_number} (#{row[0].presence || "no name"}): #{e.message}. Nothing was imported."
      end
    end
  end

  private

  def import_row(row)
    donor = Donor.find_or_create_by(name: row[0])
    donor.primary_contact = row[1] if row[1].present?
    donor.email_address = row[2] if row[2].present?
    donor.phone_number = row[3] if row[3].present?
    donor.website = row[4] if row[4].present?
    donor.relationship_to_teca = row[5] if row[5].present?
    donor.notes = row[6] if row[6].present?
    donor.donor_type = parse_type(row[7]) if row[7].present?
    donor.save!

    request = DonationRequest.create!(event_id: @event_id, donor: donor, notes: "#{@note_prefix}#{row[8]}")

    if row[9].present?
      v = Volunteer.where(email: row[9]).first
      request.volunteer = v if v
      request.save!
    end
  end

  def parse_type(type)
    case type.downcase
    when "family"
      "family"
    when "staff"
      "staff"
    when "business/non-profit"
      "business_nonprofit"
    end
  end
end
