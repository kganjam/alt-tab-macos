# AltTab (kganjam fork) — Architecture & Subsystem Map

Bootstrap doc for agents/devs working on **this fork**. It orients you to the
codebase, the subsystems we have heavily customized, and where the deeper docs
live. Read this first, then `AGENTS.md` (workflow rules), then the per-subsystem
docs linked below.

> This is a customized fork of [lwouis/alt-tab-macos](https://github.com/lwouis/alt-tab-macos).
> All of our work lives on branch `parallels-coherence-focus-fix` (the working
> mainline) and is mirrored to `master` on the fork. See **[UPSTREAM.md](UPSTREAM.md)**
> for how to pull changes from the original project.

## What this fork focuses on

Beyond stock AltTab, this fork invests heavily in:
1. **Per-window focus correctness** across Mac↔Mac, Parallels Coherence↔Mac, and
   Par↔Par transitions (never raise all of an app's windows — see the hard gate
   in `AGENTS.md` "Per-window focus behavior").
2. **Z-order stability / recency** (MRU order survives restarts, Coherence
   handoffs, lifecycle churn).
3. **Background thumbnail capture** that stays within macOS's per-client
   IOSurface budget (the subsystem that caused — and now guards against — a
   WindowServer crash; see below).

## Bundle architecture (shim + dylib)

The installed app is a tiny C shim that `dlopen`s the real Swift app as a dylib,
so dev iteration never breaks the code-signing seal / TCC grants. Full details
and the **TCC seal rules** are in `AGENTS.md` → "Bundle architecture" and
"Code signing & TCC". Entry point: `src/main.swift` (`@_cdecl("alt_tab_main")`).

## Source map (where things live)

| Subsystem | Key files | Notes |
| --- | --- | --- |
| App lifecycle / panel | `src/ui/App.swift`, `src/main.swift` | show/hide, focus commit, the in-panel thumbnail timer, profiler launch |
| Switcher panel layout | `src/ui/main-window/TilesView.swift` | tile grid, search field, and the line above the tiles with the full title of the window under the mouse, else of the selected one (`selectedTitle`; `showSelectedWindowTitle` turns it off; not in App Icons style, which has its own). The line makes the panel taller and never takes height from the tiles: a full grid already uses all of `maxThumbnailsHeight` |
| Titles pane (option) | `src/ui/main-window/TitlesPane.swift` | the full titles on the right of the tiles, in tile order (`showTitlesPane`, off by default; `titlesPaneWidth`; Thumbnails style only). A row stands for its tile: hover (`TileOverView.updateHover`) and clicks (`CursorEvents.findTile`) resolve a row to its `TileView` and go on as for the tile. Its width comes out of the grid (`TilesView.gridWidthMax`), not out of the tile size. The titles under the mouse are never scrolled by hover, only by the wheel |
| Side pane (options) | `src/ui/main-window/SidePane.swift`, `SidePaneLayoutTestable.swift` | above the titles, the Desktops (`titlesPaneOtherSpaces`) and the key of the tiles' colors (`windowColorAttribute`; colors and Desktop names come from `windowAttributesFiles`, `WindowAttributes`); below them, the most recently used windows that are no tiles, per Desktop. Its parts are not tiles: `CursorEvents` resolves a press with `SidePane.target(at:)` and acts only when it is released on the same target. An eye, a name or its digit (`SidePane.pressDigit`, from the local key monitor) changes `WindowGroups.filter` (`WindowFilter`: only these values, on every Space, or all but these) and `App.showOtherGroup` lays the tiles out again. Resting on a name or on a Desktop sets `WindowGroups.preview` after 150 ms; with the pane on, the grid always has its full size (`TilesView.layoutParentViews`), so the part stays under the pointer. After a click nothing is previewed until the pointer has left that part. Desktops are looked up by space id, never by `spaceIndexes`, which are positions and change when macOS reorders Desktops. `--side-pane` lists the parts and hit-tests each; `--side-pane-press=<index>` does what a click does, `--side-pane-rest=<index>` what resting does (-1: leaving) |
| API for other programs | `src/logic/events/ApiTestable.swift` (requests), `CliEvents.swift` (`CliServer.api`) | `docs/api.md`. JSON over the CLI's message port; ops are generic (attribute and value, no other program's words). Add an op only with a caller, and to `ApiRequest.ops` |
| Windows on other Spaces after a restart | `src/logic/WindowTokens.swift` | AX lists only the current Space's windows, and the brute-force scan stops at 1000 element ids, so an old process's windows on other Spaces stayed unknown until their Space was visited. Each element's remote token is saved within 10 s of a window being listed or removed, and tried at launch until the app answers (log tag `AXTOKENS`). A token goes only once its window has been listed or WindowServer no longer has it, so an app that hangs at launch loses none |
| Windows WindowServer has and AltTab does not list | `UnlistedWindows` in `src/logic/WindowTokens.swift` | Reviewed on each Space change and when the panel hides. An app with one on another Space is not "an app with no open window" (that tile is on every Space); an app with one on the Space you came to is asked for its windows |
| Which window in Windows is which Parallels window | `src/logic/GuestWindows.swift`, `GuestWindowsTestable.swift` | The WinSide helper finds a window by its title and takes the front one that has it, so with two notes of one title the other one came up, also from another Space. Where a title is shared, AltTab lists the guest's windows and names the target's by HWND (`SET`). The HWND is known from when the titles still differed (kept across restarts, used only while both sides have the same title), or is the one left over. Else the nth used is taken for the nth from the front, but only if two known ones or more are in the same order on both sides, those left were used since they were listed or minimized (`Window.isPlacedByUse`), and the list is from before the Mac side of the switch; such a guess is never kept, and does not count against the window that is in front. If it cannot be told or the list is late, the helper is asked by title: sending nothing leaves the keyboard in the old window (REL-110). Titles are read from WindowServer first, since `--focus` does not go through the panel, which refreshes them. |
| A Parallels window on another Space while its app is active | `Window.focus`, `isOnShownSpace` in `src/logic/Window.swift` | An active app's AX raise does not change the Space (2026-12-28: OneNote stayed on its Space though Windows had the right window). Such a target goes the way of a switch from another app: SLPS with its window id, then the key-window event, which is what changes the Space. |
| The Space of a minimized window | `src/logic/WindowSpaceTestable.swift` | WindowServer says none while it is minimized. It keeps the last one known, else the one most of its app's windows are on; taking the visible one made it follow you to every Space |
| Window / app model | `src/logic/Window.swift`, `src/logic/Windows.swift`, `src/logic/Application.swift`, `src/logic/Applications.swift` | `Windows.list` is the source of truth, **mutated on the main thread only**; `Applications.removeZombieWindows()` is the GC for windows that closed without an AX event |
| Focus / z-order / recency | `src/logic/Windows.swift` (`sortByLevel`, z-order enforcement, `updateLastFocusOrder`, persisted MRU), `Window.focus()` | Never replace `Window.focus()`'s SLPS→makeKey→AX sequence with app-level activate |
| Parallels Coherence | `src/logic/Window.swift` (Parallels focus + `scheduleFrontmostRepoke`), `src/ui/App.swift` (`scheduleParHideUi`), `src/logic/ParallelsKeyRouting.swift` | Coherence wraps the guest app as one shim wid; SLPS semantics differ. A helper's own AppKit windows (the stuck "Starting…" launcher panel) are not guest windows: hidden from the switcher, and a helper whose panel held its key window is entered by re-activating it from the target (REL-114) |
| **Thumbnail capture + IOSurface budget** | `src/logic/events/WindowCaptureEvents.swift`, `src/logic/ThumbnailCache.swift`, `src/logic/BackgroundThumbnailRefresher.swift`, `src/ui/generic-components/LightImageLayer.swift` | See dedicated section below |
| Events / observers | `src/logic/events/*.swift` (`AccessibilityEvents`, `ScreensEvents`, `SpacesEvents`, `RunningApplicationsEvents`, `SleepWakeEvents`) | AX/window/app/display/space notifications |
| Diagnostics / logging | `src/api-wrappers/Logger.swift` (`Diagnostics`) | level-gated categories; logs to `/tmp/alttab/latest.log` & `/tmp/alttab-run.log` |
| Preferences / runtime flags | `src/logic/Preferences.swift` (`Preferences`, `enum RuntimeFlags`) | **Every flag must agree between the `defaultValues` dict (registered into UserDefaults) and its `RuntimeFlags` accessor default** — a mismatch silently lets the dict win |
| Private SkyLight APIs | `src/api-wrappers/private-apis/SkyLight.framework.swift` | `CGSHWCaptureWindowList` (HW window capture), SLPS, connection id |

## Thumbnail capture & the IOSurface budget (read before touching capture)

AltTab screenshots each window for the gallery via two paths:
- **ScreenCaptureKit** (`SCScreenshotManager.captureSampleBuffer`) for native windows.
- **Private `CGSHWCaptureWindowList`** for Parallels Coherence windows and as the
  SCK fallback (it can capture minimized windows; SCK cannot).

Both return **IOSurface-backed** images. WindowServer keeps a **per-client
IOSurface tally** and calls `abort()` (`WSIOSurfaceDebugTallyAndAbort`, crashing
the whole graphics session) if a client holds too many. A background refresher
that captured every window forever, retaining one live IOSurface per window,
blew past that budget over a multi-day session → WindowServer crash.

Design that keeps us under budget:
- **`ThumbnailCache`** (`src/logic/ThumbnailCache.swift`): thread-safe per-window
  store + a min-heap scheduler. Tiers: `hot` (recency top-N, default 10), `warm`
  (shown), `cold` (off-screen/minimized). Cadence: 5s / 60s / 300s.
- **`BackgroundThumbnailRefresher`** (`src/logic/BackgroundThumbnailRefresher.swift`):
  500ms tick, pops due windows, skips minimized (frozen content), runs a ~30s
  **reconcile** (`removeZombieWindows`) so closed-without-AX-event windows release
  their surfaces, and emits the `THUMBCACHE` profiler line.
- **IOSurface-backed thumbnails, bounded not detached** (default): thumbnails are kept
  as live IOSurface-backed bitmaps (GPU-resident → fast first paint after idle; malloc
  bitmaps get memory-compressed while idle and are slow to fault+re-upload cold). The
  surface budget is bounded by the *lifecycle* fixes — unregister-on-close, the ~30s
  zombie-GC reconcile, the in-flight watchdog — so held surfaces track the live-window
  count rather than growing unbounded. (Unbounded growth — leaked surfaces for windows
  that closed without an AX event, over a multi-day session — is what crashed
  WindowServer, **not** the per-window surface.) `ThumbnailBitmap` in
  `WindowCaptureEvents.swift` + `bgThumbnailDetachNonHotTier` (default **off**) is a
  fallback that detaches non-hot captures into malloc bitmaps if the count ever creeps up.
- **Main-thread state snapshot** (`CaptureRequest`): per-window `size`/`scaleFactor`
  are snapshotted on the main thread before the concurrent `screenshotsQueue`
  runs, so the queue never reads main-owned `Windows.list`/`Window.size` (heap-race
  crash class).
- **`cachedSCWindows`** is lock-guarded; **`ActiveWindowCaptures`** is a
  token+watchdog counter; **`CGS_CONNECTION`** is computed (self-heals after a
  WindowServer restart).

**Second crash mode — the capture retry-storm (REL-102, distinct from the surface budget above):**
The budget fixes bound *how many surfaces we hold*, but a separate failure comes from
*re-dispatching captures that never complete*. Some windows (offscreen / Parallels
Coherence / dead-surface) return no capture completion at all. The original
`ThumbnailCache.rescueStuckInFlightLocked` cleared such an in-flight capture after 15s
and re-queued it at `now+1` **unconditionally**, so ~10 un-capturable windows were
re-dispatched every cycle forever. `bgThumbnailMaxConcurrent` bounds AltTab's own
in-flight count but **not** WindowServer/replayd work: under SCK each abandoned capture
strands a `replayd` thread that never returns, so the leak grows with time until replayd
hits its **513-thread dispatch limit** and its turnstile chain wedges WindowServer's main
thread → beachball (2026-07-15) / userspace-watchdog kill (2026-07-28). Three invariants
now prevent it (all flag-gated, default on):
- **Quarantine un-completable windows** (`ThumbnailCache`): a timed-out capture backs off
  exponentially and, after `bgThumbnailCaptureTimeoutQuarantineThreshold` (3) consecutive
  timeouts, is suspended for `bgThumbnailCaptureQuarantineMs` (300s). Never re-dispatch a
  window that isn't completing. Resets on any completion/activation. Logs `THUMBQUAR`.
- **WindowServer circuit breaker** (`BackgroundThumbnailRefresher.captureBudgetThisTick`,
  fed by `ActiveWindowCaptures` capture-latency/expiry telemetry): closed→open on an
  expiry burst (`bgThumbnailOverloadExpiryThreshold` 5 in 60s) or high latency; open pauses
  **all** dispatch for a cooldown; halfOpen sends exactly **one probe** and only recovers
  if it completes. So stranded-thread growth is **O(1) per cooldown, not O(time)**. Logs
  `OVERLOAD`. This — not the per-window quarantine alone — is the systemic guarantee.
- **Display-off / screen-lock hold** (`SleepWakeEvents` + `App.holdThumbnailCapturesForDisplayOff`):
  `screensDidSleep/Wake` + `com.apple.screenIsLocked/Unlocked` hold captures for the whole
  off/locked span (WindowServer isn't compositing then; captures strand and flush as a herd
  on unlock).

**Freshness is event-driven, not polled (REL-103).** A capture returns whatever the app last
presented to WindowServer. Apps that stop painting hidden windows — Edge/Chromium when
occluded, lazily-restored "sleeping" tabs after a reboot, Coherence guests — keep a frozen
(blank or old-page) frame there, so re-capturing them faster can never be fresher; it only
loads WindowServer (the idle backoff already sees the identical hash). Verified 2026-09-12
by dumping the cache (`AltTab --dump-thumbnails=<dir>`): restored Edge windows held blank
content areas and one held a different page's frame. Freshness therefore comes from
capturing at the moments pixels are actually fresh, all through the existing gates:
- **Session source** (`BackgroundThumbnailRefresher.captureSessionSource`, source
  `.sessionSource`): the window an AltTab session leaves is captured at session start while
  still frontmost — one capture per session, skipped under pressure/quarantine/recent
  capture, exempt from the post-selection pause so it lands if the user commits mid-flight.
  Previously nothing captured it (the target's AX event only bumps the target, and the
  on-show refresh is dropped when the panel closes first).
- **Activation settle** (`noteRecentlyActive`): the newly focused window is captured after
  `bgThumbnailActivationSettleMs` (1.5s) so it has repainted; the displaced one immediately.
- **Content change** (`noteContentChanged`, from `Window.updateFromAxAttributes` title/size
  changes and Coherence `refreshTitleIfChanged`): one settled capture, spaced
  ≥ `bgThumbnailContentChangeMinIntervalMs` (15s) per window. If that capture is
  pixel-identical the window is marked **frozen** (`THUMBFROZEN`, `frozen=` on `THUMBCACHE`)
  and further title changes are ignored until activation, a resize, or a real pixel change
  — so ticking titles on hidden windows cost ≤ 1 capture per visibility epoch.

**macOS 26+ lights the screen-recording indicator for EVERY window capture (REL-104).** The
purple Control Center pill used to be a ScreenCaptureKit-only cost; measured 2026-09-18 on
macOS 27.0 (26A428), the private `CGSHWCaptureWindowList` path lights it too, and it lingers
**~8–12s after the last capture**. So any background cadence (hot tier 60s) keeps it lit
essentially all the time. There is no capture API that avoids it, and the indicator itself is
a privacy signal — do not try to suppress it. The only lever is **not capturing**:
- `captureWindowsInBackground` (General tab, user-facing) off → captures only while the
  switcher is on screen. The refresher's tick returns early, and the session-source capture is
  skipped (a session — and every fast alt-tab that never shows a panel — starts before the
  panel is up, so capturing there would light the pill with nothing on screen).
- `hideThumbnails` on (or `thumbnailCaptureEnabled` false) → no captures at all, no pill ever.

**Surface watch:** the `THUMBCACHE` log line (perf level, ~every 30s) reports
`windows=` (tracked/live windows) and `surfaces=` (held IOSurface-backed thumbnails).
`surfaces` should track `windows` and **not grow** unbounded over a long session; a
rising `surfaces` decoupled from `windows` means a surface leak regressed. If it ever
creeps toward the WindowServer per-client tally, flip `bgThumbnailDetachNonHotTier` on.
For REL-102 the health signals on the same line are `inFlight` (must NOT stay pinned),
`expired`/`recentExpiries`/`timingOut`/`quarantined` (~0 in steady state), and
`captureLatencyMs` (tens of ms); `OVERLOAD`/`THUMBQUAR` are warn-level events.
`ws-mem-watch.sh` trends these plus the replayd thread count every 5 min.
Tunables: `bgThumbnail*` in `src/logic/Preferences.swift`.

**Another app screen-recording (REL-116).** `ScreenCaptureGuard` reads `CGSIsScreenWatcherPresent`
(WindowServer's shared scoreboard byte: true while any client holds a display/content stream; no
round trip) on the refresher's 500ms tick and before every capture request, and
`ForeignCaptureDetector` (pure, unit-tested) ignores samples that overlap AltTab's own SCK
screenshots (they blip the byte ~30ms). While another app streams: no background captures, and for
requests made with the switcher open `ForeignCaptureBudget` (pure, unit-tested) lets each tile in view be
captured once per opening: 32 at once and 4 a second after that, one per half second while our own captures
are slow, none but the selected one while a capture never came back. Refused tiles, and those a filter, a
search, a scroll or a Desktop's preview brings in, are asked about again every half second. A stream can be
light and last for days (REL-121), so the byte alone must never stop the tiles in view. Health: `another app
is screen-capturing: N of M windows captured`, and `foreignCapture=` / `guardSuppressed=` on the `THUMBCACHE`
line. Tunables: `screenCaptureGuard*`.

Full incident write-up and the other capture-path fixes: `experiments/release-issue-monitor.md`
(REL-100/REL-101/REL-102) and `experiments/release-risk-code-review.md` (Thumbnail/capture row).

## Diagnostics & profiling

`Diagnostics.log(category, message)` in `src/api-wrappers/Logger.swift` is
level-gated. Set the level with:
`defaults write com.lwouis.alt-tab-macos diagnosticsLevel <off|error|warn|info|perf|trace|verbose>`
(default `info`). `perf` adds switch timing, `REFRESH`, and `THUMBCACHE` counters;
`trace` adds z-order mechanics. Logs stream to `/tmp/alttab/latest.log` (and
`/tmp/alttab-run.log`). Always inspect the log, not just script exit codes.

## Build / test / run

- **Build/dev/install:** `bash ai/build.sh {compile|dev|install}` — the only
  supported loop. `compile` after every edit; `dev` for TCC-safe runtime tests;
  `install` only for shim/Pods/entitlements changes. (See `AGENTS.md`.)
- **Compile check (CI-style):**
  `xcodebuild -workspace alt-tab-macos.xcworkspace -scheme Debug -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build`
- **Unit tests (pure-logic):**
  `xcodebuild test -workspace alt-tab-macos.xcworkspace -scheme Test -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`
  Cover Appearance, shortcut recorder, keyboard-events utils, search acronyms, hold-to-cycle pacing.
  They do **not** cover focus/capture — those are validated by the eval harness.
- **Profiling:** `ai/profile.sh` (Time Profiler / tracing).

## Eval harness & release gate (focus/z-order/capture correctness)

Mechanical unit tests can't prove focus/z-order/Coherence correctness. That is
what the `ai/` eval scripts + the release gate are for:
- **`experiments/release-issue-monitor.md`** — the canonical list of every known
  regression class (REL-001…), each with a failure signal, required checks, and
  current coverage. **Check changes against this before claiming a build good.**
- **`experiments/release-risk-code-review.md`** — maps release issues to risky code.
- **`experiments/focus-hypotheses.md`** — claims/hypotheses/evidence log (read before
  changing focus/z-order/latency/Coherence/display behavior).
- **`experiments/notebook.md`** — chronological experiment + profiler run history.
- **`ai/eval-*.sh`** — the live evals (focus transitions, rapid overlap, restart
  z-order, minimized order, copy-after-focus, thumbnail/window coverage, external
  launch). Guarded by `ai/eval-user-idle-guard.sh` and `ai/eval-popup-storm-guard.sh`
  (exit `86` = contaminated desktop, stop). Run each ≥3×; treat user activity as
  contamination. See `AGENTS.md` for the full required-checks list.

## Upstream

`upstream` = lwouis/alt-tab-macos, `origin` = this fork. See **[UPSTREAM.md](UPSTREAM.md)**
for the pull/merge workflow and the current divergence assessment.
