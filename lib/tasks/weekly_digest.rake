namespace :weekly_digest do
  desc "Send this week's reminders, if it's time to (run daily by Heroku Scheduler)"
  task send: :check_mail_settings do
    results = WeeklyDigest.send_all
    puts "Weekly digest: #{results.sent.size} sent, #{results.failed.size} failed"
    abort "Some digests failed; see the log. They'll be tried again if the next run is on a Tuesday." if results.failed.any?
  end

  desc "Send one volunteer their reminder right now, whatever the day: rake 'weekly_digest:test[you@example.com]'"
  task :test, [:email] => :check_mail_settings do |_, args|
    volunteer = Volunteer.find_by(email: args[:email].to_s.strip.downcase) or abort "No volunteer with that email."
    event = Event.current or abort "There's no current auction."
    digest = WeeklyDigest.new(volunteer, event)
    abort "Nothing is due for them, so there's nothing to send." if digest.empty?

    VolunteerMailer.weekly_digest(digest).deliver_now
    puts "Sent: #{digest.subject}"
  end

  # Without these, the emails would come from and link to example.com.
  task check_mail_settings: :environment do
    missing = %w[APP_HOST MAIL_FROM].select { |name| ENV[name].blank? }
    abort "Set #{missing.to_sentence} first; see the README." if Rails.env.production? && missing.any?
  end
end
