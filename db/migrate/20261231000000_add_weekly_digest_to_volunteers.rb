class AddWeeklyDigestToVolunteers < ActiveRecord::Migration[8.1]
  def change
    add_column :volunteers, :digest_checked_on, :date
    add_column :volunteers, :digest_opted_out_at, :datetime
  end
end
