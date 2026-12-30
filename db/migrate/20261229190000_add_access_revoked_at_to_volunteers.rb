class AddAccessRevokedAtToVolunteers < ActiveRecord::Migration[8.1]
  def change
    add_column :volunteers, :access_revoked_at, :datetime
  end
end
