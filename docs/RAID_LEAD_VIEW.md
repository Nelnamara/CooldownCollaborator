# Raid lead view and one panel (design, waiting for a go on scope)

Status, 23 Nov 2026: he called the fifth mockup "well planned and polished" and asked to save it
for a go on scope and design before any of it goes into the addon. Nothing is built.

## The mockups (artifacts, private; the source of each is in tools/look-boards/, not in git)

| Pass | Link | Source |
|---|---|---|
| Looks board (picks) | https://claude.ai/artifact/FXnwbkw8WvEYuC1k2ejurX | `tools/look-boards/leader` |
| 2, Raid Lead Drawers | https://claude.ai/artifact/QJVvG4HF6BChHzVFQ355Es | `tools/look-boards/leader-proto` |
| 3 | https://claude.ai/artifact/GH9rh2PDLRoCDV21SvNCRE | `tools/look-boards/leader-proto-3` |
| 4 (board folded into the window; rejected) | https://claude.ai/artifact/1gJkFe6MMmCfrEvwoLGngU | `tools/look-boards/leader-proto-4` |
| **5, the one to build from** | https://claude.ai/artifact/4WXG28HBYnKDPCSGLyce1p | `tools/look-boards/leader-proto-5` |

Each page keeps his notes in its own db collection "notes".

## What pass 5 settles

- **The command board** sits on the top edge for the leader and assists. It can be pulled off the edge, and its edge tab puts it away. It holds:
  - **The boss part:** portrait, a short health bar, attempts, and the boss's abilities on the right with the Adventure Guide's text on hover, counting down to the next cast in a pull. Its ⚙ switches each piece and picks where attempts come from (DBM, BigWigs or CDC's own count).
  - Then rez and lust, raid cooldowns, the next plan calls (Post plan, Edit plan) and the dead list.
- **One panel.** Every window CDC has today goes into one panel on the left edge: Essentials bar, main panel, Lane view, dead list, externals strip, mana strip and burst line, plus the fight timeline and the leader parts.
  - Each part folds, or the panel shows them as tabs.
  - Any part drags out by its ⇱ handle into its own window and drops back in.
  - The panel's ⚙ holds the parts list, width, left edge or loose, and the role's starting set.
- **The modular switch.** "One panel / Separate" puts every part back in its own window, as the addon is today. His words: "This can be turned on or off in case a user likes the modular style."
- **Role sets.** A raid member starts with a short set (no boss part, no leader parts). The leader's starts with the timeline, Essentials, main panel and dead list. ⚙ adds any part.
- **The fight timeline** is for raid members too, and can be switched off.
- **In a fight** the panel keeps its size, and ⚙ and the plan editor wait for the fight to end.
- **The plan editor** lists the instance's bosses and starts on the next one not killed. Each boss has its own plans and its own active plan. The "what it hangs on" choices are only that boss's abilities. It also reads an Angry Assignments page or an MRT note.
- **Rounder frames.** The ElvUI skin stays square.

## Unknowns to check in game before building

- Neither boss mod keeps a best health %: attempts show pulls or wipes, kills and the best kill time.
- Boss health under Midnight's hidden values: a bar can show it. A "91%" text needs a test.
- The portrait and abilities come from the Encounter Journal on Retail; the Classic clients are unknown.
- On Retail a boss-mod bar's text or length can be hidden ([Plan.lua:13](../Plan.lua)). Where it is, CDC can't learn that timer's times.
- Angry Assignments (Retail only, v1.17.0) has no time markers. A call takes its time from a leading time, a boss timer's name and number, or "on pull".

## Planner picks (23 Nov, Planner Looks board)

- **When a boss is picked:** "All of the above". The boss's casts are already rows with empty slots, with three ways to fill them:
  - Fill it for me, with locks and Fill again.
  - From your best pull, which needs CDC to keep every pull of the night.
  - Last week's plan, fixed for tonight.
- **Layout:** a list by boss cast. "List by default with optional timeline view - Plays nice with CDTL".
- **Filling one call:** three suggestions, "+ Take Turns option".
- **Roster changes:** tell me before the pull, "With an auto swap option - which would then notify the new person in the plan".

"Plays nice with CDTL" (his words, 23 Nov): when CDTL3 is in use, the plan's timeline shows there rather than in a second window. What CDTL3 has today (cdtl3-dev, read 23 Nov):
- **Fight Timeline** (FightTimeline.lua): a strip from the pull to a set time, with a now line, flags, and one row per cooldown *you* pinned. It has no boss casts and no plan calls.
- **Timer-type API** (API.lua: RegisterTimerType / StartTimer / StopTimer): what CDC's Bridge.lua already feeds the Caster lane with. It is for timers that are running, not for marks at a future time.
- **Boss timing** is CDTL3 ROADMAP "feature panel card 6", not built. Forever has no game boss timeline (probe, 13 Nov); Retail is unknown.

So the plan's calls and the boss's casts on CDTL3's Fight Timeline would need a small new CDTL3 API, for example marks at fight times with an icon and a label, which CDC fills from the active plan. Without CDTL3, CDC's own optional timeline view does the job.

These are picks, not a build order: scope and design come first, with him.

## Next

He gives the go on scope (which parts, in what order) and the design step. The plan editor's filling is being worked out separately on the Planner Looks board, https://claude.ai/artifact/3TtkPXEByVqSgkM6iZ4FnZ (source `tools/look-boards/planner`, picks in db collection "picks"). It asks four questions: what is already there when a boss is picked, the layout, filling one call, and roster changes.
