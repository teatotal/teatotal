package require Tcl 9
package provide dial 2.0a1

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

    # Faces: one colour (flat) or three (outer highlight, mid, rim), and the
    # ink a caption is drawn in. `cooling` is the stock face of a count;
    # `held` is a count run out with nothing yet acting on it; `busy` is the
    # thing the dial counts for, under way. Each is mid-toned enough to sit on
    # a white ground and light enough to sit on a near-black one. No green:
    # green reads as go, and none of these states is one to act on.
    variable faces {
        cooling {#6f9ab8 #47708f #31536b}
        held    {#a8adb4 #7b8189 #5a6066}
        busy    {#f0cf7a #c79a2e #8a6a15}
    }
    variable inks {cooling #eef4fa held #1b1f24 busy #2a1f05}

    # target -> {kind end span face caption ring size photo live step}. A
    # target is a widget path, or a {treeview item} pair.
    variable targets [dict create]
    # The shared frame loop's after-id, "" when no count is running.
    variable loop ""
}

# Define or replace a face. Targets already wearing it are redrawn, so a
# theme that re-registers its faces recolours every dial on screen.
proc dial::face {name colours {ink ""}} {
    variable faces; variable inks; variable targets
    if {[llength $colours] ni {1 3}} {
        error "dial::face: COLOURS is one colour or three, got \"$colours\""
    }
    dict set faces $name $colours
    if {$ink eq ""} { dict unset inks $name } else { dict set inks $name $ink }
    dict for {t rec} $targets {
        if {[dict get $rec face] eq $name} {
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
    set photo [dict get $targets $target photo]
    dict unset targets $target
    catch { if {[Shown $target] eq $photo} { Point $target "" } }
    catch { image delete $photo }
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
    Sweep
    set want [dict create kind $kind end $end span $span face $face \
        caption $caption ring $ring size $size]

    set old ""
    if {[dict exists $targets $target]} {
        set rec [dict get $targets $target]
        if {[dict filter $rec key kind end span face caption ring size] eq $want} {
            # Nothing changed, but the picture may have: an item deleted and
            # inserted again, or another hand setting -image.
            if {[Shown $target] ne [dict get $rec photo]} { Point $target [dict get $rec photo] }
            return
        }
        set photo [dict get $rec photo]
        if {[dict get $rec size] != $size} { set old $photo; set photo "" }
    } else {
        set photo ""
    }
    if {$photo eq ""} { set photo [image create photo] }
    dict set targets $target [dict merge $want \
        [dict create photo $photo live [expr {$kind eq "count"}] step ""]]
    Draw $target
    if {$old ne ""} { catch { image delete $old } }
    if {[dict get $targets $target live]} { Schedule }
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
    Point $t [dict get $rec photo]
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
# anti-aliased edge over the last one's and thicken it.
proc dial::Paint {t p} {
    variable targets
    set rec [dict get $targets $t]
    set tmp [image create photo -data [Svg $p [dict get $rec face] [dict get $rec ring]] \
        -format [list svg -scaletowidth [dict get $rec size]]]
    try {
        [dict get $rec photo] copy $tmp -compositingrule set
    } finally {
        image delete $tmp
    }
    dict set targets $t step [Step $p [dict get $rec size]]
}

# Point a target at a photo ("" for none). A ttk::treeview does not repaint
# an item when the photo it shows changes in place, so the frame loop calls
# this for tree rows after every frame; a label repaints on its own.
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
    variable targets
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
# still running. A visible one is redrawn when its wedge has moved a pixel of
# rim; a hidden one is not drawn. A count that reaches its end is drawn lit
# once and leaves the loop. The next pass comes after the shortest wait any
# running count wants: one pixel of rim travel, clamped to 40-1000 ms, or its
# end if that is sooner. Anything a target does wrong drops that target; the
# loop raises no background error.
proc dial::Pass {} {
    variable targets; variable loop
    set loop ""
    set now [clock milliseconds]
    set next ""
    dict for {t rec} $targets {
        if {![dict get $rec live]} continue
        try {
            if {![Exists $t]} { Drop $t; continue }
            set left [expr {[dict get $rec end] - $now}]
            if {$left <= 0} {
                Paint $t 0.0
                if {[llength $t] == 2} { Point $t [dict get $rec photo] }
                dict set targets $t live 0
                continue
            }
            if {[Visible $t]} {
                set p [Share [dict get $rec end] [dict get $rec span] $now]
                if {[Step $p [dict get $rec size]] != [dict get $rec step]} {
                    Paint $t $p
                    if {[llength $t] == 2} { Point $t [dict get $rec photo] }
                }
            }
            set steps [expr {int(ceil(acos(-1) * [dict get $rec size]))}]
            set wait [expr {max(40, min(1000, [dict get $rec span] / $steps, $left))}]
            if {$next eq "" || $wait < $next} { set next $wait }
        } on error {} {
            Drop $t
        }
    }
    if {$next ne ""} { set loop [after $next dial::Pass] }
}

# The disc as SVG: the face's gradient, two rims, the wedge over the share
# `p` still to run, and the selection ring when one is asked for.
proc dial::Svg {p face ring} {
    variable W; variable CX; variable CY; variable R; variable faces
    if {![dict exists $faces $face]} { set face cooling }
    set colours [dict get $faces $face]
    if {[llength $colours] == 1} { set colours [lrepeat 3 $colours] }
    lassign $colours hi mid lo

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
