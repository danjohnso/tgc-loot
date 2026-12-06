# TGC Loot

Guild loot addon for World of Warcraft Forever. Contested main-spec items use a 6-week weighted score. Lowest score wins.

## Requirements

### General Flow

This addon requires master looter to be enabled to work.
Loot needs to be tracked as its picked up. There should be a pane of the picked up loot with bar timers for how long is left to trade it before it become soulbound. Shift-clicking on an item in the pane will start a roll. A roll starting will send out a raid warning that links what is being rolled, or if users in the raid have the addon installed, popup a window showing the item. Users can /roll in the chat, or users with the addon should have buttons to do the roll. /100 for MS, /99 for OS. After 30 seconds, a window showing all the rolls and the names of the player for the item should appear for the master looter, sorted by who should win the item. Who should win is decided first by their loot score, and then ties are resolved by their /roll result. Clicking the player name will provide an assignment confirmation. Once confirmed, when the player trades the loot master, the item should be auto traded to them. If no one wants an item, it should be designated for dis-enchant (DE) and traded the the enchanter. Certain items might be designated for the guild bank.

### Data Integrity

Guildmaster > Officer > everyone else. Data from seperate runs should sync between the GM and officers. Guild members should also get the record. Records only live for 6 weeks at a time. Memory is short.

### Loot Categories

1. MS Tier Tokens
   - Checkbox next to starting a roll for the item to say that this is a tier token
2. MS Pieces
   - default for rolled items
3. OS Tier Tokens or Pieces
   - any item that is assigned from a /99 roll with no /100 rolls

### Player Tracking

Character name, history of the actual items won, weekly data including total # of items won in each category for the previous 6 weeks (default 0) and whether or not the player was actually in attendance. If the player has a record of the week associated to their character, they were in attendance.

## Loot Score

Each loot category is scored seperately.

Score = (# of items won this lockout that others also rolled on) + (2 x 6-week rate).

The 6-week rate is contested wins divided by raid weeks attended, inside the current six-week window. Weeks roll forward. The week starts Tuesday at 15:00 UTC.

A guild wide average rate should be calculated every week as well. New guild members will use this rate until their own rate is higher.

If someone is in the raid and not a guild member, they are considered a PUG. When PUGs are rolling, the weekly factor should not be used and scores should function more as a MS>OS+1 system specific to the current raid.

## Roles

There are several roles that should be configured in the addon options.

### Loot Master

When master looter is enabled for a group, if the person is an officer or the guild master, ask to start a run. Runs should be dated. Ask to confirm the other roles configured in the addon defaults. Loot that gets picked up should be tracked as part of the run.

### Pack Mule(s)

Players can be designated targets to auto assign certain quality items too. This can be configured by a screen that allows typing in items as well as the name of who they should go to. There should also be a way to send all items of a certain quality to a person.

### Enchanter

An enchanter should be designated for the run to disenchant items that are not wanted as well as green quality items.

### Banker

Person in charge of items for the guild bank.
