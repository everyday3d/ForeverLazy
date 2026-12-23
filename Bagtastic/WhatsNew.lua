-- What's new, shown in the What's new window. Made from CHANGELOG.md by tools\make_whatsnew.ps1: do not edit by hand.
local ADDON, ns = ...
ns.NewsData = {
    { version = "0.5.3", changes = {
        "The bag window now draws when you open it during a fight.",
    } },
    { version = "0.5.2", changes = {
        "An error when the \"Bags full? Toss this\" window looked through your bags.",
        "Item names and vendor prices are read correctly, so grey-selling totals and the toss list work.",
        "No more \"bag slot textures showing\" line in chat.",
    } },
    { version = "0.5.1", changes = {
        "Fully restart the game after updating (this version adds a new file).",
        "One What's new window for all of my addons. After an update it opens by itself and lists every addon you have installed, each with its logo. Open it any time with /bt new.",
        "A shout out to the guild Leave it to Cleaver.",
    } },
    { version = "0.5.0", changes = {
        "Fully restart the game after updating.",
        "LazyBags is now Bagtastic, with a new logo. Your settings and what each character carries come along. The commands are now /bt and /bagtastic.",
        "If the old LazyBags is still installed, Bagtastic says so and waits: remove the LazyBags folder from your AddOns folder.",
    } },
    { version = "0.4.2", changes = {
        "Fully restart the game after updating.",
        "After an update, what changed is shown in chat, once.",
    } },
    { version = "0.4.1", changes = {
        "The gray items section is called Junk again.",
    } },
    { version = "0.4.0", changes = {
        "New style bags: a named list of categories down the left, each with its count. Click one to see only that kind, and the window stays the same size. Prefer it the old way? Choose \"Style: old\" in the ... settings.",
        "Items are filed by what they are: Weapons and Armor, Food & drink, Potions, Elixirs & flasks, Scrolls, Bandages, Cloth, Leather, Metal & stone, Herbs, Enchanting and more.",
        "Library books: a category that lists all 40 books for the Stormwind librarians, with a green check on the ones you have handed in and a count of how many you have completed. Books in your bags that are waiting to be handed in pulse gold.",
        "The Junk section is now called Gray.",
    } },
    { version = "0.3.8", changes = {
        "Fully restart the game after updating (this version adds a new file).",
        "Trinkets have their own section.",
        "/lb debug: prints your version and any errors from the addon since you logged in, ready to screenshot for a bug report.",
        "Gear you take off no longer shows as a new item.",
    } },
    { version = "0.3.7", changes = {
        "Faster auto loot is on to start with. Loot windows empty the moment they open. Untick it in the options, or type /lb fastloot off. It needs the game's own Auto Loot turned on.",
    } },
}
