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
check "it loads in an interpreter without Tk" [package present dial] \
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
settle 200
check "shown again, it is redrawn at once" 0 [string equal $hid [pixels .w.d]]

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
update idletasks
check "a destroyed resting label is forgotten after the next assertion" "" [dial::get .gone]

# -- the timer sleeps when there is nothing to draw --------------------------

proc passes {ms} {
    set ::passes 0
    trace add execution ::dial::Pass enter [list apply {{cmd op} { incr ::passes }}]
    settle $ms
    trace remove execution ::dial::Pass enter [list apply {{cmd op} { incr ::passes }}]
    return $::passes
}
foreach t [dict keys $::dial::targets] { dial::clear $t }
toplevel .h
ttk::label .h.d
pack .h.d
update
dial::count .h.d [expr {$NOW + 6000}] 6000 -size 22
wm withdraw .h
update
check "with every count hidden, the timer looks once a second" 1 [expr {[passes 2500] <= 4}]
set hid [pixels .h.d]
incr NOW 3000
bind .h <Map> break
wm deiconify .h
update
settle 200
check "a window shown again wakes the timer at once" 0 [string equal $hid [pixels .h.d]]
check "even when the caller's own <Map> binding breaks" 1 [expr {"dial::Reveal" eq [lindex [bindtags .h] 0]}]
dial::count .h.d [expr {$NOW + 60000}] 6000 -size 22
check "a wedge still whole sleeps until it starts to move" 1 [expr {[passes 1000] <= 2}]
destroy .h

# -- rows out of view are not drawn ------------------------------------------

foreach t [dict keys $::dial::targets] { dial::clear $t }

ttk::treeview .v -show tree -height 3
pack .v
for {set i 0} {$i < 20} {incr i} { .v insert {} end -id v$i -text "row $i" }
.v insert {} end -id par -text "parent" -open 0
.v insert par end -id kid -text "child"
update
proc paints {target ms} {
    set ::paints 0
    set tr [list apply [list {cmd op} "if {\[lindex \$cmd 1\] eq [list $target]} { incr ::paints }"]]
    trace add execution ::dial::Paint enter $tr
    settle $ms
    trace remove execution ::dial::Paint enter $tr
    return $::paints
}
dial::count {.v v15} [expr {$NOW + 10000}] 10000 -size 16
dial::count {.v kid} [expr {$NOW + 10000}] 10000 -size 16
incr NOW 3000
check "a row scrolled out of view is not drawn" 0 [paints {.v v15} 1200]
check "a row under a closed parent is not drawn" 0 [paints {.v kid} 1200]
.v see v15
update
check "scrolled into view in a window already shown, it is drawn within a frame" 1 [expr {[paints {.v v15} 300] > 0}]
.v item par -open 1
.v see kid
update
check "its parent opened, it is drawn within a frame" 1 [expr {[paints {.v kid} 300] > 0}]
destroy .v

# -- a target that fails during a pass is dropped without a background error -

ttk::treeview .e -show tree
pack .e
.e insert {} end -id x -text x
update
dial::count {.e x} [expr {$NOW + 10000}] 10000 -size 16
rename .e ::e_real
proc ::.e {args} {
    if {[lindex $args 0] eq "bbox"} { error "a treeview that fails" }
    ::e_real {*}$args
}
incr NOW 1000
settle 300
check "a row whose treeview fails mid-pass is dropped" "" [dial::get {.e x}]
check "without a background error" "" $bgerrors
rename ::.e ""
rename ::e_real .e
destroy .e

# -- a photo deleted from under a target is made again -----------------------

ttk::treeview .q -show tree
pack .q
.q insert {} end -id r -text r
ttk::label .ql
pack .ql
update
dial::rest {.q r} held -size 16
image delete [.q item r -image]
dial::rest {.q r} held -size 16
check "a resting row whose photo was deleted gets a live one back" 1 [expr {[.q item r -image] in [image names]}]
dial::rest .ql held -size 16
image delete [.ql cget -image]
check "a changed assertion after the photo was deleted is drawn" 0 [catch {dial::rest .ql busy -size 16}]
check "on a live photo" 1 [expr {[.ql cget -image] in [image names]}]
check "a ring colour Tk cannot read is refused" 1 [catch {dial::rest .ql held -ring nosuchcolour}]
# A ttk::button takes -image but has no -foreground, so a caption on it
# cannot be drawn.
ttk::button .qb
pack .qb
dial::rest .qb busy -size 16
check "a refused change takes the dial off the target" {1 {}} \
    [list [catch {dial::rest .qb busy -size 16 -caption X}] [.qb cget -image]]
check "a refused assertion is refused again when repeated" {1 1} \
    [list [catch {dial::rest .qb busy -caption X}] [catch {dial::rest .qb busy -caption X}]]
check "and leaves no record" "" [dial::get .qb]
destroy .qb
destroy .q .ql

# -- colours are read as Tk reads them ---------------------------------------

ttk::treeview .c -show tree
pack .c
.c insert {} end -id named -text n
.c insert {} end -id hex -text h
update
dial::face named LightSteelBlue3
dial::face hex "#a2b5cd"
dial::rest {.c named} named -size 16
dial::rest {.c hex} hex -size 16
check "a colour named the way Tk names it draws as its hex" [pixels {.c hex}] [pixels {.c named}]
check "a colour Tk cannot read is refused" 1 [catch {dial::face bad nosuchcolour}]
check "and an ink" 1 [catch {dial::face bad "#123456" nosuchink}]
destroy .c

# -- captions the module set are taken back ----------------------------------

ttk::label .cap
pack .cap
update
dial::rest .cap busy -caption "USING" -size 32
dial::clear .cap
check "clear takes back the caption" "" [.cap cget -text]
dial::rest .cap busy -caption "USING" -size 32
dial::rest .cap busy -size 32
check "an assertion without a caption takes back the old one" "" [.cap cget -text]
dial::rest .cap busy -caption "USING" -size 32
destroy .cap
ttk::label .cap
pack .cap
update
dial::rest .cap busy -caption "USING" -size 32
check "a label made again at the same path gets its picture back" 1 [expr {[.cap cget -image] in [image names]}]
check "and its caption" "USING" [.cap cget -text]
destroy .cap

# -- a face never defined follows cooling ------------------------------------

ttk::treeview .u -show tree
pack .u
.u insert {} end -id r -text r
update
dial::rest {.u r} nosuchface -size 16
set u0 [pixels {.u r}]
dial::face cooling {#336699 #224466 #112233} "#ffffff"
check "re-registering cooling redraws a face never defined" 0 [string equal $u0 [pixels {.u r}]]
destroy .u

# -- gone targets are swept once per idle turn, not per assertion ------------

ttk::treeview .s -show tree
pack .s
for {set i 0} {$i < 50} {incr i} { .s insert {} end -id s$i -text s$i }
update
set sweeps 0
trace add execution ::dial::Sweep enter [list apply {{cmd op} { incr ::sweeps }}]
for {set i 0} {$i < 50} {incr i} { dial::rest [list .s s$i] held -size 16 }
update idletasks
check "fifty assertions sweep once" 1 $sweeps
destroy .s

# -- sourcing the file again keeps the dials, the faces and one timer --------

ttk::label .r
pack .r
update
dial::count .r [expr {$NOW + 60000}] 60000 -size 16
set ink0 [dial::ink stopped]
uplevel #0 [package ifneeded dial [package present dial]]
check "a dial survives the file sourced again" count [dict get [dial::get .r] kind]
check "and a face the caller defined" $ink0 [dial::ink stopped]
set chains [llength [lmap id [after info] {
    expr {[string match *dial::Pass* [lindex [after info $id] 0]] ? $id : [continue]}}]]
check "and one timer" 1 [expr {$chains <= 1}]
destroy .r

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
