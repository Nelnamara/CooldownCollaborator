# CooldownCollaborator

## v2.1.2

- WoW: Forever: the new raids, Hyjal Summit and The Barrow Deeps, are in the boss list, so you can pick them in the plan editor and plan each boss
- Fixed: with the Asks tab open, a fight no longer prints "That waits for the end of the fight." in chat when you did nothing. The panel still waits quietly, and only says so when you click, drag or type a command in a fight
- Fixed: the plan editor's boss list stopped at 12, so the last bosses of Naxxramas and other long lists couldn't be picked. Scroll the list with the mouse wheel to reach them
- Retail: marked for 12.1.7, so it's no longer listed as out of date

## v2.1.1

- Test mode's strip at the top of the screen is half again as large, so it's easy to spot, along with its Party, Raid and Edit Mode buttons
- Fixed: with WhisperCast: Second Wind's Asks tab on, a roster change, a tab change or opening and closing the panel in a fight no longer causes an "AddOn tried to call the protected function" error. The panel's size and showing wait for the fight's end

## v2.1.0

- One panel: every window can sit in one panel, docked on the left edge (the start), the right edge, or the bottom by your action bars, or loose. Parts fold open or shut or show as tabs, and you can drag one out to make it its own window. Drag the title row to move it (the edge it would dock on glows), drag its CDC tab to slide it along the edge, or fold it to a small round icon. `/cdc separate` brings back separate windows
- The raid lead board for leaders and assists, on the top edge, with Before the pull in the panel
- The boss part: the boss you're on, its health, tonight's attempts and its abilities counting down. CDC learns each boss's casts from your boss mod (`/cdc bosstimes`)
- The fight timeline: the raid's cooldowns over the next three minutes against the plan
- A new plan editor: suggestions for every boss cast, Fill it for me, take turns, your best pull, last week's plan, or an Angry Assignments or MRT note. Plan any raid or dungeon before you're there
- Roster changes: Before the pull says which plan calls have nobody, and Fix swaps them. An auto swap can do it for you (off by default)
- Test mode: a made-up fight through every window, solo or in a group, Party or Raid, with look-alike party and raid frames right where Edit Mode puts yours. Nothing is sent and nothing is saved
- A What's New window after each update, and `/cdc whatsnew`
- Rounder window corners, and ElvUI's flat look when ElvUI is loaded
- Text size in Settings › Display › Looks makes the rows taller too
- The tour and Getting Started know the panel and the board
- Fixed: a blank button in the panel's gear pop-up, the plan editor's call row overlapping, and button text running past its button
- Fixed: your own cooldowns no longer show twice on CooldownTimeline3's lanes. CooldownTimeline3 tracks yours itself, so Group cooldowns now brings only your group's

## v2.0.0

- New main panel: running cooldowns first, ready ones folded per spell, two columns from 10 players, grayed dead and offline players, spell tooltips, click a row to ask, team tabs, rotation numbers and an icon style
- New windows and strips: a dead list with a Call button each, an externals strip, a mana strip anyone can Ask from, and a burst line
- The Essentials Bar shows the first few providers then "+N", with Battle Rez charges, Soulstones and world buffs. A big raid no longer breaks it
- Lane View: ready providers line up under each lane, and `/cdc nexthit` rings what will be back
- Ready alerts per spell: a sound, a flash, an icon mid screen or an early warning
- Raid plans and rotation order a leader can share, with prompts from BigWigs or DBM timers
- Your role (Everything, Basics, Healer, Tank, DPS) or kinds of spells you tick, profiles like every Ace addon's with a Default, export and import, and setups an officer can send
- Guild sharing, off by default, with a Guild tab
- Settings has six tabs and a Getting Started page that says what each window is for and shows it with sample players, plus a short tour. Windows can show only in combat or at a boss, you can skip rezzers, and there's a lighter mode
- The panel, Essentials Bar and Lane View start joined as one block
- Ready alert sounds from a list of thirty, with a speaker button on each spell
- Warlocks count as Battle Rez providers on Retail and MoP (Soulstone). Paladins and Marksmanship hunters count too, and Retail tracks Intercession
- Request Rez says when the raid's rez charges are gone and when the next one is back. Soulstones you place are shared
- Many more tracked spells on every client. Retail's older cooldowns and icons match 12.1.5, and Demonic Gateway is no longer tracked
- Group sync is gentler and fills in joiners and /reloads. Old copies of the addon still work
- New commands: `/cdc lastpull`, `/cdc post`, `/cdc report`, `/cdc tour` and `/cdc nexthit`. `/cdc roster` speaks plain words
- Translation support, with a phrase table for ten languages besides English
- A public feed for other addons
- Fixed: windows close when you leave the group
- Fixed: Request Rez uses the group's own channel and only names a dead friendly player
- Fixed: the flask and food count no longer counts you twice in a raid
- Fixed: on WoW: Forever, messages from groupmates whose names carry a surname were ignored, so nobody else seemed to run the addon
- Fixed: a ranked spell's tooltip (Rebirth and the like) shows your own rank, not the top one

## v1.1.1

- Fixed: you don't show as a ready Battle Rez or Bloodlust before you've learned it. Groupmates who haven't hit the level for it yet don't show either, and they pop in once they ding
- Fixed: the Lane view opens when you join a group, if you've turned it on. Turn it on while solo and `/cdc lanes` tells you it shows up once you're in a group

## v1.1.0

- One download now covers Retail, MoP Classic, TBC Anniversary, Classic Era and WoW: Forever
- Each client tracks its own spell list, with every rank on Classic Era, TBC Anniversary and WoW: Forever
- On Classic Era, TBC Anniversary and MoP Classic, other players' casts are read from the combat log, so your groupmates don't need the addon for their cooldowns to show
- No Bloodlust or Heroism lane on Classic Era and WoW: Forever, since they have neither
- Flask and food status on every client
- Works with CooldownTimeline3 on every client. Group cooldowns can show on CDTL3's lanes (a box in Settings, on by default when CDTL3 is loaded)
- Ready-now announcements. When your own tracked spell comes off cooldown it tells the group, so talent-shortened cooldowns don't show long on other people's screens anymore (older versions just ignore it)
- Players are tracked by name and realm, so two players with the same name from different realms don't get mixed up
- Fixed: Evoker Fury of the Aspects is tracked again (it had the wrong spell ID)
- Fixed: the Battle Rez charge timer reads the right value
- Fixed: Anti-Magic Zone is 4 minutes
- Fixed: a sync that went through doesn't get sent again, and one the game refused gets retried for about half a minute
- Fixed: the minimap button sits on the edge of WoW: Forever's bigger minimap, and stays there if the minimap is resized
- Fixed: `/cdc consumable` saves a `flask` or `food` at the end as the category
- Fixed: sync uses instance chat in instance groups
- Interface 120105 (Retail 12.1.5)

## v1.0.3

- Live local readiness for Battle-Rez and Bloodlust providers — reads your own charges and cooldown directly now that those values are no longer secret on the `player` unit in 12.0.7
- Minimap button resized to the standard 24px

## v1.0.2

- Minimap button and AddOns-list icon using the addon artwork (self-contained gold ring, fixes the off-center tracking-border offset)

## v1.0.1

- Built-in consumable tracking — Well Fed and Haste/Crit flask buffs detected automatically
- Group flask/food status strip
- Spec detection refined via `NotifyInspect`

## v1.0.0

- Initial release: shared cooldown panel (29 tracked spells across 11 classes), roster capability scan, Essentials Bar, Lane View, raid-lead Request Rez, and addon-message sync
