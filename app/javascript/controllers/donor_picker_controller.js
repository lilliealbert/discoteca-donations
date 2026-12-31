import { Controller } from "@hotwired/stimulus"

// Filters and ticks donors on the "Start new auction" form.
export default class extends Controller {
  static targets = ["row", "type", "result", "name", "year", "count", "shown"]

  connect() {
    this.filter()
  }

  filter() {
    this.rowTargets.forEach(row => {
      const matchesType = !this.typeTarget.value || row.dataset.type === this.typeTarget.value
      const matchesResult = !this.resultTarget.value || row.dataset.result === this.resultTarget.value
      row.hidden = !(matchesType && matchesResult)
    })
    this.update()
  }

  tickShown() {
    this.setShown(true)
  }

  untickShown() {
    this.setShown(false)
  }

  setShown(checked) {
    this.rowTargets.filter(row => !row.hidden).forEach(row => { this.checkbox(row).checked = checked })
    this.update()
  }

  update() {
    const selected = this.rowTargets.filter(row => this.checkbox(row).checked).length
    const shown = this.rowTargets.filter(row => !row.hidden).length

    this.countTarget.textContent = `${selected} of ${this.rowTargets.length} donors selected`
    this.shownTarget.textContent = `Showing ${shown}`

    const title = `${this.nameTarget.value.trim()} ${this.yearTarget.value}`
    this.element.dataset.turboConfirm =
      `Start ${title} with ${selected} donation requests? It becomes the current auction for all volunteers right away.`
  }

  checkbox(row) {
    return row.querySelector("input[type=checkbox]")
  }
}
