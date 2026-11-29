# Build plan: raid lead view, one panel, quick-fill plan editor

The design is in `docs/RAID_LEAD_VIEW.md` (pass 5 and the planner picks). This is how to build all of it. Nothing is built until he gives the go; the version number is his call.

## Shape

One schema pass first, then small lanes in parallel worktrees, then one integrator. Each lane owns its files and touches no one else's. After all lanes are in, one adversarial review, then a walk sheet for him.

## 0. Schema (one lane, first; everything else builds on it) — built 23 Nov on branch `raid-lead`

As built:
- **Plans:** a plan's boss is the encounter ID from ENCOUNTER_START (lane C maps the Adventure Guide's bosses onto it).
- **Active plan:** `CC:ActivePlanName` picks the fought boss's plan, else the plan for the boss about to be pulled (`CC.nextBoss`, which lane C sets), else the plan with no boss.
- **The night's pulls** are saved in `db.pulls`, not kept in memory as first written here, so a /reload keeps them.
- **Learned times:** `db.bossTimes[encounter][difficulty or 0] = { pulls, abilities = { [text] = { at, seen } } }`.
- **Panel parts:** `CC.PANEL_PARTS` / `CC.PANEL_SETS` / `CC:PanelPartOn` are in Options.lua, beside `CC.WINDOWS`.
- **Saved defaults:** `CC:FillDefaults` replaces the old fill, which put the default's own table into a save.
- **Tests:** `tools/tests/schema.lua`.

- **Window settings:**
  - `db.panel = { mode = "panel" | "separate", edge = "left" | "loose", width, parts = { [key] = on }, open = { [key] = folded or open }, tabs }`.
  - Per-role starting sets in `CC.PANEL_SETS`.
  - Existing per-window positions stay for Separate mode.
- **Board and boss settings:**
  - `db.board = { state, x, y }`.
  - `db.bossPart = { portrait, health, attempts, abilities, attemptsFrom = "dbm" | "bigwigs" | "cdc" }`.
- **Plans:**
  - `db.plans[name]` gains `boss` (the journal encounter ID) and `difficulty`.
  - `db.activePlans[boss .. ":" .. difficulty]` replaces the single `db.activePlan`.
  - Old plans migrate with no boss and stay usable.
  - A row keeps `timer` (now "Soul Tide (2)" for one cast; `TimerMatches` in Plan.lua already matches that), `at`, `player` and `spellID`.
- **Learned times:** `db.bossTimes[encounter][difficulty][ability] = { times, pulls }`, noted from the boss-mod bars.
- **Pulls of the night:** `CC.pulls` holds every pull of the night, not just the last. It is kept in memory and cleared at a new instance, like today's `CC.lastPull`.
- **Message format:** the P plan string gains `b=<encounter>` and `d=<difficulty>`. Older copies ignore keys they don't know; check that against `docs/MESSAGE_FORMAT_2.md` and its sync tests before relying on it.

## Lanes (in parallel once the schema is in)

| Lane | Builds | Files |
|---|---|---|
| A. One panel | Every window in `CC.WINDOWS` becomes a part of one left panel: folding sections or tabs, the ⇱ handle to pull a part out and drop it back (from the joined-block code in Setups.lua), the One panel / Separate switch (Separate = today's windows), role sets, width, left edge or loose. In combat the panel keeps its size, and its ⚙ waits for the fight to end. | new `Panel.lua`, Setups.lua block code |
| B. Command board | The top-edge board for leaders and assists: an edge tab, pull it off or dock it, columns for rez and lust, raid cooldowns, the next plan calls (Post plan, Edit plan) and the dead list, built from the data the windows already read. | new `Board.lua` |
| C. Boss part | Read from the Encounter Journal: the instance's bosses, the next one not killed, the portrait, and the abilities with their role marks. Attempts come from DBM's saved stats, BigWigs' stats or CDC's own count of the night. Health shows as a StatusBar (it takes the hidden value). The ability column has Adventure Guide tooltips and counts down to the next cast. There is a fallback where a client lacks the journal. | new `Boss.lua` |
| D. Learning and pulls | Note each boss-mod bar's start per ability on every pull (in a pcall; hidden bars are skipped), keep every pull of the night, and pick the best one. | Plan.lua, Setups.lua pull log |
| E. Plan editor | Replaces the 14 blank rows on the Plans tab: the boss list, plans per boss, rows per boss cast grouped by phase, three suggestions per slot, take turns, Fill it for me with locks, From your best pull, Last week's plan fixed for tonight, Angry Assignments and MRT import, and the late check. Rotation order and teams stay. | new `PlanEditor.lua`, Options.lua Plans tab |
| F. Roster | A Before the pull line ("N plan calls have nobody" with Fix) and an auto-swap setting. A swapped-in player is told: an addon message where they run CDC, a whisper where they don't. | Plan.lua, Board.lua checklist hook |
| G. Timeline | A CDTL3 marks API (marks at fight times, each with an icon and a label) on its Fight Timeline, which CDC fills from the active plan and the boss's casts. CDC's own timeline part is for when CDTL3 isn't loaded. | `cdtl3-dev` FightTimeline.lua and API.lua (its own branch and release); Bridge.lua |
| H. Looks | Rounder frames in `CC:StylePanelFrame`. The flat, square skin when ElvUI is loaded. | Essentials.lua `StylePanelFrame` |

## Integrator (one, last)

- All six TOC file lists.
- Tour.lua: the tour walks the panel's parts and the board instead of seven windows.
- Options Getting Started and `CC.WINDOW_HELP`.
- Every new phrase through `L[...]` and `tools/gen-enus.py`.
- The test suite green on all six TOCs, with new harnesses for the panel, board, boss part and editor.
- The WoW API check at 0 warnings and `dupes.py` at none.
- CHANGELOG `[Unreleased]`.

## Check in game (probe lines on his walk sheet; the lanes build with fallbacks and don't wait)

- **Encounter Journal:** portrait and abilities on Retail; whether Era, TBC, MoP and Forever have them.
- **Health text:** whether a "91%" reads on the health bar under Midnight's hidden values.
- **Boss-mod bars on Retail:** how many hide their text or length.
- **Boss timeline on Retail:** `C_EncounterTimeline` (Forever has none, CDTL3 probe 13 Nov).
- **Angry Assignments:** reading its displayed page on Retail.
