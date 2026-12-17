# awake

## NAME

awake - a clock that counts only the time the process was running, and timers that run on it

## SYNOPSIS

```tcl
package require awake

# Measure a wait in awake time.
set t0 [awake::now]
...
set spent [expr {[awake::now] - $t0}]    ;# ms awake, a sleep left out

# A deadline that a suspend cannot spend.
set id [awake::after 30000 giveUp]
awake::cancel $id

# Did the process stop running since the last check?
if {[awake::gaps] != $seen} { set seen [awake::gaps]; startOver }
```

## DESCRIPTION

`after` and `clock` measure wall time. A laptop that slept for an hour, or a process stopped and continued, wakes to find every timer due at once and every "now minus then" an hour long: the watchdog fires on a child that had two of its thirty seconds, and the request times out against a server that was never given the chance to answer. The same happens in small whenever one long callback holds the event loop. A deadline that judges someone else should count the time this process was there to hear from them, and wall time is not that.

awake keeps such a clock. A heartbeat on the event loop looks at the wall clock once a tick, and so does every read. Two looks further apart than the gap threshold mean the process was not running in between: suspended, stopped, or its loop frozen. That stretch is left out. The clock stands still across it, and the gap is counted, so a caller that needs to start something over after one can tell that it happened.

The module does not ask the operating system for a monotonic or uptime clock. Those differ by platform in whether they run through a suspend, Tcl offers none of them the same way everywhere, and none stops for a frozen event loop. Watching the spacing of its own looks covers a suspend, a stopped process and a frozen loop with the wall clock alone.

## COMMANDS

**awake::now**
: Milliseconds awake since the first call to the module. It never runs backwards and never jumps.

**awake::after** *ms* *script*
: Run *script* at global level once *ms* of awake time have passed, as `after ms script` would on the wall. Returns an id.

**awake::cancel** *id*
: Cancel a pending `awake::after`. An id that already fired, was already cancelled, or never existed is a no-op; callers need not track which.

**awake::gaps**
: How many gaps have been left out so far. Two reads that differ had a gap between them.

**awake::slept**
: Milliseconds left out so far. The difference between two reads is the length of whatever gaps fell between them.

**awake::configure** ?`-tick` *ms*? ?`-gap` *ms*?
: Set the heartbeat period (default 1000) and the gap threshold (default 5000), and return both as a dict. `-gap` must be longer than `-tick`, or every heartbeat would be a gap. With no arguments it only reports.

## NOTES

Every read is itself a look. On a resume the timers that came due while the process slept all fire at once, in no useful order, and a deadline checked by one of them does not depend on the heartbeat having had its turn first.

An `awake::after` timer is an `after` timer re-armed for what is left. When it comes due early by the awake clock, because wall time ran while the process did not, it goes back to wait out the remainder.

A gap is measured from the look before it, so the running time between that look and the stop, up to one tick, is left out with it. The error is in favour of whoever the deadline judges.

The heartbeat needs the event loop. A program that blocks without one, polling around `after ms`, is seen only at its own reads; reading more often than the gap threshold keeps the time between them counted.

A callback that holds the loop longer than the gap threshold reads as a gap, and its time is not counted. Set `-gap` above the longest one the program has. A stretch shorter than the threshold always counts, so a suspend shorter than the threshold is charged as if the process had run through it.

A wall clock set forward by more than the threshold reads as a gap. Set back, it adds nothing and is not a gap; `after` timers already armed would run late by the step, so the look that sees it re-arms the heartbeat and every pending timer.

The heartbeat is armed by the first call, not at load. A program that loads the module and never calls it has nothing in its event queue.

## REQUIREMENTS

Tcl 9. No Tk.

## KEYWORDS

clock, timer, after, deadline, timeout, suspend, sleep, resume, watchdog, event loop
