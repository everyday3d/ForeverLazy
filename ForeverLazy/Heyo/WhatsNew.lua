-- Made from Heyo\WhatsNew.lua by tools/sync_heyo.ps1: change it there, not here.
-- Heyo: what changed in each version, newest first. The "What's new" window reads this.
local HOST, host = ...
host.Heyo = host.Heyo or { embedded = true, host = host }
local ns = host.Heyo
local ADDON = "Heyo"

ns.WhatsNew = {
    {
        version = "0.4.1", date = "2027-01-01",
        changes = {
            "With BoxerUI installed, typing notices and reactions from another Heyo work again, without an error.",
        },
    },
    {
        version = "0.4.0", date = "2026-12-28",
        changes = {
            "A rounded new look for the chat window and its panels.",
            "Fully quit and restart the game after updating (there is a new file).",
        },
    },
    {
        version = "0.3.4", date = "2026-12-26",
        changes = {
            "Battle.net chats could show up under the wrong friend after restarting the game, and a reply could go to that friend. Chats are now filed by BattleTag.",
            "A Battle.net friend's chat now shows the green online dot.",
            "Chats saved the old way are kept as \"Old chat 1\", \"Old chat 2\" and so on, with the character they seemed to be with. Delete them if you do not need them.",
        },
    },
    {
        version = "0.3.3", date = "2026-12-25",
        changes = {
            "Point at an item link in a message to see its tooltip.",
            "Common items show green on incoming messages, so they read as links.",
        },
    },
    {
        version = "0.3.2", date = "2026-12-22",
        changes = {
            "Invite button at the top of a chat: brings that person into your group. In a Heyo group chat it invites everyone in it.",
        },
    },
    {
        version = "0.3.1", date = "2026-12-22",
        changes = {
            "Friends on another kind of server (PvP, say): typing notices, read receipts, effects and photos now reach a Battle.net friend there. You both need this version.",
            "The chat no longer fills up with \"No player named ... is currently playing.\"",
            "The message box empties as soon as you send.",
            "A chat picture could raise an error while the chat was being drawn.",
            "/heyo friends shows what the game says about your online Battle.net friends.",
        },
    },
    {
        version = "0.3.0", date = "2026-12-20",
        changes = {
            "Message effects: right-click Send, or More > Send with effect, to send a message as Slam, Loud, Gentle or Confetti. Their Heyo plays it on the bubble.",
            "Contact photos: each chat shows the person's class icon. More > My photo lets you pick what others see for you (class icon, just your initial, or a sticker). Options > Contact photos turns them off.",
            "Live location: More > Share live location (15 minutes, 1 hour or 8 hours) keeps your place moving on their map. They click the card to have their arrow follow you, and you can stop it any time.",
        },
    },
    {
        version = "0.2.3", date = "2026-12-20",
        changes = {
            "A new send sound: a short, airy swoosh that rises and ends on a tiny tick, closer to a phone messenger.",
        },
    },
    {
        version = "0.2.2", date = "2026-12-20",
        changes = {
            "The send sound is fixed. It was using a game sound that is silent on some clients; Heyo now plays its own soft rising swoosh when you send.",
            "Battle.net friends now show up in the list reliably: Heyo re-reads your friend list as it changes, instead of keeping the empty copy it took at login, and it works with the older friend lookup too.",
        },
    },
    {
        version = "0.2.1", date = "2026-12-20",
        changes = {
            "Every setting is in a menu now: a new Tools menu (next to Options and Quiet) holds Auto-reply, Auto-reply words, Quick switch, What's new and Bug report.",
            "Text size is picked from a list of sizes, instead of clicking through them one by one.",
            "In the menus, a setting that is on shows green and one that is off shows red.",
            "Heyo's What's new is part of the one What's new window shared by all of my addons.",
        },
    },
    {
        version = "0.2.0", date = "2026-12-20",
        changes = {
            "Fully restart the game after updating: this version adds new pictures (a round Heyo button, avatars, bubble tails).",
            "It looks more like iMessage: a round picture for every chat (in the list, the header and next to people in groups), pinned chats as big circles above the list, a small tail on the last bubble in a row, big stickers when a message is only stickers, a typing sign that is a bubble with three dots, and a round Heyo button and unread badge.",
            "Edit a message you sent within 15 minutes: click it and pick Edit. The other Heyo shows it as edited.",
            "Click a message to forward it to another chat, copy its words, or get a reminder about it in 10 minutes or an hour.",
            "Groups: rename a group, add a person, and @name highlights a message and gets through a muted group.",
            "Type :skull: :star: :love: :wink: and more to send raid icons and faces. Spell, achievement and enchant links get a hover card, like items.",
            "Right-click a chat for Alert when online and Look (a colour of your own). Search now looks through every message. There is a soft send sound (Options: Send sound), and chats you opened but never wrote in are tidied away.",
        },
    },
    {
        version = "0.1.7", date = "2026-12-19",
        changes = {
            "Battle.net friends who have Heyo get your typing sign, read receipts, reactions and unsend again: the hidden Heyo messages go to the character your friend is playing. Turn it off with the Options button or /heyo bnet off.",
            "Fixed: the note in 0.1.6 saying Battle.net chats have no typing sign or receipts was wrong for friends who have Heyo.",
        },
    },
    {
        version = "0.1.6", date = "2026-12-19",
        changes = {
            "Battle.net whispers get their own chat in Heyo, and stay out of the game's chat. Your replies go out through Battle.net, so they reach your friend on whichever character he plays.",
            "Battle.net friends who are online are in your list, even if they are not in WoW. Hover a friend's chat to see his Battle.net name, the character he is playing, level, class, zone and realm.",
            "One chat per friend: a friend's chat is named after the character he is playing, his character's whispers join it, and older chats with that character are folded into it.",
            "Battle.net chats are plain text: no typing sign, read receipts or reactions there.",
        },
    },
    {
        version = "0.1.5", date = "2026-12-19",
        changes = {
            "Text size: change it with the Options button (it steps through 11 to 18), or type /heyo size 10 to 20.",
            "Typing /w opens Heyo in more cases now: the game's own whisper mode is caught too, so \"/w \" and \"/w Name \" both open it.",
        },
    },
    {
        version = "0.1.4", date = "2026-12-19",
        changes = {
            "Typing /w (or /whisper, /tell) opens Heyo: \"/w \" opens it ready for a name, and \"/w Name \" opens that chat.",
            "Rounded bubbles, like iMessage. This version adds a new picture, so fully restart the game after updating.",
            "A red unread count on the Heyo button. It stays on screen when the button sits at the edge.",
            "Item links: hover the card under a message to see the item. Shift-click the card, the link in the message, or an item in your bags to put it in your reply box. Item names show in white inside blue and green bubbles.",
            "Friend names in the list are no longer cut off.",
            "Forever Lazy 0.60.0 has Heyo built in now. If you have both, this separate Heyo runs.",
        },
    },
    {
        version = "0.1.3", date = "2026-12-19",
        changes = {
            "Whispers now stay out of the game's chat, and starting one (/w, clicking a name, R to reply) opens Heyo. /heyo hide off brings the old way back.",
            "Battle.net friends who are online in this game show in your list, with their level, class and zone when you hover them. Click one to start a chat.",
            "An Options button in the window for the usual switches.",
        },
    },
    {
        version = "0.1.2", date = "2026-12-19",
        changes = {
            "Hover an item link in a message to see its tooltip, and Shift-click it to put it in your chat box.",
            "Blue and green bubbles, like iMessage: blue for a Windows player, green for Mac and Linux. Both of you need Heyo to see it, and /heyo colours off turns it off.",
        },
    },
    {
        version = "0.1.1", date = "2026-12-19",
        changes = {
            "A What's new window, like this one. It opens once after an update, and /heyo new opens it any time.",
            "A new message sound: a short, soft chime of our own. /heyo sound on plays it. With Heyo's sound on, Forever Lazy's extra whisper ping stays quiet, so you never hear two.",
            "Quest links get a gold ! in front of them.",
        },
    },
    {
        version = "0.1.0", date = "2026-12-18",
        changes = {
            "A chat for each person: bubbles, grouped messages, day labels, a New divider and unread counts.",
            "Under your last message: sending, delivered, read, or not delivered. Away and busy notes show in the chat.",
            "Drafts, folders, pin and mute, search inside a chat, and a pop-up for new whispers.",
            "A chat can open in its own small window (right-click it, or /heyo pop <name>). Up to three at once.",
            "Group chats for people who all have Heyo.",
            "Share my location, with a waypoint for the other player.",
            "Focus modes (Raiding, Away, Sleeping, Trading, Do not disturb) that decide who gets through and answer for you.",
            "Send later, and unsend your own message within two minutes.",
            "Suggested replies, pinned messages, a shared items page and a contact card with nicknames.",
            "Quick replies like /omw and /price, stickers, faces, raid icons and item cards.",
            "Between players who both have Heyo: a typing sign, read receipts, reactions and quoted replies.",
            "Quick switch (/heyo go) and key bindings.",
        },
    },
}
