# What you get

Moorings is a free, native menu bar app for macOS 15 or later, signed and notarized. Everything
here works on any display unless it says ultrawide. The [README](README.md) has the details for
each part.

## Window actions on every display

- A full keymap out of the box: left and right halves that cycle through 1/2, 2/3 and 1/3,
  quarters, thirds, two thirds, maximize, maximize height, center, larger, smaller, restore, and
  previous and next display. Other presets are one menu choice away, and None starts from a blank slate.
- Arrow mode: four arrow actions that read where the window is. Left and right take a half, then
  step across quarters and on to the next display. Up maximizes a free window or moves a half or
  quarter up a step. Down restores a maximized window, steps a half or quarter down, or minimizes
  a free one. The Windows keymap puts them on Control-Option arrows.
- Fill left and fill right grow the window sideways to the next window or the edge of the area,
  keeping its far edge.
- Front app windows: bring the next or previous window forward, minimize or close the front
  window, and minimize or close every other window of the app while anchored windows stay put.
- Display one to nine, and a specified size of 1680 by 1050 points that you can change. Remember
  size makes the front window's size the specified size, so other windows can take it.
- Larger, smaller, double and halve on one axis, each toward the edge you pick.
- Fourths, sixths, eighths, ninths, twelfths, sixteenths, vertical thirds, sixths and eighths,
  corner thirds, almost maximize and center prominently in the Window folder, each ready for a
  key of your choice.
- Your own sizes, as shares of the screen, each with its own shortcut.
- A gap around and between the windows an action places.
- Any action from a link such as `moorings://action?name=left-half`, so a script, a launcher or a
  Stream Deck can run it, except `close-window` and `close-others`.
- Any action from Shortcuts: Run Moorings Action takes an action name and offers the list, so a
  shortcut, Spotlight or Siri can run it.
- Extra mouse buttons bound to actions.
- Clicks on the red, yellow and green buttons, plain or with Shift, Option or Command, bound to
  actions. Unbound clicks keep the button's own behavior.
- Shortcuts that switch off while an app you name is in front.
- Behavior choices: repeat presses that cycle sizes, traverse or cycle displays, cycle quadrants or
  switch sides, screen edge gaps, room for the Stage Manager strip, Enhanced UI handling, a cursor
  that follows the window, a hidden menu bar icon, display ordering, maximize again to restore,
  center half cycling, halves that keep the other axis, the smallest size a window shrinks to, how
  much of the area almost maximize fills, how far larger and smaller step, and whether a move to an
  edge centers on the other axis.
- An experimental switch that slides windows into place instead of jumping, off by default.
- Unsnap restore: dragging a placed window away gives it its earlier size back.
- Double-click a title bar to maximize or restore, with apps you name left alone.
- Chains: a named list of actions that runs one step per press on the same window, stopping on
  the last step or looping back to the first, with its own shortcut, mouse button and menu entry.
- The Moorings menu under the pointer, from a shortcut or a mouse button, without bringing
  Moorings to the front.
- Throw with a held key: pick Right Option, Right Command, Right Control or Fn in Settings >
  Behavior, hold it and move the pointer. A short move toward a side or corner picks a half or a
  quarter, a longer one picks thirds, sixths, maximize or center, and a footprint shows where the
  window will land. Letting go sends the window that was under the pointer there, focused or not.
  Arrow keys switch to a grid of cells instead, Shift-arrows grow the pick, and Return applies it.
  Off until you pick a key.
- The grid: the Grid action lays a grid of cells over the front window's area. Drag across the
  cells you want and let go, or click one cell, and the window fills them. Arrow keys and Return
  work too, and Escape or a click off the grid puts it away. Grid takes the size set in Settings >
  Behavior, and an action named like grid:8x6 has its own.
- Move and resize by hovering: pick the keys in Settings > Behavior, hold them and move the
  pointer, no click needed. The window under the pointer follows it, or with the resize keys it
  grows and shrinks from its nearest corner. Off until you pick keys. Anchored windows stay put.
- Shared edge resize: pick the keys in Settings > Behavior, hold them and drag an edge windows
  share, and every window along that line resizes as one divider, such as all four panes of a grid.
  Off until you pick keys. On Windows the keys go in the settings file.
- Undo move and Redo move step a window back through its last ten moves by moorings and forward
  again, each window on its own.
- Quick positions: move the front window to an edge, a corner or the center without resizing it.
- Stash: park a window at the left, right or bottom edge with a sliver showing, by the Stash
  action or by dragging it to the edge with Command held. Rest the pointer on the sliver and it
  slides out, move away and it slides back. Clicking it, or Stash again, ends the stash, and
  Unstash all brings every parked window back. An edge another display touches is skipped, and on
  the ultrawide a side with anchored apps is too. Parked windows go back when Moorings quits.

## Snap by dragging

- Drag a window to an edge or corner, see a footprint of where it lands, and let go to snap it.
- On the ultrawide, the strips stand in for the screen edges, and holding Option while dropping a
  window on a strip anchors its app there.
- Settings > Snapping picks the action for each edge and corner, separately for landscape and
  portrait displays, turns areas off, names keys that must be held to snap, and sets the edge
  margins and corner sizes. The strips on the ultrawide keep their own zones.
- The footprint's fill opacity, border width, color, fade and fade time are yours to set, and a
  haptic tap can mark each new zone.
- Custom areas: any part of a display, as shares from 0 to 1, mapped to any action or size of
  your own. They come before the edges, off the ultrawide. Make drop zones, in Settings >
  Workspaces, turns a workspace's windows off the ultrawide into areas, so a window dropped on one
  takes that window's place.
- The snap panel: pause for a moment while dragging and a row of targets appears above the
  pointer, each drawn as the part of the screen it fills. Drop the window on one to apply it.
  Pick and order the targets in Settings > Snapping. Off until you turn it on.

## Organize

- Tile columns, tile rows, tile all or one app, cascade all or one app, cycle stacked windows,
  cycle slot windows, and reverse.
- The Channel folder at the top of the menu: Fit channel (fit-channel, ⌃⌥⌘T) lays out every
  channel window at once by how many there are, halves for two, a two by two grid for four, and
  for three or five the front window gets a column twice as tall as the rest. Fill channel with
  all (fill-channel-with-all, ⌃⌥⌘↩) makes every channel window fill the channel.
- Cycle channel windows (cycle-channel-windows) walks the channel's windows, each filling as it
  comes forward. It is unbound by default, and Control-Left and Right do it while a window fills
  the channel.
- An optional badge counts the windows stacked at a corner when the pointer rests there, and
  cycle stacked windows walks the same windows.
- Tidy lines up the two or three front windows, and Undo tidy puts everything back. Organize
  and channel actions leave stashed and cast-off windows where they are.
- Tiling keeps the free windows of each display in a tall, tall right, wide, columns, rows, BSP,
  three column, widescreen tall, two pane or fullscreen layout as windows open and close, in the
  channel on the ultrawide. A window you drag, resize or move with an action floats until you choose
  a layout again. Grow or shrink the main window, and focus or swap the window to the left, right,
  above or below, with tiling on or off.

## Workspaces

- Display memory, with nothing to save: Moorings remembers where every free window sat on each set
  of displays. Unplug the portable monitor or let the monitors sleep, plug back in or wake, and
  every window goes back where it was, even when macOS piled it on another screen. A window you
  moved yourself while a display was away stays where you put it, and a workspace tied to that set
  recalls instead.
- Save the slots, widths, heights and the frame of every free window on every display under a
  name, then recall it from the menu, a shortcut or a link.
- Tie a workspace to a set of displays, and plugging into that setup recalls it. Mark one to come
  back on any display change.
- A window saved on a display that is no longer attached comes back on the main screen, placed in
  proportion to where it sat on the saved setup.
- Open missing apps: a recall opens the apps a workspace names that are not running, with the file
  or URL an imported settings file names, and places their windows once they show.
- App rules: name an app and an action, and its first window goes there when it appears.
- Profiles: save shortcuts, snapping, behavior, chains and menu under a name with a group of
  workspaces, and switch between them from the menu or a shortcut. Anchored apps stay put.

## Anchored apps

- Up to twelve apps held at the screen edges: a top and bottom slot on each side, each holding up
  to three apps side by side, with the open middle, the channel, left for everything else.
- The apps in a slot share it in the order chosen. Swap with, or Move left and right (up and down in
  a stacked slot), change it. An app that will not shrink to its share keeps its size and the others
  share the rest. Each app's smallest and largest size is learned and kept across relaunches.
- Anchoring tries the app at its tile size first. An app that does not fit gets a
  question with its sizes, offering only answers that work: Move to a slot where it fits, Replace an
  app, Cover the slot, or Make room by widening the strip, moving the row line, or both, with the
  middle's new width and the other row's new height. When only the row line has to move and every
  app on the side has a known width, a second Make room also narrows the strip to what they need and
  gives the middle the rest. Cancel anchors nothing.
- Cover the slot, or Option-click on an anchored window's green button: the app takes the whole slot
  over the others. Clicking one of them sends it to the Dock, and switching to it brings it back,
  even after Command-M. Cycle slot windows walks the tiles and then the cover.
- A slot that cannot fit all its apps tiles those that fit and minimizes the rest until there is
  room, shown as "in the Dock" in the menu. One you bring up, from the Dock, Command-Tab or Show,
  stays up until you click an anchored app it covers, with a one-time message saying how to bring it
  back. Drag it and it keeps that spot. Back to its corner forgets the spot. It moves into its tile
  when room opens, and what is up or down survives a Moorings restart.
- Move to another slot from the app's menu, the front app's entry, or an Option-drop on that slot's
  strip, without unanchoring. A cover stays a cover, and the fit question asks first when needed.
  The Windows tray lists Move entries in each slot's folder.
- Unanchor all empties a slot. The menu stays open while you anchor and unanchor.
- Nothing is anchored until you choose an app, so a first start moves no window. One message
  says how to anchor the first app.
- With no ultrawide attached, the widest display anchors. One side takes half of it, and both
  sides take a third each on a display at least 1920 points wide. On a laptop the left side holds
  and the right side's apps wait in the channel, with one message that says so. Widths and Adjust
  strips stay with the ultrawide, which keeps its own widths.
- Anchor *app* at the top of the menu holds the app you were just using.
- Width and height presets, with a label that says how wide the channel is. Widths holds a
  Presets folder with the built-ins and your own saved pairs. Heights keeps its taller and shorter
  items and per-side presets.
- Adjust strips opens an on-screen editor over the ultrawide. Drag each strip edge or row line,
  use the arrows or type a percent. Arrow keys step 1 percent and Shift steps 5. Tab moves between
  fields, Return keeps the changes and Escape puts back the widths and heights from when it opened.
  The arrows, Return and Escape reach it whichever app is in front, and go back when it closes.
  Windows move live. Typed values clamp so a strip never goes below its app's minimum and the
  channel keeps its minimum share. It is also a bindable shortcut action, adjust-strips.
- Settings, Layout, has a Strips section with number fields for left width, right width and each
  side's top row.
- Click an anchored window's green button to lift it over the channel at full height, and click
  again to lower it.
- Drag an anchored window away, move it with a keyboard shortcut, or tile it with macOS's own
  tiling, and Moorings lets it go, with a message that says how to bring it back. It can cover its
  own strip and the channel but never the other side's strip. An app that nudges its own window
  stays anchored and is put back.
- A slot holds every window of its app on the ultrawide, such as a second Finder or terminal
  window, stacked with the newest in front. Its row in Anchored apps says how many windows it
  holds. A half or a third on a slot window places it inside the slot, Restore gives it the whole
  slot back, and cycle slot windows (Control-Option-Command-Down, or Up to go back) brings the
  next one forward. Turn off "A slot holds all of an app's windows" in Settings, Behavior, to keep
  an anchored app's other windows in the channel instead. Open and save panels and sheets stay
  where they open.
- When Moorings starts, or the window a slot holds closes, the app's window already in that strip
  keeps the slot, so the window you see anchored stays put.
- An app with a minimum width keeps it, and its strip grows to fit.
- Anchored apps that are not running open in the background at launch.
- A side with nothing anchored gives its space to the channel.
- On an ultrawide, an anchored app that quits leaves its strip empty, so nothing else moves. A
  window you drag there stays, and the app takes the strip back when it opens again.

## The channel

- A free window that strays into a strip is pushed back. One that is too wide is narrowed and
  grows back when the channel widens.
- Cast off this window lets one window cover the strips, even an anchored app, until it closes
  or you click again.
- A free window's green button fills the channel, and a second click puts it back. Native
  fullscreen fills the channel instead of covering the anchored apps. An anchored app stays
  fullscreen, so a video can take the whole screen, and returns to its slot when it leaves
  fullscreen. Each kind of window has its own switch.
- While a window fills the channel, Control-Left and Right walk the channel's windows and each
  fills as it comes forward. Anywhere else the keys are macOS's, and they go back to macOS a
  moment after a fill ends. Up and Down walk a slot, Left and Right walk the channel. Settings >
  Lift turns it off.

## Settings window

- Record shortcuts, edit custom sizes, manage workspaces, bind mouse buttons, and pick the keymap,
  snapping, gap and fullscreen handling.
- A Behavior tab for repeat presses, minimum sizes, edge gaps, the pointer, the title bar and
  display order.
- A Menu tab to pin actions to the top of the Window folder, hide the ones you never use, and
  build chains.
- Export every choice to one JSON file and import it on another Mac.
- Restore defaults resets shortcuts, snapping and behavior, and keeps your anchored
  apps, sizes and workspaces.

## Out of sight

- One sailboat in the menu bar and no Dock icon.
- Pause Moorings freezes everything until Resume Moorings. While paused the sailboat's sails are
  lowered, the menu says nothing is held, and anchoring an app says it waits for Resume.
- Messages appear in a banner at the top right, not in macOS notifications, so there is no
  notification permission to grant.
- Quit Moorings from the menu and an octopus pulls the sailboat under the water. With Reduce
  Motion on it just quits.
- Start Moorings at login is one menu switch, and Settings > General says when macOS needs you
  to allow it in Login Items. Opening Moorings while it runs shows the settings window.
- Moorings checks for a new release every six hours, and when the menu opens an hour after the
  last check, and offers it at the top of the menu. Choosing the offer, or clicking the banner
  Check for Updates… shows, downloads the release, verifies its Apple signature and notarization,
  and restarts into it at once. A copy that cannot replace itself opens the release page instead.
  With Install updates automatically on, Moorings does the same on its own once the Mac has sat
  idle for 30 seconds, and choosing the ready line in the menu restarts into it now.
- Installs with `brew install --cask dcadolph/tap/moorings`, or from the signed and notarized dmg
  on each release. The release's `SHA256SUMS` is signed through Sigstore and every file carries a
  build attestation, so `gh attestation verify` or `cosign verify-blob` checks a download.
- `moorings://selftest` checks the layout against real probe windows, then puts your slots back.
- `moorings://selftest?apps=<bundle ids>` checks move, resize, snap and restore on other apps' windows.
  A resize the app holds at its own minimum size reads MIN instead of FAIL.
- The layout is checked when a window opens, closes or moves, when an app launches or hides, and
  when displays change. No layout timer runs while nothing moves.
- Nothing moves while the mouse button is down, and a window that keeps fighting its place is
  left alone for a minute.
- Without Accessibility access, a warning sign and one banner lead to the right settings page.
- Tip the harbormaster, below a separator just above Quit Moorings, opens the GitHub Sponsors
  page. Nothing asks for a tip.

## Coming from Rectangle

- Settings > General > Import from Rectangle brings over shortcuts, gaps, snapping and behavior
  choices, and asks before it applies them.
- The default keymap matches the old one.
- Links and scripts keep the same action names and need the `moorings://action?name=<action>`
  URL.
- [COMPARISON.md](COMPARISON.md) lists every feature with the check behind it.

<details>
<summary>Last call</summary>

You found the bar. It also serves the site's 404 page.

<img src="site/beach-bar.jpg" width="500" alt="Drawing of a beach bar under palm trees, two bartenders at the counter holding up drinks and a surfboard menu out front">

</details>
