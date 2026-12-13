# dial

## NAME

dial - a countdown drawn as a disc with a wedge that sweeps away, on its own clock, in a label or in a treeview row

## SYNOPSIS

```tcl
package require dial

# The big disc: a label with a caption over it.
ttk::label .cool
dial::count .cool [expr {[clock milliseconds] + 30000}] 30000 -caption "COOL-DOWN" -size 96

# The small mark: the image of a treeview row.
$tree insert {} end -id example.com -text "example.com"
dial::count [list $tree example.com] $endMs $spanMs -size 16

# At rest, and off.
dial::rest  .cool busy -caption "USING" -size 96
dial::clear [list $tree example.com]
```

## DESCRIPTION

A count running down wants a shape that cannot be read backwards. A shrinking bar still reads as a filling bar, and a bare number says nothing about how much of the wait is left. dial draws the MOBA/RPG ability idiom instead: a disc with a dark wedge over the time still to run, sweeping away clockwise, so the disc is fully dark when the count starts and fully lit when it expires.

A caller asserts what a target shows, and the module keeps it true. `dial::count` says a target counts down to an end time; `dial::rest` says it shows a face with no wedge. The module owns one photo per target, redraws it in place on a shared timer while a count runs, and stops when the count reaches its end. An assertion identical to the last one changes nothing, so a caller that polls its own state can assert on every poll without remembering what it said before.

The disc is one SVG rendered through Tk 9's native svg photo format, so there are no image files to ship and no external renderer. Everything outside the disc is transparent, its edge blended by alpha, so the photo composites onto whatever ground the widget or the row has: a theme's background, a selected row's highlight, a row tagged in its own colour.

## TARGETS

A target is where a dial is shown.

**A widget** that takes `-image`, such as a `label` or `ttk::label`. This is the big disc. It can carry a caption: text is not in the SVG, because nanosvg, the renderer behind Tk's svg photo format, parses `<text>` and draws nothing, so the caption rides on the widget as `-text` with `-compound center`, in the face's ink.

**A `{treeview item}` pair.** The dial is the item's `-image`, drawn in the tree column beside the row's text. This is the small mark in a list. A row's text is the caller's, so a caption on a row is an error.

A ttk::treeview does not repaint an item when the photo it shows changes in place, where a label does. The module therefore points a row at its photo again after every frame; a caller does nothing about it.

## FACES

A face is the disc's colour: one colour for a flat disc, or three for a radial gradient (outer highlight, mid, rim), and optionally an ink for a caption. Three come with the module:

**cooling**
: The stock face of a count.

**held**
: A count that has run out with nothing yet acting on it.

**busy**
: Whatever the dial counts for, under way.

Each stock face is mid-toned enough to sit on a white ground and light enough to sit on a near-black one, which is the constraint that picked them. None of them is green: green reads as go, and no state here is one to act on. A caller with its own palette defines the faces it wants with `dial::face` and leaves the rest at the stock colours. A face the module does not know draws as `cooling`, so a target always has a disc.

## COMMANDS

**dial::count** *target* *end* *span* ?*-face* *f*? ?*-caption* *text*? ?*-ring* *colour*? ?*-size* *px*?
: Show a count on *target*. *end* is the `clock milliseconds` moment the count reaches zero. *span* is how many milliseconds the full disc stands for; the wedge covers `(end - now) / span`, clamped to 0..1. A *span* longer than the time left starts the disc part-cleared. The face is `cooling` unless *-face* names another. When the count reaches *end* the disc is drawn lit once and the target leaves the timer; it stays lit until something else is asserted. A different *end* re-anchors the sweep.

**dial::rest** *target* *face* ?*-caption* *text*? ?*-ring* *colour*? ?*-size* *px*?
: Show *face* on *target* with no wedge and no timer.

**dial::clear** *target*
: Take the dial off *target*: its `-image` is emptied if it still shows the module's photo, a caption the module set is taken back if the label still shows it (its `-compound` and `-foreground` stay as the module set them), the photo is deleted, and the target is forgotten. A target the module does not know is left alone, so a caller may clear every row it is not counting on each poll.

**dial::get** *target*
: What was last asserted on *target*, as a dict of `kind` (`count` or `rest`), `end`, `span`, `face`, `caption`, `ring` and `size`, or the empty string for a target the module does not know. It is how a test reads a dial without comparing pixels.

**dial::face** *name* *colours* ?*ink*?
: Define or replace a face. *colours* is one colour or a list of three, in any form Tk reads, a platform's system colours included. *ink* is the caption colour; a face without one takes no caption. With Tk loaded, a colour or ink Tk cannot read is refused here. Targets already wearing *name* are redrawn, so a theme that registers its faces again recolours every dial on screen; redefining `cooling` also redraws targets wearing a face never defined, which draw as `cooling`.

**dial::ink** *face*
: The caption colour of *face*, or the empty string for a face given none.

The options of `count` and `rest`:

*-caption* *text*
: For a widget target: sets its `-text`, `-compound center`, and `-foreground` to the face's ink. A later assertion without a caption takes the text back if the label still shows it, and otherwise leaves the widget's text to the caller. A widget that takes `-image` but not `-foreground`, such as a `ttk::button`, cannot carry a caption.

*-ring* *colour*
: A selection ring drawn outside the rims, empty for none, in any colour Tk reads. Its geometry belongs to the module, so it scales with the disc; its colour comes from the caller, because whether a dial is the selected one is a fact only the caller holds.

*-size* *px*
: The photo's width in pixels, fixed per target. The default is one line of `TkDefaultFont`. Asserting a new size draws a new photo and deletes the old one.

## THE TIMER

One `after` loop serves every target, and only the targets with a count still running cost it anything; a thousand rows never asserted cost nothing. The loop sleeps for the shortest wait any running count wants, and no count waits past its end:

- A count with more time left than its *span* shows a whole wedge, and sleeps until the time left falls to the span.
- A count sweeping where it can be seen is redrawn when its wedge has moved by a pixel of rim, and waits one pixel of rim travel, clamped to 40 ms - 1 s.
- A count sweeping where it cannot be seen is not drawn. In a window that is shown - a widget that is not viewable, or a row scrolled out of view or under a closed parent, which the treeview gives no bbox - it is looked at again at the same interval, so it is current when it comes into view. In a window that is not shown it is looked at once a second, and when that toplevel is mapped again, such as a window brought back from the tray, the loop wakes at once.

To hear a toplevel being mapped, the module puts the binding tag `dial::Reveal` first in the `bindtags` of each toplevel holding a count, so a caller's own `<Map>` binding on the toplevel runs after it, and one ending in `break` does not cancel the wake.

Every time the module reads is `clock milliseconds`. A test or a screenshot rig that maps the `clock` ensemble's `milliseconds` to a fixed value gets the same frame every time.

An assertion that changes something draws once, visible or not. An identical one draws nothing; it checks only that the target still shows the module's photo, and points it back if not, caption included. A row deleted and inserted again under the same id, a label made again at the same path, or another hand setting `-image`, gets its dial back on the next identical assertion. A photo deleted from under a target is made again, by the next assertion or the next frame. An assertion that cannot be drawn leaves no record and no dial on the target, so repeating it is refused again.

A counting target whose widget, treeview or row has gone is forgotten on the timer's next pass. A resting one is forgotten in the idle turn after the next assertion on any target: gone targets are swept once per idle turn, so a poll that asserts on every row costs time in proportion to the rows. Anything a target does wrong during a pass drops that target. The timer raises no background error.

Sourcing the file again, in an interpreter where it is already loaded, keeps the faces, the targets and the one timer.

## NOTES

The photo is updated in place with `copy -compositingrule set`. The default rule would composite each frame's anti-aliased edge over the last one's, and the edge would thicken as the wedge swept.

The disc carries two rims, because one cannot serve both grounds: the pale outer ring separates the disc from a dark ground, the dark inner ring from a light one. Each is invisible against the ground it is not for.

The ring is two strokes, not one. The `busy` face is amber, and a gold ring laid straight onto gold reads as a slightly fatter disc rather than as a selection; the dark stroke inside it is the separation that makes the ring a ring.

A frame, render and in-place copy together, measured about 0.09 ms for a 16 px row mark and 0.26 ms for a 64 px disc on the machine the module was built on.

## REQUIREMENTS

Tcl 9 and Tk 9, the latter for the svg photo format. The module is Tk-free at load - it defines procedures and nothing else, and creates no image before the first assertion - so it can be required into an interpreter that has no Tk and may never draw.

## CHANGES

**2.0.1**, in draft as `2.0.1a1`, which `package prefer latest` loads. A row scrolled into view or opened inside a window already shown is drawn within a frame, not within a second. The `dial::Reveal` tag goes first among a toplevel's bindtags, so a caller's `<Map>` binding that breaks no longer cancels the wake. A refused assertion takes its dial off the target. Colours are read through Tk at each render, so a system colour that follows light or dark mode is drawn as it is now. The calls are unchanged.

**2.0**. The dial runs its own clock and draws into a target, a widget or a treeview row: `count`, `rest`, `clear` and `get` replace 1.0's `photo` and `show`, and a caller no longer ticks, computes the wedge, or hands photos back. A face may be one colour, and its ink is optional. A 1.0 caller stays on `dial-1.0.tm`, which remains beside it.

## KEYWORDS

countdown, dial, timer, SVG, photo, wedge, treeview, Tk
