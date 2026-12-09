# Jebena expansion plan: more players, more ways to play

Status: **proposal, waiting for the author's decisions** (see "Decisions needed"). Nothing here changes the v1 rules in `AGENTS.md` until the author says so.

This extends `docs/SPEC.md`. The author wants Jebena to grow into a bigger library that works for different group sizes, includes party games, and can be played either by passing one phone around or with each person on their own phone over a hotspot or Wi-Fi, with no internet.

## What we take from the reference (ideas only, not art)

A popular one-phone "1, 2, 3, 4 player" collection was studied as a reference for structure. We copy none of its art, names, colors, mascots or layouts. Ideas worth keeping:

- **Player count first.** The home screen asks how many people are playing, then shows only the games that fit. This matches our plan.
- **Separate lists for a team mode and a party mode**, not only for numbers.
- **Per-player colour and score at the bottom of every list**, so the scoreboard is always visible.
- **A short how-to-play carousel (about four cards) before each game**, with a difficulty slider where a computer opponent exists.
- **A "New" ribbon** on recently added games (we already have this).
- **Settings worth having:** volume, vibration, left-handed layout for split-screen games, and a frame-rate or quality setting for weak phones.
- **A "who is it" yes/no guessing game and an impostor game** as party favourites.

Things we do not do: ads, "targeted ads" toggles, "share to unlock a game", or any dark pattern. Jebena stays free of ad and analytics SDKs.

## Player tiers (proposed)

| Tier | Players | Notes |
| --- | --- | --- |
| Solo | 1 | Against the computer |
| Pair | 2 | |
| Trio | 3 | |
| Quartet | 4 | Largest split-screen size |
| Teams | 2 vs 2 (and larger teams) | Teams of 2 or more |
| Party | 5 to 12 | Needs per-person private screens or turns |

A game declares its player range; it appears in every tier its range touches. The spec's current tiers (Solo 1, Pair 2, Trio 3-5, Party 6+) can be kept if the author prefers fewer buttons.

## Three ways to play

Every game declares which of these it supports.

1. **Pass the phone.** One phone, people take turns. Works for everything. (This is what Milestone 1 builds.)
2. **Shared screen.** Several people touch one phone at once, for example split-screen duels for 2 to 4 players.
3. **Own phones (local network).** Each person plays on their own phone. One phone hosts. Phones find each other over a hotspot or Wi-Fi with no internet.

Own phones matter most for party games: in an impostor game everyone sees their own secret word privately instead of passing the phone around.

## Local network design

### Model
- **One host phone, many clients.** The host holds the real game state and rules (authoritative host). Clients send intentions ("I tapped answer 3") and receive state updates. This avoids sync bugs and cheating.
- **Pass-the-phone is the same engine** with every player on the host device, so a game is written once and works in all modes.
- A small **`GameTransport` interface** with two implementations: in-process (pass the phone) and local network. Games talk only to the session, never to sockets.
- Each player has a `seat` (and optionally a `deviceId`), so the shell knows whose phone to show private information on.
- Game messages are small JSON events. The host sends the whole state after each change when states are small, which makes reconnecting simple.

### Finding each other
- Host shows a **4-digit room code** (and may show its IP address as a fallback). Clients type the code.
- Discovery by **UDP broadcast on the local network**; if broadcast is blocked, the client can type the host's IP. A QR code is optional later (it needs the camera permission, so not in the first version).
- **Hotspot use:** one phone turns on its hotspot, the others join it, and the hotspot phone hosts. Plain Wi-Fi works when all phones are on the same router.
- Limits to test on real phones, not assume: some routers block device-to-device traffic ("client isolation"), and hotspot addresses differ between phone makers.

### Tech choices
- Use Dart's built-in sockets and WebSockets (`dart:io`). **No new package is needed**, which keeps the app small. Any later package needs a reason in `docs/DEPENDENCIES.md`.
- Reconnection: a client that drops can rejoin with the same seat and receives the full state.
- A disconnected player is shown clearly; the host can wait, skip them, or end the game.
- All traffic stays on the local network. There is no server, no account and no data leaves the phones.

### Permissions and the privacy promise
- Android needs the **INTERNET permission for any socket use, including purely local traffic.** There is no "local network only" permission. Reading Wi-Fi state and joining multicast need small extra permissions if used.
- So the v1 rule "no network permission" cannot hold once this feature exists. The honest replacement: **"The app only talks to other phones on your own local network. It has no internet servers, no accounts, no ads and no analytics."**
- Because of this, the CI check that blocks INTERNET in the release manifest must be replaced by one that blocks everything else suspicious (for example, any HTTP client package, analytics or ad SDK) and documents the one permission.
- Network code must be isolated in `lib/core/net/` so it is easy to audit.
- Ship it as an **opt-in mode**: the app works fully with pass-the-phone and never opens a socket until someone chooses "Own phones".

## Games and the modes they support

| Game | Players | Pass the phone | Shared screen | Own phones |
| --- | --- | --- | --- | --- |
| Fidel Word Duel (built) | 2 teams | yes | no | later (teams answer on own phones) |
| Gebeta | 1-2 | yes | no | yes (each player on own phone) |
| Spy / impostor | 3-12 | yes | no | **best**: private word on each phone |
| Truth or Dare | 2-12 | yes | no | optional |
| Act It Out | 3-12 | yes | no | optional (guesser's phone) |
| Tap Duels | 2-4 | no | yes | no |
| Guess the person (yes/no) | 2 | yes | no | yes (secret character on own phone) |
| Quiz show (host plus contestants) | 2-12 | yes | no | yes (buzz in from own phone) |

New candidates that suit Ethiopia:
- **Guess the person** with original characters drawn with varied Ethiopian hairstyles, clothing (such as the habesha kemis, netela and shamma) and regional looks. Characters must be original illustrations, not copies of any existing set.
- **Proverbs and sayings (ተረትና ምሳሌ).** Finish the proverb, or guess its meaning.
- **Riddles (ዕንቆቅልሽ).** A classic family riddle round, with the answer revealed by the host.
- **Name that song or place**, text only (no copyrighted audio), with Ethiopian cities, landmarks and foods.
- **Coffee-ceremony round flow** once the author confirms the round names.

Rules for any of these come from the author. Codex implements the simplest common version and lists variants under "Needs author confirmation".

## Suggested milestones

| Milestone | Scope |
| --- | --- |
| 2 | Shell fixes (shell launches `buildGame`; session reports completion), Gebeta, Truth or Dare |
| 3 | Spy, Act It Out (pass the phone first) |
| 4 | Tap Duels (shared screen), mascot and winner scene, size and low-end phone pass |
| 5 | `GameTransport` interface and the in-process implementation; refactor games to use it |
| 6 | Local network host and join (room code, broadcast discovery, reconnect), Spy over own phones first |
| 7 | More games on own phones (Gebeta, guess the person, quiz show); more content packs |

Do Milestone 5 before 6 so the network is added behind an interface that every game already uses.

## Size and performance

- The 20 MB per-architecture limit still applies. `x86_64` was at 19.07 MB in the last report, so decide first: raise the limit, or stop shipping `x86_64` in release builds.
- Network mode must not hurt the pass-the-phone path: lazy-load the networking code.
- Keep state messages small and rate-limited for real-time games; Tap Duels stays on one screen.

## Decisions needed from the author

1. **Allow local-network play?** If yes, the rule "no network permission" in `AGENTS.md` and `docs/SPEC.md` changes to the local-network-only promise above. Only the author edits those rules.
2. **Tiers:** keep the spec's Solo 1 / Pair 2 / Trio 3-5 / Party 6+, or switch to Solo / Pair / Trio / Quartet / Teams / Party?
3. **Maximum party size:** 8, 10 or 12?
4. **Size limit:** raise the 20 MB limit, or drop `x86_64` from release builds?
5. **Which new games to build first** from the list above, and the rules for each as your family plays them.
6. Whether iOS is wanted later (it needs its own local-network permission prompt).
