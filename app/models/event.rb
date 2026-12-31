class Event < ApplicationRecord
  has_many :donation_requests, dependent: :destroy
  has_many :donations, dependent: :destroy

  scope :newest_first, -> { order(year: :desc, date: :desc, id: :desc) }

  normalizes :name, with: ->(name) { name.squish }
  normalizes :venue, with: ->(venue) { venue.squish.presence }

  validates :name, presence: true,
                   uniqueness: { scope: :year, case_sensitive: false, message: "and year match an auction that already exists" }
  validates :year, numericality: { only_integer: true, in: 2000..2100 }
  validates :start_time, presence: { message: "is needed when there's an end time" }, if: :end_time

  # The auction that dashboards, menus and the public offer form use.
  def self.current
    find_by(current: true)
  end

  def make_current!
    transaction do
      Event.where(current: true).where.not(id: id).update_all(current: false)
      update!(current: true)
    end
  end

  def title
    "#{name} #{year}"
  end

  # "6-10pm", "11am-2:30pm", or "6pm" when there's no end time.
  def hours
    return unless start_time
    return clock(start_time) unless end_time

    from = clock(start_time)
    from = from.delete_suffix(start_time.strftime("%P")) if start_time.strftime("%P") == end_time.strftime("%P")
    "#{from}-#{clock(end_time)}"
  end

  private

  def clock(time)
    time.strftime(time.min.zero? ? "%-l%P" : "%-l:%M%P")
  end
end
