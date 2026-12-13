package require Tcl 9
package provide dial 2.0.1a1

# dial - a countdown drawn as a disc with a wedge that sweeps away, on its own
# clock, in a label or in a treeview row.
#
# The MOBA/RPG ability idiom. A dark wedge covers the time still to run and
# sweeps clockwise, so the disc is fully dark the moment the count starts and
# fully lit as it reaches zero. A shrinking bar still reads as a filling bar;
# a wedge that clears cannot be read backwards.
#
# A caller asserts what a target shows - a count to an end time, or a face at
# rest - and the module keeps it true: it owns one photo per target, redraws
# it in place on a shared timer while a count runs, and stops at the end. An
# identical assertion changes nothing, so a caller that polls can re-assert
# every poll without remembering what it said last.
#
# Everything outside the disc is transparent, so the photo composites onto
# whatever ground the widget or the row has. Text is not in the SVG: nanosvg,
# the renderer behind Tk's svg photo format, parses <text> and draws nothing,
# so a label's caption rides on the widget as -text with -compound center.
#
# Tk-free at load: the module defines procedures and nothing else, so it can
# be required into an interpreter that has no Tk and may never draw. The
# first assertion is the first thing that needs Tk.

namespace eval dial {
    # Design-space geometry. The photo is rasterised to whatever pixel width
    # the caller asks for, so these are ratios in disguise, not screen sizes.
    variable W 88
    variable CX 44.0
    variable CY 44.0
    variable R 39.0

    # The state below is set on the first load only, so sourcing the file
    # again keeps the faces a caller defined, the dials on screen, and one
    # timer.
    if {![info exists ::dial::targets]} {
        # Faces: one colour (flat) or three (outer highlight, mid, rim), and
        # the ink a caption is drawn in. `cooling` is the stock face of a
        # count; `held` is a count run out with nothing yet acting on it;
        # `busy` is the thing the dial counts for, under way. Each is
        # mid-toned enough to sit on a white ground and light enough to sit on
        # a near-black one. No green: green reads as go, and none of these
        # states is one to act on.
        variable faces {
            cooling {#6f9ab8 #47708f #31536b}
            held    {#a8adb4 #7b8189 #5a6066}
            busy    {#f0cf7a #c79a2e #8a6a15}
        }
        variable inks {cooling #eef4fa held #1b1f24 busy #2a1f05}

        # target -> {kind end span face caption ring size photo live step}.
        # A target is a widget path, or a {treeview item} pair.
        variable targets [dict create]
        # after-ids of the shared frame loop and of the pending sweep for
        # gone targets, "" when none is pending.
        variable loop ""
        variable sweep ""
    }
}

# Define or replace a face. Targets already wearing it are redrawn, so a
# theme that re-registers its faces recolours every dial on screen; targets
# wearing a face never defined draw as `cooling` and follow it.
proc dial::face {name colours {ink ""}} {
    variable faces; variable inks; variable targets
    if {[llength $colours] ni {1 3}} {
        error "dial::face: COLOURS is one colour or three, got \"$colours\""
    }
    # A colour Tk cannot read is refused here when Tk is loaded; without Tk
    # it is refused by the first assertion that draws the face.
    if {[info commands ::winfo] ne ""} { foreach c [concat $colours $ink] { Rgb $c } }
    dict set faces $name $colours
    if {$ink eq ""} { dict unset inks $name } else { dict set inks $name $ink }
    dict for {t rec} $targets {
        set f [dict get $rec face]
        if {$f eq $name || ($name eq "cooling" && ![dict exists $faces $f])} {
            try { Draw $t } on error {} { Drop $t }
        }
    }
}

# The caption colour that goes with a face, "" for a face given no ink.
proc dial::ink {name} {
    variable faces; variable inks
    if {![dict exists $faces $name]} { set name cooling }
    return [dict getdef $inks $name ""]
}

proc dial::count {target end span args} {
    if {![string is entier -strict $end]} { error "dial::count: END is clock milliseconds, got \"$end\"" }
    if {![string is entier -strict $span] || $span <= 0} {
        error "dial::count: SPAN is a positive number of milliseconds, got \"$span\""
    }
    Assert count $target $end $span $args
}

proc dial::rest {target face args} {
    if {[dict exists $args -face]} { error "dial::rest: the face is the second argument" }
    Assert rest $target "" "" [list -face $face {*}$args]
}

# Take the dial off a target. A target the module does not know is left
# alone, so a caller may clear every row it is not counting on each poll.
proc dial::clear {target} {
    variable targets
    set target [list {*}$target]
    if {![dict exists $targets $target]} return
    set rec [dict get $targets $target]
    dict unset targets $target
    catch { if {[Shown $target] eq [dict get $rec photo]} { Point $target "" } }
    catch { Uncaption $target $rec }
    catch { image delete [dict get $rec photo] }
}

# What was last asserted on a target, "" for one the module does not know.
proc dial::get {target} {
    variable targets
    set target [list {*}$target]
    if {![dict exists $targets $target]} { return "" }
    return [dict filter [dict get $targets $target] key kind end span face caption ring size]
}

# ---- internals ---------------------------------------------------------------

proc dial::Assert {kind target end span opts} {
    variable targets
    set target [list {*}$target]
    if {[llength $opts] % 2} { error "dial::$kind: options come in pairs: $opts" }
    set face cooling; set caption ""; set ring ""; set size ""
    foreach {k v} $opts {
        switch -- $k {
            -face    { set face $v }
            -caption { set caption $v }
            -ring    { set ring $v }
            -size    { set size $v }
            default  { error "dial::$kind: unknown option \"$k\"" }
        }
    }
    switch -- [llength $target] {
        1 {
            if {![winfo exists $target]} { error "dial::$kind: no widget \"$target\"" }
            if {[catch {$target cget -image}]} { error "dial::$kind: \"$target\" takes no -image" }
        }
        2 {
            lassign $target tv item
            if {![winfo exists $tv] || [winfo class $tv] ne "Treeview"} {
                error "dial::$kind: \"$tv\" is not a treeview"
            }
            if {![$tv exists $item]} { error "dial::$kind: $tv has no item \"$item\"" }
            if {$caption ne ""} {
                error "dial::$kind: a caption goes on a label; a tree row's text is the caller's"
            }
        }
        default { error "dial::$kind: a target is a widget or a {treeview item} pair" }
    }
    if {$caption ne "" && [ink $face] eq ""} {
        error "dial::$kind: face \"$face\" has no ink for a caption"
    }
    if {$size eq ""} { set size [font metrics TkDefaultFont -linespace] }
    if {![string is entier -strict $size] || $size <= 0} {
        error "dial::$kind: -size is a positive pixel width, got \"$size\""
    }
    if {$ring ne ""} { Rgb $ring }
    # Gone targets are swept once per idle turn, not once per assertion, so a
    # poll over many rows stays linear in their number.
    variable sweep
    if {$sweep eq ""} { set sweep [after idle dial::Sweep] }
    if {$kind eq "count"} { Watch $target }
    set want [dict create kind $kind end $end span $span face $face \
        caption $caption ring $ring size $size]

    set old ""
    set photo ""
    if {[dict exists $targets $target]} {
        set rec [dict get $targets $target]
        if {[dict filter $rec key kind end span face caption ring size] eq $want} {
            # Nothing changed, but the picture may have: a row deleted and
            # inserted again, a label made again at the same path, another
            # hand setting -image, or the photo deleted.
            set photo [dict get $rec photo]
            if {[catch {image type $photo}]} {
                Draw $target
            } elseif {[Shown $target] ne $photo} {
                Point $target $photo
                Caption $target $rec
            }
            return
        }
        if {[dict get $rec caption] ne "" && $caption eq ""} { Uncaption $target $rec }
        set photo [dict get $rec photo]
        if {[dict get $rec size] != $size} { set old $photo; set photo "" }
    }
    if {$photo eq ""} { set photo [image create photo] }
    dict set targets $target [dict merge $want \
        [dict create photo $photo live [expr {$kind eq "count"}] step ""]]
    # An assertion that cannot be drawn leaves no record behind, so the same
    # assertion repeated is refused again rather than taken as identical.
    try {
        Draw $target
    } on error {msg opts} {
        catch { if {[Shown $target] eq [dict get $targets $target photo]} { Point $target "" } }
        Drop $target
        return -options $opts $msg
    }
    if {$old ne ""} { catch { image delete $old } }
    if {[dict get $targets $target live]} { Schedule }
}

# Take back a caption the module set, when the label still shows it.
proc dial::Uncaption {t rec} {
    if {[llength $t] == 1 && [dict get $rec caption] ne ""
            && [$t cget -text] eq [dict get $rec caption]} {
        $t configure -text ""
    }
}

# Wake the timer when the toplevel holding a count is mapped again, such as a
# window brought back from the tray, so its dials are current at once rather
# than at the hidden rate's next look. The tag goes first, so a caller's own
# <Map> binding that ends in break cannot cancel the wake.
proc dial::Watch {t} {
    set top [winfo toplevel [lindex $t 0]]
    set tags [bindtags $top]
    if {"dial::Reveal" ni $tags} {
        bindtags $top [linsert $tags 0 dial::Reveal]
        bind dial::Reveal <Map> dial::Wake
    }
}

proc dial::Wake {} {
    variable loop
    if {$loop ne ""} { Schedule }
}

# A colour as #rrggbb. nanosvg reads hex and a few names, and draws any other
# name grey without a word; Tk reads every name it knows, including a
# platform's system colours, and refuses the rest. It is read at each render,
# so a system colour that follows light or dark mode is drawn as it is now.
proc dial::Rgb {c} {
    lassign [winfo rgb . $c] r g b
    return [format #%02x%02x%02x [expr {$r >> 8}] [expr {$g >> 8}] [expr {$b >> 8}]]
}

# Draw a target as asserted, whatever its visibility, and point it at its
# photo. A label takes its caption here; a tree row has no caption.
proc dial::Draw {t} {
    variable targets
    set rec [dict get $targets $t]
    set p 0.0
    if {[dict get $rec kind] eq "count"} {
        set p [Share [dict get $rec end] [dict get $rec span] [clock milliseconds]]
    }
    Paint $t $p
    Point $t [dict get $targets $t photo]
    Caption $t $rec
}

proc dial::Caption {t rec} {
    if {[llength $t] == 1 && [dict get $rec caption] ne ""} {
        $t configure -text [dict get $rec caption] -compound center \
            -foreground [ink [dict get $rec face]]
    }
}

# The fraction of the count still to run.
proc dial::Share {end span now} {
    set p [expr {double($end - $now) / $span}]
    return [expr {$p < 0.0 ? 0.0 : $p > 1.0 ? 1.0 : $p}]
}

# The wedge's position in steps of one pixel of rim, so a frame that would
# draw the same pixels is skipped.
proc dial::Step {p size} {
    return [expr {int(ceil($p * ceil(acos(-1) * $size)))}]
}

# Render into the target's own photo in place. The copy's `set` rule replaces
# every pixel, alpha included; the default rule would composite each frame's
# anti-aliased edge over the last one's and thicken it. A photo deleted from
# under the target is made again and the target pointed at it.
proc dial::Paint {t p} {
    variable targets
    set rec [dict get $targets $t]
    set photo [dict get $rec photo]
    set fresh [catch {image type $photo}]
    if {$fresh} {
        set photo [image create photo]
        dict set targets $t photo $photo
    }
    set tmp [image create photo -data [Svg $p [dict get $rec face] [dict get $rec ring]] \
        -format [list svg -scaletowidth [dict get $rec size]]]
    try {
        $photo copy $tmp -compositingrule set
    } finally {
        image delete $tmp
    }
    dict set targets $t step [Step $p [dict get $rec size]]
    if {$fresh} { Point $t $photo }
}

# Point a target at a photo ("" for none).
proc dial::Point {t photo} {
    if {[llength $t] == 1} {
        $t configure -image $photo
    } else {
        lassign $t tv item
        $tv item $item -image $photo
    }
}

proc dial::Shown {t} {
    if {[llength $t] == 1} { return [$t cget -image] }
    lassign $t tv item
    return [$tv item $item -image]
}

proc dial::Exists {t} {
    lassign $t w item
    if {![winfo exists $w]} { return 0 }
    return [expr {[llength $t] == 1 || [$w exists $item]}]
}

# A label is visible when it is viewable; a row also when it is scrolled into
# view and its parents are open, which is when the treeview gives it a bbox.
proc dial::Visible {t} {
    lassign $t w item
    if {![winfo viewable $w]} { return 0 }
    return [expr {[llength $t] == 1 || [$w bbox $item] ne ""}]
}

proc dial::Drop {t} {
    variable targets
    if {![dict exists $targets $t]} return
    catch { image delete [dict get $targets $t photo] }
    dict unset targets $t
}

# Forget targets whose widget or item has gone, so a caller that destroys a
# label without clearing it does not leave its photo behind.
proc dial::Sweep {} {
    variable targets; variable sweep
    set sweep ""
    dict for {t rec} $targets {
        if {[catch {Exists $t} ok] || !$ok} { Drop $t }
    }
}

proc dial::Schedule {} {
    variable loop
    after cancel $loop
    set loop [after idle dial::Pass]
}

# One pass of the shared frame loop. It walks only the targets with a count
# still running, and each says how long it can wait:
#   more time left than its span: the wedge is whole, so it waits until the
#     time left falls to the span;
#   sweeping and visible: redrawn when the wedge has moved a pixel of rim,
#     and waits one pixel of rim travel, clamped to 40-1000 ms;
#   sweeping and hidden in a window that is shown, such as a row scrolled
#     out or under a closed parent: not drawn, and looked at again in one
#     pixel of rim travel, so it is current when it comes into view;
#   sweeping in a window that is not shown: looked at again in a second.
# None waits past its end. At its end a count is drawn lit once and leaves the
# loop. Anything a target does wrong drops that target; the loop raises no
# background error.
proc dial::Pass {} {
    variable targets; variable loop
    set loop ""
    set now [clock milliseconds]
    set next ""
    dict for {t rec} $targets {
        if {![dict get $rec live]} continue
        try {
            if {![Exists $t]} { Drop $t; continue }
            set end [dict get $rec end]
            set span [dict get $rec span]
            set left [expr {$end - $now}]
            if {$left <= 0} {
                Frame $t 0.0
                dict set targets $t live 0
                continue
            }
            set steps [expr {int(ceil(acos(-1) * [dict get $rec size]))}]
            set gap [expr {max(40, min(1000, $span / $steps))}]
            if {$left > $span} {
                set wait [expr {$left - $span}]
            } elseif {[Visible $t]} {
                set p [Share $end $span $now]
                if {[Step $p [dict get $rec size]] != [dict get $rec step]} { Frame $t $p }
                set wait $gap
            } elseif {[winfo viewable [winfo toplevel [lindex $t 0]]]} {
                set wait $gap
            } else {
                set wait 1000
            }
            set wait [expr {min($wait, $left)}]
            if {$next eq "" || $wait < $next} { set next $wait }
        } on error {} {
            Drop $t
        }
    }
    if {$next ne ""} { set loop [after $next dial::Pass] }
}

# Draw one frame. A treeview does not repaint a row when the photo it shows
# changes in place, so a row is pointed at its photo again; a label repaints
# on its own.
proc dial::Frame {t p} {
    variable targets
    Paint $t $p
    if {[llength $t] == 2} { Point $t [dict get $targets $t photo] }
}

# The disc as SVG: the face's gradient, two rims, the wedge over the share
# `p` still to run, and the selection ring when one is asked for.
proc dial::Svg {p face ring} {
    variable W; variable CX; variable CY; variable R; variable faces
    if {![dict exists $faces $face]} { set face cooling }
    set colours [dict get $faces $face]
    if {[llength $colours] == 1} { set colours [lrepeat 3 $colours] }
    lassign [lmap c $colours { Rgb $c }] hi mid lo
    if {$ring ne ""} { set ring [Rgb $ring] }

    set b "<defs><radialGradient id='f' gradientUnits='userSpaceOnUse'"
    append b " cx='30' cy='26' r='58'>"
    append b "<stop offset='0%' stop-color='$hi'/>"
    append b "<stop offset='60%' stop-color='$mid'/>"
    append b "<stop offset='100%' stop-color='$lo'/></radialGradient></defs>"

    # Two rims, because one cannot serve both grounds: the pale outer ring
    # separates the disc from a dark ground, the dark inner ring from a light
    # one. Each is invisible against the ground it is not for.
    append b "<circle cx='$CX' cy='$CY' r='[expr {$R + 2}]' fill='none'"
    append b " stroke='#9bb3c6' stroke-width='1.6' opacity='0.55'/>"
    append b "<circle cx='$CX' cy='$CY' r='$R' fill='url(#f)'"
    append b " stroke='#24323d' stroke-width='2'/>"

    if {$p > 0.0005} { append b [Wedge $p] }

    # Last, so nothing draws over it. Two strokes, not one: on the amber busy
    # face a gold ring laid straight on reads as a fatter disc, and the dark
    # stroke inside it is what makes the ring a ring. Its outer edge lands at
    # 42.9 in a half-width of 44, so it stays inside the viewBox at any size.
    if {$ring ne ""} {
        append b "<circle cx='$CX' cy='$CY' r='[expr {$R + 1.4}]' fill='none'"
        append b " stroke='#1b1f24' stroke-width='1.6'/>"
        append b "<circle cx='$CX' cy='$CY' r='[expr {$R + 2.8}]' fill='none'"
        append b " stroke='$ring' stroke-width='2.2'/>"
    }

    set svg "<svg xmlns='http://www.w3.org/2000/svg' width='$W' height='$W'"
    append svg " viewBox='0 0 $W $W'>$b</svg>"
    return $svg
}

# The darkening pie slice over the share still to run, from twelve o'clock
# clockwise. A full circle has no arc endpoint to name, so it is a plain disc.
proc dial::Wedge {p} {
    variable CX; variable CY; variable R
    set deg [expr {$p * 360.0}]
    if {$deg >= 359.9} {
        return "<circle cx='$CX' cy='$CY' r='$R' fill='#0a0e14' opacity='0.72'/>"
    }
    set a  [expr {($deg - 90.0) * acos(-1) / 180.0}]
    set ex [expr {$CX + $R * cos($a)}]
    set ey [expr {$CY + $R * sin($a)}]
    set large [expr {$deg > 180 ? 1 : 0}]
    return "<path d='M $CX $CY L $CX [expr {$CY - $R}]\
            A $R $R 0 $large 1 $ex $ey Z' fill='#0a0e14' opacity='0.72'/>"
}
