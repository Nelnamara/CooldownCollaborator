-- Test mode (pass 7, RL7_SPEC section 3; the owner's marks 6 B, 7 A, 8 C, 9 C). This file is the outline:
-- the API the panel (Panel.lua), the board (Board.lua) and test mode itself share, with working bodies that
-- only keep the state. Lane T fills in the fight, the strip and the look-alike frames.
--
-- - Start: Settings > Getting Started "Test mode" button; `/cdc test` (toggles); a "Test mode" button in the
--   panel's gear pop-up. Only out of combat. Stop: the strip's Stop, `/cdc test` again, the gear's button (it
--   reads "Stop test mode" while on), and it stops by itself when combat starts (PLAYER_REGEN_DISABLED), on
--   logout, or on a /reload (never saved as on).
-- - While on: a made-up fight plays in a loop (LOOP 45 s) across every CDC window that is open, solo or in a
--   group, as the look board shows: pull countdown 5..1 (PULL 5) on the board's tab and the Essentials banner,
--   the fight clock, a made-up boss (Rethilgore) whose health drains on the board's boss part and the Boss part,
--   cooldowns used and counting down in the main panel, timeline, lanes and strips (Shield Wall 8 s, Blessing
--   of Protection 12, Innervate 15, Tranquility 21; raid adds more: Bloodlust, Spirit Link, Aura Mastery...), a
--   death at 18 (Torvald: Dead list row, red badges on the CDC tab, the board's tab and the orb), Lunastra's
--   Rebirth at 24 (Battle Rez to "0 ready"), Torvald back at 26, an ask at 30 ("Brightmane asks for Power Word:
--   Fortitude"), the kill at KILL 40 ("Rethilgore defeated"), then it starts over. The board's numbers
--   (MOMENTS, EV, SP, RAIDORDER in tools/look-boards/leader-proto-6/proto.src.html) are the script. Party: 5
--   (you + Brakka, Lunastra, Brightmane, Torvald; "you" is the player's own name and class); Raid: 20
--   (RAIDORDER).
-- - Nothing is ever sent: every addon message, chat line and whisper CDC would send is dropped while test mode
--   is on (one guard in the send queue), and nothing it shows is kept (saved data, learned boss times, pull
--   logs, kills untouched).
-- - The strip (7 A): window style (dark fill, thin ACCENT edge, corner 6), top center, below the board and its
--   tab when they overlap it: "Test mode · a made-up fight, nothing is sent to your group" · Party | Raid (kit
--   choice row) · the fight clock · Edit Mode (where the client has Edit Mode) · Stop (the kit's button).
-- - The game's party/raid frames (9 C):
--   - CDC's look-alikes: while test mode runs, CDC draws frames that look like the game's default party frames
--     (Party: 5 portrait + name + health + power, the way the board draws them) or compact raid frames (Raid: a
--     4 x 5 grid, 72 x 36, class-colored health, name), with the made-up group, health wobbling a little,
--     Torvald grey and "Dead" from 18 to 26. They sit where the game's own party / raid frames are (read their
--     frames' rect if the game has them placed; else the game's default spot), labeled small "Test mode
--     sample". Never the game's real frames; CDC's own frames only.
--   - The strip's Edit Mode button opens the game's Edit Mode (ShowUIPanel(EditModeManagerFrame) where
--     EditModeManagerFrame:CanEnterEditMode() is true), out of combat only; the strip's hint: "Tick Party
--     Frames or Raid Frames there to see the game's own samples (your name on each)". While Edit Mode shows the
--     game's party (or raid) samples (EditModeManagerFrame:ArePartyFramesForcedShown() /
--     AreRaidFramesForcedShown(), read-only), CDC's look-alike of that kind hides. CDC never changes Edit
--     Mode's settings itself, never writes editModeActive, and when test mode stops it closes Edit Mode only if
--     it opened it (HideUIPanel). On clients without Edit Mode the button is not there.
--
-- The API (CC.testMode is the state: a table while on, nil while off; no saved setting holds it):
--   CC:TestModeOn() -> boolean
--   CC:StartTestMode(size) -> boolean: size "party" | "raid" (default "party"); refuses in combat (false)
--   CC:StopTestMode()
--   CC:ToggleTestMode() -> boolean: on after the call
--   CC:TestModeSize() -> "party" | "raid", or nil while off
--   CC:TestFightTime() -> seconds into the loop (0 to LOOP), or nil while off

CC.TEST_LOOP = 45    -- the made-up fight's length in seconds; it starts over then
CC.TEST_PULL = 5     -- the pull countdown before it
CC.TEST_KILL = 40    -- the boss dies here

local SIZES = { party = true, raid = true }

function CC:TestModeOn()
    return self.testMode ~= nil
end

function CC:StartTestMode(size)
    if InCombatLockdown() or self.inCombat then return false end
    size = SIZES[size] and size or "party"
    if self.testMode then
        self.testMode.size = size
        return true
    end
    self.testMode = { size = size, started = GetTime() }
    return true
end

function CC:StopTestMode()
    self.testMode = nil
end

function CC:ToggleTestMode()
    if self.testMode then
        self:StopTestMode()
        return false
    end
    return self:StartTestMode()
end

function CC:TestModeSize()
    return self.testMode and self.testMode.size or nil
end

function CC:TestFightTime()
    local t = self.testMode
    if not t then return nil end
    return (GetTime() - (t.started or GetTime())) % CC.TEST_LOOP
end
