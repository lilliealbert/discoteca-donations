# Spreadsheet apps run cells beginning with these characters as formulas, and
# some of our data comes from the public offer form. A leading apostrophe makes
# the app treat the cell as text.
module CsvSafe
  FORMULA_PREFIX = /\A[=+\-@＝＋－＠\t\r\n]/

  def self.row(values)
    values.map { |value| value.is_a?(String) && value.match?(FORMULA_PREFIX) ? "'#{value}" : value }
  end
end
