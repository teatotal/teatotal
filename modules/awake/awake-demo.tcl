#!/usr/bin/env tclsh9.0
# A standalone demo of awake: a stretch with the event loop running, a
# stretch with it frozen (standing in for a suspended laptop; the gap
# threshold is lowered so one second is enough), and a timer set across
# such a freeze. Each line shows the wall clock beside the awake clock. It
# loads only the awake module - no Tk.
#
# Run it:   tclsh9.0 modules/awake/awake-demo.tcl

package require Tcl 9
set HERE [file dirname [file normalize [info script]]]
foreach md [glob -directory [file dirname $HERE] -type d *] { ::tcl::tm::path add $md }
package require awake

awake::configure -tick 50 -gap 500

set wall0 [clock milliseconds]
set awake0 [awake::now]
proc report {what} {
    puts [format "  %-34s wall %5d ms   awake %5d ms   gaps %d" $what \
        [expr {[clock milliseconds] - $::wall0}] \
        [expr {[awake::now] - $::awake0}] [awake::gaps]]
}
proc drain {ms} {
    set ::_drained 0
    after $ms {set ::_drained 1}
    vwait ::_drained
}

puts "1. The event loop runs for 300 ms: the two clocks agree."
drain 300
report "after the loop ran"
puts ""

puts "2. The loop is frozen for a second: nothing looked at the clock, so"
puts "   the awake clock leaves the second out and counts one gap."
after 1000
report "after the freeze"
puts ""

puts "3. A timer for 400 ms of awake time, with a one-second freeze 100 ms"
puts "   in. On the wall it fires about 1.4 s after it was set: the wall"
puts "   counted the freeze and the timer did not."
set wall0 [clock milliseconds]
set awake0 [awake::now]
awake::after 400 {report "the timer fires"; set ::done 1}
drain 100
after 1000
report "just after the freeze"
vwait ::done
