# TGC Loot

Guild loot addon for World of Warcraft Forever as an extension to Gargul. Contested main-spec items use a 6-week weighted score. Lowest score wins.

## Requirements

### General Flow

This addon requires master looter to be enabled to work.
Loot needs to be tracked as its picked up. There should be a pane of the picked up loot with bar timers for how long is left to trade it before it become soulbound. Shift-clicking on an item in the pane will start a roll. A roll starting will send out a raid warning that links what is being rolled, or if users in the raid have the addon installed, popup a window showing the item. Users can /roll in the chat, or users with the addon should have buttons to do the roll. /100 for MS, /99 for OS. After 30 seconds, a window showing all the rolls and the names of the player for the item should appear for the master looter, sorted by who should win the item. Who should win is decided first by their loot score, and then ties are resolved by their /roll result. Clicking the player name will provide an assignment confirmation. Once confirmed, when the player trades the loot master, the item should be auto traded to them. If no one wants an item, it should be designated for dis-enchant (DE) and traded the the enchanter. Certain items might be designated for the guild bank.

### Data Integrity

Guildmaster > Officer > everyone else. Data from seperate runs should sync between the GM and officers. Guild members should also get the record. Attendance and awarded items are kept. The score reads a configurable number of weeks, 6 by default. An officer, or any guild rank above Officer, can export that record from the Weighted loot settings page and import one to replace it. The same rule covers every other officer action.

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

The rate is contested wins divided by raid weeks attended, inside the scoring window. That window defaults to six weeks and can be changed. Weeks roll forward. The week starts Tuesday at 8:00 server time, and that week is the lockout. Attendance and awarded items stay in the record when the window changes, so a later formula can still read them. Attendance history lists the stored weeks for the active raid group. Choosing a week shows who was recorded present.

A guild wide average rate should be calculated every week as well. Guild members use this rate until their own rate is higher. The scores list shows each player's guild rank.

PUG is a guild rank as well as anyone who is not in the guild. While a PUG is rolling, the weekly factor is not used and scores work from the current week's contested items. A PUG with two raid weeks inside the six-week window moves up to the next guild rank, and the weekly rate applies to them again. A PUG rank does not count toward the guild average.

## Test Run

A raid has 10 players: Winde, Sunash, Quatra, Drobnic, Crocco, Davy, Kehalani, Dns, Zug, and PUG1.
These are all guild players except PUG1.

### Week 1

Week 1 is the first week on record. All 10 players are marked present before the first roll. Nobody has a prior win, so every opening score is 0.00 and a tie breaks on the higher roll. Every win this week is a main-spec piece or a tier token. There are no off-spec wins. One roller on a main-spec item is free.

| # | Item | Contest | Rolls | Score at the roll | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | Bryntroll | MS piece | Winde 82, Quatra 67, Sunash 41 | 0.00, 0.00, 0.00 | Winde wins the roll. +1 MS piece. |
| 2 | Vanquisher token | MS tier | Drobnic 90, Sunash 55, Crocco 12 | 0.00, 0.00, 0.00 | Drobnic wins the roll. +1 MS tier. |
| 3 | Glorenzelg | MS piece | Winde 95, Crocco 70, Davy 44, Kehalani 18 | 3.00, 0.22, 0.22, 0.22 | Crocco wins. Winde is last on score. +1 MS piece. |
| 4 | Cryptmaker | MS piece, one roller | Dns 50 | 0.44 | Dns wins. Free, no +1. |
| 5 | Death's Choice | MS piece | Zug 88, Dns 30 | 0.44, 0.44 | Zug wins the roll. +1 MS piece. |
| 6 | Oathbinder | MS piece, PUG1 rolling | PUG1 73, Dns 60, Winde 40 | 0.00, 0.00, 1.00 | Weekly rate is off for this item. PUG1 wins the tie. +1 MS piece, left out of the guild average. |
| 7 | Tiny Abomination | MS piece, one roller | Kehalani 20 | 0.67 | Kehalani wins. Free, no +1. |

Saved record after those awards. Every player has 1 week of attendance. The score is the current-lockout +1 count plus twice the rate. A new member uses the guild average until their own rate is higher. PUG1's rate stays 0. Guild averages are MS tier 0.11 (1/9), MS piece 0.33 (3/9), and OS 0.00.

| Player | Guild | Weeks | Tier +1 | Piece +1 | OS +1 | Tier score | Piece score | OS score |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Winde | yes | 1 | 0 | 1 | 0 | 0.22 | 3.00 | 0.00 |
| Sunash | yes | 1 | 0 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Quatra | yes | 1 | 0 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Drobnic | yes | 1 | 1 | 0 | 0 | 3.00 | 0.67 | 0.00 |
| Crocco | yes | 1 | 0 | 1 | 0 | 0.22 | 3.00 | 0.00 |
| Davy | yes | 1 | 0 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Kehalani | yes | 1 | 0 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Dns | yes | 1 | 0 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Zug | yes | 1 | 0 | 1 | 0 | 0.22 | 3.00 | 0.00 |
| PUG1 | no | 1 | 0 | 1 | 0 | 0.00 | 1.00 | 0.00 |

Cryptmaker and Tiny Abomination are saved on Dns and Kehalani as main-spec wins with no +1. They do not change the counts or the scores above.

### Week 2

The same 10 players are present. This is a new lockout, so the current-lockout count starts at 0. The week 1 +1s stay in the six-week rate, and each player now has 2 weeks attended. Winde, Crocco, and Zug open at 1.00 on pieces. Drobnic opens at 1.00 on tier. The other guild members open at 0.33 on pieces and 0.11 on tier. PUG1 opens at 0.00. There are no off-spec wins.

| # | Item | Contest | Rolls | Score at the roll | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | Shadow's Edge | MS piece | Sunash 80, Quatra 40, Winde 99 | 0.33, 0.33, 1.00 | Sunash wins the tie. Winde's 99 loses. +1 MS piece. |
| 2 | Conqueror token | MS tier | Drobnic 95, Crocco 62, Kehalani 15 | 1.00, 0.11, 0.11 | Crocco wins the tie. Drobnic's 95 loses. +1 MS tier. |
| 3 | Ramaladni's Blade | MS piece | Quatra 55, Davy 20, Sunash 10 | 0.44, 0.44, 2.00 | Quatra wins the tie. Sunash is last on score. +1 MS piece. |
| 4 | Hersir's Greatspear | MS piece, one roller | Dns 48 | 0.56 | Dns wins. Free, no +1. |
| 5 | Val'anyr | MS piece, PUG1 rolling | Sunash 90, Davy 70, PUG1 40 | 1.00, 0.00, 0.00 | Weekly rate is off for this item. Davy wins the tie with PUG1. Sunash's 90 loses. +1 MS piece. |

Saved record after those awards. The score is this lockout's +1 count plus twice the six-week rate. Guild averages are MS tier 0.11 (2/18), MS piece 0.33 (6/18), and OS 0.00. PUG1's week 1 piece still does not raise a guest's score.

| Player | Guild | Weeks | Tier this lockout | Piece this lockout | Tier score | Piece score | OS score |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Winde | yes | 2 | 0 | 0 | 0.22 | 1.00 | 0.00 |
| Sunash | yes | 2 | 0 | 1 | 0.22 | 2.00 | 0.00 |
| Quatra | yes | 2 | 0 | 1 | 0.22 | 2.00 | 0.00 |
| Drobnic | yes | 2 | 0 | 0 | 1.00 | 0.67 | 0.00 |
| Crocco | yes | 2 | 1 | 0 | 2.00 | 1.00 | 0.00 |
| Davy | yes | 2 | 0 | 1 | 0.22 | 2.00 | 0.00 |
| Kehalani | yes | 2 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Dns | yes | 2 | 0 | 0 | 0.22 | 0.67 | 0.00 |
| Zug | yes | 2 | 0 | 0 | 0.22 | 1.00 | 0.00 |
| PUG1 | no | 2 | 0 | 0 | 0.00 | 0.00 | 0.00 |

Hersir's Greatspear is saved on Dns as a main-spec win with no +1. Winde, Crocco, and Zug still carry their week 1 piece +1. Drobnic still carries the week 1 tier +1.
