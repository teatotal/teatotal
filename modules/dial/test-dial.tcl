#!/usr/bin/env wish9.0
# Tests for the dial module: that it loads without Tk; that a count and a
# rest draw into a label and into a treeview row; that an identical assertion
# changes nothing yet puts back a lost picture; that the frames follow the
# clock and stop at the end; that a hidden dial is not drawn; that clear, a
# destroyed widget and a deleted row leave no background error; and that the
# in-place redraw keeps the photo transparent outside the disc. The clock is
# frozen and moved by hand, so every frame is repeatable. The counts here are
# invented for the tests; the module knows nothing of any program that uses it.
package require Tcl 9
package require Tk
set ROOT [file dirname [file dirname [file dirname [file normalize [info script]]]]]
foreach md [glob -directory [file join $ROOT modules] -type d *] { ::tcl::tm::path add $md }
package prefer latest
package require dial

set fails 0
proc check {name expected actual} {
    if {$expected ne $actual} {
        puts "FAIL: $name"
        puts "  expected: <$expected>"
        puts "  actual:   <$actual>"
        incr ::fails
    } else {
        puts "ok:   $name"
    }
}

# The clock, frozen at NOW and moved by hand.
set NOW 1000000000
proc ::frozen_ms {} { return $::NOW }
namespace ensemble configure ::clock -map \
    [dict replace [namespace ensemble configure ::clock -map] milliseconds ::frozen_ms]

# Let the frame loop run for a while of real time.
proc settle {{ms 250}} { after $ms {set ::settled 1}; vwait ::settled; update }
proc pixels {target} {
    set im [expr {[llength $target] == 1 ? [$target cget -image] : [[lindex $target 0] item [lindex $target 1] -image]}]
    return [zlib crc32 [$im data -format png]]
}
set bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]

# -- it loads where there is no Tk -------------------------------------------

set c [interp create]
$c eval [list foreach md [glob -directory [file join $ROOT modules] -type d *] { ::tcl::tm::path add $md }]
check "it loads in an interpreter without Tk" 2.0a1 \
    [$c eval {package prefer latest; package require dial}]
check "and creates no image there" "" [$c eval {info commands ::image}]
interp delete $c

# -- a count on a label: the big disc with its caption -----------------------

ttk::label .l
pack .l
update
dial::count .l [expr {$NOW + 10000}] 10000 -caption "COOL-DOWN" -size 64
set photo [.l cget -image]
check "the label shows a photo" 1 [expr {$photo in [image names]}]
check "drawn at the size asked for" 64 [image width $photo]
check "the caption is on the label" "COOL-DOWN" [.l cget -text]
check "centred over the disc" center [.l cget -compound]
check "in the face's ink" [dial::ink cooling] [.l cget -foreground]
check "get reads back what was asserted" \
    [dict create kind count end [expr {$NOW + 10000}] span 10000 face cooling caption COOL-DOWN ring "" size 64] \
    [dial::get .l]

# -- an identical assertion changes nothing, but puts a lost picture back ----

set before [pixels .l]
dial::count .l [expr {$NOW + 10000}] 10000 -caption "COOL-DOWN" -size 64
check "an identical assertion keeps the photo" $photo [.l cget -image]
check "and its pixels" $before [pixels .l]
.l configure -image ""
dial::count .l [expr {$NOW + 10000}] 10000 -caption "COOL-DOWN" -size 64
check "an identical assertion puts back a picture another hand took" $photo [.l cget -image]

# -- the frames follow the clock ---------------------------------------------

settle
check "a frozen clock draws the same frame" $before [pixels .l]
incr NOW 5000
settle
set half [pixels .l]
check "a moved clock moves the wedge" 0 [string equal $before $half]
check "in place, on the same photo" $photo [.l cget -image]
dial::count .l [expr {$NOW + 10000}] 10000 -caption "COOL-DOWN" -size 64
check "a new end re-anchors the sweep" $before [pixels .l]

# -- the end: drawn lit, then left alone -------------------------------------

ttk::label .lit
pack .lit
update
dial::rest .lit cooling -size 64
incr NOW 20000
settle
check "past its end a count is the face at rest" [pixels .lit] [pixels .l]
check "get still says what was asserted" count [dict get [dial::get .l] kind]
check "and the loop has stopped" "" $::dial::loop

# -- the in-place redraw keeps the outside transparent -----------------------

set p [.l cget -image]
check "the corner is transparent" 0 [lindex [$p get 0 0 -withalpha] 3]
# .l went from dark to lit in place; .lit was drawn lit once. Equal PNGs mean
# the anti-aliased edge did not thicken over the frames between.
check "the edge alpha matches a fresh render" [pixels .lit] [pixels .l]

# -- a tree row: the small mark ----------------------------------------------

ttk::treeview .t -show tree -height 4
pack .t
foreach id {a b c d} { .t insert {} end -id $id -text "$id.example" }
update
dial::count {.t a} [expr {$NOW + 5100}] 5100 -size 16
check "a row shows the dial" 1 [expr {[.t item a -image] in [image names]}]
check "at the row size" 16 [image width [.t item a -image]]
check "a caption on a row is an error" 1 [catch {dial::count {.t a} [expr {$NOW + 5100}] 5100 -size 16 -caption x}]
# A treeview does not repaint a row when its photo changes in place, so each
# frame must point the row at the photo again.
set repoints 0
trace add execution .t enter [list apply {{cmd op} {
    if {[llength $cmd] == 5 && [lrange $cmd 1 3] eq {item a -image}} { incr ::repoints }
}}]
set r0 [pixels {.t a}]
incr NOW 2550
settle
check "a row's wedge moves with the clock" 0 [string equal $r0 [pixels {.t a}]]
check "and the row is pointed at its photo again" 1 [expr {$repoints > 0}]
set repoints 0
settle
check "a frozen clock draws no frames" 0 $repoints

# A row deleted and inserted again under its id comes back blank; the next
# identical assertion puts the dial back.
.t delete b
.t insert {} 1 -id b -text "b.example"
dial::count {.t b} [expr {$NOW + 5100}] 5100 -size 16
set pb [.t item b -image]
.t delete b
.t insert {} 1 -id b -text "b.example"
settle
dial::count {.t b} [expr {$NOW + 5100}] 5100 -size 16
check "a row inserted again gets its dial back" 1 [expr {[.t item b -image] in [image names]}]

# -- rows at rest, in stock and caller-defined gradient faces ----------------

dial::face stopped {#e06a5a #b83a2c #7a2016} "#fff4f2"
dial::rest {.t c} busy -size 16
dial::rest {.t d} stopped -size 16
check "a resting row is not counting" rest [dict get [dial::get {.t c}] kind]
check "a stock face and a gradient face differ" 0 [string equal [pixels {.t c}] [pixels {.t d}]]
set unringed [pixels {.t d}]
dial::rest {.t d} stopped -size 16 -ring "#f5c542"
set ringed [pixels {.t d}]
check "a ring on a row changes the disc" 0 [string equal $unringed $ringed]
dial::face stopped {#5ae06a #2cb83a #167a20} "#f2fff4"
check "re-registering a face redraws the rows wearing it" 0 [string equal $ringed [pixels {.t d}]]

# -- faces: one colour, no ink, unknown --------------------------------------

dial::face flat "#888888"
dial::rest {.t c} flat -size 16
check "a one-colour face draws" 16 [image width [.t item c -image]]
check "and has no ink" "" [dial::ink flat]
check "a caption over an ink-less face is an error" 1 [catch {dial::rest .lit flat -caption x}]
check "an unknown face's ink is the cooling ink" [dial::ink cooling] [dial::ink nosuchface]
check "COLOURS is one colour or three" 1 [catch {dial::face two {#111111 #222222}}]

# -- a size change retires the old photo -------------------------------------

set old [.lit cget -image]
dial::rest .lit cooling -size 32
check "a new size draws a new photo" 32 [image width [.lit cget -image]]
check "and the old one is gone" 0 [expr {$old in [image names]}]

# -- a hidden dial is not drawn ----------------------------------------------

toplevel .w
ttk::label .w.d
pack .w.d
update
dial::count .w.d [expr {$NOW + 10000}] 10000 -size 32
wm withdraw .w
update
set hid [pixels .w.d]
incr NOW 5000
settle
check "a withdrawn dial is not redrawn" $hid [pixels .w.d]
wm deiconify .w
update
settle 1100
check "shown again, it is redrawn" 0 [string equal $hid [pixels .w.d]]

# -- clear -------------------------------------------------------------------

set keep [.lit cget -image]
dial::clear {.t nosuchrow}
dial::clear .nosuchlabel
check "clearing an unknown target touches nothing" $keep [.lit cget -image]
set pc [.t item c -image]
dial::clear {.t c}
check "clear takes the dial off the row" "" [.t item c -image]
check "and deletes its photo" 0 [expr {$pc in [image names]}]
check "and forgets the target" "" [dial::get {.t c}]

# -- gone targets: no background error ---------------------------------------

dial::count {.t a} [expr {$NOW + 5100}] 5100 -size 16
set pa [.t item a -image]
.t delete a
dial::count .w.d [expr {$NOW + 10000}] 10000 -size 32
destroy .w
settle
check "a deleted row is forgotten" "" [dial::get {.t a}]
check "and its photo deleted" 0 [expr {$pa in [image names]}]
check "a destroyed label is forgotten" "" [dial::get .w.d]
check "neither raised a background error" "" $bgerrors
ttk::label .gone
pack .gone
update
dial::rest .gone held
destroy .gone
dial::rest .lit held -size 32
check "a destroyed resting label is forgotten at the next assertion" "" [dial::get .gone]

# -- assertions a caller gets wrong are errors -------------------------------

check "a widget that takes no -image is refused" 1 [catch {dial::rest .t held}]
check "a missing row is refused" 1 [catch {dial::count {.t nosuchrow} $NOW 1000}]
check "SPAN must be positive" 1 [catch {dial::count .lit $NOW 0}]
check "an unknown option is refused" 1 [catch {dial::rest .lit held -colour red}]

if {$fails} {
    puts "$fails failures"
    exit 1
} else {
    puts "all tests passed"
    exit 0
}
