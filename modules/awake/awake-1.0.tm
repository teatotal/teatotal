package require Tcl 9
package provide awake 1.0

# awake - a clock that counts only the time the process was running, and
# timers that run on it.
#
# [after] and [clock] measure wall time. A laptop that slept for an hour, or
# a process stopped and continued, wakes to find every timer due at once and
# every "now minus then" an hour long: the watchdog fires on a child that
# had two of its thirty seconds, the request times out against a server
# that was never given the chance to answer. The same happens in small
# whenever one long callback holds the event loop. A deadline that judges
# someone else should count the time this process was there to hear from
# them, and wall time is not that.
#
# awake keeps such a clock. A heartbeat on the event loop looks at the wall
# clock once a tick, and so does every read. Two looks further apart than
# the gap threshold mean the process was not running in between - suspended,
# stopped, or its loop frozen - and that stretch is left out: the clock
# stands still across it and the gap is counted, so a caller can also learn
# that one happened.
#
#   set t0 [awake::now]
#   ...
#   set spent [expr {[awake::now] - $t0}]      ;# ms awake, the sleep left out
#
#   set id [awake::after 30000 giveUp]         ;# 30 s of awake time
#   awake::cancel $id
#
#   awake::now
#     Milliseconds awake since the first call to the module.
#   awake::after ms script
#     Run script at global level once ms of awake time have passed. Returns
#     an id for awake::cancel.
#   awake::cancel id
#     Cancel a pending awake::after. An id that fired, was cancelled, or
#     never existed is a no-op.
#   awake::gaps
#     How many gaps have been left out so far. Compare two reads to learn
#     whether one fell between them.
#   awake::slept
#     Milliseconds left out so far.
#   awake::configure ?-tick ms? ?-gap ms?
#     The heartbeat period (default 1000) and the gap threshold (default
#     5000). Returns the settings as a dict.
#
# Details that exist because their absence would bite:
#   reads   every read is itself a look. On a resume the timers that came
#           due while the process slept all fire at once, in no useful
#           order, and a deadline checked by one of them must not depend on
#           the heartbeat having had its turn first.
#   timers  an awake::after timer is an [after] timer re-armed for what is
#           left: firing early by the awake clock, because wall time ran
#           while the process did not, it goes back to wait out the
#           remainder.
#   edge    a gap is measured from the look before it, so the running time
#           between that look and the stop, up to one tick, is left out
#           with it. The error is in favour of whoever the deadline judges.
#   loop    the heartbeat needs the event loop. A program that blocks
#           without one is seen only at its own reads; read more often than
#           the gap threshold and the time between counts.
#   busy    a callback that holds the loop longer than the gap threshold
#           reads as a gap, and its time is not counted. Set -gap above the
#           longest one the program has. A stretch shorter than the
#           threshold always counts, a short suspend included.
#   steps   a wall clock set forward by more than the threshold reads as a
#           gap. Set back, it adds nothing and is not a gap; [after] timers
#           already armed would run late by the step, so the look that sees
#           it re-arms the heartbeat and every pending timer.
#   start   the heartbeat is armed by the first call, not at load: a program
#           that loads the module and never calls it has nothing in its
#           event queue.
#
# Written against Tcl 9; no dependencies beyond it.

namespace eval ::awake {
    variable tick 1000      ;# heartbeat period, ms
    variable gap 5000       ;# looks further apart than this bracket a gap
    variable base 0         ;# awake ms counted up to the last look
    variable mark ""        ;# wall ms at the last look, "" before the first
    variable gaps 0         ;# gaps left out
    variable slept 0        ;# ms left out
    variable beat ""        ;# the heartbeat's [after] token
    variable timers         ;# id -> dict {due script token}
    array set timers {}
    variable seq 0
}

# One look at the wall clock: count the time since the last look, or leave
# it out when it is too long to have been spent running. Returns the awake
# clock. Inside this namespace [after] is awake::after, so the Tcl command is
# always spelled ::after.
proc ::awake::Look {} {
    variable tick
    variable gap
    variable base
    variable mark
    variable gaps
    variable slept
    variable beat
    variable timers
    set wall [clock milliseconds]
    set back 0
    if {$mark ne ""} {
        set d [expr {$wall - $mark}]
        if {$d > $gap} {
            incr gaps
            incr slept $d
        } elseif {$d >= 0} {
            incr base $d
        } else {
            set back 1
        }
    }
    set mark $wall
    if {$back && $beat ne ""} {
        ::after cancel $beat
        set beat ""
    }
    if {$beat eq ""} { set beat [::after $tick ::awake::Beat] }
    if {$back} {
        foreach id [array names timers] {
            ::after cancel [dict get $timers($id) token]
            Arm $id
        }
    }
    return $base
}

# The heartbeat: a look once a tick while the event loop runs, so the only
# stretches no look covers are the ones the process did not run in.
proc ::awake::Beat {} {
    variable beat
    set beat ""
    Look
}

proc ::awake::now {} {
    return [Look]
}

proc ::awake::gaps {} {
    variable gaps
    Look
    return $gaps
}

proc ::awake::slept {} {
    variable slept
    Look
    return $slept
}

proc ::awake::configure {args} {
    variable tick
    variable gap
    variable beat
    if {[llength $args] % 2} { error "awake::configure: options come in pairs" }
    set new [dict create -tick $tick -gap $gap]
    foreach {k v} $args {
        if {![dict exists $new $k]} { error "awake::configure: unknown option $k" }
        if {![string is entier -strict $v] || $v <= 0} {
            error "awake::configure: $k wants a millisecond count above 0, got \"$v\""
        }
        dict set new $k $v
    }
    # A threshold no longer than the tick would make every heartbeat a gap.
    if {[dict get $new -gap] <= [dict get $new -tick]} {
        error "awake::configure: -gap must be longer than -tick"
    }
    if {[llength $args]} {
        # Close the stretch so far under the old settings, then take the new.
        Look
        set tick [dict get $new -tick]
        set gap [dict get $new -gap]
        ::after cancel $beat
        set beat [::after $tick ::awake::Beat]
    }
    return $new
}

proc ::awake::after {ms script} {
    variable timers
    variable seq
    if {![string is entier -strict $ms] || $ms < 0} {
        error "awake::after: wants a millisecond count, got \"$ms\""
    }
    set id "awake#[incr seq]"
    set timers($id) [dict create due [expr {[Look] + $ms}] script $script token ""]
    Arm $id
    return $id
}

proc ::awake::cancel {id} {
    variable timers
    if {![info exists timers($id)]} { return }
    ::after cancel [dict get $timers($id) token]
    unset timers($id)
}

# Arm the [after] timer under an awake timer for the awake time it has left.
proc ::awake::Arm {id} {
    variable timers
    set left [expr {max(0, [dict get $timers($id) due] - [Look])}]
    dict set timers($id) token [::after $left [list ::awake::Fire $id]]
}

# The [after] timer came due. By the awake clock that can be early, the wall
# having run while the process did not; then wait out the remainder. The
# timer's entry is removed before the script runs, so a script may cancel its
# own id or arm the next timer.
proc ::awake::Fire {id} {
    variable timers
    if {![info exists timers($id)]} { return }
    if {[dict get $timers($id) due] > [Look]} {
        Arm $id
        return
    }
    set script [dict get $timers($id) script]
    unset timers($id)
    uplevel #0 $script
}
