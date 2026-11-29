# Message format 2 (CooldownCollaborator, 18 Nov 2026)

The schema step for round 3 of docs/REVIEW_PLAN.md. Every sync feature builds on this. Goals: say who runs the
addon and which version (P13), fill in a joiner or a /reload at once (P16, R4), send gently in big raids (P35),
stop forged or relayed cooldowns (R11, R10), and leave room for the guild, plan and setup messages (P41, P42,
P12, P39, P11). Old copies (1.0.x, 1.1.x) must keep working beside new ones.

Built on the `review-sync` branch (19 Nov 2026): Comms.lua holds the wire, the queue and the receivers. Where
the build differs from the first draft of this page, the text below says what was built, and "Changes from the
draft" at the end lists each difference and why.

## What stays

- Prefixes `CDCOLLAB` (cooldowns) and `CDCBUFF` (flask and food).
- A cast is still announced as the 1.x line `spellID:secondsAgo:name:class`, and ready-now as `R:spellID`. Both
  old and new copies read them, so a mixed group keeps working. (Casts come one at a time, so batching them
  gains nothing; the batch below is for state.)
- `CDCBUFF` `flask:N:food:N` stays as is, at the start. Since 19 Nov (the look-essentials lane, P47) one field
  pair follows per extra buff count the sender's client has, `:<key>:<0|1>`, for example
  `flask:1:food:0:ds:1:zg:0:sf:1:wb:0:dm:1:pp:0:el:1`. Old copies match `flask:(%d):food:(%d)` and stop there,
  so they read the start as before. Keys are lowercase letters (`CC.BuffCategories`, Consumables.lua):
  `ds` Rallying Cry of the Dragonslayer, `zg` Spirit of Zandalar, `sf` Songflower Serenade, `wb` Warchief's
  Blessing, `dm` any Dire Maul buff, `pp` a protection potion, `el` an elixir. Era, TBC and Forever send all
  seven, MoP only `el`, Retail none. A receiver keeps only the keys its own client has; a key the sender leaves
  out is unknown for that player (an older copy, or another client). On Era, TBC and MoP every member's buffs
  are readable, so the bar counts what it reads on them itself as well; on Retail and Forever these fields are
  the only source.

## New kinds (CDCOLLAB, a letter then `:`; old copies drop them: `tonumber("H")` is nil)

All new messages start `<kind>:2:` (2 = format version). Fields are `:`-separated; lists use `,` inside an entry
and `;` between entries. One message is at most 255 bytes; longer content is split as described under Chunks.

| Kind | Body | Sent when | Answer |
|---|---|---|---|
| `H` hello | `H:2:<addonVersion>:<client>` (client = `retail`, `mists`, `tbc`, `era`, `forever`) | on joining a group, on login or /reload while grouped (after a random 1 to 3 s wait), and as part of the answer to a `Q` | none |
| `Q` state request | `Q:2` | right after your own hello on join, login or /reload | each member who runs format 2 answers with `H`, `S` and `CDCBUFF`, after a random 0 to 3 s wait. One answer per member per 10 s: a request inside the 10 s is answered when they are up, and an `S` still waiting in the queue answers any request that arrives meanwhile |
| `S` state | `S:2:<class>:<id>,<secondsAgo>;<id>,<secondsAgo>;...` (a list too long for one message: every part but the last ends `;+`) | in answer to `Q`; right after your own `Q` on join, login or /reload (so the group hears what you have running); and at every boss end (with the per-spell 1.x lines as well while a 1.x copy is in the group) | none |
| `C` battle rez charges | `C:2:<charges>:<max>:<secondsToNext>` (whole seconds; `C:2:0:0:0` = the pool is gone) | by a player who can read the raid's charge pool (their own rez spell), when it changes, after a random 0 to 1.5 s; skipped when another reader has just said the same | none |
| `T` Soulstone placed | `T:2:<Name-Realm>:<secondsAgo>` (the target; one decimal) | Retail and Forever only: by the warlock when its own Soulstone lands on a living group member (also in the answer to `Q`, on joining and at a boss end while the stone lasts). Era, TBC and MoP see it in the combat log, so nothing is sent there | none |
| `P` plan / order | `P:2:<planId>:<part>/<parts>:<data>` | when a leader shares a raid cooldown plan or a rotation order | none |
| `O` officer setup | `O:2:<setupId>:<part>/<parts>:<data>` | guild channel only, when an officer sends a setup | the member's own Accept / Not now / Never |
| `A` plan calls swapped to you | `A:2:<Name-Realm>:<boss name>:<spellID>,t,<timer text>;<spellID>,a,<seconds>;...` (a list too long for one message ends `;+<how many more>`) | by the group's leader or an assist, when a roster swap (Fix, or the auto swap) gives the named player calls in the active plan, and only to a player whose hello says this version or newer (others get a whisper); out of combat and outside an encounter, one per player per swap | none |

`S` lists only the sender's own cooldowns that are still running, flasks and food included (a ready spell is left
out: absence means ready). `secondsAgo` has one decimal. On receipt each listed entry replaces what the receiver
holds for that sender (the sender's own word). A built-in spell of the sender's that the receiver holds as
running but the whole list leaves out is set ready; two kinds are left to run out instead: a timer from the
combat log (the sender's copy may be older and not track that spell) and a custom spell (the sender may not have
it). The receiver's `CC.rezCharges = { charges, max, nextAt, from }` comes from `C`.

## The combat rez pool and Soulstones (19 Nov additions)

- In raids and Mythic+ every combat rez (Rebirth, Intercession, Raise Ally and, on Retail and MoP, Soulstone)
  uses one charge pool. Readers are a player's own Battle Rez spell and, on Retail and MoP, a warlock's
  Soulstone. `CC:RezPool()` gives the pool counted on to now (a recharge that has come due adds its charge).
  When it is known and empty, nobody can be brought back, a placed Soulstone included: every Battle Rez entry
  of `GetCapabilityStatus` carries `noCharges = true` (data only; the bar's look comes later), and Request Rez
  prints "No Battle Rez charges; next in M:SS" instead of naming a rezzer.
- `T` belongs to its sender, the warlock: the body names the stone's target, which must be a current group
  member; `secondsAgo` must lie in 0 .. the buff's length. Every copy keeps `CC.stones[target] = { from,
  placedAt, duration }`; `duration` is the buff's length in the game data (SpellDuration: 900 s on Retail and
  MoP, 1800 s on Era, TBC and Forever; a `buff` field on the Soulstone data row wins). One stone per warlock: a
  new one replaces their last. The warlock's own copy takes the target as the cast starts
  (`UNIT_SPELLCAST_SENT`: the cast's target name, else a friendly player targeted, else the warlock itself, all
  in a pcall) and records it when the cast lands on someone living; a Soulstone on the dead is a rez, not a
  placement. Era, TBC and MoP record other warlocks' stones from the combat log's `SPELL_CAST_SUCCESS` target.
  Stones are saved with the timers and pruned when their target leaves the group or the buff runs out.

## Who a cooldown belongs to

- A format 2 message always belongs to its sender (the game's Name-Realm). Nothing in a body can name someone
  else. A 1.x `R:spellID` is the sender's own too.
- A 1.x cast line is accepted only when its bare name is the sender's own name. Old 1.0.1 to 1.0.3 copies relayed
  other players' state with someone else's name; those relays are dropped (that relay is what undid ready-nows,
  R10, and what let a hand-made message pin a cooldown on another player, R11).
- `secondsAgo` must lie in 0 .. the spell's duration; a negative, huge or not-a-number value is dropped, not
  stored (in `S` an entry must be `<digits>,<digits and a point>`).
- Messages are accepted only from the group channels (`PARTY`, `RAID`, `INSTANCE_CHAT`) and only from a current
  group member; whispers are ignored, and so are our own messages coming back. `GUILD` is read only for `O`
  and, with guild sharing on, `H`, `Q` and `S` (The guild channel, below), each into the guild's own tables,
  never into the group's.

## A copy's version

`CC.peers[name] = { version, client, proto = 2, heardAt }` from hellos (a hello of a later format, `H:3:...`, is
recorded the same way with its number). A member heard sending 1.x lines (a cast or `R:`) but no hello is
`proto = 1`. A member who leaves the group is forgotten. That table drives: who runs it (P13, `/cdc roster`
prints the version, "old version" for an older one or a 1.x copy, "no hello" for a member no copy was heard
from), whether a boss end still sends 1.x lines (only while a `proto = 1` member is in the group), and the
guessed marks (P44: `GetCapabilityStatus` sets `guessed = true` for a provider with no hello, no cast seen and no
combat-log cast: "ready as far as we know").

## Sending gently

All CDCOLLAB and CDCBUFF sends go through one queue: at most one message every 0.25 s per channel (an attempt
the game refuses counts), answers jittered as above, the same text on the same channel again within 1 s dropped,
and the 1.x retry rule kept (a send the game refuses is tried again every 2 s, 15 times at most). A message is
built when it goes out, so waiting in the queue doesn't age its `secondsAgo`. After a boss ends, ready-nows the
game refused during that fight are re-sent once, for spells still ready (R9). Nothing is queued for the group
while solo: a cast made solo reaches the group in the `S` sent on joining (guild sends, below, still go).

## Chunks

`P` and `O` data is the same text encoding the profile export uses (P15): a version, then key=value pairs,
escaped for `:` `;` `,`. Split into parts of at most 200 bytes of data; the receiver keeps parts for 30 s and
uses the content only when all parts of one id have arrived: `CC.payloads[kind][sender][id] = { data, at }`
(ids are letters, digits, `_` and `-`, 32 at most; 64 parts at most).

Rotation orders (P39, 19 Nov) are the first reader: `P:2:rot-<spellID>:<part>/<parts>:<data>` with data
`1;s=<spellID>;o=<Name-Realm>,<Name-Realm>,...` (each name with `%` `:` `;` `,` `=` written as `%XX`; an empty
`o=` clears the order). The panel takes one only from the group's leader or (in a raid) an assistant, the newest
first, into `CC.rotations[spellID] = { names }`; ours (`CC:SetRotation`, from Settings) are saved in
`db.rotations` and go to the group while we lead it or assist.

Raid plans (Plan.lua) travel as `P:2:<plan name's letters, digits, _ and ->:...` with data
`1;k=plan;n=<name>;b=<encounter>;d=<difficulty>;bn=<boss name>;r=t,<timer text>,<player>,<spellID>;r=a,<seconds>,<player>,<spellID>`.
`b` (the encounter ID of ENCOUNTER_START), `d` (a difficulty ID) and `bn` were added for the raid lead view
(23 Nov) and are sent only when the plan has them; a copy from before them skips keys it doesn't know, so it
takes the plan as one with no boss. A timer text may name one cast, `Soul Tide (2)`, which matches only that
bar. The copy that takes a plan makes it active for its boss (`db.activePlans`) or, with no boss, as the one
active plan (`db.activePlan`).

## Plan calls swapped to a player (A, 23 Nov)

The raid lead view's roster lane (PlanRoster.lua). When the active plan's calls whose player isn't in the group are
swapped to someone who is (the pull checklist's Fix, or the auto swap with `db.planAutoSwap`), each player who
gained calls is told once for that swap: `A:2:<target>:<boss name>:<calls>` on the group's channel. The target is
the player's Name-Realm as the roster has it; the boss name may be empty (a plan with no boss); each call is
`<spellID>,t,<timer text>` (on a boss timer, `Soul Tide (2)`) or `<spellID>,a,<seconds>` (a time into the fight),
`;` between calls. The target and boss name, and a timer's text, have `%` `:` `;` `,` `|` and line breaks written
as `%XX`. A message stays under 255 bytes: calls that don't fit are counted at the end as `+<N>`.

Every copy hears it on the group's channel; only the target's copy shows it (a chat line naming the sender and the
calls, the ready alert's sound and the mid-screen icon of the first call's spell), and only when the sender is the
group's leader or an assist (the rule shared plans follow). It is sent only to a player whose format 2 hello gives
the sender's version or a newer one, so a copy that reads it is sure to; a player with an older copy or no copy gets
one whisper with the same calls instead (on WoW: Forever to their full "Name Surname"). Nothing is sent in combat or
an encounter: it waits for the end. Undo in the plan editor tells nobody.

Older copies ignore it: a 1.x copy reads only `spellID:secondsAgo:...` lines (`tonumber("A")` is nil) and a format 2
copy from before it drops a kind it doesn't know.

## The guild channel (P41, 19 Nov)

Optional and off by default (`db.guildSync`; `CC:SetGuildSync(on)`). With it on, the same format 2 messages also
go over `GUILD`: `H` and `Q` and our `S` a few seconds after login or after turning it on (a random 3 to 6 s),
our `S` again 1 s after each of our own casts and ready-nows (one message for a burst; no 1.x lines go over the
guild), and `H` every 5 minutes. A guild `Q` is answered with `H` and `S` after a random 0 to 5 s, once per 30 s
(a request inside the 30 s is answered when it is up). Each goes through the one send queue with its own
spacing; a guild send waiting while it is turned off is dropped.

What the guild sends is read into its own tables, never the group's: `CC.guildPeers[name] = { version, client,
proto, heardAt }` from `H` (an `S` heard first counts as a hello) and `CC.guildState[name] = { class, spells =
{ [id] = usedAt }, heardAt }` from `S` (each `S` replaces the sender's whole list; `;+` parts are joined the same
way as the group's). A guildmate not heard for 11 minutes is forgotten. The panel's Guild tab lists the ones
outside our group with their lust and Battle Rez (by their class's provider spells; a spell their last `S` leaves
out is ready). Off: nothing goes out over `GUILD`, guild `H`, `Q` and `S` are dropped and the tables are let go.
`O` stays as above either way.

## Saved timers (R4, P16)

At logout or /reload every running timer is saved as a real clock time: `db.timers = { wall = time(), clock =
GetTime(), players = { [Name-Realm] = { class, spells = { [id] = time() it was used } } }, stones = { [target] =
{ from, at = time() placed, duration } } }`. At login ours come
back at once and a groupmate's once they are in the group (for a minute after login); after a /reload, where
`GetTime()` has gone on, the saved clock pair gives the exact time, otherwise `time()` gives it to the second. A
restored time never beats a live message: any cast line or `S` entry that differs from it by more than 0.25 s
replaces it, and an `S` that leaves it out sets it ready. The game writes saved data only at logout or /reload,
so after a crash only what the group answers to our `Q` comes back.

## Changes from the draft

- Hellos are answered through the state request. The draft answered a hello from someone not heard before; a
  joiner (or a /reload) always sends `Q` right after `H`, so the answer to `Q` now carries `H` too. That way a
  /reload, whose sender the others heard before, still learns everyone's version, and nobody answers the
  answers.
- The joiner also sends its own `S` (and `CDCBUFF`) after its `Q`: the draft's `Q` only filled in the joiner, not
  the group about the joiner's own running cooldowns (or a cast made while solo).
- One answer per 10 s defers a later request to the end of the 10 s instead of dropping it, so a second joiner
  inside the window still gets an answer.
- `S` at a boss end is sent always, also when a 1.x copy is in the group (then with the 1.x lines too), so the
  absence rule clears anything the fight held back.
- `S` gained the `;+` continuation, so "absence means ready" still holds for a list split over messages.
- `C` gained `C:2:0:0:0` for the end of the pool, and readers skip a repeat of what another reader just sent.
- The saved-timer format (`db.timers`) is new; the draft only named the goal.
