# CooldownCollaborator

> **WoW:** Retail 12.1.7 · MoP Classic 5.5.4 · TBC Anniversary 2.5.6 · Classic Era 1.15.9 · WoW: Forever 1.60.1 · **Author:** Nelnamara

CooldownCollaborator gives your group a live shared view of every major defensive and utility cooldown — who has it, how long until it's back, and whether it's ready to assign. Works for both 5-man party and full 40-player raids with automatic layout switching. One download covers all five clients, and each client tracks its own spell list.

**New in 2.1.0:** every window in one panel that docks on any edge, a raid lead board, the boss you're on with its abilities, a plan editor that can plan any raid before you're there, and a test mode that plays a made-up fight through every window. A What's New window opens once after the update (`/cdc whatsnew` any time).

**Try it in your groups.** Testing in all kinds of groups (dungeons, raids, battlegrounds, with friends who run it too) is encouraged and appreciated. Tell us what you see, good or bad, in [Issues](https://github.com/Nelnamara/CooldownCollaborator/issues).

---

## Features

- **One panel, on any edge** — every window is a part of one panel, docked on the left edge (the start), the right edge, or the bottom by your action bars, or loose. Parts fold open or shut, or show as tabs; drag one out by its grip to make it its own window. The orb folds the panel to a small round icon. `/cdc separate` gives each window its own place instead (see Placing the panel)
- **Raid lead board** — for the group's leader and assists, on the top edge: the boss, Battle Rez and Bloodlust, the raid cooldowns (click one to ask), the plan's next calls with Post plan and Edit plan, and the dead with a Call button each. In the panel, leaders also get Raid lead and Before the pull (flask, food, rez, lust, the ready check, the plan, and plan calls that have nobody)
- **Boss part** — the boss you're on or pull next: its picture, health, tonight's attempts and its abilities from the Adventure Guide, counting down to their next cast. CDC learns each boss's casts from your boss mod's bars, pull after pull (`/cdc bosstimes`)
- **Fight timeline** — the raid's cooldowns over the next three minutes, with a mark where the plan calls each one, red when it won't be back
- **Plan editor** — Settings › Plans: pick a raid or dungeon (where you are, or any of them ahead of time), then a boss, then fill a call for each of its casts from three suggestions, or let Fill it for me do it. Take turns, start from your best pull or last week's plan, or bring in an Angry Assignments or MRT note. When the roster changes, Before the pull says which calls have nobody and Fix swaps them
- **Test mode** — a made-up 45-second fight in a loop through every open window, solo or in a group, Party or Raid, with look-alike party and raid frames where Edit Mode puts yours. Nothing is sent and nothing is saved (see Test mode)
- **What's New window** — opens once after an update with what changed and the whole changelog; `/cdc whatsnew` opens it any time
- **The cooldown list** — one list. Running cooldowns first, ready ones folded per spell, two columns from 10 players, grayed dead and offline owners, a `?` on guessed ones, version dots by each name, the next Bloodlust in the title, an icon style, an effect bar for active externals, spell tooltips, click to ask (whisper; Shift for the group). Retail tracks 43 spells, each other client has its own list (see Tracked Cooldowns)
- **Roster capability scan** — knows who *can* provide Bloodlust/Heroism/Time Warp/Fury of the Aspects or a Battle Rez before anyone has cast anything, based on class and level (no Bloodlust or Heroism on Classic Era and WoW: Forever)
- **Essentials Bar** — slim always-visible view of those raid-wide resources: the first few ready providers then "+N", Battle Rez charges, Soulstones, world buffs, and a flask/food count
- **Lane View** — icons slide along a bar from "just used" to "ready"; ready providers line up on a row under each lane; `/cdc nexthit` rings what will be back by then
- **Request Rez** — raid leader/assist (or party leader, or anyone in a 5-man) targets a dead player and announces which Battle Rez provider is ready, by name; says when the raid's charges are gone and when the next one is back
- **Dead list** — a window listing the dead in the leader's order with a Call button each; opens when someone dies in combat
- **Externals strip, mana strip, burst line** — externals with owner and time left; mana spells with how many are ready and an Ask button anyone may press; your big cooldowns above the group's lust and Power Infusion
- **Ready alerts** — per spell: sound, row and bar flash, optional icon mid screen, optional warning N seconds before
- **Raid plans and rotation order** — a leader makes a plan in the plan editor and shares it over the group channel; a prompt bar shows your planned uses from BigWigs or DBM timers or a time into the fight; rotation order shows as numbers on the rows
- **Teams** — a tab on the panel for the players you pick
- **Your role** — Everything (default), Basics, Healer, Tank, DPS, each saying what it tracks; or tick whole kinds of spells
- **Joined windows** — in the Separate style, the panel, Essentials Bar and Lane View start as one block that moves together; pull one loose, drop it back to rejoin
- **Profiles and officer setups** — named profiles, export and import, per-character window places; an officer can send a setup, and members Accept, Not now or Never
- **Guild sharing** — off by default; adds a Guild tab and sends hello, state requests and states on the guild channel
- **Pulls and keys** — last pull log, post who is ready to raid chat, ask the group again when a key starts
- **Cauldron/Feast tracking** — register a consumable buff by spell ID once (`/cdc consumable`) and it's tracked like any other shared resource
- **Live countdowns** — refresh with green/yellow/red status coloring, or a lighter mode that refreshes less often
- **Class color coding** — per-class stripe and name coloring
- **Party and raid support** — tracks `party1`–`party4` in 5-mans and `raid1`–`raid40` in raids
- **Addon sync** — message format 2 (see `docs/MESSAGE_FORMAT_2.md`): hidden addon messages to your party, raid or instance group only (the guild only with guild sharing on), carrying your own cooldowns, buff status, version, battle rez charges, Soulstone placements and what leaders and officers share; late joiners and /reloads are filled in; old 1.x copies still work
- **Standalone settings window** — six tabs (Getting Started, Display, Lists, Spells, Plans, Profiles); not registered through Blizzard's Settings panel, so it never blocks your spellbook
- **Ready-now announcements** — when your own tracked spell comes off cooldown, your client tells the group
- **Works with CooldownTimeline3** — group cooldowns can show as icons on CooldownTimeline3's lanes (see below)
- **Translations** — every player-visible string goes through a phrase table (`Locales/`): deDE, esES, esMX, frFR, itIT, koKR, ptBR, ruRU, zhCN, zhTW. A language shows English until it is translated on CurseForge
- **Public feed** — other addons can read the group's cooldowns (`docs/API.md`)
- **Draggable and lockable** — position and scale saved between sessions

---

## Requirements

- One of: WoW Retail 12.1.7 (Midnight), MoP Classic 5.5.4, TBC Anniversary 2.5.6, Classic Era 1.15.9, or WoW: Forever 1.60.1
- No library dependencies
- CooldownTimeline3 is optional
- **Retail and WoW: Forever: both players need the addon.** The game hides other players' casts from addons there, so each client tracks its own cast and shares it. A player without the addon is invisible to it.
- **Classic Era, TBC Anniversary and MoP Classic: your groupmates don't need it for their cooldowns to show.** Other players' casts are read from the combat log. Ready-now announcements and flask/food status still come only from players who have the addon.

---

## Installation

Drop the `CooldownCollaborator` folder into your client's AddOns folder, or install via the CurseForge app. The same folder works on every client.

| Client | AddOns folder |
|---|---|
| Retail (Midnight) | `World of Warcraft\_retail_\Interface\AddOns\` |
| MoP Classic | `World of Warcraft\_classic_\Interface\AddOns\` |
| TBC Anniversary | `World of Warcraft\_anniversary_\Interface\AddOns\` |
| Classic Era | `World of Warcraft\_classic_era_\Interface\AddOns\` |
| World of Warcraft: Forever | `World of Warcraft\_forever_\Interface\AddOns\` |

Works immediately in any party or raid; `/cdc` toggles the panel.

---

## Works with CooldownTimeline3

CooldownCollaborator works together with the addon **CooldownTimeline3** (CDTL3), on every client both support. CC tracks and syncs your group's cooldowns. CDTL3 can show them on its lanes.

- When CDTL3 is loaded, CC adds a timer type called **Group cooldowns** at login.
- Each of your group members' tracked cooldowns (on Retail and WoW: Forever, those who run CC) then shows as an icon on a CDTL3 lane with a countdown. Your own aren't sent: CDTL3 already tracks your spells, with your real cooldown times. The icon leaves when the cooldown ends or the player reports it ready.
- Icons go to **Lane 1** by default. To pick another lane, or switch them off, open CDTL3 and go to **Filters > Defaults**, then choose **Group cooldowns**.
- To see who owns each icon, open CDTL3 and go to **Lanes > (your lane) > General** and turn on **Caster lane**. Each caster's name shows in class color under the icon.
- In CC's settings window, the checkbox **Show group cooldowns on CooldownTimeline3's lanes** turns this on or off. It is on by default and only appears when CDTL3 is loaded.
- CC works fine without CDTL3. The link does nothing then.

---

## Usage

### Slash Commands

- **`/cdc`** — Toggle main panel visibility
- **`/cdc lock`** / **`/cdc unlock`** — Lock or unlock the position of the windows
- **`/cdc reset`** — Reset the panel to its default position (in the one panel: docked on the left edge, 30% down)
- **`/cdc settings`** — Open the settings window
- **`/cdc essentials`** — Toggle the Essentials Bar
- **`/cdc lanes`** — Toggle the Lane View
- **`/cdc nexthit <seconds or M:SS>`** / **`/cdc nexthit off`** — Set or clear the Lane View's look-ahead: what will be back by then gets a gold ring
- **`/cdc roster`** — Print the current roster capability scan
- **`/cdc rez`** — Call a Battle Rez on your current (dead) target. With nobody targeted it calls the top of the dead list. The party leader, a raid leader or assist, or anyone in a 5-man
- **`/cdc lastpull`** — Print the last pull's log
- **`/cdc bosstimes`** — List the casts CDC has learned for the boss, from the boss mod's bars on earlier pulls
- **`/cdc lead`** — Open the raid lead board (the group's leader and assists)
- **`/cdc panel`** / **`/cdc separate`** — Every window in one panel, or each window on its own as before
- **`/cdc join`** — Put the parts you pulled out of the panel back in
- **`/cdc post`** — Post who is ready to raid chat
- **`/cdc report`** — Open a box with what to paste into a new issue on GitHub
- **`/cdc tour`** — Take the tour again: one step for each window that is on, with Lock in place at the end (it also runs by itself the first time you are in a group)
- **`/cdc test`** — Start or stop test mode: a made-up fight through every open window, nothing sent (see Test mode below)
- **`/cdc whatsnew`** — Open the What's New window: what changed in this version, and the whole changelog
- **`/cdc consumable <spellID> <seconds> <flask|food|other> <name>`** — Register a flask, food or Cauldron/Feast-style buff for tracking. `flask` and `food` count in the Flask / Food line; `other` is tracked but not counted. Leave the category out and it is guessed from the name (the word flask or food anywhere in it)
- **`/cdc consumable remove <spellID>`** — Stop tracking a consumable you added (they are also listed, with Remove buttons, on the Custom Spells tab in settings)
- **`/cdc verbose`** — Toggle detailed cast/sync logging, for diagnosing tracking issues
- **`/cdc debug`** — Print all tracked cooldowns, remaining times, and group/encounter state

### Settings

Open with `/cdc settings`, or right-click the minimap button. Six tabs: **Getting Started** (pick a window to read what it is for and see it with made-up players, Test mode, Take the tour, What's new, Report a problem, the CooldownTimeline3 link), **Display** (windows on or off, lock and reset, opacity and scale, Looks (frame style, background, border, bar texture, text size, font, panel and board size), lighter mode, windows only in combat or at a boss, guild sharing), **Lists** (Essentials bar and burst line choices, rezzers to skip), **Spells** (Your role, kinds of spells, Default Spells, Custom Spells), **Plans** (the plan editor, rotation order, teams) and **Profiles** (Default, New, Copy from, Delete and Reset like every Ace addon, export and import, officer setups, layouts, last pull). Settings > Spells opens with **Your role** cards.

Any other text after `/cdc` toggles the panel.

### Placing the panel

In the one panel style (the start; `/cdc separate` gives each window its own place instead) every window is a part of one panel. The panel sits in one of four places:

- **Left edge** (the start), its top 30% of the way down the screen. While Blizzard's raid frame manager shows (the small tab on the screen's left in a group), the panel starts just right of it and moves with it as it opens and closes. The panel's CDC tab stands on its right side.
- **Right edge**: the mirror of the left, flush against the screen's right side. Its CDC tab is on the panel's left side and reads bottom to top, like the left one. Nothing is kept clear on the right, so the panel may cover the quest tracker there; slide it out of the way.
- **Bottom edge**, by the action bars. The title row is at the bottom, the parts stack upward above it (the first part nearest the title row), and the CDC tab stands on the panel's top edge, near its left end. The panel uses the left or the right half of the bottom (the bars' side row, below):
  - **Beside the bars**, where that side has room for the panel (the free width from the screen's edge to the bars, less 8 units, holds the panel at its width and size). Its title row lies along the screen's bottom edge, 8 units from the bars, and it never covers them. On the left side it starts past the raid frame manager, as on the left edge.
  - **On top of the bars**, where that side has no room. WoW: Forever's default bars fill the whole bottom row on most screens, so this is what you see there. The title row rests on the bars' top edge, and the panel slides along their top within their width: from their left end on the left side, or up to their right end on the right side (again past the raid frame manager on the left).
  - Which of the two you get is checked again when the UI scale or the game window's size changes, when the panel's width or size changes, and as the panel refreshes, so a bottom panel can sit beside the bars on a big screen and on top of them on a small one. Your choice of the bottom edge and its side is kept either way.
  - The bars are the game's own bottom row: the main bar, the bottom left and bottom right bars, the micro menu, the bags and the main bar's gryphon end caps, whichever are shown in the bottom part of the screen (wherever Edit Mode put them). With ElvUI or Bartender CDC can't see the bars, so it takes the middle third of the screen's width, 90 units tall, as the bars.
  - The **▼** at the start of the title row folds the panel down to its title row, with the CDC tab still standing on top; **▲** opens it again. On the bottom edge the close button folds it too, and a click on the CDC tab folds or opens it.
- **Loose**: anywhere you drop it. A loose panel has no CDC tab until you put it away; then the tab on the left edge brings it back.

**Moving it.** Drag the panel by its title row. It comes off its edge at once and follows the cursor. While you drag, the edge it would dock on glows with a strip in the accent color, once the panel is within 60 units of it: the left edge (past the raid frame manager), the right edge, or the bottom on whichever side of the bars the panel's middle is over (along the free stretch of the bottom beside the bars, or along that half of the bars' top edge where there's no room beside them). Let go while an edge glows and the panel docks there, at that spot. Let go with no glow and it stays loose where you dropped it.

**Sliding it along its edge.** Drag the CDC tab instead. On the left or right edge the panel slides up and down; on the bottom it slides sideways, within its side of the bars (or along the bars' top, when it sits on them). It stays on the screen, and its place along the edge is kept. Pull the tab more than 60 units away from the edge (toward the middle of the screen; upward on the bottom) and the panel comes loose and follows the cursor, the same as a title-row drag: the glow shows, and letting go docks it or leaves it loose. A click on the CDC tab without dragging puts the panel away or brings it back.

**The gear.** The panel's gear pop-up has a **Sits on** row: **Left · Right · Bottom · Loose**. Left, Right and Bottom put the panel on that edge at its starting spot (30% down on the left or right; on the bottom, snug against the bars, or at their end when it sits on top of them); Loose puts it a little off the edge it was on. Moved to another edge, the panel opens. While the panel is on the bottom, a second row, **Beside the action bars**, picks **Left of the bars** or **Right of the bars**. The gear opens only out of combat.

**The undock button.** In the title row, between the gear and the orb. Docked, its tip says **Take off the edge**, and a click leaves the panel loose a little off the edge. Loose, its tip says which edge it came off (**Put back on the left edge**, the right edge or the bottom edge), and a click docks it there again at that edge's starting spot.

**Fold to an icon.** The orb button in the title row folds the panel to a round icon, on any edge. The icon shows a red badge with the number of dead, a green ring and glow while a Battle Rez is ready, and an orange dot while Bloodlust is ready; its tooltip lists them. Click it to open the panel as it was; drag it to move the icon (its place is kept). Before you first drag it, it sits beside the panel where the CDC tab is, or above the CDC tab on the bottom edge.

**Locked.** While the windows are locked (`/cdc lock`), the title row, the CDC tab and the icon don't drag. Clicks still work.

**In a fight.** The panel moves in combat as it does out of it, except while it holds a protected button: the Cast button on the Asks tab, when WhisperCast: Second Wind is loaded. Then moving it, sliding it, folding it (to the icon or, on the bottom, to its title row) and opening it from the icon wait for the end of the fight, and CDC says so in chat once.

### The raid lead board

The board (for the group's leader and assists, or anyone not in a group: `/cdc lead`, or right-click the minimap button) docks on the top edge, centered at the start.

- **Slide it along the top**: drag it anywhere on the board (its title row or its body; its buttons and rows keep their own clicks). Docked, the board moves sideways only, follows the cursor and stays on the screen; its RAID LEAD tab moves with it. The drag never takes it off the top, and it works in a fight. Where you leave it is kept.
- **The undock button** (⧉, in its title row): docked, **Take off the edge** makes it loose, below the top edge; loose, **Put back on the edge** docks it again. A loose board moves anywhere by its title row; dropped near the top edge it docks there, centered.
- The close button puts it away to its RAID LEAD tab on the top edge, and a click on the tab brings it back.

### The plan editor

Settings › Plans holds the plan editor (the board's **Edit plan** opens it too). On the left, pick where to plan, then a boss, then one of its plans.

- **Where you are** (the start) lists the bosses of the dungeon or raid you are standing in, starting on the next one you haven't killed. Outside one, it lists the bosses CDC already knows from your plans and pulls.
- **Plan a raid before you're there**: open the list at the top left and pick any raid or dungeon (raids first). Its bosses show in the game's order, wherever you are. A plan you make for one of them is for every difficulty, so when you walk in and pull that boss on Normal, Heroic or Mythic, it is the boss's plan. Make active and Share work as they do inside. CDC remembers your pick; while you stand in an instance, the editor opens on Where you are and keeps your pick for later.
- **A boss nobody has pulled yet** has no casts to fill. Use **+ Add call** to put calls at a time into the fight (1:30) or on a boss timer's text. After your first pull with DBM or BigWigs, CDC knows the boss's casts and lists them.

On Retail and MoP Classic the list is the Adventure Guide's current raids and dungeons. On Classic Era, TBC Anniversary and WoW: Forever it is the game's own list of raids and dungeons for that client; a raid the game data doesn't have yet shows once CDC updates its list.

### Test mode

Test mode plays a made-up fight through CDC's windows so you can see them move and place them where you want them, solo or in a group, without waiting for a real pull.

**Start it** with **Test mode** on Settings › Getting Started, the **Test mode** button in the panel's gear pop-up, or `/cdc test`. It starts only out of combat. Starting it ends the tour or a window's sample if one is showing.

**Stop it** with **Stop** on its strip, `/cdc test` again, or the same buttons in Settings and the gear (they read **Stop test mode** while it runs). It also stops by itself when a fight starts (it says so in chat), when you log out, and on a /reload: it is never kept on.

**What it shows.** A 45-second fight against a made-up boss, Rethilgore, over and over. Times below are seconds into the 45; spells come from your client's own list, so one your client doesn't track is left out (no Bloodlust on Classic Era or WoW: Forever), and a class your client doesn't have plays one it has.

- **0 to 5**: the pull countdown, on the Essentials Bar and the board's RAID LEAD tab ("pull 5" to "pull 1").
- **5**: **Pull** (each moment shows as a short note mid screen). The fight clock starts, the boss part (in the panel and on the board) shows Rethilgore's health draining to the kill, and its made-up abilities count down to their casts.
- **8, 12, 15, 21**: Shield Wall, Blessing of Protection (Hand of Protection on MoP Classic), Innervate and Tranquility are used and count down in the main panel, the timeline, the Lane View and the strips. The made-up plan, named "Test mode", calls Shield Wall, Blessing of Protection and Tranquility at their times.
- **18**: **Torvald has died**. He is on the Dead list, and the red badges on the CDC tab, the board's tab and the icon count him.
- **24**: **Lunastra casts Rebirth** on Torvald, and Battle Rez goes to 0 ready.
- **26**: Torvald is back.
- **30**: **Brightmane asks for Power Word: Fortitude** (a note only; it doesn't go in WhisperCast's Asks tab).
- **40**: **Rethilgore defeated**; at 45 it starts over, with every cooldown ready again.

**Party or Raid**, picked on the strip. Party is five: you (your own name and class) with Brakka, Lunastra, Brightmane and Torvald. Raid is twenty, and adds more raid cooldowns (Bloodlust at 6, Ironbark at 14, Anti-Magic Zone at 19, Blessing of Sacrifice at 23, Spirit Link Totem at 27, Rallying Cry at 29, Anti-Magic Shell at 31, Aura Mastery at 33) and a second death, Quill at 31.

**The strip** sits at the top center of the screen, below the board and its tab when they'd be in the way: **Test mode** · "a made-up fight, nothing is sent to your group" · **Party | Raid** · the fight clock ("pull in 5", then the time, then "defeated") · **Edit Mode** · **Stop**.

**The party and raid frames.** While test mode runs, CDC draws look-alikes of the game's own party frames or raid frames, made with the game's own art: on Forever and Retail the modern party frames, on Classic Era, TBC and MoP the Classic party frames (Party: the four other members, as the game's party frames never show you: class circles, the name, health and power), and the game's raid frames on every client (Raid: twenty in four groups, laid out the way your Edit Mode Groups setting says: separate groups in columns or rows under their "Group 1" to "Group 4" titles, or one combined flow with your Row Size and sort order; at the raid frame size set in Edit Mode, with its Display Border, the role icons where the client has them (not on Classic Era), class colors or your health color, and the power bars only when Display Power Bars is on, healers only if you picked that). With raid-style party frames turned on, Party draws you and the four with the raid look under the "Party" title, you first. The made-up group is in them, health wobbling a little, and Torvald grayed with "Dead" from 18 to 26. They sit exactly where your own party or raid frames are, placed the way the game places its own: where you moved them in Edit Mode, CDC uses the same saved spot (so raid frames anchored on the right grow to the left, as the game's do), at the same Frame Size; where they sit in the game's default spot, they follow the game frame's own spot (on a client without those frames, the game's starting spot beside the raid frame manager). A small "Test mode sample" label sits above them. They are CDC's own frames, never the game's, and CDC never changes the game's frames. They show only while the game shows none of its own party or raid frames with real people in them (solo, or with your group frames hidden); in a group with the game's frames showing, those are what you see.

**Edit Mode.** On clients with Edit Mode the strip has an **Edit Mode** button that opens the game's own Edit Mode, out of combat only (it reads **Close Edit Mode** while open). Its tip: tick **Party Frames** or **Raid Frames** there to see the game's own samples, with your name on each. While Edit Mode shows the game's party samples (or raid samples), CDC's look-alike of that kind hides. CDC never changes Edit Mode's settings; when test mode stops it closes Edit Mode only if the strip opened it.

**Nothing is sent and nothing is kept.** While test mode runs no addon message goes out, so your own cooldowns aren't shared with your group until it stops. No chat line or whisper goes out either: Call, Rez, Ask, Post and every other chat line or whisper CDC would send say "Test mode is on, so nothing was sent." A real plan notice made meanwhile waits and goes after test mode stops. Nothing it shows is saved: no plan, learned boss time, pull, kill or death.

**The panel shows while it runs**, even if you closed it and even solo. In the Separate style the windows that are on show the fight, and the ones that are off stay off. The board shows it when the board is open.

### Tracked Cooldowns

**Retail (43):** Rallying Cry · Shield Wall · Last Stand · Challenging Shout · Aura Mastery · Lay on Hands · Blessing of Protection · Blessing of Sacrifice · Intercession · Guardian of Ancient Kings · Ardent Defender · Guardian Spirit · Pain Suppression · Power Word: Barrier · Leap of Faith · Power Infusion · Anti-Magic Zone · Raise Ally · Icebound Fortitude · Vampiric Blood · Harrier's Cry · Heroism · Bloodlust · Spirit Link Totem · Ancestral Protection Totem · Healing Tide Totem · Time Warp · Ice Block · Soulstone · Revival · Life Cocoon · Fortifying Brew · Tranquility · Rebirth · Innervate · Survival Instincts · Darkness · Metamorphosis · Rewind · Rescue · Zephyr · Time Dilation · Fury of the Aspects

**MoP Classic (41):** Rallying Cry · Skull Banner · Demoralizing Banner · Mocking Banner · Shield Wall · Last Stand · Lay on Hands · Hand of Protection · Hand of Sacrifice · Hand of Salvation · Devotion Aura · Guardian of Ancient Kings · Ardent Defender · Power Word: Barrier · Divine Hymn · Hymn of Hope · Vampiric Embrace · Guardian Spirit · Pain Suppression · Power Infusion · Anti-Magic Zone · Raise Ally · Icebound Fortitude · Vampiric Blood · Bloodlust · Heroism · Spirit Link Totem · Healing Tide Totem · Stormlash Totem · Time Warp · Soulstone · Revival · Life Cocoon · Avert Harm · Fortifying Brew · Tranquility · Ironbark · Innervate · Rebirth · Stampeding Roar · Survival Instincts

**TBC Anniversary (23):** Shield Wall · Challenging Shout · Last Stand · Lay on Hands · Divine Intervention · Blessing of Protection · Power Infusion · Pain Suppression · Shadowfiend · Lightwell · Fear Ward · Bloodlust · Heroism · Mana Tide Totem · Earth Elemental Totem · Reincarnation · Misdirection · Soulstone Resurrection · Innervate · Rebirth · Tranquility · Challenging Roar · Goblin Sapper Charge

**Classic Era (16):** Shield Wall · Challenging Shout · Last Stand · Lay on Hands · Divine Intervention · Blessing of Protection · Power Infusion · Lightwell · Mana Tide Totem · Reincarnation · Soulstone Resurrection · Innervate · Rebirth · Tranquility · Challenging Roar · Goblin Sapper Charge

**WoW: Forever (17):** the same sixteen as Classic Era, plus Fear Ward, with Forever's own timers (Lay on Hands 20 minutes, Shield Wall 15 minutes).

**Combat rez providers:** Retail: Rebirth, Raise Ally, Intercession, Soulstone. MoP Classic: Rebirth, Raise Ally, Soulstone. Classic Era, TBC Anniversary, WoW: Forever: Rebirth (Soulstone is tracked there, a stone placed beforehand). On Retail every combat rez draws from one shared charge pool; with none left nobody can be rezzed.

Every rank of a spell counts on Classic Era, TBC Anniversary and WoW: Forever. Each client also tracks its own flask and food buffs. You can add any custom spell or consumable buff in-game.

---

## Changelog

### v2.1.2
- WoW: Forever: the new raids, Hyjal Summit and The Barrow Deeps, are in the boss list, so you can pick them in the plan editor and plan each boss
- Fixed: with the Asks tab open, a fight no longer prints "That waits for the end of the fight." in chat when you did nothing. The panel still waits quietly, and only says so when you click, drag or type a command in a fight
- Fixed: the plan editor's boss list stopped at 12, so the last bosses of Naxxramas and other long lists couldn't be picked. Scroll the list with the mouse wheel to reach them
- Retail: marked for 12.1.7, so it's no longer listed as out of date

### v2.1.1
- Test mode's strip at the top of the screen is half again as large, so it's easy to spot, along with its Party, Raid and Edit Mode buttons
- Fixed: with WhisperCast: Second Wind's Asks tab on, a roster change, a tab change or opening and closing the panel in a fight no longer causes an "AddOn tried to call the protected function" error. The panel's size and showing wait for the fight's end

### v2.1.0
- One panel: every window now sits in one panel, docked on the left edge of the screen at the start, each part folding open or shut (or as tabs), in a narrow, normal or wide width, docked or loose. Drag a part out by its grip to make it its own window and drop it back near the panel; the panel's gear picks what shows for a raid member and for a leader. `/cdc separate` (or the gear's Style) brings back today's separate windows, and `/cdc panel` puts them in one panel again. Upgrading players start in the one panel too
- The raid lead board, for the group's leader and assists: a board on the top edge with the boss, Battle Rez and Bloodlust, the raid cooldowns (click one to ask), the plan's next calls with Post plan and Edit plan, and the dead with a Call button each. Pull it off the edge or put it away to its tab; `/cdc lead` or a right-click on the minimap button opens it. In the panel, leaders also get Raid lead and Before the pull (flask, food, rez, lust, the ready check, the plan, and plan calls that have nobody)
- The boss part: the boss you are on or pull next, its picture, health, tonight's attempts (from DBM, BigWigs or CDC's own count) and its abilities from the Adventure Guide, counting down to their next cast
- CDC learns each boss's casts from your boss mod's bars, pull after pull, and keeps the night's pulls through a /reload. `/cdc bosstimes` lists what it learned
- The fight timeline: the raid's cooldowns over the next three minutes, with a mark where the plan calls each one, red when it won't be back. With a CooldownTimeline3 that has fight marks (its next release), the plan's calls and the boss's casts also show on its Fight Timeline
- A new plan editor on the Plans tab: pick the boss, then fill a call for each of its casts from three suggestions, or let Fill it for me do it, take turns, start from your best pull or last week's plan, or bring in an Angry Assignments or MRT note. Calls that won't be back in time show in red
- When the roster changes, Before the pull says which plan calls have nobody and Fix swaps them; an auto swap can do it by itself (off by default). Whoever is swapped in is told, by CDC where they run it, by whisper where they don't
- Rounder window corners, and ElvUI's flat look when ElvUI is loaded
- The tour and Getting Started know the panel: the tour walks its parts and the board
- The panel docks on any edge: the left (the start), the right, or the bottom by the action bars (beside them where that side has room, on top of them where it hasn't, as with WoW: Forever's default bars), or loose. Drag its title row and the edge it would dock on glows; let go to dock there. Drag its CDC tab to slide it along its edge, or pull it off to take it loose. The gear's Sits on row (and, on the bottom, Left of the bars or Right of the bars) and the undock button place it too, and on the bottom a ▼ folds it to its title row (see Placing the panel)
- The raid lead board slides along the top edge: drag it anywhere on the board
- Test mode: a made-up 45-second fight in a loop through every open window, solo or in a group, Party or Raid, with look-alike party and raid frames and a button for the game's Edit Mode. Nothing is sent to your group and nothing is saved. Start it from Settings › Getting Started, the panel's gear or `/cdc test` (see Test mode)
- The docked panel starts right of Blizzard's raid frame manager while it shows, and follows it as it opens and closes
- Rows grow with Settings › Display › Looks' Text size: the heights in the panel, its parts, loose and Separate windows and the board
- American spelling in the addon's text (color, not colour)
- The plan editor plans any raid or dungeon before you're there: pick it from the list at its top left, and a plan made there is the boss's plan on every difficulty
- Test mode's look-alike party frames show the four others (the game's party frames never show you), and the raid look-alikes sit where Edit Mode keeps your raid frames, in Group 1 to Group 4 columns with role icons, the game's colors, and power bars only when Edit Mode shows them
- A What's New window opens once after an update, with this list and the whole changelog; `/cdc whatsnew` opens it any time, and so does What's new on Settings › Getting Started
- Fixed: a blank button in the panel's gear pop-up, the plan editor's call row overlapping, and button text running past its button
- Fixed: your own cooldowns no longer show twice on CooldownTimeline3's lanes. CooldownTimeline3 tracks yours itself, so Group cooldowns now brings only your group's

### v2.0.0
- New main panel, dead list, externals strip, mana strip, burst line, Essentials Bar and Lane View looks (see Features)
- Ready alerts (thirty sounds, a speaker on each spell), raid plans, rotation order, teams, Your role cards, Ace-style profiles with a Default, officer setups, guild sharing
- Getting Started says what each window is for and shows it with sample players; a first-run tour; the panel, Essentials Bar and Lane View start joined
- Settings: six tabs with a Getting Started page, window on/off, combat or boss only, rezzers to skip, lighter mode
- Warlocks (Soulstone) are Battle Rez providers on Retail and MoP; Retail tracks Intercession; Request Rez knows when the raid's charges are gone
- Many more tracked spells on every client; Retail data matches 12.1.5 and Demonic Gateway is dropped
- Group sync format 2: hello, state request, shared charges and Soulstones; late joiners filled in; old copies still understood
- New commands: lastpull, post, report, tour, nexthit; `/cdc roster` in plain words
- Fixed: on WoW: Forever, groupmates whose names carry a surname were ignored; a ranked spell's tooltip shows your own rank
- Translation support (phrase table, ten languages); public feed for other addons
- Fixed: Essentials Bar overflow in raids, windows staying up after leaving the group, minimap drag scale, flask/food double count

### v1.1.1
- Fixed: you don't show as a ready Battle Rez or Bloodlust before you've learned it. Groupmates who haven't hit the level for it yet don't show either, and they pop in once they ding
- Fixed: the Lane view opens when you join a group, if you've turned it on. Turn it on while solo and `/cdc lanes` tells you it shows up once you're in a group

### v1.1.0
- One download now covers Retail, MoP Classic, TBC Anniversary, Classic Era and WoW: Forever
- Each client tracks its own spell list, with every rank on Classic Era, TBC Anniversary and WoW: Forever
- On Classic Era, TBC Anniversary and MoP Classic, other players' casts are read from the combat log, so groupmates don't need the addon for their cooldowns to show
- No Bloodlust or Heroism lane on Classic Era and WoW: Forever, which have neither
- Flask and food status on every client
- Works with CooldownTimeline3 on every client: group cooldowns can show on CDTL3's lanes (Settings checkbox, on by default when CDTL3 is loaded)
- Ready-now announcements: when your own tracked spell comes off cooldown it tells the group, so talent-shortened cooldowns no longer show long on other clients (older clients ignore it)
- Players are keyed by name and realm, so same-named players from different realms no longer clash
- Fixed: Evoker Fury of the Aspects is tracked again (it had the wrong spell ID)
- Fixed: the Battle Rez charge timer reads the right value
- Fixed: Anti-Magic Zone is 4 minutes
- Fixed: a sync that went through is no longer sent again, and one the game refused is retried for about half a minute
- Fixed: the minimap button sits on the rim of WoW: Forever's larger minimap, and stays there if the minimap is resized
- Fixed: `/cdc consumable` now saves a trailing `flask` or `food` as the category
- Fixed: sync uses instance chat in instance groups
- Interface 120105 (Retail 12.1.5)

### v1.0.3
- Live local readiness for Battle-Rez and Bloodlust providers — reads your own charges and cooldown directly now that those values are no longer secret on the `player` unit in 12.0.7
- Minimap button resized to the standard 24px

### v1.0.2
- Minimap button and AddOns-list icon using the addon artwork (self-contained gold ring, fixes the off-center tracking-border offset)

### v1.0.1
- Built-in consumable tracking — Well Fed and Haste/Crit flask buffs detected automatically
- Group flask/food status strip
- Spec detection refined via `NotifyInspect`

### v1.0.0
- Initial release: shared cooldown panel (29 tracked spells across 11 classes), roster capability scan, Essentials Bar, Lane View, raid-lead Request Rez, and addon-message sync

---

## Roadmap

<details>
<summary>Planned</summary>

- **Click-to-expand missing buffs** — show *which* group members are missing flask/food by name
- **Dual potion tracking** — combat/utility potion usage windows (e.g. Voidlight)
- **Consumable ranks** — quality-tiered food/flask display (legendary → quest-grade)
- **Encounter sync hardening** — broader retry coverage across death/lockdown windows
- **Per-spec capability detail** — distinguish talented Battle-Rez/Lust availability, not just class

</details>

---

## Feature Requests

<details>
<summary>How to request</summary>

Open an issue on [GitHub](https://github.com/Nelnamara/CooldownCollaborator/issues) or leave a CurseForge comment — include the class/spell you'd like tracked.

</details>

---

## Compatibility / Midnight Notes

On Classic Era, TBC Anniversary and MoP Classic, other players' casts are also read from the combat log. Retail and WoW: Forever close it to addons.

On Retail and WoW: Forever, CC detects your own casts via `UNIT_SPELLCAST_SUCCEEDED` on the `player` token only — `spellID` is secret on `party`/`raid` tokens (confirmed by live testing), so other players' cooldowns arrive solely via the addon-message sync, never by reading their cast event.

`C_Spell.GetSpellCooldown()` timing fields are secret in Midnight, so countdowns are based on known base durations (talent reductions aren't considered) — which means they're correct for every player in your group regardless of talents. Sync messages carry elapsed-time-since-cast, not an absolute timestamp (`GetTime()` is per-client, not a shared clock), and each client re-anchors incoming data to its own clock on arrival.

---

## Author

Nelnamara — [CurseForge](https://www.curseforge.com/wow/addons/cooldowncollaborator) · [GitHub](https://github.com/Nelnamara/CooldownCollaborator)
