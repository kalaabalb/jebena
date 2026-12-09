# Jebena expansion plan: more players, more ways to play

Status: **approved. The author delegated every decision to Claude on 2026-12-10; the decisions are recorded at the end of this file** and the rule files (`AGENTS.md`, `docs/SPEC.md`) were updated to match.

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

## Player tiers

| Tier | Players | Notes |
| --- | --- | --- |
| Solo | 1 | Against the computer |
| Pair | 2 | |
| Trio | 3 | |
| Quartet | 4 | Largest split-screen size |
| Party | 5 to 12 | Needs per-person private screens or turns |

Team games (for example the Word Duel) do not get their own tier: they register a wide player range and split players into teams on the setup screen.

A game declares its player range; it appears in every tier its range touches.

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

## Decisions (made 2026-12-10, author delegated all of them)

1. **Local-network play: yes.** It is opt-in and isolated in `lib/core/net/`. No network permission is added before Milestone 6. After that, INTERNET is declared only because Android needs it for local sockets. The privacy promise: the app talks only to other phones on your own network, with no internet servers, accounts, ads or analytics. CI replaces the "no INTERNET" check with: no HTTP client or telemetry packages, and the permission list must match an allow-list.
2. **Tiers:** Solo 1, Pair 2, Trio 3, Quartet 4, Party 5-12. There is no separate Teams tier; a game that is played in teams declares a wide range and splits the players into teams on setup. The Word Duel registers as 2-12 players, split into two teams, and a game with two players is simply one per team.
3. **Maximum party size: 12.**
4. **Size:** keep the 20 MB limit. Gate `arm64-v8a` and `armeabi-v7a`; measure and report `x86_64` but do not gate it.
5. **Build order:** Milestone 2 is Gebeta and Truth or Dare plus the shell fixes. Spy follows. Proverbs and riddles are cheap content-only games and come right after. Guess the person needs original character art and waits until the art pass.
6. **iOS: not now.** Android first. Revisit after `v0.1.0`.
7. **Android app id:** `io.github.kalaabalb.jebena` (a standard id when no domain is owned; cheap to change before the first release).
8. **Ceremony round names:** use አቦል (Abol), ቶና (Tona) and በረካ (Baraka) as the three round names in Amharic, with the Latin spelling in English. The author can change the spelling at any time in the localization table.
9. **Kept as built:** one round is one full play of a game; remembered player names become the team names; the Ethiopian calendar is the default scoreboard date; the licence holder stays the handle `kalaabalb`; both "sister" questions stay.
10. **Gebeta rules:** Codex implements the simplest widely used version, documents it in the game's README, and lists it under "Needs author confirmation". The author may change it later.
