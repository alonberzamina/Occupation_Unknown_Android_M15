# Occupation Unknown — Case Pack Authoring Standard v1

## Pack
Every pack has:
- `id`: stable lowercase identifier, e.g. `starter_archive`
- `name`: player-facing title that does not reveal occupations
- `description`: short theme description
- `included`: whether shipped with the base app
- `sortOrder`: display order

Do not encode the number of cases into pack metadata. The app derives case
counts from the content itself.

## Case
Every case has:
- globally unique `id`
- `packId`
- fictional `alias`
- hidden canonical `occupation`
- `difficulty`: Easy / Normal / Hard
- exactly 30 master emails

Solved cases count toward the same lifetime detective career regardless of pack.

## Master inbox
Every email has:
- `subject`
- `from`
- `body`
- `cost`
- `clueRole`: strong / supporting / context / red_herring
- `subjectStrength`: weak / medium / strong

The player never sees `clueRole` or `subjectStrength`.

Recommended 30-message pool:
- at least 4 strong
- at least 6 supporting
- remaining messages distributed across context and red herrings

A strong default is 4 strong / 6 supporting / 10 context / 10 red herrings.

The pool may vary slightly, but it must contain enough messages for every
difficulty recipe.

## Investigation recipes
Easy:
- 2 strong
- 3 supporting
- 2 context
- 1 red herring

Normal:
- 1 strong
- 3 supporting
- 2 context
- 2 red herrings

Hard:
- 1 strong
- 2 supporting
- 2 context
- 3 red herrings

The selected eight are shuffled and persisted for the active investigation.
A reassigned Unsolved case generates a fresh balanced eight.

The engine stores master-email indexes previously presented for failed attempts.
Reassignment prefers unseen messages within each clue-role bucket. Previously
seen messages are used only when the remaining unseen pool cannot satisfy the
difficulty recipe.

## Quality rules
1. Do not state the occupation directly in a subject or message.
2. Strong clues should be decisive through evidence, not answer words.
3. Supporting clues should become meaningful when combined.
4. Context should make the inbox feel like a real working person's inbox.
5. Red herrings must be believable personal or incidental messages.
6. Higher Budget costs should generally correspond to more useful evidence.
7. Subject lines are free information, so subject strength must be considered
   separately from body strength.
8. Avoid repeated templates, sender names, scenarios, and phrasing across cases.
9. Give each inbox a small believable human/workplace story when possible.
10. Accepted occupation aliases must cover reasonable equivalent guesses without
    making the answer matcher overly broad.

## IDs
Case IDs must be globally unique across all packs. Future packs should reserve
non-overlapping ranges or use a globally unique naming convention.


## Repeated occupations
Occupations may repeat across different cases and difficulties.

The uniqueness requirement applies to the investigation, not the occupation:
every Case ID must represent its own fictional person/context, master inbox,
story, clue structure, Budget costs, and difficulty experience.

Repeated occupations should not simply reuse or lightly paraphrase another
case's clues.
