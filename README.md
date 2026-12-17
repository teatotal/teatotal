# teatotal

teatotal comes from tea lovers' affection for Tcl and the lamentation that the language has no public repository where anyone can put a module.

teatotal is that repository. A pull request adding a module is always accepted; whether a module is promoted on the front page is editorial, but the source goes in regardless, as long as no syntax error prevents it from being used in the simplest cases. If you wrote a module, PR yourself in. Anyone who fetched a module from here knows the one stable place its updates will keep arriving.

The gate is transparency, not review: a module here is plain Tcl source, one readable `.tm` file with no binary payload, so a PR is a diff anyone can inspect and what you fetch is what you can read. The one exception to always-accepted is malice; a module found to be malicious comes out. The rest of the rules we build as it moves.

There is nothing here to keep alive. No server, no client, no build farm, no registry format: a directory tree of `.tm` files is already a package repository, which is how TIP 189 designed them, and git carries the tree. Any clone is the complete archive, man pages included; the day this copy goes unmaintained, every clone already is the repository.

## The modules

The starting stock is in-house: modules grown inside our own desktop applications and cut out once their edges stopped moving. Every module here runs on Tcl 9. That is the house guarantee and the reason for the requirement: if your tclsh is 9.0, anything you fetch from this repository loads and works. For the in-house stock the label is tested, each suite running under tclsh9.0, or wish9.0 where Tk is involved, before a release lands here (see Tests). Each module is MIT licensed, self-contained in one `.tm` file, and has a man page beside it.

Drop a single module on your `::tcl::tm::path` and `package require` it, or take the shelf whole:

```sh
git clone https://github.com/teatotal/teatotal.git
```

```tcl
::tcl::tm::path add /path/to/teatotal/modules/deadman
package require deadman
```

Or put the whole shelf on the path:

```tcl
foreach dir [glob -directory /path/to/teatotal/modules -type d *] {
    ::tcl::tm::path add $dir
}
```

| Module                      | The problem it solves                                                                                                                                                                 |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [awake](modules/awake/awake.md)         | A deadline set with `after` or measured with `clock` counts wall time, so a laptop that slept through it, or an event loop one long callback held up, finds every timer due at once and judges whoever it was waiting on as late. awake is a clock that counts only the time the process was running: a heartbeat on the event loop notices a stretch nothing ran in and leaves it out, timers set on it wait for awake time, and a caller can ask whether such a gap happened. |
| [cdp](modules/cdp/cdp.md)             | Driving a browser over the DevTools protocol needs a websocket stack before the first command. cdp speaks minimal RFC6455 itself over a raw loopback socket: id-matched commands, an event buffer for reading the page's own network traffic, blocking reads for scripts and event-loop-pumping reads for a host whose loop must stay live. |
| [deadman](modules/deadman/deadman.md)       | An exec wedges, and the kill that follows takes the launcher while its forked children keep the lock file. deadman runs the command in its own process group, kills the whole tree on stall, wall clock, or the caller's own check, and reports the real exit code and which detector fired. |
| [dial](modules/dial/dial.md)           | A count running down wants a shape that cannot be read backwards: a shrinking bar still reads as a filling bar, and a bare number says nothing about how much of the wait is left. dial draws a disc with a dark wedge over the time still to run, sweeping away clockwise. Give it the end time once and it keeps the wedge moving itself, as a captioned disc in a label or a small mark in a treeview row. It is one inline SVG through Tk 9's own photo format, transparent outside the disc, so it sits on any theme or row colour. |
| [jobloop](modules/jobloop/jobloop.md)       | Background work on an event-driven app either blocks the loop or grows hand-rolled `after`/coroutine scaffolding with no cancel, no cap, and no account of what runs. jobloop runs each job as a coroutine on the loop you already have, with the full lifecycle: cancel mid-wait, per-kind caps, pacing floors and holds, an event stream. No `Thread` package anywhere; jobpool's event-loop twin. |
| [jobpool](modules/jobpool/jobpool.md)       | `tpool` runs your jobs but owns none of their lifecycle: you cannot cancel one that is already running, hold the queue, or cap one kind of work while the rest fan out. jobpool adds the per-job state machine, cooperative cancel and pause, per-kind caps, pacing floors and holds, and an event stream a subscriber follows; jobloop's threaded twin, built on the lifecycle class jobloop publishes, for work that burns CPU or blocks. |
| [leash](modules/leash/leash.md)           | Destroy a TclOO object and a timer it armed still fires, into a dead command name; the mixin's destructor cancels whatever is pending.                                                |
| [must](modules/must/must.md)           | A regular expression run over bulk text tests every haystack with the full matcher, when a plain substring scan could rule most of them out first. must derives from a pattern the literal factor every match must contain, so a caller gates lines, files, or index lookups with `string first` and runs the regex only where the factor appears - grep's dfamust as a Tcl proc, one-sided by design so it never rejects a real match. |
| [ocmdline](modules/ocmdline/ocmdline.md)     | Parsing that keeps occurrence order, because a flag that negates the one after it or cuts a list in two needs the order a settings dict throws away. Parse and help both render from one option table, so the help cannot promise a flag the parser refuses, which is the drift every hand-rolled argv loop eventually grows. |
| [querybuilder](modules/querybuilder/querybuilder.md) | A filter bar hand-rolled from comboboxes has no owner: applied state scatters across widgets, folding hides values, removal loses identity. querybuilder holds criteria as chips with stable ids, per-facet editors declared as data, and a collapse that summarizes but never hides. The structured half of [the query contract](query-contract.md); the consumer merges its fragment with searchfield's. |
| [searchfield](modules/searchfield/searchfield.md) | A search entry wired straight to the answer path scans the corpus on every keystroke, and the case toggle, scope picker, and filter pills around it grow as ad hoc glue. searchfield owns the line: debounced live publishing, a phrase-quoting grammar, region and case, consumer-supplied token pills, and promotion of typed structure into criteria. The typed half of [the query contract](query-contract.md); querybuilder is the structured half. |
| [streamdoc](modules/streamdoc/streamdoc.md)   | Stream a line into a Tk text widget while someone reads it, or fold a section above them, and their scroll jumps; streamdoc brackets every mutation so the line they are on stays put. |
| [streamtree](modules/streamtree/streamtree.md) | `ttk::treeview` cannot wrap a row, embed a widget in one, or take a streamed insert without the view jumping. This tree, drawn in a text widget under treeview's own vocabulary, can. |
| [tkdown](modules/tkdown/tkdown.md)         | Chat and transcript bodies arrive as markdown, which a text widget shows as raw markers; tkdown paints the forms such bodies carry (fences, tables, headings, lists, emphasis) onto plain tags, the parse half Tk-free. |
| [tomledit](modules/tomledit/tomledit.md)   | A tool writing into a TOML config file the user also edits by hand either round-trips the document through a parser, losing comments and spacing, or edits blind. tomledit is line surgery under path addressing (`screen.bloom`, `ssh.host[1].port`): an edit changes one key's bytes, everything else provably keeps its own, and a document beyond its flat-scalar subset is refused rather than guessed at. |
| [yamlmuster](modules/yamlmuster/yamlmuster.md) | A hand-grown validator for parsed YAML makes every caller pay for every check, and its rules files are code you have to trust. yamlmuster indexes rules by level, group, and severity for partial validation - you pay only for the checks you select, and `stats` shows the bill - and loads them through a policed interpreter whose whole command table is `level`/`child`/`rule`, so a rules file can only declare. Dict-in: your parser parses, yamlmuster validates, at a measured YAML 1.1 (tcllib yaml) compatibility level. |

## Demos

Each module's directory under `modules/` holds everything it ships: the `.tm` file, its man page, its tests, and a runnable demo - the layout tcllib and tklib use. One launcher shows every demo:

```sh
wish9.0 demos/gallery.tcl
```

The gallery lists the demos, paints the selected module's man page into a reading pane, runs a demo as a deadman-watched subprocess with its output streaming below, and shows its source - and is itself built from the module stock it demonstrates. Each demo also runs standalone:

- `modules/awake/awake-demo.tcl` - the wall clock beside the awake clock through a stretch with the event loop running and one with it frozen, then a timer that waits out a freeze (`tclsh9.0 modules/awake/awake-demo.tcl`).
- `modules/cdp/cdp-demo.tcl` - a real browser asked its version and evaluated from Tcl; launch Chromium with `--remote-debugging-port` and point `CDP_WS_URL` at a page target (header comment shows the two commands).
- `modules/deadman/deadman-demo.tcl` - a clean exit, a stall kill, and a TERM-trapper met with escalation; the same verdict dict for each.
- `modules/dial/dial-demo.tcl` - three countdowns on one clock, the wedge fully dark at the start of a window and fully lit at its end; the ringed disc shows the selection mark.
- `modules/jobloop/jobloop-demo.tcl` - two kinds of waiting work on one event loop, a paced kind launching in visible gaps, one job cancelled mid-wait between beats.
- `modules/jobpool/jobpool-demo.tcl` - a batch through a two-slot pool, every state change printed, one job cancelled mid-run, one kind held to a single worker.
- `modules/leash/leash-demo.tcl` - counters whose timers die with their owner; destroy one card and the others keep counting.
- `modules/must/must-demo.tcl` - the factor pulled from a handful of patterns, then a scan where the regex runs only on the lines the factor keeps (`tclsh9.0 modules/must/must-demo.tcl`).
- `modules/ocmdline/ocmdline-demo.tcl` - a tea timer whose help and parser render from one option table (`tclsh9.0 modules/ocmdline/ocmdline-demo.tcl --help`).
- `modules/querybuilder/querybuilder-demo.tcl` - a tea shelf filtered by criteria chips: combobox editors, one bespoke control, an optional facet revealed from the rail, chips that survive collapse.
- `modules/searchfield/searchfield-demo.tcl` - the two halves of the query contract wired by their consumer: typed terms merge with builder criteria, `origin:japan` promotes into a chip, a collapsed builder mirrors as pills in the field.
- `modules/streamdoc/streamdoc-demo.tcl` - a streaming feed of foldable regions that never moves the line you are reading.
- `modules/streamtree/streamtree-demo.tcl` - a sortable, resizable, streaming tree drawn in one text widget.
- `modules/tkdown/tkdown-demo.tcl` - a markdown sampler pane; the font-size spinbox refits the table live.
- `modules/yamlmuster/yamlmuster-demo.tcl` - a campaign ruleset over clean and broken dicts, two partial passes with the bill each one paid, a hostile rules file refused at load (`tclsh9.0 modules/yamlmuster/yamlmuster-demo.tcl`).

## Tests

Every module carries its standalone tests in its own directory, and one script runs them together:

```sh
tests/run.sh
```

The runner turns the StreamTree and StreamDoc audit gates on for the whole suite, so a passing assertion is not the whole bar: a test that silently desyncs a base-class mark still fails on the `INVARIANT @` line the gate writes. Tk tests run under `wish9.0` on a private Xvfb display, never an existing one where the windows would land over your work; the rest run under `tclsh9.0`. The script prints one line per test, exits with the failure count, and ends on `SUITE PASS` or `SUITE FAILED`. The `bench-*.tcl` scripts beside them are benchmarks, left out of the run.

## Contributing

Send a pull request with a `modules/name/` directory holding your `name-version.tm` file (lowercase name, as TIP 590 recommends) and a `name.md` man page beside it. The module is plain Tcl source and runs on Tcl 9: that is the promise every download from here carries, so yours carries it too. That is the whole bar: the PR will be merged.

The in-house modules grow inside the applications they were written for and sync here when a version is published. This repository is the published home of their source and man pages: the code evolves in its host, and each release lands here as the stable copy you fetch. If you carry one of these files in your own `vendor/` directory, `docs/vendoring.md` sets out how a copy tracks its release.

## License

[MIT](LICENSE).
