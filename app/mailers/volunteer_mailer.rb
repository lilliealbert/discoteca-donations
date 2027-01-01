class VolunteerMailer < ApplicationMailer
  helper OutreachHelper

  # Longer lists end with a link to the dashboard.
  MAX_LISTED = 10

  def weekly_digest(digest)
    @digest = digest
    @opt_out_url = digest_opt_out_url(token: digest.volunteer.generate_token_for(:digest_opt_out))

    # Lets mail apps show their own unsubscribe button.
    headers["List-Unsubscribe"] = "<#{@opt_out_url}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
    mail(to: digest.volunteer.email, subject: digest.subject)
  end
end
