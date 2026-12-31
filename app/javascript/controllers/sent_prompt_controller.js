import { Controller } from "@hotwired/stimulus"

// Asks "Did you send it?" when a volunteer comes back after opening the email.
// Remembered for the tab, since phones often reload the page on return.
export default class extends Controller {
  static targets = ["prompt"]
  static values = { key: String }

  connect() {
    this.showIfOpened = this.showIfOpened.bind(this)
    window.addEventListener("focus", this.showIfOpened)
    document.addEventListener("visibilitychange", this.showIfOpened)
    this.showIfOpened()
  }

  disconnect() {
    window.removeEventListener("focus", this.showIfOpened)
    document.removeEventListener("visibilitychange", this.showIfOpened)
  }

  opened() {
    sessionStorage.setItem(this.keyValue, "opened")
  }

  dismiss() {
    sessionStorage.removeItem(this.keyValue)
    this.promptTarget.hidden = true
  }

  showIfOpened() {
    if (document.visibilityState !== "visible") return
    if (sessionStorage.getItem(this.keyValue)) this.promptTarget.hidden = false
  }
}
