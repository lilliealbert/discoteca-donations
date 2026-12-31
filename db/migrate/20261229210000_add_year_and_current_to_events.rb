class AddYearAndCurrentToEvents < ActiveRecord::Migration[8.1]
  def up
    add_column :events, :year, :integer
    add_column :events, :current, :boolean, default: false, null: false
    # The database guarantees there's never more than one current auction.
    add_index :events, :current, unique: true, where: "current"

    # "DiscoTECA 2026" becomes name "DiscoTECA", year 2026.
    execute <<~SQL
      UPDATE events
      SET year = substring(name from '(\\d{4})$')::integer,
          name = regexp_replace(name, '\\s+\\d{4}$', '')
      WHERE name ~ '\\S\\s+\\d{4}$'
    SQL
    execute "UPDATE events SET year = EXTRACT(YEAR FROM COALESCE(date, created_at)) WHERE year IS NULL"
    execute "UPDATE events SET current = TRUE WHERE id = (SELECT id FROM events ORDER BY year DESC, date DESC NULLS LAST, id DESC LIMIT 1)"

    change_column_null :events, :year, false
  end

  def down
    execute "UPDATE events SET name = name || ' ' || year"
    remove_column :events, :current
    remove_column :events, :year
  end
end
