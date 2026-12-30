const isBlank = (value) => value === "" || value === "—"

// Natural, case-insensitive text order ("2nd" before "10th"). Blank cells stay
// at the bottom whichever way the column is sorted.
export function compareCells(a, b, direction) {
  if (isBlank(a) || isBlank(b)) return isBlank(a) - isBlank(b)

  const order = a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" })
  return direction === "asc" ? order : -order
}
