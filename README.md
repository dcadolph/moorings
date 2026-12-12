<p align="center">
  <img src="moorings.jpg" alt="Three boats on moorings in a calm cove" width="100%">
</p>

<h1 align="center">moorings</h1>

<p align="center">
  <a href="https://macmoorings.com"><img src="https://img.shields.io/badge/macmoorings.com-Download_for_Mac-0a6c74?style=for-the-badge&logo=apple&logoColor=white" alt="macmoorings.com: Download for Mac"></a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-0a6c74" alt="License: Apache-2.0"></a>
  <img src="https://img.shields.io/badge/swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/platform-macOS_15+-lightgrey?logo=apple&logoColor=white" alt="Platform: macOS 15 or later">
</p>

https://github.com/user-attachments/assets/bc1d5b54-385f-4d38-a45f-492e0b1a6117

<p align="center"><sub>The video starts muted. Tap the speaker icon for sound.</sub></p>

A free window manager for every Mac. Snap windows with a key or a drag, and on an ultrawide, pin
your always-on apps to the edges. No ultrawide? Moorings anchors on your widest display instead.

A native menu bar app, signed and notarized, with a full set of window shortcuts, drag snapping,
tiling, saved layouts and profiles on every display, and up to four apps parked on the edges of an
ultrawide.
[FEATURES.md](FEATURES.md) lists everything you get.

## How moorings started

There are some windows I don't want to have to find. I just want them to be right there on the
screen, ready to go, no matter how much jumping around I'm doing in other apps or windows.

With a standard sized monitor, apps like Rectangle deliver everything you could reasonably want.
You only have enough space to anchor or park a persistent window, so the fact that Rectangle's
Todo mode only locks down one specified app or window is logical.

For an ultrawide user, the goal posts shift a bit. You still want Rectangle features like
setting your window widths, organizing your windows, snap shortcuts, and more. However, a single
Todo zone just doesn't cut it. For many people optimizing what they have on screen, both sides
of the ultrawide typically need to be parked apps or they go to waste.

Long story short, I created moorings because one Todo zone left half my ultrawide empty, I
wanted more flexibility, and I wanted the customization and the ability to tailor things
to my ultrawide way of working.

## Contents

- [How moorings started](#how-moorings-started)
- [Requirements](#requirements)
- [Install](#install)
- [Windows](#windows)
- [Quickstart](#quickstart)
- [Docs](#docs)
- [Moving from the Hammerspoon version](#moving-from-the-hammerspoon-version)
- [Coming from Rectangle](#coming-from-rectangle)
- [Building](#building)
- [Support](#support)
- [License](#license)

## Requirements

- macOS 15 Sequoia or later, on Apple silicon or Intel
- Accessibility permission for Moorings
- Any other window manager quit, since both would move windows

## Install

With Homebrew:

```sh
brew install --cask dcadolph/tap/moorings
```

Or download `moorings_vX.Y.Z_macos_universal.dmg` from the
[latest release](https://github.com/dcadolph/moorings/releases/latest), open it, and
double-click Moorings. After one okay it copies itself into Applications, starts from there,
ejects the disk image, and moves it to the Trash. Dragging Moorings onto Applications works too,
and then it asks once before trashing the disk image. The zip is still attached for scripts and
Homebrew. Both are signed with a Developer ID and notarized by Apple. `SHA256SUMS` on the release
lists their checksums and is signed through Sigstore by the release workflow, and each file
carries a build attestation. To check a download, run
`gh attestation verify moorings_vX.Y.Z_macos_universal.dmg --repo dcadolph/moorings`, or verify
the checksums with cosign:

```sh
cosign verify-blob SHA256SUMS --signature SHA256SUMS.sig --certificate SHA256SUMS.pem \
  --certificate-identity-regexp '^https://github.com/dcadolph/moorings/\.github/workflows/release\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
shasum -a 256 -c SHA256SUMS --ignore-missing
```

Open Moorings. A small sailboat appears in the menu bar. The first time, a banner asks for
Accessibility access: click it, turn on Moorings in Privacy & Security, and the sailboat is
ready. Until then the sailboat shows a warning sign and the menu's first entry opens the same
settings page. Nothing needs a restart after the grant.

With Install updates automatically on, Moorings downloads, verifies and installs new releases
itself. To update by hand, take the offer at the top of the menu, or run
`brew upgrade --cask moorings`. To uninstall, quit Moorings and run
`brew uninstall --cask moorings`, or drag it to the Trash.

Moorings stays off the Mac App Store because store apps must run in Apple's sandbox, and a
sandboxed build of Moorings could not move other apps' windows. Mac builds come signed and notarized, Windows builds come as a zip,
and both are attached to every release here, free.

## Windows

An early Windows build holds apps in the side strips of an ultrawide the same way, and on your
widest display when no ultrawide is attached. It runs on Windows 11 and lives in the notification
area.

- Anchor an app from the tray menu to Left top, Left bottom, Right top or Right bottom, and its
  window stays in that strip. The slot's folder opens again after each change, and an app that does
  not fit asks first, offering only the answers that work, as on the Mac.
- Any other window that lands on a strip goes back into the channel. A held window moved by hand
  is released, kept out of the other side's strip, and Ctrl+Alt+Backspace puts it back.
- Most of the Mac's default keymap on Ctrl+Alt: Ctrl+Alt+Left gives a window the channel's left
  half, and Ctrl+Alt+Enter lifts a held window over the channel.
- On a keyboard layout with AltGr, such as German or Polish, AltGr still types its characters,
  so AltGr+E types the euro sign or ę. Left Ctrl with left Alt runs the shortcut while left Alt
  is held, so a macro tool that sends the whole chord at once types the character instead. A
  window run as administrator is the exception: Windows drops what Moorings types into it, so
  the character is lost there. A shortcut on a key that AltGr makes a dead key on any installed
  layout is left unbound. Save a report lists both.
- Without an ultrawide, one anchored side takes half of the display. Both sides take a third each
  when the display is at least 1920 wide at its scale, and on a narrower one the right side waits
  in the channel.
- Stash parks a window at a screen edge with a sliver showing, by its action or a drag to the edge
  with the Windows key held. Resting the pointer on the sliver slides it out, and moving away slides
  it back. Unstash all windows is in the tray menu, and quitting puts every stashed window back.
- Organize and Channel in the tray menu tile, cascade, mirror and cycle the free windows, fit the
  channel's windows, and line up the front two or three, with Undo tidy to put them back. The stack
  badge counts windows stacked on one corner when `stacking.badge` is on in the settings file.
- With a window filling the channel in front, Ctrl+Left and Ctrl+Right walk the channel's windows.
  Everywhere else they move by a word as usual, from the moment another window comes to the front.
- Tiling in the tray menu keeps the free windows of each display in a tall, tall right, wide,
  columns, rows, BSP, three column, widescreen tall, two pane or fullscreen layout as windows open
  and close, as on the Mac. A window you drag, resize or move with an action floats until you choose
  a layout again.
- Workspaces in the tray menu save where every free window sits and put them back on Recall. A
  workspace tied to the displays attached now comes back by itself when they are plugged in again,
  and it can open the apps that are not running. App rules in the settings file place an app's
  first window when it starts.
- Windows minimizes the windows of a monitor you unplug. Moorings shows them again on a monitor
  that stays, without taking the focus, with anchored apps on their strips, and puts them back
  where they were when the monitor returns. It does so even when "Minimize windows when a monitor
  is disconnected" is on in Settings, since that is the default and Moorings cannot tell it from
  a choice. A window you minimized before the unplug stays minimized.
- Profiles in the tray menu switch the shortcuts, sizes, snapping and app rules at once, as on the
  Mac. Import settings file reads a file exported from Moorings on a Mac or Windows, and Export
  settings file writes one either can import.
- Pause and Launch at login are in the tray menu, and so are strip widths on an ultrawide.
- Shared edge resize, as on the Mac: name its keys under `overlay.edgeResize` in the settings
  file, such as `["ctrl", "alt"]`, then hold them and drag an edge windows share, and every window
  along that line resizes as one divider. Off until keys are named. Anchored windows stay put.
- Custom sizes from the settings file show in a Custom sizes folder in the tray menu, and the gap
  applies to them as on the Mac. A shortcut set for `show-menu` opens the tray menu at the
  pointer, and the window in front keeps the foreground once the menu closes.
- Settings live in `%APPDATA%\Moorings\choices.json`. Open settings file in the tray menu opens
  it, and Moorings reads it again when it changes or on Reload settings, so shortcuts and chains
  edited there take hold without a restart.
- Moorings keeps a log in `%LOCALAPPDATA%\Moorings\moorings.log`. Save a report in the tray menu
  writes one text file to the desktop with the version, the monitors, the shortcuts it could not
  bind and why, the settings, and the end of the log.
- When a newer release is out, the tray menu offers it at the top.

Download `moorings_windows_x64.zip` from the
[latest release](https://github.com/dcadolph/moorings/releases/latest). Unzip it, keep the files
together, and run `MooringsWin.exe`. The build is not signed yet, so SmartScreen may ask once:
click More info, then Run anyway. The `README-windows.txt` inside walks through the first run.

## Quickstart

1. Click the app you want on an edge, open the Moorings menu, choose **Anchor** *app*, and pick a
   slot. Its window moves to that edge and stays there.
2. Press Control-Option-Left in any other window. It takes the left half of the channel, the
   open middle of the ultrawide, or of the whole screen on any other display. Press again for two
   thirds and one third.
3. Drag a window to a screen edge. A footprint shows where it lands. Let go to snap it.
4. Click an anchored window's green button to lift it over the channel. Click again to lower it.

## Light on your Mac

As light as Rectangle on each action: the same 2.6 ms of CPU, a tenth of Loop's, and less memory
than either. Measured side by side with Rectangle 2.0.4 and Loop 1.4.2 on an M1 Max:

| Measure        | Moorings | Rectangle | Loop     |
| -------------- | -------- | --------- | -------- |
| CPU per action | 2.6 ms   | 2.6 ms    | 25 ms    |
| Memory         | 22 MB    | 27 MB     | 55 MB    |
| Idle, 2 min    | 0.0234 s | 0.0052 s  | 0.0112 s |

Moorings holds anchored apps and the channel on every action and still matches Rectangle, which
moves one window and stops. Watching every window costs more over a working desk: about 1.3 s of
CPU in a scripted two minutes, against about 0.1 s for each of the others. At rest it runs no layout
work and uses 0.02 percent of one core. The release gate holds it at or under Rectangle's CPU per
action. Method in [COMPARISON.md](COMPARISON.md#energy).

## Docs

How Moorings compares with every other Mac window manager, row by row with a check for each: [COMPARISON.md](COMPARISON.md).

### Menu

The menu rebuilds each time it opens. From the top: an update offer when one is waiting, the
Pause Moorings toggle (Resume Moorings while paused), Re-moor now,
Anchor the front app, or Move to another slot and Unanchor while it is anchored, Cast off this window, a Re-moor entry for each released app,
then the Anchored apps, Window, Lift, Workspaces, Profiles, Widths and Heights folders, Settings,
Start Moorings at login, Check for Updates…, Check for updates automatically, Install updates
automatically, Tip the harbormaster, and Quit. Quit pulls the sailboat under the water before
Moorings exits, unless Reduce Motion is on.

### Window actions

Every action works on the front window. On the ultrawide it works inside the channel, and on any
other display inside the usable screen. Left and right halves cycle through 1/2, 2/3 and 1/3 on
repeat presses, and the first and last thirds step across the three thirds. The Window folder
lists every action with its shortcut, so it doubles as a cheat sheet. The default keymap:

| Action&nbsp;              | Shortcut&nbsp;  | In plain English&nbsp;                           |
|---------------------------|-----------------|--------------------------------------------------|
| Left, right half          | ⌃⌥← ⌃⌥→         | Control + Option + Left Arrow or Right Arrow     |
| Top, bottom half          | ⌃⌥↑ ⌃⌥↓         | Control + Option + Up Arrow or Down Arrow        |
| Quarters                  | ⌃⌥U ⌃⌥I ⌃⌥J ⌃⌥K | Control + Option + U, I, J or K                  |
| First, center, last third | ⌃⌥D ⌃⌥F ⌃⌥G     | Control + Option + D, F or G                     |
| Two thirds                | ⌃⌥E ⌃⌥R ⌃⌥T     | Control + Option + E, R or T                     |
| Maximize                  | ⌃⌥↩             | Control + Option + Return                        |
| Maximize height           | ⌃⌥⇧↑            | Control + Option + Shift + Up Arrow              |
| Center                    | ⌃⌥C             | Control + Option + C                             |
| Larger, smaller           | ⌃⌥= ⌃⌥-         | Control + Option + Equals or Minus               |
| Restore                   | ⌃⌥⌫             | Control + Option + Delete                        |
| Previous, next display    | ⌃⌥⌘← ⌃⌥⌘→       | Control + Option + Command + Left or Right Arrow |
| Cycle slot windows        | ⌃⌥⌘↓ ⌃⌥⌘↑       | Control + Option + Command + Down or Up Arrow    |
| Fit channel               | ⌃⌥⌘T            | Control + Option + Command + T                   |
| Fill channel with all     | ⌃⌥⌘↩            | Control + Option + Command + Return              |
| Cycle channel windows     | ⌃← ⌃→           | Control + Left or Right, while a fill is up      |

Window > Keymap switches to another preset, or to None to start from a blank slate. Fourths, sixths, eighths, ninths, twelfths,
sixteenths, vertical thirds, sixths and eighths, corner thirds, almost maximize, center
prominently and the move actions have no key until you record one in Settings.

Window > Displays sends the front window to display one through nine, counted left to right with a
row of displays above another counted first. Specified sizes it to 1680 by 1050 points unless you
change it, centered and shrunk to fit, and Remember size makes the front window's size the specified
size. Window > One axis makes it wider, narrower, taller or shorter in 30 point steps, or doubles or
halves one side toward the edge you pick. The side names such as `left-side` and `center-section`
are aliases of the halves. On an anchored window, Maximize lifts it and Restore puts it back in its
slot. Window > Ignore shortcuts in *app* turns the shortcuts off while that app is in front, so its
own keys work.

Window > Size and move also moves the window to an edge, a corner or the center without resizing
it. Undo move and Redo move step a window back through its last ten moves by Moorings and forward
again, and each window keeps its own history.

Window > Arrow mode has four actions that read where the window is. Left and right take a half,
then step across quarters and on to the next display. Up maximizes a free window or moves a half
or quarter up a step. Down restores a maximized window, steps a half or quarter down, or
minimizes a free one. Window > Keymap > Windows puts them on Control-Option arrows. Fill left and
Fill right grow the window sideways to the next window or the edge of the area and keep its far
edge.

Window > Front app brings the app's next or previous window forward, minimizes or closes the
front window, or minimizes or closes every other window of the app. Anchored windows stay put.

### Links

Scripts, launchers and Stream Decks can drive Moorings with links:

```sh
open "moorings://action?name=left-half"
open "moorings://workspace?name=Desk"
open "moorings://settings"
open "moorings://banner?text=hello"
open "moorings://status"
open "moorings://selftest"
```

Shortcuts can run any action too. Run Moorings Action takes an action name and offers the list,
chains, workspaces and profiles included, so a shortcut, Spotlight or Siri can move a window.

Links refuse `close-window` and `close-others`, and any chain with either as a step. Those run
only from shortcuts and the menu.

`status` writes the screens, slots and every window Moorings sees to the unified log under the
`com.dcadolph.moorings` subsystem.

### Custom sizes, gap, buttons and chains

Settings > Sizes adds sizes as shares of the area: x and y place the top left corner, w and h set
the size, from 0 to 1. Each size can take a shortcut and shows in Window > Custom sizes. Window >
Gap leaves 4 to 16 points around each window an action places, and Settings > Layout sets any gap
up to 100. Settings > Layout > Mouse buttons binds the middle, back, forward and sixth buttons to
any action. Settings > Layout > Title bar buttons binds a click on the red, yellow or green button,
plain or with Shift, Option or Command, to any action. A click you leave unbound keeps the
button's own behavior. Option-click on the green button starts bound to fill-slot, which turns an
anchored app's cover of its slot on and off.

Settings > Menu builds chains: a named list of actions that runs one step per press on the same
window, and stops on the last step or loops back to the first. A chain takes its own shortcut,
mouse button and menu entry. The same tab pins actions to the top of the Window folder and hides
the ones you never use. The `show-menu` action opens the Moorings menu under the pointer, from a
shortcut or a mouse button, without bringing Moorings to the front.

### Behavior choices

Settings > Behavior sets each of these, and the JSON file Settings exports keeps them under
`settings.behavior`.

- `subsequentExecution`: what pressing the same shortcut again does. `cycle-sizes` (the default)
  steps a half through 1/2, 2/3 and 1/3. `traverse-displays` sends a right half on to the next
  display as its left half, and a left half to the previous display as its right half.
  `traverse-and-cycle` does that until it would wrap, then cycles sizes.
  `cycle-displays` places the same action on the next display, `cycle-quadrants` steps a corner
  across the four quarters, `switch-sides` flips a half to the other side, and `none` stays put.
- `screenEdgeGapTop`, `screenEdgeGapBottom`, `screenEdgeGapLeft`, `screenEdgeGapRight` and
  `screenEdgeGapTopNotch` keep points free at the screen edges. `gapsOnMainOnly` limits them to the
  main display and `applyGapsToMaximize` set to false lets maximize ignore them.
- `stageSize` is the width the Stage Manager strip takes when it shows, and
  `alwaysAccountForStage` keeps it free even when it does not. On the ultrawide the strip only
  comes off a channel that reaches the screen edge.
- `enhancedUI` turns an app's Enhanced UI off while an action or a drag snap moves its window, so
  apps such as Slack land on the exact frame. `automatic` (the default) turns it back on afterward except in Chromium
  browsers.
- `moveCursor` moves the pointer to the middle of a window that a shortcut, the menu or a link
  moved.
- `unsnapRestore` (on by default) gives a window that a shortcut, the menu or a drag snap placed
  its earlier size back as soon as you drag it away, with the window kept under the pointer.
- `doubleClickTitleBar` (off by default) maximizes a window when you double-click its title bar,
  and restores it when the window still sits where that maximize put it. It works only when System
  Settings > Desktop & Dock > Double-click a window's title bar is set to Do Nothing, so macOS and
  Moorings never both act. `doubleClickIgnoredApps` lists bundle ids it leaves alone.
- `hideMenuBarIcon` hides the icon. Open Moorings again to reach Settings.
- `screensOrderedByX` orders displays for the display actions: `y-then-min-x` (the default),
  `min-x` or `mid-x`.
- `specifiedWidth` and `specifiedHeight` set the Specified size in points.
- `almostMaximizeWidth` and `almostMaximizeHeight` (90% by default) are the share of the area Almost
  maximize fills, from 30% to 100%. Import from Rectangle carries its own over.
- `sizeStep` (30 points by default) is how far Larger, Smaller and the one-axis steps move each
  edge. It stands in for Rectangle's `sizeOffset`.
- `centeredDirectionalMove` (on by default) makes Move left, right, up and down also center the
  window on the other axis. Off, a move keeps the other axis where it is, as Rectangle does by
  default.
- `repeatedMaximizeRestores` makes Maximize pressed again restore the window, while it still sits
  where that maximize put it.
- `centerHalfCycles` steps Center half through 1/2, 2/3 and 1/3 on repeat presses, as the sides do.
- `halvesPreserveOtherAxis` keeps the window's height and top on a left or right half, and its width
  and left edge on a top or bottom half.
- `minimumWindowWidth` and `minimumWindowHeight` (25% by default) are the smallest share of the area
  Smaller, the one-axis Smaller and the Halve actions shrink a window to.
- `animate` (off by default, experimental) slides a window a shortcut, the menu or a link moves
  over 150 ms instead of jumping. Drag snap, anchors, push back and lift never animate, and the
  last write always lands on the exact frame.

### Throw, grid and hover

Settings > Behavior > Throw with a held key picks Right Option, Right Command, Right Control or
Fn. Hold it and move the pointer. A short move toward a side or corner picks a half or a quarter,
a longer one picks thirds, sixths, maximize or center, and a footprint shows where the window
will land. Let go and the window that was under the pointer goes there, focused or not. Arrow
keys switch to a grid of cells instead, Shift-arrows grow the pick, Return applies it and Escape
cancels. It is off until you pick a key.

Window > Size and move > Grid lays a grid of cells over the front window's area. Drag across the
cells you want, or click one, and the window fills them. Arrow keys and Return work too, and
Escape or a click off the grid puts it away. Grid uses the size set in Settings > Behavior, and an
action named like `grid:8x6` has its own.

Settings > Behavior > Move and resize by hovering takes two sets of keys. Hold the move keys and the
window under the pointer follows it, no click needed. Hold the resize keys and it grows and shrinks
from its nearest corner. The same section takes keys for shared edge resize: hold them and drag an
edge windows share, and every window along that line resizes as one divider, such as all four panes
of a grid. All three are off until you pick keys, and anchored windows stay put.

### Stash

Window > Stash parks the front window at the left, right or bottom edge with a sliver showing.
Dragging a window to one of those edges with Command held does the same. Rest the pointer on the
sliver and the window slides out, move away and it slides back. Click in it, or choose Stash
again, to end the stash, and Unstash all brings every parked window back. An edge another display
touches is skipped, and on the ultrawide so is a side with anchored apps. Parked windows go back
when Moorings quits.

### Organize

The Channel folder at the top of the menu arranges every free window in the channel at once.
Fit channel (⌃⌥⌘T) lays them out by how many there are: one fills the channel, two take halves,
three and five give the front window a column twice as tall as the others, four make a two by
two grid, and more make a grid whose cells keep a window's shape. The front window always gets
the biggest place, so click another window and press it again to give that one the place. Fill
channel with all (⌃⌥⌘↩) makes every channel window fill the channel with the front one on top,
and Control-Left and Right then walk them. Tidy 2 or 3 front windows lines up just the front
two or three side by side. Stashed and cast-off windows stay where they are. Undo tidy puts back
every window a fill, fit, tidy or action moved.

Window > Organize tiles the free windows on the front window's display in columns, rows or a
grid, tiles one app's windows in a grid, cascades them all or one app's, cycles the windows
stacked at the front window's corner, and mirrors them left to right. Windows are stacked when their top-left corners sit together, within one overlap offset
step of each other, whatever their size. With Settings > Behavior > Show how many windows are
stacked on, resting the pointer at a window's top-left corner shows the count at its top-right
corner, and moving the pointer hides it.

Window > Tiling keeps the free windows of each display in a tall, tall right, wide, columns, rows,
BSP, three column, widescreen tall, two pane or fullscreen layout as windows open and close, inside
the channel on the ultrawide. A window you drag, resize or move with an action floats until you
choose a layout again, and the others stay put. Grow main and Shrink main change the main window's
share, and the focus and swap actions reach the window to the left, right, above or below, with
tiling on or off. Tiling actions have no keys until you record them.

### Workspaces

Display memory needs no workspace. Moorings remembers where every free window sat on each set of
displays it has seen. When a set comes back, after a monitor is plugged in again or the displays
wake, it waits a moment for the displays to settle and puts each free window back where it sat,
including windows macOS moved to another screen while the display was gone. A window you dragged or
placed with an action in the meantime stays where you put it. A workspace tied to that set, or one
marked to come back on any display change, recalls in its place.

Workspaces > Save workspace stores the slots, widths, heights and the frame of every free window
under a name. Recall puts it back, matching windows by app and title. A window saved on a display
that is no longer attached comes back on the main screen, in proportion to where it sat. Recall
with these displays ties a workspace to the displays attached now, and plugging into that set
recalls it.

Settings > Workspaces has two switches per workspace. Open missing apps makes a recall open the apps
it names that are not running and place their windows once they show. Recall on any display change
brings it back whenever a display comes or goes. Make drop zones turns the windows the workspace
saved on a display other than the ultrawide into custom sizes with snap areas to match, so a window
dropped on one takes that saved window's place. Making them again replaces the ones the workspace
made before. App rules, on the same tab, name an app and an action, and the app's first window goes
there when it appears.

### Profiles

Profiles > Save current as profile stores the shortcuts, keymap, custom sizes, gap, snapping,
behavior, stacking, chains, menu, app rules, mouse buttons and title bar clicks under a
name. Switching to it, from the menu, a shortcut or `moorings://action?name=profile:<name>`, puts
them back and recalls the workspaces it groups, in order. Settings > Workspaces renames a profile,
picks its workspaces, records its shortcut, and saves the current settings into it. Anchored apps
and strip sizes belong to the desk, so a profile never moves them.

### Settings window

Open it from the menu, or open Moorings again while it runs. It records shortcuts, edits custom
sizes, renames and ties workspaces, picks the keymap, snap areas, gap, mouse buttons and fullscreen
handling, and exports or imports every choice as one JSON file. Imported workspaces
come back untied, since the file may come from another desk. Restore defaults, under the tabs,
asks once and then puts shortcuts, snapping and behavior back to their defaults.
Anchored apps, strip sizes, ignored apps, custom sizes and workspaces stay.

### Snap by dragging

Drag a window to an edge or corner of any display and a footprint shows where it lands. Edges
give halves, corners quarters, the top edge maximizes, and the bottom edge gives thirds. On the
ultrawide the strips stand in for the screen edges. Hold Option while dropping a window on a
strip to anchor its app in that slot, or to move an anchored app there. Window > Snap windows by dragging turns it off.

Settings > Snapping changes the map on every display but the ultrawide: the action for each edge
and corner on landscape and portrait displays, areas that never snap, keys that must be held to
snap, edge margins and corner sizes. The keys to hold apply on the ultrawide too. It also styles
the footprint (fill opacity, border, color, fade) and can add a haptic tap on a Force Touch
trackpad as the footprint moves to a new zone.

Custom areas map any part of a display, as shares from 0 to 1, to an action or a size of your
own, and they come before the edges. The snap panel, once turned on, appears when you pause for a
moment while dragging: a row of targets above the pointer, each drawn as the part of the screen
it fills. Drop the window on one to apply it. Settings > Snapping picks and orders the targets.
Custom areas work on every display but the ultrawide, where the strips keep their zones. The
panel works everywhere.

### Anchored apps

An ultrawide has four slots, a top and bottom on each side. A slot holds up to three apps, side by
side across the slot in the order Anchored apps lists them, or top to bottom when the slot is taller
than wide. Swap with another app, or Move left and right (up and down when stacked), to change the
order. An app that will not shrink to its share keeps its size and the others share the rest.
Moorings learns each app's smallest and largest size as it places it and keeps them across
relaunches. A slot alone on its side takes the full height. A side with nothing anchored gives its
width to the channel. Widths and Heights set the strip widths and the split between rows, with
presets. Anchored apps that are not running open in the background at launch. Unanchor all, at the
bottom of a slot's menu, empties it, and the menu stays open while you anchor and unanchor.

To move an anchored app to another slot, pick Move to and the slot in its menu, or in the front
app's entry at the top of the Moorings menu, or hold Option and drop its window on that slot's
strip. It stays anchored the whole time, still covers if it covered, and gets the same question as
anchoring when it does not fit. The Windows tray lists Move entries in each slot's folder.

Before anchoring an app, Moorings tries it at the size its tile would be. When it will
not fit, a question says what it needs and what the slot has, such as "Wyze needs 788 x 816. Top
left has 462 x 705 beside iTerm and Bitwarden.", and offers only the answers that work: Move to a
slot where it fits, Replace an app whose place would make room, Cover the slot, or Make room by
widening the strip, moving the row line, or both, which names how narrow the middle gets and how
short the other row gets. The row line moves only when the other row's apps still fit and it keeps
at least 320 points. When only the row line has to move and every app on that side has a known
width, a second Make room also narrows the strip to what they need, naming its old and new width
and how much the middle grows. Return never picks it. Return picks a Cover that fits first, then a
Make room that only moves the row line and leaves it between 40 and 60 percent, then Move. Cancel
anchors nothing. Windows asks the same question in the tray.

A cover takes the whole slot over the slot's other apps. Clicking one of them sends the cover to
the Dock, and switching to its app brings it back, even after you minimize it yourself. Cycle slot
windows walks the whole slot when it has a cover, the tiles and then the cover. Cover the slot in
the app's menu, or Option-click on its green button, turns it on and off.

When a slot cannot fit all its apps, such as after a display change, Moorings tiles the ones that
fit, in order, and minimizes the rest until there is room again. Their rows say "in the Dock".
Bring one up from the Dock, with Command-Tab, or with Show in its menu, and it stays up over the
slot until you click an anchored app it covers. Then it goes back to the Dock, and the first time
a message says how to bring it back. Drag it somewhere else and it stays there and comes back to
that spot next time. Back to its corner forgets the spot. When room opens it moves into its tile
by itself. Moorings remembers what is up and what is in the Dock across its own restart.

When an anchored app quits, its strip stays empty and the channel keeps its width, so no other
window moves. A window you drag into the empty strip stays there. When the app opens again it
takes its strip back, and a window in the strip moves into the channel.

With no ultrawide attached, Moorings anchors on the widest display instead, the main one on a tie.
One anchored side takes half of it. Both sides take a third each on a display at least 1920 points
wide. On a narrower one, such as a laptop, the left side holds and the right side's apps stay in
the channel, with one message that says so. On a display that is not an ultrawide, a side whose
anchored apps are all closed gives its width to the channel until one opens. Widths and Adjust strips belong to the ultrawide and
are hidden on other displays, and the widths you set there are kept for it. With nothing anchored,
a normal display behaves like any other.

An ultrawide split between two computers, often called picture by picture, shows your Mac only its
share, and Moorings anchors on that share like any other display. Tie one workspace to the whole
panel and one to the split, and each puts the windows back when the monitor switches. Some
monitors keep the whole panel's mode after the switch, so pick the share's resolution once in
System Settings > Displays. Half of a 3440 by 1440 panel is 1720 points wide, narrower than a
16 inch MacBook Pro at its default 1728 points, so the anchors go to the laptop unless its lid is
closed or it uses a larger text size. Picture in picture is not supported, since the Mac still
sees the whole panel.

Adjust strips, in either menu, a bindable shortcut action named adjust-strips, opens an editor
over the ultrawide. Each inner strip edge has a drag bar, arrows and a typed percent field, and
each strip's row line has up and down arrows and a field. Arrow keys step 1 percent and Shift
steps 5. Tab moves between fields, Return keeps the changes and Escape puts back the widths and
heights from when it opened. The arrows, Return and Escape reach the editor whichever app is in
front, and go back to your apps when it closes. Windows move live. Typed values clamp so a strip
never goes narrower than its app's minimum and the channel keeps its minimum share. Settings,
Layout, has a Strips section with number fields for left width, right width and each side's top
row.

An app that will not shrink to its strip keeps its own width, and its strip grows to fit. Widths
names the app and disables the presets that would squeeze it.

### Lift and release

Click an anchored window's green button, or use the Lift folder, to lift it over its strip and the
channel at full height. Click again to lower it. Drag an anchored window away, move it with a
keyboard shortcut, or tile it with macOS's own tiling, and Moorings lets it go, with a banner that
says to click its green button or press Restore. An app that nudges its own window a few points
stays anchored and is put back. The Re-moor entry and Re-moor now also bring it back. A window let
go this way can cover its own strip and the channel but not the other side's strip. Drag it over
and it comes back to that strip's edge.

### The channel

A free window that strays into a strip is pushed back, and one too wide is narrowed and grows
back when the channel widens. Cast off this window lets one window cover the strips until it
closes or you click again. A free window's green button fills the channel, and a second click
puts it back. Native fullscreen on the ultrawide fills the channel instead. On an anchored app it
stays fullscreen, so a video can take the whole screen, and the app returns to its slot when it
leaves fullscreen. The Lift folder has a switch for each.

While a window fills the channel, Control-Left and Right walk the channel's windows, and each
fills as it comes forward. Anywhere else those keys are macOS's own, and they return to macOS a
moment after a fill ends. Up and Down walk a slot, Left and Right walk the channel. The same
actions are in the Channel folder as Cycle channel windows and Cycle channel windows backward
(cycle-channel-windows), and you can bind them to any shortcut. Turn the keys off in Settings >
Lift.

### Guards

Nothing moves while the mouse button is down. A window that keeps fighting its place is left
alone for a minute. Pause Moorings freezes everything, including the shortcuts and the green
button. Moorings checks the layout when a window opens, closes or moves, when an app launches or hides,
and when displays change. No layout timer runs while nothing moves.

### Selftest

Run `make probe` in `mac/` once to build and register the probe, a plain window app made for
testing. Then leave a slot empty, keep your hands off the mouse, and open `moorings://selftest`.
Moorings anchors the probe in the empty slot, opens throwaway windows, checks each layout rule
against them, then puts your slots back and quits the probe. Each check logs PASS or FAIL, and a
banner gives the total.

`moorings://selftest?apps=com.tinyspeck.slackmacgap,org.videolan.vlc` checks other apps instead:
it moves, resizes, snaps and restores the front window of each, logs PASS or FAIL per case with
the app's version, and puts the window back. A resize the app holds at its own minimum size logs
MIN instead of FAIL.

## Moving from the Hammerspoon version

Versions before 1.5.0 ran inside Hammerspoon. To move over, run `moorings uninstall` and
`brew uninstall moorings`, then install the cask. Slots, widths and choices start fresh. Choose
your anchored apps once from the menu.

## Coming from Rectangle

Quit the old app first so the two do not fight over the same keys. Settings > General > Import
from Rectangle brings over your shortcuts, gaps, snapping and behavior choices, and asks before
it applies them. The default keymap matches the old one. Links and scripts keep the same action
names and need the `moorings://action?name=<action>` URL. [COMPARISON.md](COMPARISON.md) lists
every feature with the check behind it.

## Building

The code is three Swift packages. `core/` is MooringsCore, with three libraries. MooringsCore holds
the pure logic: geometry, snapping, actions, anchors and pacing. MooringsEngine holds the seven
platform protocols (WindowStore, ScreenSource, OverlayView, Notifier, Clock, Scheduler and
ChoicesStore) and the code that runs on them: DragFollower, ActionRunner, PassLoop, the
organizer and stack badge, the stasher, the tiler, workspaces, the throw overlay, the grid picker
and the hover mover.
MooringsTesting holds a fake for every protocol and the contract suites, in plain Swift with no
XCTest. `mac/` is the Mac app, with the release build, Makefile and Info.plist. `windows/` is
MooringsWin, the Windows app, built only on Windows. Both apps depend on `core/`.

Run `swift test` in `core/` for the core tests, the engine tests on the fakes and the contract
suites on the fakes. Run `swift build` in `mac/` to build the app, and `make app` or `make zip` to
bundle it.

Run `make probe`, then `swift test` in `mac/` for the contract suites on the Mac adapters against
real probe windows. The shell or test host needs Accessibility access (System Settings, Privacy and Security,
Accessibility). Without it the suites skip and print a line saying so. The suites move real windows
while they run, so do not use the Mac until they finish. GitHub's macOS runner has the grant, so CI
runs them too.

The Windows contract has no test target. It runs on GitHub's Windows runner on every push as
`MooringsWin.exe --probe contracts`, against stand-in windows the exe opens, next to the other
probes in the windows workflow.

## Support

moorings is free and will stay free. If I ever stop maintaining it, I'll archive it, and the code
stays open.

## License

Apache-2.0. See `LICENSE`.
