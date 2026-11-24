-- TBC Anniversary (2.5.6): tracked spells, checked against the game data of
-- build 2.5.6.70577 (SpellName, SpellCooldowns, SpellMisc icons). Ranks lowest
-- first. Bloodlust and Heroism are Shaman only on this client. variants = other
-- IDs the same spell casts with; like ranks they record under the base ID.
-- kind = what the spell is for (rez, lust, external, raid, personal, mana, utility).
-- effect = how long an external's or raid defensive's effect lasts, in seconds:
-- SpellMisc DurationIndex -> SpellDuration of this build, a ranked spell's from
-- its top rank (Blessing of Protection: 6, 8 and 10 s; Lay on Hands is instant).
CC.SpellData = {
    -- Warrior
    [871]   = { name = "Shield Wall",            duration = 1800, icon = 132362, class = "WARRIOR", kind = "personal" },
    [1161]  = { name = "Challenging Shout",      duration = 600,  icon = 132091, class = "WARRIOR", kind = "utility" },
    [12975] = { name = "Last Stand",             duration = 480,  icon = 135871, class = "WARRIOR", kind = "personal" },

    -- Paladin
    [633]   = { name = "Lay on Hands",           duration = 3600, icon = 135928, class = "PALADIN", ranks = { 633, 2800, 10310, 27154 }, kind = "external" },
    [19752] = { name = "Divine Intervention",    duration = 3600, icon = 136106, class = "PALADIN", kind = "rez" },
    [1022]  = { name = "Blessing of Protection", duration = 300,  icon = 135964, class = "PALADIN", ranks = { 1022, 5599, 10278 }, kind = "external", effect = 10 },

    -- Priest
    [10060] = { name = "Power Infusion",         duration = 180,  icon = 135939, class = "PRIEST", kind = "utility" },
    [33206] = { name = "Pain Suppression",       duration = 120,  icon = 135936, class = "PRIEST", kind = "external", effect = 8 },
    [34433] = { name = "Shadowfiend",            duration = 300,  icon = 136199, class = "PRIEST", kind = "mana" },
    [724]   = { name = "Lightwell",              duration = 360,  icon = 135980, class = "PRIEST",  ranks = { 724, 27870, 27871, 28275 }, kind = "raid", effect = 180 },
    [6346]  = { name = "Fear Ward",              duration = 180,  icon = 135902, class = "PRIEST", kind = "utility" },

    -- Shaman. Reincarnation: the spellbook has the passive 20608, the rez itself
    -- casts 21169 (same cooldown category), which records under 20608.
    [2825]  = { name = "Bloodlust",              duration = 600,  icon = 136012, class = "SHAMAN", level = 70, kind = "lust" },
    [32182] = { name = "Heroism",                duration = 600,  icon = 132313, class = "SHAMAN", level = 70, kind = "lust" },
    [16190] = { name = "Mana Tide Totem",        duration = 300,  icon = 135861, class = "SHAMAN", kind = "mana" },
    [2062]  = { name = "Earth Elemental Totem",  duration = 1200, icon = 136024, class = "SHAMAN", kind = "utility" },
    [20608] = { name = "Reincarnation",          duration = 3600, icon = 136080, class = "SHAMAN",  variants = { 21169 }, kind = "rez" },

    -- Hunter
    [34477] = { name = "Misdirection",           duration = 120,  icon = 132180, class = "HUNTER", kind = "utility" },

    -- Warlock. The cooldown sits on the soulstone item (these spells have no
    -- SpellCooldowns row), so the game can't say when it is ready again: 30 min
    -- (every soulstone item's ItemEffect category cooldown), and no "ready now"
    -- announcement.
    [20707] = { name = "Soulstone Resurrection", duration = 1800, icon = 136210, class = "WARLOCK", ranks = { 20707, 20762, 20763, 20764, 20765, 27239 }, itemCooldown = true, kind = "rez" },

    -- Druid
    [29166] = { name = "Innervate",              duration = 360,  icon = 136048, class = "DRUID", kind = "mana" },
    [20484] = { name = "Rebirth",                duration = 1200, icon = 136080, class = "DRUID",   ranks = { 20484, 20739, 20742, 20747, 20748, 26994 }, level = 20, kind = "rez" },
    [740]   = { name = "Tranquility",            duration = 600,  icon = 136107, class = "DRUID",   ranks = { 740, 8918, 9862, 9863, 26983 }, kind = "raid", effect = 8 },
    [5209]  = { name = "Challenging Roar",       duration = 600,  icon = 132117, class = "DRUID", kind = "utility" },

    -- Items (no class): Goblin Sapper Charge, item 10646. No SpellCooldowns row; the item's effect
    -- has a 300 s cooldown (ItemEffect 98888), so like a soulstone there is no ready-now watch.
    -- Settings lists it under "Items" so it can be unticked.
    [13241] = { name = "Goblin Sapper Charge",   duration = 300,  icon = 135826, class = "ITEMS", itemCooldown = true, kind = "utility" },
}

-- Who can provide each raid-wide capability (Roster.lua).
CC.Providers = {
    BLOODLUST = {
        SHAMAN = { 2825, 32182 },
    },
    BATTLEREZ = {
        DRUID = { 20484 },
    },
}

-- Built-in consumable buffs. Auras are readable here and one buff comes in many
-- IDs (dozens of "Well Fed"), so these match by aura NAME; the ID only names
-- the entry. Durations from SpellDuration (flasks 2 h, most Well Fed 30 min).
CC.ConsumableMatch = "name"
CC.BuiltinConsumables = {
    [17626] = { name = "Flask of the Titans",         duration = 7200, icon = 134842, class = "CONSUMABLE", consumable = true, category = "flask" },
    [17627] = { name = "Distilled Wisdom",            duration = 7200, icon = 134877, class = "CONSUMABLE", consumable = true, category = "flask" },
    [17628] = { name = "Supreme Power",               duration = 7200, icon = 134821, class = "CONSUMABLE", consumable = true, category = "flask" },
    [17629] = { name = "Chromatic Resistance",        duration = 7200, icon = 134828, class = "CONSUMABLE", consumable = true, category = "flask" },
    [28518] = { name = "Flask of Fortification",      duration = 7200, icon = 134742, class = "CONSUMABLE", consumable = true, category = "flask" },
    [28519] = { name = "Flask of Mighty Restoration", duration = 7200, icon = 134741, class = "CONSUMABLE", consumable = true, category = "flask" },
    [28520] = { name = "Flask of Relentless Assault", duration = 7200, icon = 134740, class = "CONSUMABLE", consumable = true, category = "flask" },
    [28521] = { name = "Flask of Blinding Light",     duration = 7200, icon = 134739, class = "CONSUMABLE", consumable = true, category = "flask" },
    [28540] = { name = "Flask of Pure Death",         duration = 7200, icon = 134738, class = "CONSUMABLE", consumable = true, category = "flask" },
    [42735] = { name = "Chromatic Wonder",            duration = 7200, icon = 134828, class = "CONSUMABLE", consumable = true, category = "flask" },
    [19705] = { name = "Well Fed",                    duration = 1800, icon = 136000, class = "CONSUMABLE", consumable = true, category = "food"  },
}

-- boss list begin (tools/gen-bosses.py writes this block; edit the script, not the block)
-- The bosses of each dungeon and raid of TBC Anniversary (no Encounter Journal), from build 2.5.6.70577's DungeonEncounter
-- and Map tables: CC.InstanceBossList[instance map ID] = { { id = encounter ID, name, difficulty }, ... } in
-- the game's order; a row with no difficulty is on every difficulty (Boss.lua picks the instance's).
CC.InstanceBossList = {
    [33] = { -- Shadowfang Keep
        { id = 464, name = "Rethilgore" },
        { id = 465, name = "Razorclaw the Butcher" },
        { id = 466, name = "Baron Silverlaine" },
        { id = 467, name = "Commander Springvale" },
        { id = 468, name = "Odo the Blindwatcher" },
        { id = 469, name = "Fenrus the Devourer" },
        { id = 470, name = "Wolf Master Nandos" },
        { id = 471, name = "Archmage Arugal" },
    },
    [36] = { -- Deadmines
        { id = 161, name = "Rhahk'zor" },
        { id = 162, name = "Sneed" },
        { id = 163, name = "Gilnid" },
        { id = 164, name = "Mr. Smite" },
        { id = 165, name = "Cookie" },
        { id = 166, name = "Captain Greenskin" },
        { id = 167, name = "Edwin VanCleef" },
    },
    [43] = { -- Wailing Caverns
        { id = 585, name = "Lady Anacondra", difficulty = 1 },
        { id = 586, name = "Lord Cobrahn", difficulty = 1 },
        { id = 587, name = "Kresh", difficulty = 1 },
        { id = 588, name = "Lord Pythas", difficulty = 1 },
        { id = 589, name = "Skum", difficulty = 1 },
        { id = 590, name = "Lord Serpentis", difficulty = 1 },
        { id = 591, name = "Verdan the Everliving", difficulty = 1 },
        { id = 592, name = "Mutanus the Devourer", difficulty = 1 },
    },
    [47] = { -- Razorfen Kraul
        { id = 438, name = "Roogug", difficulty = 1 },
        { id = 440, name = "Death Speaker Jargba", difficulty = 1 },
        { id = 439, name = "Aggem Thorncurse", difficulty = 1 },
        { id = 441, name = "Overlord Ramtusk", difficulty = 1 },
        { id = 883, name = "Agathelos the Raging", difficulty = 1 },
        { id = 443, name = "Charlga Razorflank", difficulty = 1 },
    },
    [48] = { -- Blackfathom Deeps
        { id = 219, name = "Ghamoo-ra", difficulty = 1 },
        { id = 220, name = "Lady Sarevess", difficulty = 1 },
        { id = 221, name = "Gelihast", difficulty = 1 },
        { id = 222, name = "Lorgus Jett", difficulty = 1 },
        { id = 224, name = "Old Serra'kis", difficulty = 1 },
        { id = 225, name = "Twilight Lord Kelris", difficulty = 1 },
        { id = 226, name = "Aku'mai", difficulty = 1 },
    },
    [70] = { -- Uldaman
        { id = 547, name = "Revelosh", difficulty = 1 },
        { id = 548, name = "The Lost Dwarves", difficulty = 1 },
        { id = 549, name = "Ironaya", difficulty = 1 },
        { id = 551, name = "Ancient Stone Keeper", difficulty = 1 },
        { id = 552, name = "Galgann Firehammer", difficulty = 1 },
        { id = 553, name = "Grimlok", difficulty = 1 },
        { id = 554, name = "Archaedas", difficulty = 1 },
    },
    [90] = { -- Gnomeregan
        { id = 379, name = "Grubbis", difficulty = 1 },
        { id = 378, name = "Viscous Fallout", difficulty = 1 },
        { id = 380, name = "Electrocutioner 6000", difficulty = 1 },
        { id = 381, name = "Crowd Pummeler 9-60", difficulty = 1 },
        { id = 382, name = "Mekgineer Thermaplugg", difficulty = 1 },
    },
    [109] = { -- Sunken Temple
        { id = 492, name = "Avatar of Hakkar", difficulty = 1 },
        { id = 488, name = "Jammal'an the Prophet", difficulty = 1 },
        { id = 486, name = "Dreamscythe", difficulty = 1 },
        { id = 487, name = "Weaver", difficulty = 1 },
        { id = 490, name = "Morphaz", difficulty = 1 },
        { id = 491, name = "Hazzas", difficulty = 1 },
        { id = 493, name = "Shade of Eranikus", difficulty = 1 },
    },
    [129] = { -- Razorfen Downs
        { id = 434, name = "Tuten'kash", difficulty = 1 },
        { id = 435, name = "Mordresh Fire Eye", difficulty = 1 },
        { id = 436, name = "Glutton", difficulty = 1 },
        { id = 437, name = "Amnennar the Coldbringer", difficulty = 1 },
    },
    [189] = { -- Scarlet Monastery
        { id = 444, name = "Interrogator Vishas", difficulty = 1 },
        { id = 445, name = "Bloodmage Thalnos" },
        { id = 446, name = "Houndmaster Loksey", difficulty = 1 },
        { id = 447, name = "Arcanist Doan", difficulty = 1 },
        { id = 448, name = "Herod", difficulty = 1 },
        { id = 449, name = "High Inquisitor Fairbanks", difficulty = 1 },
        { id = 450, name = "High Inquisitor Whitemane", difficulty = 1 },
    },
    [209] = { -- Zul'Farrak
        { id = 593, name = "Hydromancer Velratha", difficulty = 1 },
        { id = 594, name = "Ghaz'rilla", difficulty = 1 },
        { id = 595, name = "Antu'sul", difficulty = 1 },
        { id = 596, name = "Theka the Martyr", difficulty = 1 },
        { id = 597, name = "Witch Doctor Zum'rah", difficulty = 1 },
        { id = 598, name = "Nekrum Gutchewer", difficulty = 1 },
        { id = 599, name = "Shadowpriest Sezz'ziz", difficulty = 1 },
        { id = 600, name = "Chief Ukorz Sandscalp", difficulty = 1 },
    },
    [229] = { -- Blackrock Spire
        { id = 267, name = "Highlord Omokk", difficulty = 1 },
        { id = 268, name = "Shadow Hunter Vosh'gajin", difficulty = 1 },
        { id = 269, name = "War Master Voone", difficulty = 1 },
        { id = 270, name = "Mother Smolderweb", difficulty = 1 },
        { id = 271, name = "Urok Doomhowl", difficulty = 1 },
        { id = 272, name = "Quartermaster Zigris", difficulty = 1 },
        { id = 274, name = "Halycon", difficulty = 1 },
        { id = 273, name = "Gizrul the Slavener", difficulty = 1 },
        { id = 275, name = "Overlord Wyrmthalak", difficulty = 1 },
        { id = 276, name = "Pyroguard Emberseer", difficulty = 1 },
        { id = 277, name = "Solakar Flamewreath", difficulty = 1 },
        { id = 278, name = "Warchief Rend Blackhand", difficulty = 1 },
        { id = 279, name = "The Beast", difficulty = 1 },
        { id = 280, name = "General Drakkisath", difficulty = 1 },
    },
    [230] = { -- Blackrock Depths
        { id = 227, name = "High Interrogator Gerstahn", difficulty = 1 },
        { id = 228, name = "Lord Roccor", difficulty = 1 },
        { id = 229, name = "Houndmaster Grebmar", difficulty = 1 },
        { id = 230, name = "Ring of Law", difficulty = 1 },
        { id = 231, name = "Pyromancer Loregrain", difficulty = 1 },
        { id = 232, name = "Lord Incendius", difficulty = 1 },
        { id = 233, name = "Warder Stilgiss", difficulty = 1 },
        { id = 234, name = "Fineous Darkvire", difficulty = 1 },
        { id = 235, name = "Bael'Gar", difficulty = 1 },
        { id = 236, name = "General Angerforge", difficulty = 1 },
        { id = 237, name = "Golem Lord Argelmach", difficulty = 1 },
        { id = 238, name = "Hurley Blackbreath", difficulty = 1 },
        { id = 239, name = "Phalanx", difficulty = 1 },
        { id = 240, name = "Ribbly Screwspigot", difficulty = 1 },
        { id = 241, name = "Plugger Spazzring", difficulty = 1 },
        { id = 242, name = "Ambassador Flamelash", difficulty = 1 },
        { id = 243, name = "The Seven", difficulty = 1 },
        { id = 244, name = "Magmus", difficulty = 1 },
        { id = 245, name = "Emperor Dagran Thaurissan", difficulty = 1 },
    },
    [249] = { -- Onyxia's Lair
        { id = 1084, name = "Onyxia" },
    },
    [269] = { -- Opening of the Dark Portal
        { id = 1919, name = "Aeonus" },
        { id = 1920, name = "Chrono Lord Deja" },
        { id = 1921, name = "Temporus" },
    },
    [309] = { -- Zul'Gurub
        { id = 785, name = "High Priestess Jeklik" },
        { id = 784, name = "High Priest Venoxis" },
        { id = 786, name = "High Priestess Mar'li" },
        { id = 787, name = "Bloodlord Mandokir" },
        { id = 788, name = "Edge of Madness" },
        { id = 789, name = "High Priest Thekal" },
        { id = 790, name = "Gahz'ranka" },
        { id = 791, name = "High Priestess Arlokk" },
        { id = 792, name = "Jin'do the Hexxer" },
        { id = 793, name = "Hakkar" },
    },
    [329] = { -- Stratholme
        { id = 473, name = "Hearthsinger Forresten", difficulty = 1 },
        { id = 474, name = "Timmy the Cruel", difficulty = 1 },
        { id = 476, name = "Commander Malor", difficulty = 1 },
        { id = 475, name = "Willey Hopebreaker", difficulty = 1 },
        { id = 477, name = "Instructor Galford", difficulty = 1 },
        { id = 478, name = "Balnazzar", difficulty = 1 },
        { id = 472, name = "The Unforgiven", difficulty = 1 },
        { id = 479, name = "Baroness Anastari", difficulty = 1 },
        { id = 480, name = "Nerub'enkan", difficulty = 1 },
        { id = 481, name = "Maleki the Pallid", difficulty = 1 },
        { id = 482, name = "Magistrate Barthilas", difficulty = 1 },
        { id = 483, name = "Ramstein the Gorger", difficulty = 1 },
        { id = 484, name = "Lord Aurius Rivendare", difficulty = 1 },
    },
    [349] = { -- Maraudon
        { id = 422, name = "Noxxion", difficulty = 1 },
        { id = 423, name = "Razorlash", difficulty = 1 },
        { id = 427, name = "Tinkerer Gizlock", difficulty = 1 },
        { id = 424, name = "Lord Vyletongue", difficulty = 1 },
        { id = 425, name = "Celebras the Cursed", difficulty = 1 },
        { id = 426, name = "Landslide", difficulty = 1 },
        { id = 428, name = "Rotgrip", difficulty = 1 },
        { id = 429, name = "Princess Theradras", difficulty = 1 },
    },
    [389] = { -- Ragefire Chasm
        { id = 430, name = "Oggleflint" },
        { id = 432, name = "Jergosh the Invoker" },
        { id = 433, name = "Bazzalan" },
        { id = 431, name = "Taragaman the Hungerer" },
    },
    [409] = { -- Molten Core
        { id = 663, name = "Lucifron" },
        { id = 664, name = "Magmadar" },
        { id = 665, name = "Gehennas" },
        { id = 666, name = "Garr" },
        { id = 667, name = "Shazzrah" },
        { id = 668, name = "Baron Geddon" },
        { id = 669, name = "Sulfuron Harbinger" },
        { id = 670, name = "Golemagg the Incinerator" },
        { id = 671, name = "Majordomo Executus" },
        { id = 672, name = "Ragnaros" },
    },
    [429] = { -- Dire Maul
        { id = 343, name = "Zevrim Thornhoof", difficulty = 1 },
        { id = 344, name = "Hydrospawn", difficulty = 1 },
        { id = 345, name = "Lethtendris", difficulty = 1 },
        { id = 346, name = "Alzzin the Wildshaper", difficulty = 1 },
        { id = 350, name = "Tendris Warpwood", difficulty = 1 },
        { id = 347, name = "Illyanna Ravenoak", difficulty = 1 },
        { id = 348, name = "Magister Kalendris", difficulty = 1 },
        { id = 349, name = "Immol'thar", difficulty = 1 },
        { id = 361, name = "Prince Tortheldrin", difficulty = 1 },
        { id = 362, name = "Guard Mol'dar", difficulty = 1 },
        { id = 363, name = "Stomper Kreeg", difficulty = 1 },
        { id = 364, name = "Guard Fengus", difficulty = 1 },
        { id = 365, name = "Guard Slip'kik", difficulty = 1 },
        { id = 366, name = "Captain Kromcrush", difficulty = 1 },
        { id = 367, name = "Cho'Rush the Observer", difficulty = 1 },
        { id = 368, name = "King Gordok", difficulty = 1 },
    },
    [469] = { -- Blackwing Lair
        { id = 610, name = "Razorgore the Untamed" },
        { id = 611, name = "Vaelastrasz the Corrupt" },
        { id = 612, name = "Broodlord Lashlayer" },
        { id = 613, name = "Firemaw" },
        { id = 614, name = "Ebonroc" },
        { id = 615, name = "Flamegor" },
        { id = 616, name = "Chromaggus" },
        { id = 617, name = "Nefarian" },
    },
    [509] = { -- Ruins of Ahn'Qiraj
        { id = 718, name = "Kurinnaxx" },
        { id = 719, name = "General Rajaxx" },
        { id = 720, name = "Moam" },
        { id = 721, name = "Buru the Gorger" },
        { id = 722, name = "Ayamiss the Hunter" },
        { id = 723, name = "Ossirian the Unscarred" },
    },
    [531] = { -- Ahn'Qiraj Temple
        { id = 709, name = "The Prophet Skeram" },
        { id = 710, name = "Silithid Royalty" },
        { id = 711, name = "Battleguard Sartura" },
        { id = 712, name = "Fankriss the Unyielding" },
        { id = 713, name = "Viscidus" },
        { id = 714, name = "Princess Huhuran" },
        { id = 715, name = "Twin Emperors" },
        { id = 716, name = "Ouro" },
        { id = 717, name = "C'thun" },
    },
    [532] = { -- Karazhan
        { id = 652, name = "Attumen the Huntsman" },
        { id = 653, name = "Moroes" },
        { id = 654, name = "Maiden of Virtue" },
        { id = 655, name = "Opera Hall" },
        { id = 656, name = "The Curator" },
        { id = 657, name = "Terestian Illhoof" },
        { id = 658, name = "Shade of Aran" },
        { id = 659, name = "Netherspite" },
        { id = 660, name = "Chess Event" },
        { id = 661, name = "Prince Malchezaar" },
        { id = 662, name = "Nightbane" },
    },
    [533] = { -- Naxxramas
        { id = 1107, name = "Anub'Rekhan" },
        { id = 1110, name = "Grand Widow Faerlina" },
        { id = 1116, name = "Maexxna" },
        { id = 1117, name = "Noth the Plaguebringer" },
        { id = 1112, name = "Heigan the Unclean" },
        { id = 1115, name = "Loatheb" },
        { id = 1113, name = "Instructor Razuvious" },
        { id = 1109, name = "Gothik the Harvester" },
        { id = 1121, name = "The Four Horsemen" },
        { id = 1118, name = "Patchwerk" },
        { id = 1111, name = "Grobbulus" },
        { id = 1108, name = "Gluth" },
        { id = 1120, name = "Thaddius" },
        { id = 1119, name = "Sapphiron" },
        { id = 1114, name = "Kel'Thuzad" },
    },
    [534] = { -- The Battle for Mount Hyjal
        { id = 618, name = "Rage Winterchill" },
        { id = 619, name = "Anetheron" },
        { id = 620, name = "Kaz'rogal" },
        { id = 621, name = "Azgalor" },
        { id = 622, name = "Archimonde" },
    },
    [540] = { -- Hellfire Citadel: The Shattered Halls
        { id = 1935, name = "Blood Guard Porung" },
        { id = 1936, name = "Grand Warlock Nethekurse" },
        { id = 1937, name = "Warbringer O'mrogg" },
        { id = 1938, name = "Warchief Kargath Bladefist" },
    },
    [542] = { -- Hellfire Citadel: The Blood Furnace
        { id = 1922, name = "The Maker" },
        { id = 1923, name = "Keli'dan the Breaker" },
        { id = 1924, name = "Broggok" },
    },
    [543] = { -- Hellfire Citadel: Ramparts
        { id = 1891, name = "Omor the Unscarred" },
        { id = 1892, name = "Vazruden the Herald" },
        { id = 1893, name = "Watchkeeper Gargolmar" },
    },
    [544] = { -- Magtheridon's Lair
        { id = 651, name = "Magtheridon" },
    },
    [545] = { -- Coilfang: The Steamvault
        { id = 1942, name = "Hydromancer Thespia" },
        { id = 1943, name = "Mekgineer Steamrigger" },
        { id = 1944, name = "Warlord Kalithresh" },
    },
    [546] = { -- Coilfang: The Underbog
        { id = 1945, name = "Ghaz'an" },
        { id = 1946, name = "Hungarfen" },
        { id = 1947, name = "Swamplord Musel'ek" },
        { id = 1948, name = "The Black Stalker" },
    },
    [547] = { -- Coilfang: The Slave Pens
        { id = 1939, name = "Mennu the Betrayer" },
        { id = 1940, name = "Quagmirran" },
        { id = 1941, name = "Rokmar the Crackler" },
    },
    [548] = { -- Coilfang: Serpentshrine Cavern
        { id = 623, name = "Hydross the Unstable" },
        { id = 624, name = "The Lurker Below" },
        { id = 625, name = "Leotheras the Blind" },
        { id = 626, name = "Fathom-Lord Karathress" },
        { id = 627, name = "Morogrim Tidewalker" },
        { id = 628, name = "Lady Vashj" },
    },
    [550] = { -- Tempest Keep
        { id = 730, name = "Al'ar" },
        { id = 731, name = "Void Reaver" },
        { id = 732, name = "High Astromancer Solarian" },
        { id = 733, name = "Kael'thas Sunstrider" },
    },
    [552] = { -- Tempest Keep: The Arcatraz
        { id = 1913, name = "Dalliah the Doomsayer" },
        { id = 1914, name = "Harbinger Skyriss" },
        { id = 1915, name = "Wrath-Scryer Soccothrates" },
        { id = 1916, name = "Zereketh the Unbound" },
    },
    [553] = { -- Tempest Keep: The Botanica
        { id = 1925, name = "Commander Sarannis" },
        { id = 1926, name = "High Botanist Freywinn" },
        { id = 1927, name = "Laj" },
        { id = 1928, name = "Thorngrin the Tender" },
        { id = 1929, name = "Warp Splinter" },
    },
    [554] = { -- Tempest Keep: The Mechanar
        { id = 1930, name = "Nethermancer Sepethrea" },
        { id = 1931, name = "Pathaleon the Calculator" },
        { id = 1932, name = "Mechano-Lord Capacitus" },
        { id = 1933, name = "Gatewatcher Gyro-Kill" },
        { id = 1934, name = "Gatewatcher Iron-Hand" },
    },
    [555] = { -- Auchindoun: Shadow Labyrinth
        { id = 1908, name = "Ambassador Hellmaw" },
        { id = 1909, name = "Blackheart the Inciter" },
        { id = 1910, name = "Murmur" },
        { id = 1911, name = "Grandmaster Vorpil" },
    },
    [556] = { -- Auchindoun: Sethekk Halls
        { id = 1902, name = "Talon King Ikiss" },
        { id = 1903, name = "Darkweaver Syth" },
        { id = 1904, name = "Anzu" },
    },
    [557] = { -- Auchindoun: Mana-Tombs
        { id = 1899, name = "Nexus-Prince Shaffar" },
        { id = 1900, name = "Pandemonius" },
        { id = 250, name = "Yor", difficulty = 2 },
        { id = 1901, name = "Tavarok" },
    },
    [558] = { -- Auchindoun: Auchenai Crypts
        { id = 1889, name = "Exarch Maladaar" },
        { id = 1890, name = "Shirrak the Dead Watcher" },
    },
    [560] = { -- The Escape From Durnholde
        { id = 1905, name = "Lieutenant Drake" },
        { id = 1906, name = "Epoch Hunter" },
        { id = 1907, name = "Captain Skarloc" },
    },
    [564] = { -- Black Temple
        { id = 601, name = "High Warlord Naj'entus" },
        { id = 602, name = "Supremus" },
        { id = 603, name = "Shade of Akama" },
        { id = 604, name = "Teron Gorefiend" },
        { id = 605, name = "Gurtogg Bloodboil" },
        { id = 606, name = "Reliquary of Souls" },
        { id = 607, name = "Mother Shahraz" },
        { id = 608, name = "The Illidari Council" },
        { id = 609, name = "Illidan Stormrage" },
    },
    [565] = { -- Gruul's Lair
        { id = 649, name = "High King Maulgar" },
        { id = 650, name = "Gruul the Dragonkiller" },
    },
    [568] = { -- Zul'Aman
        { id = 1189, name = "Akil'zon" },
        { id = 1190, name = "Nalorakk" },
        { id = 1191, name = "Jan'alai" },
        { id = 1192, name = "Halazzi" },
        { id = 1193, name = "Hex Lord Malacrass" },
        { id = 1194, name = "Zul'jin" },
    },
    [580] = { -- The Sunwell
        { id = 724, name = "Kalecgos" },
        { id = 725, name = "Brutallus" },
        { id = 726, name = "Felmyst" },
        { id = 727, name = "Eredar Twins" },
        { id = 728, name = "M'uru" },
        { id = 729, name = "Kil'jaeden" },
    },
    [585] = { -- Magister's Terrace
        { id = 1894, name = "Kael'thas Sunstrider" },
        { id = 1895, name = "Priestess Delrissa" },
        { id = 1897, name = "Selin Fireheart" },
        { id = 1898, name = "Vexallus" },
    },
}
-- boss list end
