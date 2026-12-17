#!/usr/bin/env tclsh9.0
# Tests for the awake module: that the clock follows the wall while the
# process runs and stands still across a stretch it did not run in, that a
# read sees a gap without waiting for the heartbeat, that a timer waits for
# awake time and not for the wall, and that a wall clock set back neither
# counts nor strands a timer. The first part drives the module with a wall
# clock the test sets by hand; the second freezes the event loop for real.
# The module knows nothing of any program that uses it.
package require Tcl 9
set ROOT [file dirname [file dirname [file dirname [file normalize [info script]]]]]
foreach md [glob -directory [file join $ROOT modules] -type d *] { ::tcl::tm::path add $md }
package require awake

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
# True when $actual lies in [$lo, $hi]; the bounds are loose because the
# second part measures real time on a machine that may be busy.
proc within {name lo hi actual} {
    check $name 1 [expr {$actual >= $lo && $actual <= $hi}]
    if {$actual < $lo || $actual > $hi} { puts "  ($actual not in $lo..$hi)" }
}
# Run the event loop for this long.
proc drain {ms} {
    set ::_drained 0
    after $ms {set ::_drained 1}
    vwait ::_drained
}
set bgerrors 0
proc bgerror {msg} { incr ::bgerrors; puts stderr "bgerror: $msg" }

# -- a wall clock set by hand -------------------------------------------------
#
# The module reads the wall through [clock milliseconds]; a command of that
# name in its own namespace is found first, which lets the test say what
# time it is.

set wall 1000000
proc ::awake::clock {args} { return $::wall }

check starts-at-zero 0 [awake::now]
incr wall 700
check follows-the-wall 700 [awake::now]
incr wall 5000
check at-the-threshold-still-counts 5700 [awake::now]
check no-gap-yet 0 [awake::gaps]

# About fifteen minutes pass between two looks.
incr wall 936000
check stands-still-across-a-gap 5700 [awake::now]
check the-gap-is-counted 1 [awake::gaps]
check and-its-length 936000 [awake::slept]
incr wall 250
check runs-on-after-it 5950 [awake::now]

# A read is a look: the gap is seen by whichever accessor comes first.
incr wall 60000
check gaps-sees-it-first 2 [awake::gaps]
check now-agrees 5950 [awake::now]

# A wall clock set back adds nothing and is no gap.
incr wall -3600000
check set-back-adds-nothing 5950 [awake::now]
check set-back-is-no-gap 2 [awake::gaps]
incr wall 40
check runs-on-from-the-new-wall 5990 [awake::now]

# A timer pending when the wall is set back is re-armed by the look that
# sees it, and fires once its awake time has passed.
set fired {}
awake::after 50 {lappend ::fired survived}
incr wall -3600000
awake::now
drain 80
check a-set-back-leaves-the-timer-pending {} $fired
incr wall 60
drain 150
check and-it-fires-on-awake-time survived $fired
check with-no-gap-counted 2 [awake::gaps]

# -- configure ----------------------------------------------------------------

check and-the-clock-where-it-should-be 6050 [awake::now]

check settings-default {-tick 1000 -gap 5000} [awake::configure]
check settings-set {-tick 20 -gap 150} [awake::configure -tick 20 -gap 150]
check bad-option 1 [catch {awake::configure -beat 5}]
check bad-value 1 [catch {awake::configure -tick 0}]
check gap-not-above-tick 1 [catch {awake::configure -tick 100 -gap 100}]
check a-refused-change-changes-nothing {-tick 20 -gap 150} [awake::configure]

# -- the real wall, the real event loop ---------------------------------------
#
# From here the clock is the machine's. Handing the wall back is itself a
# jump the module reads as one more gap, which the baselines below absorb.

rename ::awake::clock ""
awake::configure -tick 20 -gap 300

set t0 [awake::now]
drain 200
within runs-with-the-loop 190 400 [expr {[awake::now] - $t0}]

# A frozen loop longer than the threshold: nothing fires, nothing looks.
set t0 [awake::now]
set g0 [awake::gaps]
set s0 [awake::slept]
after 700
within a-frozen-loop-is-left-out 0 100 [expr {[awake::now] - $t0}]
check and-counted-as-a-gap 1 [expr {[awake::gaps] - $g0}]
within and-measured 700 1500 [expr {[awake::slept] - $s0}]

# A block shorter than the threshold is time spent running.
set t0 [awake::now]
set g0 [awake::gaps]
after 100
within a-short-block-counts 95 299 [expr {[awake::now] - $t0}]
check and-is-no-gap 0 [expr {[awake::gaps] - $g0}]

# Without the event loop, the program's own reads are the looks.
set t0 [awake::now]
set g0 [awake::gaps]
for {set i 0} {$i < 6} {incr i} { after 50; awake::now }
within reads-alone-keep-the-clock 295 600 [expr {[awake::now] - $t0}]
check and-raise-no-gap 0 [expr {[awake::gaps] - $g0}]

# -- timers -------------------------------------------------------------------

set fired {}
set t0 [awake::now]
awake::after 100 {lappend ::fired [expr {[awake::now] - $::t0}]}
drain 60
check not-before-its-time {} $fired
drain 120
check fires-once 1 [llength $fired]
within at-its-time 100 220 [lindex $fired 0]

# The wall runs out while the loop is frozen; the timer waits for the rest.
set fired {}
set t0 [awake::now]
set w0 [clock milliseconds]
awake::after 300 {lappend ::fired [expr {[clock milliseconds] - $::w0}]}
drain 100
after 600
drain 60
check a-timer-does-not-fire-across-a-gap {} $fired
drain 300
check it-fires-after-the-rest 1 [llength $fired]
within having-waited-the-gap-out-too 900 1400 [lindex $fired 0]

# cancel: pending, fired, and unknown ids.
set fired {}
set id [awake::after 30 {lappend ::fired cancelled}]
awake::cancel $id
awake::cancel $id
set id [awake::after 30 {lappend ::fired ran}]
drain 100
awake::cancel $id
awake::cancel no-such-id
check cancel-stops-one-and-spares-the-other ran $fired

# A script may arm the next timer and cancel another from inside a firing.
set fired {}
set doomed [awake::after 80 {lappend ::fired doomed}]
awake::after 30 {
    lappend ::fired first
    awake::cancel $::doomed
    awake::after 30 {lappend ::fired second}
}
drain 200
check a-firing-script-may-arm-and-cancel {first second} $fired

check after-wants-a-count 1 [catch {awake::after soon {}}]
check after-refuses-a-negative 1 [catch {awake::after -5 {}}]
set fired {}
awake::after 0 {lappend ::fired zero}
drain 30
check zero-fires-on-the-next-turn zero $fired

check no-background-errors 0 $bgerrors

puts [expr {$fails ? "FAILED ($fails)" : "PASS"}]
exit $fails
