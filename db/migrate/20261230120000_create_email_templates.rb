class CreateEmailTemplates < ActiveRecord::Migration[8.1]
  def change
    create_table :email_templates do |t|
      t.references :volunteer, null: false, foreign_key: true, index: false
      t.string :kind, null: false
      t.text :body, null: false
      t.timestamps

      t.index [:volunteer_id, :kind], unique: true
    end
  end
end
