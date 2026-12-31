module ApplicationHelper
  # Only links real web addresses; older records may hold anything, including
  # javascript: URLs submitted through the public form.
  def website_link(website, **options)
    url = Donor.normalize_value_for(:website, website)
    return website unless url&.match?(Donor::HTTP_URL)

    link_to website, url, target: "_blank", rel: "noopener noreferrer", **options
  end

  # When the auction is, for the email templates: "on April 17, 2026", or
  # just "in 2026" until the event has a date.
  def auction_when(format = "on %B %-d, %Y")
    event = template_event
    return "this school year" unless event

    event.date ? event.date.strftime(format) : "in #{event.year}"
  end

  # " at the Verdi Club from 6-10pm", leaving out whatever isn't set yet.
  def auction_venue_and_hours
    event = template_event
    return unless event

    venue = " at #{event.venue}" if event.venue
    hours = " #{event.end_time ? "from" : "at"} #{event.hours}" if event.hours
    "#{venue}#{hours}"
  end

  # The email as HTML, with its [placeholders] filled in. Blank lines separate
  # paragraphs. The "on" is replaced too, since an undated auction is "in 2026".
  def email_template_body(template)
    text = template.body
                   .gsub(/(\bon\s+)?\[auction date\]/i) { auction_when(template.date_format) }
                   .gsub(/\[your name\]/i) { template.volunteer.name.to_s }
                   .gsub(/\[your email\]/i) { template.volunteer.email }
    simple_format(h(fill_in_last_donation(text)), class: "mb-4")
  end

  # Drops the whole sentence if there's nothing on record. Left as a
  # placeholder on the templates page, which isn't about a particular donor.
  def fill_in_last_donation(text)
    return text unless @donation_request

    placeholder = /\[last year['’]s donation\]/i
    donated = @donation_request.last_years_donations.filter_map(&:summary).uniq.to_sentence
    return text.gsub(placeholder) { donated } if donated.present?

    text.gsub(/[^.!?\n]*#{placeholder}[^.!?\n]*[.!?]*/, "")
  end

  # A rendered email as plain text, for links that open it in a mail app.
  # Made from the HTML so the two can't drift apart.
  def email_plain_text(html)
    fragment = Nokogiri::HTML5.fragment(html)
    fragment.css("br").each { |br| br.replace("\u2028") }
    fragment.css("p").map { |p| p.text.split("\u2028").map(&:squish).join("\n").strip }.compact_blank.join("\n\n")
  end

  # The auction an email template is about.
  def template_event
    @donation_request&.event || Event.current
  end
end
