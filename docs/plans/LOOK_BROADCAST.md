# The Look: Megacity broadcast

The style guide for the new loop's screens. The user chose it on 2026-10-20 from two rounds of Today mockups ("Nomenklatura: three looks for Today" canvas, board F).

The decision is recorded in CORE_LOOP_REDESIGN.md §11 (Look). The portraits are documented in ART_PORTRAITS.md. This file is the reference for building screens in the look.

## The idea

**Today is the state's own television channel**, "Channel 1 · The Party speaks". The screen reads like a news broadcast in a near-future one-party megacity:
- a live chyron;
- a BREAKING banner over the skyline;
- tonight's bulletin;
- what is on your desk.

The neon belongs to the state: red for danger and the Party's signage, gold for the Party's marks and for your own controls.

**Paper survives as paper.** Decrees, documents, events and the Party press are still paper. They appear laid over the broadcast in the paper theme.

## Where it applies

| Screen | Look |
|---|---|
| Today, People, a person's file, the move and answer sheets, the front breakdowns, the rival counter sheet, the tab bar | Broadcast |
| Country (the Grid and the Plan, with a SOCIETY / ECONOMY switch), Codex, the Standing Committee session, the People's Congress and World Affairs sheets | Broadcast (2026-10-21) |
| Dynamic events, summons, settings | Paper, laid over the broadcast |
| The classic loop | Paper: the harness's legacy strategies only |

In code, `.broadcastTheme()` swaps the theme for a screen and everything it presents. `.paperTheme()` brings the paper back for a document shown inside it. Both live in `Views/Broadcast/Broadcast.swift`.

## Colour

All colours are theme tokens (`BroadcastTheme`), so token-built views follow without changes.

| Role | Token | Value |
|---|---|---|
| Ground | `parchment`, `schemeDark` | #0D0204, near-black crimson |
| Cards | `parchmentDark`, `agedPaper` | #170507 |
| Rules, borders | `borderTan` | #3A0F12 |
| Text | `inkBlack` | #F6ECE6 |
| Secondary text | `inkGray` | #C9AFA9 |
| Tertiary text | `inkLight` | #A08A84 |
| Party red | `stampRed` | #E5281D: kickers, the rival |
| Banner and tag fill | `stampRedDark` | #B81D14, with white text |
| Neon red | `heroRed` | #FF3B30: headlines, danger figures |
| Party gold | `accentGold` | #FFC24B: your controls, section titles, the crawl |
| Gain | `approvedGreen` | #5BD38A |
| Cost | `urgentRed` | #FF4D40 |
| Undecided | `bronzeGold` | #E0A84A |

**Rules for using them:**
- Neon red is for the most important thing on the screen at the time; keep it rare.
- Gold marks what you can do: END THE DAY, the active tab, a section title.
- Never put body text in red.
- Text contrast: secondary text on the ground is about 10:1, and white on `stampRedDark` passes AA.

## Type

The web fonts in the mockup are replaced by fonts that ship with iOS (`BroadcastType`):

| Use | Font | Where |
|---|---|---|
| Display | Futura Condensed ExtraBold | headlines, figures, section titles, END THE DAY, the banner |
| Label | system bold, condensed width | kickers, tags, the crawl, readout labels |
| Data | system monospaced semibold | times, codes, odds |
| Reading | system regular | bodies, because lines, briefings |

Do not use `.width(.compressed)` with heavy weights. On the iOS 26.2 simulator, compressed black left whole screens blank.

## The pieces

| Piece | What it is | Code |
|---|---|---|
| Chyron | Two lines at the top of Today: a red LIVE line with the lead story, and a gold crawl of the quarter's news with a Party slogan after every two stories. It stands still with Reduce Motion on. | `BroadcastChyron`, `BroadcastCrawl` |
| Header | "Channel 1 · The Party speaks", TODAY, the date, END THE DAY in gold, and icons for Congress, the World, notices and settings | `BroadcastHeader` |
| Readouts | The five fronts as figure, label, danger bar and clock. Each opens its breakdown. | `BroadcastReadouts`, `FrontReading.figure` |
| Breaking banner | The front in most danger, in neon over the skyline. It says BREAKING at danger 65 or more, otherwise TOP STORY. It opens the breakdown. | `BreakingBanner`, `BroadcastSkyline` |
| Bulletin | The Morning, as "Tonight's bulletin". Each story has a red or gold rule, a face, a kicker, a headline and a because line. | `MorningSection` |
| On your desk | The Agenda: a source tag (THE RIVAL in red, BRIEFING or DOCUMENT in gold) and a condensed headline | `AgendaSection` |
| Portraits | Lithographs from the asset catalog, with an initials plate for anyone without one | `PortraitView`, `TodayFaceBadge` |

### The chyron's content

- **The LIVE line** shows the lead front: "<front>: <clock or status>".
- **The crawl** shows:
  - the quarter's Morning stories, uppercased and cut to 90 characters;
  - the treasury;
  - Party slogans from `TodayView.slogans`.
- Slogans must be fictional and in-world. The content scrub tests cover them like any other game text.

## Motion

- The crawl is one repeating linear animation at 38 points per second. Do not drive it with a `TimelineView` that changes layout every frame: an earlier version did, and it stopped the rest of Today from drawing. The crawl sits in overlays, so its width never becomes the layout's.
- The banner's headline has a neon glow. It doesn't flicker; the mockup's flicker was dropped for accessibility.

## Portraits

- Every main character has a propaganda-lithograph portrait. The asset is `portrait_<templateId>` in `Assets.xcassets/Portraits`. The list, prompts and Canva media ids are in ART_PORTRAITS.md.
- The current assets are 161×200 thumbnails. Replace them with full-size exports from Canva before release, keeping the same asset names.
- Shapes:
  - in People, 52×65 framed in the person's stance colour (green with you, gold undecided, red against);
  - in a person's file, 96×120;
  - on cards, a square crop from the top.
- Residents and citizens will share a seeded pool of surveillance stills, with the overlay drawn in code. That pool isn't built yet.

## Still to do

- Go over the Grid and Plan sheets (region, segment and instrument details) screen by screen: they follow the tokens, but some cards were laid out for paper.
- Codex timestamps come from the device clock ("20.10 10:48"). They should be given in the game's calendar.
- The People's Congress header shows the flag_1 photo: US-style stripes with a hammer and sickle in a gear. Decide whether it fits the fictional-world rule.
- Turn the night overlay into a "sign-off" screen.
- Bring the event pop-ups into the broadcast as a "special report", or keep them as paper documents.
- Export the full-size portraits.
- Build the surveillance-still pool for citizens.
- Fix fronts with long figures: some (the Street's "HIGH", long rumors) fall back to a shrunk status.
