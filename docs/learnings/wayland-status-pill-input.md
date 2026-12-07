[< Back to learnings](index.md)

# Wayland: the status pill's transparent window swallows clicks

A native-Wayland client cannot make part of its window click-through, so the
status pill's window (512x614 on GNOME) blocks hover and clicks over an area far larger
than the ~48x14 pill; the fix is to publish the pill's painted box in the window
title and let the GNOME extension clip the window to it.

```
renderer (linux-status-shape.js)  ->  document.title = "Status|x,y,w,h"
extension (wispr-flow-window-bridge) reads the title -> actor.set_clip(x,y,w,h)
```

## Symptom

An app or game behind the pill: its buttons under the pill's window do not
highlight and cannot be clicked, and a fullscreen game that loses focus to the
pill's window minimizes.

## What does not work

- Wispr's own approach: poll the pixel under the cursor and toggle
  `setIgnoreMouseEvents`. The poll is blind on native Wayland (see
  "Electron 43 made the pill deaf" below), and up to Electron 42 the call
  did nothing there anyway.
- `BrowserWindow.setShape(rects)`. Electron 42 accepts the call, but the
  compositor's pointer pick at a point outside the rects still returns the
  window. Measured in an isolated headless GNOME Shell: before and after
  `setShape`, `global.stage.get_actor_at_pos()` at an empty point of the window
  returned the window both times.
- Resizing the window to the pill. It is `resizable:false`, so Mutter clamps it,
  and the hover UI (toolbar, tooltips) and the toasts above the pill need the
  room. `linux-status-compact.sh` still shrinks it to 200x110 outside GNOME,
  where there is no clip, and those get cut off there.

## What works

`Clutter.Actor.set_clip()` on the window actor restricts both painting and
pointer picking to that rectangle. Points inside it hit the window; points
outside fall through to whatever is beneath. Removing the clip restores the old
behaviour. On the same GNOME 50.1 / mutter 18 test, the clip on the window actor
alone was enough.

The compositor cannot see the DOM, so the renderer tells it. The window title is
the one channel a Wayland client has to the compositor with no new protocol and
no preload/IPC change. The status page sets `document.title="Status"` once at
startup and never again, and the app reads that window's title only for logs and
process stats (it tells the status window apart by object, not by title), so the
title is free to carry the box.

## The title format

The title is a contract between the two repos: `linux-status-shape.js` here
writes it, and `STATUS_TITLE_RE` in the helper's
`src/backend/gnome_extension/extension.js` parses it. Change both together.

```
Status|x,y,w,h
```

`x,y,w,h` are integers in CSS pixels, relative to the window's top-left corner:
the painted box plus a 6px pad, clamped to the window. A bare `Status` (an
unpatched app, or before the first measurement) means no box, and the extension
leaves the window unclipped. The extension also recognises the pill by this
title, with or without a box, so the `Status` prefix must stay.

## What "painted" means

It mirrors Wispr's own hit test, where any pixel with alpha > 0 captures input,
including its alpha `0.004` hit-area elements. The snippet takes the union of
visible, non-zero-size elements that have a background, image, shadow, border,
text or pseudo-element content, whose opacity chain is not ~0. The hidden state
variants (`visibility:hidden`) are excluded. While the pointer is over the pill,
the small containers in the `:hover` chain are included, so the pointer cannot
slip out through the gap between the pill and its hover-only UI.

Resting state, measured on the rendered page: the only pixels with alpha > 0 are
the 48x14 hit area at (76, 88), so the published box is `70,82,60,26` with the
6px pad; hovering grows it to `70,56,60,52` and it shrinks back afterwards.

## Fullscreen apps

The box still captures clicks over its own 60x26. While a fullscreen window is
showing on the pill's monitor, the extension also makes the window actor and all
its descendants non-reactive (on the actor alone, the surface child is still
picked), so even that area falls through.

## Testing without a second seat

Run a headless shell with its own D-Bus session and config so the real session is
untouched, load the extension, and probe with `global.stage.get_actor_at_pos()`:

```
XDG_RUNTIME_DIR=... XDG_CONFIG_HOME=... XDG_DATA_HOME=... GSETTINGS_BACKEND=keyfile \
  dbus-run-session -- gnome-shell --headless --wayland --no-x11 \
  --virtual-monitor 1280x720 --wayland-display=probe-wl --unsafe-mode
```

`setsid` children escape a process-group kill, and `pkill -f` matches its own
command line; kill test shells by exact PID after checking `/proc/<pid>/environ`.

## Keeping a big window above

The extension keeps the pill above other windows. Mutter refuses focus to a
newly shown window that "above" windows cover 60% or more of
(`window_would_mostly_be_covered_by_always_above_window`), and it measures
cover by frame rects, so the clip does not help. A small window opening near
the bottom centre would map unfocused under the full-size pill. The extension
therefore drops the pill's above state on `window-created` and restores it
once that window emits `shown` (or after 1 s, for windows created hidden).

## Moving the pill (GNOME)

Wispr's own pill drag can't work on Wayland: a client can't move its own
window. The helper's GNOME extension (v0.1.7) does it in the compositor.
Its pointer watch samples the left button. A press inside the painted box
that moves 6px starts a compositor window move
(`begin_grab_op(Meta.GrabOp.MOVING, ...)`), and Super+drag works as with
any window. On `grab-op-end` the drop spot is saved to
`~/.config/wispr-flow-linux/status-position.json`, as fractions of the
monitor, and clamped on screen. A drop within 40px of the default spot
clears it.

The pill's actor is reparented into `global.top_window_group`, above Shell
chrome such as the dock and the top bar. It goes back to `window_group`
while the screen is locked or the overview is open.

Two rules came out of a gnome-shell 50.1 segfault in an early version:

- Never move a window from inside a grab-op signal. `move_frame()` from
  `grab-op-end` crashed the shell, and with it the whole Wayland session.
  The extension saves the drop spot in the handler and re-pins from an
  idle. It also skips every pin while `global.display.is_grabbed()`.
- Never try extension code in the live session. The helper repo's
  `tests/nested-shell/run.sh` runs a throwaway headless gnome-shell on a
  private D-Bus session, with keyfile settings and temporary dirs. It
  drags a stand-in pill with a virtual pointer: away, back near home,
  past each edge, over the Ubuntu dock, with and without Super.

Known limits: a plain drag that starts on a toolbar button can fire that
button (Super+drag never does), and a plain drag can't lift the pill
higher than the 614px window is tall.

## Electron 43 made the pill deaf

Wispr 1.6.1710 ships Electron 43, which implements
`setIgnoreMouseEvents(true)` on native Wayland with an empty input region.
Earlier Electrons ignored the call there. Wispr's click-through poll reads
`screen.getCursorScreenPoint()`, and a Wayland client only learns where the
pointer is while the pointer is over one of its own surfaces. So the poll
sees the cursor "outside", makes the window ignore the pointer, and the
pointer can never reach the window again to correct it. The pill stopped
reacting to hover and clicks after the 1.6.1337 to 1.6.1710 upgrade, while
the extension's drag, which samples the pointer itself, still worked. Wispr's
log showed it: the `[StatusWindow] Mouse input received` line it writes on
every press on the pill stopped appearing.

Measured in the nested shell with a stand-in pill run by Wispr's own
Electron 43.8.8: after `setIgnoreMouseEvents(true, {forward:true})` the
window got no enter, motion or button events, lifted or not; with the call
made a no-op it got all of them.

`linux-wayland-ignore-mouse.sh` puts the old behaviour back: on native
Wayland (the gate `linux-status-picker-anchor.sh` uses) it replaces
`BrowserWindow.prototype.setIgnoreMouseEvents` with a no-op before any
window exists. That covers the pill and the other overlays that use the
same cursor poll, such as the context-menu drawer. Under X11 and XWayland
the poll sees the real cursor and the call works as upstream intends, so
the guard leaves it alone. On GNOME the extension's clip still does the
click-through.

To check it in the nested shell, run the helper repo's
`tests/nested-shell/run.sh` with `NESTED_CLIENT` set to an Electron app
(Wispr's binary with a stand-in `resources/app`), and look for `enter`
lines from the client.
