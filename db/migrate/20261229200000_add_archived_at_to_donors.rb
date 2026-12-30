class AddArchivedAtToDonors < ActiveRecord::Migration[8.1]
  def change
    add_column :donors, :archived_at, :datetime
  end
end
