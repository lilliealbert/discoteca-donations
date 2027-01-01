# See http://localhost:3000/rails/mailers/volunteer_mailer/weekly_digest
class VolunteerMailerPreview < ActionMailer::Preview
  # Whoever has the most to do in the local database.
  def weekly_digest
    digests = Volunteer.all.map { |volunteer| WeeklyDigest.new(volunteer, Event.current) }
    VolunteerMailer.weekly_digest(digests.max_by { |digest| digest.follow_ups.size + digest.unstarted.size })
  end
end
