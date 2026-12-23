-- What's new, shown in the What's new window. Made from CHANGELOG.md by tools\make_whatsnew.ps1: do not edit by hand.
local ADDON, ns = ...
ns.NewsData = {
    { version = "0.5.2", changes = {
        "Guild map: your own dot is gone from your minimap, and positions update every 4 seconds.",
    } },
    { version = "0.5.1", changes = {
        "If the guild map keeps hitting an error, it now switches itself off and tells you.",
    } },
    { version = "0.5.0", changes = {
        "Guild members on the map: see them as class-coloured dots with a green ring on the world map and minimap. Off until you tick it (options, the compass's right-click menu, or /tn guild); it works both ways, guild only.",
        "It works with OpenMap too: guild members sharing with OpenMap show on your map, and see you.",
        "Restart the game after updating.",
    } },
    { version = "0.4.2", changes = {
        "Quest, creature and item data updated from QuestieDB 1.1.16.",
    } },
    { version = "0.4.1", changes = {
        "The compass no longer shows a skull where nothing needs killing: a quest item to use shows that item's picture, and a friendly person to talk to shows a speech bubble.",
    } },
    { version = "0.4.0", changes = {
        "Fully restart the game after updating (this version adds a new file).",
        "TrueNorth can hand in your finished quests for you. It is off by default: turn it on in Options (\"Hand in finished quests for me\") or from the right-click menu on the compass.",
        "It only hands in quests that are done. It never accepts a quest, and when a quest gives a choice of rewards it stops and lets you pick. Hold Shift to do it by hand.",
        "If Forever Lazy is already handing in your quests, TrueNorth stays quiet so the two never fight over the same quest.",
    } },
    { version = "0.3.2", changes = {
        "Fully restart the game after updating (this version adds a new file).",
        "One What's new window for all of my addons. After an update it opens by itself and lists every addon you have installed, each with its logo. Open it any time with /fc new.",
        "A shout out to the guild Leave it to Cleaver.",
    } },
    { version = "0.3.1", changes = {
        "Fully restart the game after updating.",
        "Quest data rebuilt from QuestieDB 1.1.15.",
        "After an update, what changed is shown in chat, once.",
    } },
    { version = "0.3.0", changes = {
        "Fully restart the game after updating.",
        "The addon folder is now TrueNorth. Your settings and pins move over by themselves. A small ForeverLazyCompass folder comes with it to carry them; delete it after your first login if you like.",
    } },
}
