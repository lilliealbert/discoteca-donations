module OutreachHelper
  # Past this, browsers and mail apps may cut the link off, so the email has to
  # be pasted in instead. The longest standard letter is under half this.
  MAX_LINK_LENGTH = 6_000

  OutgoingEmail = Data.define(:to, :subject, :body) do
    def fits_in_link?
      encode(body).length <= MAX_LINK_LENGTH
    end

    def gmail_url
      "https://mail.google.com/mail/?view=cm&fs=1&to=#{encode(to)}&su=#{encode(subject)}#{"&body=#{encode(body)}" if fits_in_link?}"
    end

    # Mail apps expect Windows-style line breaks.
    def mailto_url
      "mailto:#{encode(to)}?subject=#{encode(subject)}#{"&body=#{encode(body.gsub("\n", "\r\n"))}" if fits_in_link?}"
    end

    private

    def encode(text)
      ERB::Util.url_encode(text)
    end
  end

  # The next email to this donor from the signed-in volunteer, ready to open in
  # a mail app. Nil without an address to send it to.
  def outgoing_email(donation_request)
    kind = donation_request.next_email_kind
    to = donation_request.donor.email_address.to_s.strip
    return if kind.nil? || to.blank?

    if kind == "staff_letter"
      subject = EmailTemplate::STAFF_SUBJECT
      html = render("templates/staff_letter_body", staff_name: donation_request.donor.primary_contact)
    else
      template = EmailTemplate.for(current_volunteer, kind)
      subject = template.subject
      html = render("templates/email_body", template: template)
    end
    OutgoingEmail.new(to: to, subject: subject, body: email_plain_text(html))
  end

  def gmail_search_url(email)
    "https://mail.google.com/mail/u/0/#search/#{ERB::Util.url_encode("to:#{email.strip}")}"
  end

  # One or two sentences on where things stand with this donor.
  def outreach_summary(donation_request)
    sent = donation_request.emails_sent
    total = DonationRequest::ASKED_STATUSES.size
    last_email = "Email #{sent} of #{total} was sent#{" on #{outreach_date(donation_request.last_emailed_on)}" if donation_request.last_emailed_on}."

    case donation_request.next_step
    when :not_emailed then "This donor hasn't been emailed yet."
    when :waiting
      if donation_request.follow_up_on
        "#{last_email} Follow up on #{outreach_date(donation_request.follow_up_on)} if you don't hear back."
      else
        "You've sent all four emails. Thank you for sticking with it! Now it's up to them."
      end
    when :follow_up
      donation_request.in_conversation_at ? "It's been two weeks since you last talked. Time to check in!" : "#{last_email} It's time to follow up!"
    when :in_conversation
      if donation_request.offered?
        "They've offered to donate."
      else
        "You're talking with them. Check in by #{outreach_date(donation_request.follow_up_on)} if it goes quiet."
      end
    when :no_reply then "You've sent all four emails and it's been a week. If you don't expect an answer, mark it as a no."
    end
  end

  def outreach_date(date)
    date.strftime("%B %-d")
  end
end
