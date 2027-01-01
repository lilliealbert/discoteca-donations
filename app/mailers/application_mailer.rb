class ApplicationMailer < ActionMailer::Base
  # The same sender as password resets, set by MAIL_FROM.
  default from: -> { Devise.mailer_sender }
  layout "mailer"
end
