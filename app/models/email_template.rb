# A volunteer's own version of one of the emails sent to donors. Until they
# save one, they see the shared wording below.
class EmailTemplate < ApplicationRecord
  Kind = Data.define(:title, :subject, :description, :date_format, :default_body)

  KINDS = {
    "request_letter" => Kind.new(
      title: "Generic Business Donation Request Letter",
      subject: "Donation request from Thomas Edison Charter Academy",
      description: "Initial outreach template for local businesses",
      date_format: "on %B %-d",
      default_body: <<~TEXT.strip
        Greetings from Thomas Edison Charter Academy!

        I'm the proud parent of a student at Thomas Edison Charter Academy (TECA), a nonprofit Title I public school serving TK-8th grade students in the Mission. Each year, our PTA hosts a fundraiser and auction that helps fund essential programs and student enrichment opportunities. I'm writing to ask if you'd be willing to support our students with a tax-deductible donation.

        This year's auction will be held on [auction date]. We expect about 100 attendees, a mix of parents and teachers, who would be delighted to support your business. In the past, the generosity of community businesses and organizations has enabled us to build a library, install a turf soccer field, and enrich our science curriculum.

        In recognition of your generosity, your company's name will appear on the event promotional materials and signage, both online and at our in-person auction. This is an outstanding opportunity to promote your business among a local audience, all while improving the lives of students in your community.

        Thank you for considering this opportunity to help our students flourish!

        Sincerely,
        [your name]
        TECA PTA member
        [your email]
      TEXT
    ),
    "returning_donor_letter" => Kind.new(
      title: "Returning Donor Request Letter",
      subject: "Thank you from Thomas Edison Charter Academy, and this year's auction",
      description: "Initial outreach template for donors who gave last year",
      date_format: "on %B %-d",
      default_body: <<~TEXT.strip
        Hello again from Thomas Edison Charter Academy!

        Thank you so much for donating to our PTA auction last year. Support like yours helps fund essential programs and enrichment opportunities for our students, and we're so grateful to have you in our corner.

        We're now planning this year's auction, which will be held on [auction date], and I'm writing to ask if you'd be willing to support our students again with a tax-deductible donation. The same donation as last year would be wonderful, and so would something new! Since it's been a minute, last year you donated: [last year's donation].

        As a reminder, TECA is a nonprofit Title I public school serving TK-8th grade students in the Mission. We'll again recognize your generosity in our event promotional materials and signage, both online and at our in-person auction.

        If you'd like to take part, just reply to this email and I'll take care of the rest. Thank you again for all you've done for our students!

        Sincerely,
        [your name]
        TECA PTA member
        [your email]
      TEXT
    ),
    "first_followup" => Kind.new(
      title: "First Follow-Up Email",
      subject: "Following up: Thomas Edison Charter Academy auction",
      description: "Follow up with businesses that haven't responded",
      date_format: "on %B %-d, %Y",
      default_body: <<~TEXT.strip
        Hello!

        I wanted to follow up on my previous message about supporting Thomas Edison Charter Academy's annual auction fundraiser. I know how busy things can get, so I wanted to reach out in case my earlier email got lost in the shuffle.

        Our auction will be held on [auction date], and we're still looking for local businesses to contribute donations. Any contribution, big or small, makes a real difference for our students and helps fund essential programs at our Title I public school in the Mission.

        As a reminder, your business will be recognized on our event materials and signage, giving you great visibility among our community of parents and teachers.

        If you have any questions or would like to discuss donation options, please don't hesitate to reach out. We're happy to make the process as easy as possible for you.

        Thank you for considering!

        Best regards,
        [your name]
        TECA PTA member
        [your email]
      TEXT
    ),
    "second_followup" => Kind.new(
      title: "Second Follow-Up Email",
      subject: "Still collecting donations for Thomas Edison Charter Academy's auction",
      description: "Another friendly nudge for unresponsive contacts",
      date_format: "on %B %-d, %Y",
      default_body: <<~TEXT.strip
        Hi there! I hope this finds you well.

        We're still collecting donations for Thomas Edison Charter Academy's annual auction fundraiser on [auction date] and would love to have your business participate. Even a smaller contribution like a gift card or gift certificate would be greatly appreciated and would help support essential programs for our students.

        If you have any questions or would like to discuss options, just reply to this email. Thank you for your time and consideration!

        Warm regards,
        [your name]
        TECA PTA member
        [your email]
      TEXT
    ),
    "third_followup" => Kind.new(
      title: "Third Follow-Up Email (Final)",
      subject: "Last call: Thomas Edison Charter Academy auction donations",
      description: "Last chance before the donation deadline",
      date_format: "on %B %-d, %Y",
      default_body: <<~TEXT.strip
        Hello!

        I'm reaching out one last time about Thomas Edison Charter Academy's auction fundraiser on [auction date]. Our donation deadline is approaching, so this will be my last ping :)

        If you're able to contribute, we'd be so grateful for any donation—gift cards, products, services, or experiences all make wonderful auction items. Your business will be recognized on our event materials and in front of our community of parents and teachers.

        If you're unable to participate this year, no problem at all. Thank you for taking the time to consider our request, and we hope to connect with you in the future!

        All the best,
        [your name]
        TECA PTA member
        [your email]
      TEXT
    )
  }.freeze

  STAFF_SUBJECT = "Would you like to be part of our PTA auction?"

  belongs_to :volunteer

  # Browsers submit textareas with \r\n line endings.
  normalizes :body, with: ->(body) { body.gsub(/\r\n?/, "\n").strip }

  validates :kind, inclusion: { in: KINDS.keys }, uniqueness: { scope: :volunteer_id }
  validates :body, presence: true, length: { maximum: 10_000 }

  delegate :title, :subject, :description, :date_format, :default_body, to: :details

  # The volunteer's saved version, or an unsaved one with the shared wording.
  def self.for(volunteer, kind)
    find_by(volunteer: volunteer, kind: kind) ||
      new(volunteer: volunteer, kind: kind, body: KINDS.fetch(kind).default_body)
  end

  # Letters end with the note about TECA and the PTA's tax ID.
  def letter?
    kind.end_with?("_letter")
  end

  def customized?
    persisted?
  end

  def default_wording?
    body == default_body
  end

  private

  def details
    KINDS.fetch(kind)
  end
end
