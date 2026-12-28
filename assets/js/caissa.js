// Pass both to the LiveSocket of your app:
//
//     import * as caissa from "caissa"
//
//     new LiveSocket("/live", Socket, {
//       params: () => ({_csrf_token: csrfToken, ...caissa.params()}),
//       hooks: {...colocatedHooks, ...caissa.hooks},
//     })
export {hooks} from "phoenix-colocated/caissa"

// Seat tokens live in sessionStorage: a reload keeps the seat, while a new tab joins as
// another player. Only the latest few are kept because they are sent on every connect.
const SEATS_KEY = "caissa:seats"
const MAX_SEATS = 5
const loadSeats = () => {
  try {
    return JSON.parse(sessionStorage.getItem(SEATS_KEY)) || {}
  } catch (_error) {
    return {}
  }
}

export const params = () => ({caissa_seats: loadSeats()})

window.addEventListener("phx:caissa:seat", ({detail: {room_id, token}}) => {
  const {[room_id]: _previous, ...others} = loadSeats()
  const seats = [...Object.entries(others), [room_id, token]].slice(-MAX_SEATS)
  try {
    sessionStorage.setItem(SEATS_KEY, JSON.stringify(Object.fromEntries(seats)))
  } catch (_error) {
    // Storage may be unavailable; the game still works without seat recovery
  }
})

// The styles are loaded in the page itself. A copy in <head> keeps the page styled while
// LiveView replaces it with the next one
const keepStyles = () => {
  const link = document.querySelector("body link[data-caissa-shared]")
  if (link) document.head.append(link.cloneNode())
}
if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", keepStyles)
else keepStyles()
