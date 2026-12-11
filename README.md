# Spotlite

A small, native macOS command palette for finding emoji, generating random values, freeing local ports, and doing quick math. Keep using Spotlight to launch apps. Press **⌥ Space** for the rest.

<p align="center">
  <img src="docs/images/palette.png" width="536" alt="Spotlite with Emoji, Random, Kill Port, and Calculator">
</p>

Spotlite runs offline, with no Dock or menu bar icon. It's built with SwiftUI and AppKit and has no third-party package dependencies.

## Build and run

You'll need macOS 14 or later and Xcode with Swift 5.10 or later. Select Xcode as the active developer directory before building.

```sh
git clone https://github.com/eimg/spotlite.git
cd spotlite
./scripts/build_app.sh
open dist/Spotlite.app
```

The build script creates a locally signed app in `dist/`. For everyday use, quit Spotlite, move the app to Applications, and open it there before enabling **Start at login**.

Opening **Spotlite** from Spotlight or Finder brings up Preferences. Click **Palette shortcut** and press a new key combination to change the shortcut. If it's already taken, the previous shortcut stays active. Close the window to keep Spotlite running in the background, or choose **Quit Spotlite** to exit.

## Using the palette

Press **⌥ Space**, type the first few letters of a tool, and press **Tab** or **Return**. The tool stays at the start of the input while you type your query. Press **Delete** in an empty field to go back one level.

| Tool | Try it |
| --- | --- |
| **Emoji** | Type `em`, press Tab, then search for `joy` or browse by category. Click an emoji or press Tab to see its name. Return copies the emoji and closes the palette. |
| **Random** | Pick **Password** and type `32` for a 32-character password. Choose **Name** and type `mm` for a Myanmar name, or choose **Number** and enter `10 500` for an inclusive range. |
| **Kill Port** | Type an exact port number or choose a listener with the arrows, a click, or Return. Check the PID and working directory, then press **⌘ Return** to request termination. |
| **Calculator** | Type `(1250 + 350) * 1.05` directly into the palette and press Return to copy `1680`. Percentages work as fractions, so `200 * 15%` gives `30`. |

<p align="center">
  <img src="docs/images/emoji.png" width="536" alt="Emoji browser with category shortcuts and a keyboard-navigable grid">
</p>

Random also generates UUIDs, example email addresses, placeholder text, and hex colors. Passwords use the system's secure random source. Spotlite stores your shortcut and up to ten recent emoji locally. Copied values go to the system clipboard. Spotlite marks passwords as sensitive, but clipboard managers that ignore this marker may still retain them.

Kill Port lists TCP listeners owned by your user account. A partial port number, a process name, or a port shared by several processes requires an explicit selection. Refreshing the list keeps the selection only if the same listener is still present. Before sending `SIGTERM`, Spotlite rechecks the listener and process identity. A process may ignore the signal or be restarted by a service manager. Press **⌘ R** to refresh the list.

### Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌥ Space | Show or hide the palette |
| ↑ ↓ | Move between results |
| ← → | Move across the emoji grid |
| Tab | Complete a tool or select an emoji |
| Return | Open a tool, copy a result, or select a port |
| ⌘ R | Regenerate values or refresh ports |
| ⌘ Return | Terminate the selected listener |
| ⌘ , | Open Preferences from the palette |
| Esc | Dismiss the palette or cancel shortcut recording |

## Development

Open `Package.swift` in Xcode or use Swift Package Manager from the project root.

```sh
swift test
SPOTLITE_TEST_WINDOW=1 swift test
```

The first command skips tests that open windows. The second runs the full suite in a logged-in macOS session. The port test uses Python 3 to start a temporary loopback listener and stops only that test process.

The app and window code live in [Sources/Spotlite](Sources/Spotlite). The calculator, emoji search, generators, and port management live in [Sources/SpotliteCore](Sources/SpotliteCore).

## License and data

Spotlite's code is available under the [MIT License](LICENSE).

The bundled emoji catalog combines [Unicode Emoji 17.0](https://www.unicode.org/Public/17.0.0/emoji/emoji-test.txt) with [English search keywords from CLDR 48](https://github.com/unicode-org/cldr/blob/release-48/common/annotations/en.xml). These data files are covered by the [Unicode License v3](Sources/SpotliteCore/Resources/UNICODE-LICENSE.txt). See [scripts/emoji_data.py](scripts/emoji_data.py) to regenerate the catalog. Emoji appearance depends on the fonts in your macOS version.
