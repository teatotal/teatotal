#!/usr/bin/env wish9.0
# A standalone demo of the dial module in both of its forms. Above, three big
# discs count down different windows under a caption, the rightmost ringed as
# the selected one; when a count runs out the disc rests as READY. Below, a
# treeview laid out like a list of sites carries the small form: rows cooling
# down beside rows at rest as busy, held, and a face the demo defines. No row
# prints seconds: the sweep alone says how much of the wait is left.
#
# The demo never animates anything itself. Every half second it asserts what
# each target should show, the way a program polling its own state would, and
# the module keeps the wedges moving between polls. Start hands every count a
# fresh window. It loads only the dial module.
#
# Run it with bare wish:   wish9.0 modules/dial/dial-demo.tcl

package require Tcl 9
package require Tk

set HERE [file dirname [file normalize [info script]]]
foreach md [glob -directory [file dirname $HERE] -type d *] { ::tcl::tm::path add $md }
package prefer latest
package require dial

# A face of the demo's own, a gradient and an ink, the way a program with its
# own palette adds a state the module does not ship.
dial::face stopped {#e8836f #c0462f #7d2414} "#fff3ef"

set LINE [font metrics TkDefaultFont -linespace]

# The counts: target -> span in ms. END holds when each one runs out.
set SPANS {short 6000 medium 15000 long 30000 alpha.example 8000 beta.example 20000}
proc start {} {
    set now [clock milliseconds]
    dict for {name span} $::SPANS { set ::END($name) [expr {$now + $span}] }
}

# One poll: say what every target shows now. Asserting the same count again
# changes nothing, so the poll keeps no memory of what it said last time.
proc poll {} {
    set now [clock milliseconds]
    foreach {name ring} {short "" medium "" long "#f5c542"} {
        if {$now < $::END($name)} {
            dial::count .deck.$name $::END($name) [dict get $::SPANS $name] \
                -caption "COOL-DOWN" -ring $ring -size [expr {$::LINE * 6}]
        } else {
            dial::rest .deck.$name held -caption "READY" -ring $ring -size [expr {$::LINE * 6}]
        }
    }
    set mark [expr {$::LINE * 3 / 2}]
    foreach site {alpha.example beta.example} {
        if {$now < $::END($site)} {
            dial::count [list .sites $site] $::END($site) [dict get $::SPANS $site] -size $mark
            .sites item $site -text "$site\nCool-down"
        } else {
            dial::rest [list .sites $site] held -size $mark
            .sites item $site -text "$site\nIdle"
        }
    }
    dial::rest {.sites gamma.example} busy -size $mark
    dial::rest {.sites delta.example} held -size $mark
    dial::rest {.sites epsilon.example} stopped -size $mark
    after 500 poll
}

pack [ttk::frame .bar] -side top -fill x
ttk::label .bar.t -text "dial demo - a countdown that cannot be read backwards"
pack .bar.t -side left -padx 6 -pady 4
ttk::button .bar.go -text Start -command start
pack .bar.go -side right -padx 6 -pady 4

pack [ttk::frame .deck -padding 12] -fill x
foreach name {short medium long} {
    ttk::label .deck.$name
    pack .deck.$name -side left -padx 14
}

ttk::treeview .sites -show tree -height 10
pack .sites -fill both -expand 1 -padx 12 -pady {0 12}
foreach {site words} {
    alpha.example   "Cool-down"
    beta.example    "Cool-down"
    gamma.example   "Using"
    delta.example   "Waiting"
    epsilon.example "Tripped"
} {
    .sites insert {} end -id $site -text "$site\n$words" -height 2
}

start
poll
wm title . "dial demo"
