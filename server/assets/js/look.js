// Themes and sounds from Letforge (https://github.com/Nagatani/Letforge), copied to
// assets/letforge by its CLI. See docs/letforge.md
import {startLetforge} from "../letforge/kit/elements"
import "../letforge/web-components/tl-segmented-control"
import "../letforge/web-components/tl-select"
import "../letforge/web-components/tl-switch"

const read = (key) => {
  try {
    return localStorage.getItem(key)
  } catch (_error) {
    return null
  }
}

const letforge = startLetforge({
  // The theme was chosen under phx:theme before Letforge was added
  initial: {mode: read("phx:theme") || "system", volume: 0.5},
  storageKey: "caissa:letforge",
})

const {dataset} = document.documentElement
const theme = document.getElementById("look-theme")
const mode = document.getElementById("look-mode")
const sound = document.getElementById("look-sound")

const show = () => {
  const {settings} = letforge.getSnapshot()
  theme.value = dataset.look ? settings.preset : ""
  mode.value = settings.mode
  sound.checked = !settings.muted
}
show()
letforge.subscribe(show)

theme.addEventListener("tl-change", ({detail: {value}}) => {
  // The default look is that of Caissa itself
  if (value) dataset.look = "letforge"
  else delete dataset.look
  try {
    if (value) localStorage.setItem("caissa:look", "letforge")
    else localStorage.removeItem("caissa:look")
  } catch (_error) {
    // Only for this page, then
  }
  letforge.setPreset(value || "minimal")
})
mode.addEventListener("tl-change", ({detail: {value}}) => letforge.update({mode: value}))
sound.addEventListener("tl-change", ({detail: {checked}}) => letforge.update({muted: !checked}))

const RESULTS = {win: "complete", lose: "incorrect", draw: "message", over: "message"}
window.addEventListener("phx:caissa:turn", () => letforge.play("reminder"))
window.addEventListener("phx:caissa:finished", ({detail: {result}}) => letforge.play(RESULTS[result]))

export {letforge}
