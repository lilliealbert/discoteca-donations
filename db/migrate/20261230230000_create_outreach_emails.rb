class CreateOutreachEmails < ActiveRecord::Migration[8.1]
  def change
    create_table :outreach_emails do |t|
      t.references :donation_request, null: false, foreign_key: true, index: false
      t.references :volunteer, null: false, foreign_key: true
      t.integer :number, null: false
      t.datetime :sent_at, null: false
      t.timestamps

      t.index [:donation_request_id, :number], unique: true
    end

    add_column :donation_requests, :in_conversation_at, :datetime
    add_column :donation_requests, :claimed_at, :datetime
  end
end
