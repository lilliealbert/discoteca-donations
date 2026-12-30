import { Controller } from "@hotwired/stimulus"
import { compareCells } from "../lib/compare_cells"

export default class extends Controller {
  static targets = ["header", "body"]
  static values = { storageKey: { type: String, default: "" } }

  connect() {
    // Defer until after Stimulus has fully connected all targets
    requestAnimationFrame(() => this.restoreSortState())
  }

  get storageKeyName() {
    return this.storageKeyValue || `sortable-table:${window.location.pathname}`
  }

  restoreSortState() {
    if (!this.hasBodyTarget) return

    const saved = localStorage.getItem(this.storageKeyName)
    if (!saved) return

    try {
      const { columnKey, direction } = JSON.parse(saved)
      const header = this.headerTargets.find(h => h.dataset.columnKey === columnKey)
      if (header && direction) {
        this.applySort(header, direction)
      }
    } catch (e) {
      // Invalid saved state, ignore
    }
  }

  saveSortState(columnKey, direction) {
    localStorage.setItem(this.storageKeyName, JSON.stringify({ columnKey, direction }))
  }

  sort(event) {
    const header = event.currentTarget
    const columnKey = header.dataset.columnKey
    const currentDirection = header.dataset.sortDirection || "none"
    const newDirection = currentDirection === "asc" ? "desc" : "asc"

    this.applySort(header, newDirection)
    this.saveSortState(columnKey, newDirection)
  }

  applySort(header, direction) {
    const columnIndex = Array.from(header.parentElement.children).indexOf(header)
    // Reset all headers
    this.headerTargets.forEach(h => {
      h.dataset.sortDirection = "none"
      const icon = h.querySelector("[data-sort-icon]")
      if (icon) icon.setAttribute("class", "ml-1 h-4 w-4 text-gray-400 opacity-0 group-hover/header:opacity-100")
    })

    // Set current header
    header.dataset.sortDirection = direction
    const icon = header.querySelector("[data-sort-icon]")
    if (icon) {
      icon.setAttribute("class", "ml-1 h-4 w-4 text-gray-600")
      icon.innerHTML = direction === "asc"
        ? '<path stroke-linecap="round" stroke-linejoin="round" d="M4.5 15.75l7.5-7.5 7.5 7.5" />'
        : '<path stroke-linecap="round" stroke-linejoin="round" d="M19.5 8.25l-7.5 7.5-7.5-7.5" />'
    }

    // Sort the rows
    const tbody = this.bodyTarget
    const rows = Array.from(tbody.querySelectorAll("tr"))

    rows.sort((a, b) => {
      const aCell = a.cells[columnIndex]
      const bCell = b.cells[columnIndex]

      if (!aCell || !bCell) return 0

      return compareCells(this.getCellValue(aCell), this.getCellValue(bCell), direction)
    })

    // Re-append sorted rows
    rows.forEach(row => tbody.appendChild(row))
  }

  getCellValue(cell) {
    // Check for data-sort-value attribute first
    if (cell.dataset.sortValue) {
      return cell.dataset.sortValue
    }
    // Get text content, trimmed
    return cell.textContent.trim()
  }
}