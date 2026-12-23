# Changelog

## 0.5.2

### Fixed
- Guild map: your own dot no longer shows on your minimap (a surname could stop your own messages being recognised), and positions update every 4 seconds instead of 15.

## 0.5.1

### Changed
- If the guild map keeps hitting an error, it now switches itself off and tells you.

## 0.5.0

### New
- Guild members on the map: see them as class-coloured dots with a green ring on the world map and minimap. Off until you tick it (options, the compass's right-click menu, or /tn guild); it works both ways, guild only.
- It works with OpenMap too: guild members sharing with OpenMap show on your map, and see you.
- Restart the game after updating.

## 0.4.2

### Changed
- Quest, creature and item data updated from QuestieDB 1.1.16.

## 0.4.1

### Fixed
- The compass no longer shows a skull where nothing needs killing: a quest item to use shows that item's picture, and a friendly person to talk to shows a speech bubble.

## 0.4.0

Fully restart the game after updating (this version adds a new file).

### New
- TrueNorth can hand in your finished quests for you. It is off by default: turn it on in Options ("Hand in finished quests for me") or from the right-click menu on the compass.
- It only hands in quests that are done. It never accepts a quest, and when a quest gives a choice of rewards it stops and lets you pick. Hold Shift to do it by hand.
- If Forever Lazy is already handing in your quests, TrueNorth stays quiet so the two never fight over the same quest.

## 0.3.2

Fully restart the game after updating (this version adds a new file).

### New
- One What's new window for all of my addons. After an update it opens by itself and lists every addon you have installed, each with its logo. Open it any time with `/fc new`.
- A shout out to the guild Leave it to Cleaver.

## 0.3.1

Fully restart the game after updating.

### New
- Quest data rebuilt from QuestieDB 1.1.15.
- After an update, what changed is shown in chat, once.

## 0.3.0

Fully restart the game after updating.

### Changed
- The addon folder is now `TrueNorth`. Your settings and pins move over by themselves. A small `ForeverLazyCompass` folder comes with it to carry them; delete it after your first login if you like.

## 0.2.0

Fully restart the game after updating (this version adds a new file).

### New
- **ForeverLazy Compass is now TrueNorth**, with a new logo. Your settings and pins are kept. The addon folder keeps its old name.
- **Thank people who buff you:** right-click the bar to switch it on (off to start with). Thank with `/thank`, your own emote or a whisper.
- `/truenorth` opens the same commands as `/fc`.

## 0.1.18

Fully restart the game after updating (this version adds a new file).

### New
- **`/fc debug`** now also prints your version, any errors, and why the riding set did or didn't go on (`/fc why` does the same).

## 0.1.17

### Changed
- Quest data updated to QuestieDB 1.1.14: new creature and object spots.

## 0.1.16

### Fixed
- A mount trinket that was already on when you mounted no longer stays on after you get off.

## 0.1.15

### New
- **Trade skills:** `/lazy crafts` or `/fc crafts` opens a small window with your trade skill levels. `/lazy` is only taken when Forever Lazy is not installed.

## 0.1.14

### Changed
- **Quest data:** updated from QuestieDB 1.1.12.

## 0.1.13

### New
- **Riding set for every slot:** your mount-speed gear and enchants go on when you mount, along with your mount trinket. Press "Riding set: every slot" in the settings to see each slot, drop your own pick on one, or right-click a slot to leave it alone.

### Changed
- **Mount trinkets:** only trinkets that really add mount speed are offered, and ones that work in certain places (The Desert Rose) are only worn there.
- **Quest data:** updated from QuestieDB 1.1.11.

## 0.1.12

### Changed
- **Two mount trinkets:** the second mount trinket (Desert Rose and the like) now goes in your second trinket slot, and the first mount trinket in your first slot.

## 0.1.11

### New
- **Two mount trinkets:** a tick box in the settings (off until you tick it). When you mount, a second mount trinket goes into your first trinket slot as well, and your own come back when you get off. Pick it with the new Second mount trinket button.

## 0.1.10

Fully restart the game after updating (this version adds a new file).

### New
- **Version line in the settings:** shows which version is running and whether a newer one has been seen. An addon cannot look it up online, so it learns of a newer version from players in your group or guild who run one, and says so in chat once.


## 0.1.9

Fully restart the game after updating (this version adds a new file).

### New
- **Mount trinket:** your chosen trinket (Carrot on a Stick to start with) is put on when you mount, and your own comes back when you get off. On to start with; the settings have a Riding section where you also choose the trinket. With Forever Lazy installed, Forever Lazy does this instead.

## 0.1.8

Fully restart the game after updating (this version adds new files).

### New
- **My class compass skin:** a different look for each of the nine classes, picked for you.
- **Closing-in glow:** over the last 60 yards, the marker you're heading for glows, grows and pulses faster. On to start with; you can switch it off.

## 0.1.7

Fully restart the game after updating (this version adds new files).

### New
- **Compass skins.** Parchment, Gold trim, Minimal, Neon, Faction banner, Ruler, Snowstorm and Gryphons, besides the usual look. Pick one in the options, or right-click the compass.

## 0.1.6

A `/reload` is enough after updating.

### Changed
- **Lighter on your computer.** The bar, its markers and party sharing do less work each time they update.
- **Fresh quest data** from QuestieDB 1.1.10.

## 0.1.5

A `/reload` is enough after updating.

### New
- **The compass tells you when you get there.** It flashes gold and gives a soft ding when you reach one of your pins or a guard's spot. On to start with; switch it off in the bar's right-click menu or the settings.

## 0.1.4

A `/reload` is enough after updating.

### Fixed
- A guard's answer is caught even if you take a while choosing, and asking for the same thing again marks it again.

## 0.1.3

A `/reload` is enough after updating.

### New
- **Guard pictures.** Ask a guard where something is and it goes on the compass with a picture of what you asked for, until you get there.

### Changed
- **The soft pill look is now the usual one.** The plain bar is still there: right-click the bar, or the settings page.
- **Fresh quest data** from QuestieDB 1.1.9.

Please report anything that looks wrong.

## 0.1.2

### New
- **Soft pill look** (off until you pick it: right-click the bar, or the settings page). A rounded, outlined bar with a pointer in the middle, bigger and bolder N, E, S and W, markers that fade and shrink towards the edges, and a different picture for each kind of marker: a skull for what to kill, `?` for a hand-in, a star for your pins, a diamond for the next stop, a dot in their class colour for your group, and a tombstone for your body.
- **Fresh quest data** from QuestieDB 1.1.8.

Please report anything that looks wrong.
## 0.1.1

### Fixed
- A skull on every quest buried the rest of the bar. Only your top quest (the focused one, else the nearest) gets a skull now; other unfinished quests are thin gold ticks, and hand-ins keep their `?`.
- Where markers meet, the more important one is now on top.

## 0.1.0

The first release. Please report what you see.

- A compass bar with directions and distances.
- Your quests: the nearest place for each one, and where to hand it in, where a location is known.
- Your own map pins: Alt + left-click the world map, or `/fc pin`.
- Your group (outdoors) and your body when you are a ghost.
- Works with or without Questie: its data is used when installed, and the quest you focus in Questie goes first. Without TomTom, Questie's TomTom buttons put a pin on the compass.
- Sharing one bar with Forever Lazy needs a Forever Lazy newer than 0.35.1. With 0.35.1, switch its compass off with `/lazy compass`.
