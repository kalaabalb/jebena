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

In the network version, the host keeps the selected set and shows each question
with a 30-second timer. Other phones receive four choices and answer for their
assigned team. The host accepts the first answer from each seat for that
question. A choice already counted for that team does not score twice. At the
end of the timer, or after every seat has answered, each team gets one point per
distinct choice plus the existing five-seconds-remaining bonus. The network
version currently uses the first four entries in each question's answer list as
its choices; confirm that choice presentation and scoring variant before
extending the content packs.
