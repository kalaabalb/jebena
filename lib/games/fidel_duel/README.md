# Fidel Word Duel

## Current rules

This module preserves the quiz behavior from the original app. Two teams take
turns choosing from six questions on a triangle board. Each question has a clue
word and seven answers. A team has 30 seconds to mark answers; the round ends
when time runs out or all seven answers are marked. The score is one point per
marked answer plus one point for every five seconds remaining. The selected
question is then unavailable, and turns alternate until all six questions
have been played. The team with the higher total wins; equal scores are shown
as a draw. The source rules define no additional penalties.

## Own phones

Every phone shows the question word and text. Players type answers and can
submit several during the 30-second round; the host can also submit. The host
checks exact answers after trimming outer whitespace, collapsing inner spaces,
and ignoring case. Each accepted answer scores once per team, even if several
teammates type it. Wrong answers do not score. Each seat may submit at most 12
answers of up to 40 characters per question. Phones receive private accepted /
not-accepted feedback and see team answer counts. The host can end a round early
with Next. At round end, all phones see the question's accepted answers; Next
advances through six questions. Team scores use the existing per-answer point
and five-seconds-remaining bonus.

### Needs author confirmation

- Confirm the matching rules: trim outer whitespace, collapse internal
  whitespace runs to one space, ignore case, and otherwise require an exact
  match (no fuzzy matching).
