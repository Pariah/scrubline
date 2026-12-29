# Scrubline

Shorter, tidier system lines in chat. For WoW Forever.

- **Loot**: `You receive loot: [Linen Cloth]x3.` becomes `+ Linen Cloth (3)`; others' loot, currency and new mounts too.
- **Money**: Blizzard's money lines go; every change to your gold prints one line with coin icons, summed at vendors
  and the mailbox.
- **Loot rolls**: need / greed picks are hidden and each roll ends in one line: `!Vex: Gutripper (Need 87)`.
- **Honor**: as is, shortened (`+ 12 Honor: Defias Rogue`) or hidden.
- **Auctions**: "Auction created" lines wait while the Auction House is open, then one summary.
- **Experience, reputation, quests, achievements, skills**: one short line each. New-spell spam becomes one
  line: `+ Spells: Sinister Strike 3, Gouge, Evasion`.
- **Group and friends**: `R + Vex` / `P - Kira` for joins and leaves, a status dot for friends, guild and Battle.net
  friends coming online or going offline. Names in class colour.
- **Chat**: `[Party]` becomes `P`, `[2. Trade - City]` becomes `2.`, player names lose their brackets.
- **Status**: AFK, DND and rested as short tags. "You are not in a raid group" spam is hushed inside instances.

Every filter has its own switch in `/scrub` (or `/scrubline`, or Options > AddOns > Scrubline), with a before / after
sample. Changes apply at once. The About page has a switch for the options window's drop shadow.

What players type is never changed, apart from the channel tag and name brackets. During boss encounters, while chat
is locked down, every line passes through untouched. Lines with Questie links are left alone.

With EllesmereUI Chat loaded, channel tags and player names are left to it (it draws its own copy of every line);
every other filter works.

Inspired by Chat Cleaner by Lars Norberg. Scrubline is an independent rewrite; don't run both.

## Install

Needs [**Xlibris**](https://github.com/Pariah/xlibris) (the look and window it shares with its sibling addons). Copy the `Xlibris` and `Scrubline` folders into
`World of Warcraft/_forever_/Interface/AddOns/`, then restart the game.

## License

MIT, see [LICENSE](LICENSE).
