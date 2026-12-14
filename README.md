# Occupation Unknown — Milestone 15: Master Inbox 30→8 + Unseen-First

Version 0.15.1+30

## 30-message master inboxes
Every current case now has 30 master emails.

Current content:
- 125 cases
- 3,750 master emails
- Starter Archive: 100 cases
- After Hours: 25 cases

The player still sees only 8 messages in an investigation.

The existing balanced difficulty recipes remain unchanged:
- Easy: 2 strong / 3 supporting / 2 context / 1 red herring
- Normal: 1 strong / 3 supporting / 2 context / 2 red herrings
- Hard: 1 strong / 2 supporting / 2 context / 3 red herrings

Increasing the master pool changes variety, not the scoring scale or number of
messages shown.

## Unseen-first reassignment
CaseProgress now stores `seenEmails`, the master-email indexes that have already
appeared in investigations for that Case ID.

When an Unsolved case is assigned again:
1. the engine preserves its previously seen history;
2. it builds a new balanced 8-message inbox;
3. within each clue-role bucket, unseen master messages are preferred;
4. previously seen evidence is used only when unseen messages cannot satisfy
   the required recipe.

With the current 30-message pools, a second attempt can produce a completely
fresh balanced set of eight for every existing case.

The active eight remain stable while a case is in progress and across app
restarts.

## Repeated occupations
Official content rule:
`Occupations may repeat. Cases must be unique.`

A repeated occupation is valid when the Case ID represents a meaningfully
different investigation: different fictional person/context, story, master
inbox, clue structure, Budget costs, and/or difficulty.

This supports Easy/Normal/Hard interpretations of the same occupation and
allows future packs to revisit professions without repeating the same puzzle.

## Content expansion
The previous 2,500 master emails are preserved.
1,250 additional context/red-herring messages expand all 125 cases from 20 to
30 master emails without changing their existing strong/supporting evidence.

## Preserved
- 125 cases
- Starter Archive + After Hours
- M14 pack selection and All Installed Packs
- M13 pack architecture
- M11 five-star results and Quick scoring
- 8-message playable inbox
- one global active case
- pending Pack + Difficulty + Game Mode
- global Career Score and rank
- solved-only Archive
- hidden occupations after failure
- AGP 8.11.1 / Kotlin 2.2.20 / Gradle 8.13


## 0.15.1 — Unseen-first capacity fix

The original M15 test exposed a real content-capacity edge case: several
30-message pools did not contain enough Strong or Supporting messages to
guarantee a completely fresh second balanced investigation.

The affected master inboxes were strengthened while keeping 30 total messages
per case.

Minimum role capacity is now sufficient for two non-overlapping attempts:

- Easy: at least 4 Strong / 6 Supporting / 4 Context / 2 Red Herrings
- Normal: at least 2 Strong / 6 Supporting / 4 Context / 4 Red Herrings
- Hard: at least 2 Strong / 4 Supporting / 4 Context / 6 Red Herrings

The strict unseen-first test remains in place: attempt #2 must share zero
master-email indexes with attempt #1 for every current case.
