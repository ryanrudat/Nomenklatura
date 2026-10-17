# Action Cut Proposal — Depth Over Breadth

Date: 2026-07-12 · Basis: machine inventory of all player-facing actions (214 inventory rows; 211 unique — `economic_data`/`economic_favors`/`economic_reform` are double-listed under personal and economic).
Design goal: every surviving action touches ≥1 real system or carries lasting state. Flat stat-trade clones are content debt.
Rule respected throughout: no cut removes any system's only entry point (verified per cluster; entry-point notes inline).

---

## 1. Summary Table

| Family | Current | Tier A (dead) | Tier B (merged away) | Final kept | Of which Tier D rework |
|---|---|---|---|---|---|
| Personal | 55 | 26 | 10 | 19 | 3 |
| Security | 28 | 0 | 16 | 12 | 3 |
| Economic | 38 | 3 (dupes) | 20 | 15 | 4 |
| Party | 28 | 0 | 19 | 9 | 3 |
| Military | 22 | 0 | 11 | 11 | 3 |
| Diplomatic | 22 | 1 | 5 | 16 | 3 |
| State Ministry | 21 | 0 | 12 | 9 | 3 |
| **Total** | **214** | **30** | **93** | **91** | **22** |

Net: **214 → 91 (−57%)**. Nothing kept is a pure flat stat trade unless it fills a unique niche or is queued for a Tier D hook.

---

## 2. Tier A — Dead or Unreachable (safe deletes, zero player impact)

### A1. Unreachable track actions (player is permanently position 8 / `.shared` track — generator returns `[]`)
All 21: `security_surveillance`, `security_dossiers`, `security_intimidate`, `diplomatic_contacts`, `diplomatic_intelligence`, `diplomatic_prestige`, `economic_data`, `economic_favors`, `economic_reform`, `party_cadres`, `party_doctrine`, `party_appointments`, `ministry_bureaucracy`, `ministry_efficiency`, `ministry_coalition`, `military_officers`, `military_loyalty`, `military_intelligence`, `regional_base`, `regional_results`, `regional_connections`.
(The economic three also appear as `personal:economic_*` rows in the economic family — same code, delete once.)

### A2. Unsatisfiable / no-handler actions
- `seek_promotion_<track>_<index>` — templated; positionsAbove is always empty at index 8.
- `mentor_protege`, `test_protege` — gated on a SuccessionRelationship that is never constructed anywhere.
- `identify_protege` — reachable but broken: never creates a protege (SuccessionRelationship.init is dead code); it is `cultivate_informants` with false flavor. Delete with the protege line.
- `leadership_challenge` — TRAP: no service handles the id; a sitting General Secretary pays 2AP, −20 standing, −30 network for literally nothing. Delete (the premise is also incoherent — the player already holds supreme leadership).
- `direct_espionage` (diplomatic) — requiredTrack `security` can never be satisfied. *Optional revive:* drop the track gate and it becomes a live espionage lever; otherwise delete. Recommendation: delete now, the intel niche is covered by `authorize_backchannel`/`expand_embassy`.

### A3. Engine-level dead code (from prior passes — delete alongside)
`ForeignCountry.initializeEconomicSystem` · `SuccessionRelationship.init` (never called) · `DynamicEventTemplate.generate` + unused `EventTriggerCondition` paths · `ProjectService.detectProjectFromChoice` · `PendingProject` factory helpers · CharacterAgencyService's 4 superseded private generators · `NPCBehaviorTypes.newAgent` · `GameCharacter.wouldJoinCoalition`.

**Tier A total: 30 action rows (27 unique actions) + 8 dead code items. No gameplay change whatsoever.**

---

## 3. Tier B — Merge Candidates

Format: **survivor ← absorbed**. Survivor keeps the most interesting variant's flavor; merged profile listed.

### Personal
- **`cultivate_informants` ← `secure_allies`, `prepare_defenses`, `deep_intelligence`** — all flat network drips; `deep_intelligence` is strictly worse than its base. Merged: network +4, standing +1; add a real NetworkContactSystem template so it finally spawns contacts (the family name promises informants).
- **`private_audience` ← `demonstrate_loyalty`, `repair_patron_relationship`** — one patron-maintenance action; magnitude scales up when patronFavor < 40 (absorbing repair's conditional niche). Merged: patronFavor +6/+10 (low favor), reputationLoyal +5.
- **`spread_rumors` ← `expose_failures`** — expose is a weaker no-risk clone. Keep spread's discovery risk + reputationCunning. Merged: rivalThreat −8, reputationCunning +5, medium discovery risk.
- **`control_narrative` ← `propaganda_directive`**; **`suppress_samizdat` ← `censor_foreign`** — two media actions instead of four; censor is a smaller-number twin of suppress.
- **`launch_anticorruption` ← `authorize_detention`, `purge_bureau`, economic `purge_ministry`** — four prosecution-adjacent openers with near-clone profiles. Survivor keeps the ProsecutionPipelineService hook (still multiply-entered via security family — rule safe), gains a target-frame choice (rival / bureau / ministry) that varies the stat mix. `purge_ministry` never touched a character anyway.

### Security (worst duplication in the game — the dead evidence store makes 6 actions no-ops)
- **`conduct_surveillance` ← `request_surveillance_warrant`, `file_suspicious_activity`, `search_personnel_records`, `authorize_communications_intercept`, `interview_associates`, `read_security_briefing`** — all feed the write-only suspicion/evidence variables; three are literal no-ops, two are free stat pumps. One surveillance action, 1-turn op, network +3; evidence output becomes meaningful only if the store is wired (see Tier D `plant_evidence`).
- **`launch_formal_investigation` ← `open_case_file`, `initiate_senior_investigation`, `investigate_politburo_member`** — one rank-scaled investigation: duration/stakes scale with target rank, committee approval auto-required above rank 4, can reach rank 8 (preserving investigate_politburo's unique ceiling). Keeps ProsecutionPipelineService + pending-op + committee hooks.
- **`order_shuanggui` ("Order Special Measures Detention") ← `issue_arrest_warrant`, `request_shuanggui`** — issue_arrest_warrant is effect-identical; request is the junior variant. Merged: maxTargetPosition 5, committee approval above rank 4, full shuanggui engine (sole shuanggui entry after merge — kept, rule safe).
- **`recommend_prosecution` ← `prepare_show_trial`** — prepare is strictly worse (same trial, +2 turns, committee tax). Merged: +10 standing, +10 eliteLoyalty, initiates ShowTrialService trial. (`order_show_trial` in personal remains the rival-targeted sibling.)
- **`conduct_interrogation` ← `authorize_enhanced_interrogation`** — bigger-number duplicate; merged action offers an "enhanced" toggle trading intl standing for success chance.
- **`launch_anti_corruption_campaign` ← `order_mass_detention`** — both faction-flavored stat swings that detain/investigate nobody; merged keeps decree/committee hooks with a severity dial.
- **`order_vertical_inspection` ← `approve_mass_surveillance`** — merged: network +15, stability +3, decree-eligible, 2-turn op.
- **Cut outright: `control_security_apparatus`** — bug-grade infinite +10 standing/+20 network pump (0 cooldown, 100%, dead flag). No survivor needed.

### Economic
- **`meet_quota` ("Set Production Quotas") ← `exceed_quota`, `set_regional_quota`, `propose_efficiency`, `prioritize_sector`, `report_production`** — five interchangeable indOutput/standing trades. Merged: one quota action with an ambition toggle (safe = meet_quota numbers; Stakhanovite = exceed_quota risk/reward — keep that flavor).
- **`reallocate_budget` ← `request_resources`, `authorize_imports`, `allocate_labor`** — one resource-shuffle action with a source choice (budget / imports / labor) mapping to the three old stat mixes.
- **`crisis_mobilization` ← `declare_economic_emergency`, `economic_decree`, `emergency_requisition`** — the redundant emergency quartet becomes one decree-capable crisis lever; keep mobilization's committee hook and the emergency flavor text.
- **`agricultural_reform` ← `reform_agricultural_procurement`** — near-identical twins; merged action should actually apply the regional agriculture delta that procurement defined but never fired.
- **`five_year_plan` ← `expand_fyp_targets`** — expand is the gambling variant; merged: ambition tiers inside one action (see Tier D — this one must get real plan state).
- **`command_economy_reform` ← `propose_economic_relaxation`** — same reform gamble at two sizes; merged and routed through the real R1/R2 reform system (Tier D).
- **Cut: `trade_agreement`** — creates no agreement, selects no partner; the diplomatic `negotiate_trade` does this properly (real ActiveTreaty). Absorbed cross-family.
- **Cut all 4 bureau wrappers: `econ_adjust_quota`, `econ_allocate_resources`, `econ_launch_project`, `econ_inspection`** — strictly-worse duplicate surfaces charging network for identical effects (econ_inspection is also a three-way mislabel). Bureau ops layer retains other tasks; rule safe.

### Party
- **`organize_party_meeting` ← `attend_study_session`, `submit_self_criticism`, `distribute_propaganda`, `democratic_evaluation`** — five spammable filler trades become one. Merged: eliteLoyalty +2, standing +4, network +3, 2-turn cooldown.
- **`approve_senior_appointments` ← `evaluate_member_attitudes`, `recommend_party_membership`, `approve_cadre_transfer`, `submit_personnel_recommendation`** — every one of these has dead character-target effects (targetCadre hardcoded nil). One personnel action, and wire the target picker so `initiatesPromotion` finally fires (Tier D).
- **`direct_national_propaganda` ← `manage_local_propaganda`, `direct_propaganda_operations`** — a 3-rung magnitude ladder becomes one action with an investment scale.
- **`coordinate_united_front` ← `direct_provincial_united_front`** — scaled duplicate.
- **`control_central_nomenklatura` ← `manage_provincial_nomenklatura`** — scaled duplicate.
- **`convene_party_plenum` ← `draft_policy_proposal`, `issue_party_directive`** — three flat governance trades; survivor keeps the committee-bypass hook.
- **`launch_nationwide_campaign` ← `launch_study_campaign`** — same campaign pipeline at two scales; merged action picks scope (3-turn study / 5-turn nationwide). Campaign pipeline retains this + `purge_faction`; rule safe.
- **Cut all 4 bureau wrappers: `party_personnel_review`, `party_launch_campaign`, `party_faction_maneuver`, `party_rectification`** — duplicate entry points that charge network for identical effects; `party_faction_maneuver` even advertises effects the action doesn't have.

### Military
- **`publish_political_report` ← `report_political_attitude`, `evaluate_officer_loyalty`** — evaluate forces a target selection then ignores it; all three are the same standing/network trade. (Scrub the real-world PLA Daily flavor while merging.)
- **`theater_political_directive` ← `coordinate_dual_command`, `conduct_study_session`** — three flat loyalty+standing trades at three sizes.
- **`service_arm_inspection` ← `assess_unit_readiness`** — near-duplicates.
- **`recommend_promotion` ← `recommend_general_promotion`, `appoint_commissar`, `appoint_theater_commander`** — the only real promotion (positionIndex bump) absorbs its scaled twin and the two fake "appointments" that move no personnel state. Merged: rank-scaled, committee approval above a rank threshold.
- **`investigate_corruption` ← `flag_suspicious_behavior`** — same punish-an-officer disposition hit; survivor gets the prosecution hook in Tier D. `enforce_discipline` and `block_promotion` stay (distinct rungs of the disposition ladder feeding ConspiracyService).
- **`nationwide_military_purge` ← `anti_corruption_sweep`** — same campaign at two scales; merged with a scope dial. Campaign tracker retains this + `launch_ideological_campaign`; rule safe.
- **`military_political_reform` ← `cmc_personnel_directive`** — both "reshape the military" no-ops; survivor keeps the committee gate (killing CMC's ungated best-in-family stat package is a feature). Scrub the real-world 2016-reform description.

### Diplomatic (healthiest family — light touch)
- **`meet_foreign_official` ← `draft_cable`, `lobby_trade_policy`** — the two pure standing gambles fold into the real relationship-builder.
- **`propose_cultural_exchange` ← `sponsor_treaty`** — sponsor is a misleadingly named bigger-number clone that creates no treaty.
- **`authorize_backchannel` ← `request_intel`** — same intel gain; backchannel's risk/reward failure case is the interesting variant. `expand_embassy` stays (treasury-for-infrastructure niche).
- **`expel_diplomats` ← `recall_ambassador`** — near-twins; expel's counterintel effect (their espionageActivity −20) is the more interesting half.

### State Ministry (biggest proportional cut — position-8 Chairman shouldn't be compiling statistics)
- **Cut outright: `compile_statistics`, `assist_inspection`, `draft_regulations`** — tier-1 clerk filler with zero hooks; no survivor needed.
- **`coordinate_commission_work` ← `coordinate_departments`, `allocate_resources`** — three coordination trades at three sizes.
- **`negotiate_budget` ← `prepare_budget_proposal`** — half-magnitude duplicate.
- **`chair_executive_meeting` ← `implement_policy`, `issue_ministry_directive`, `present_state_council_report`** — four standing farms become one; extend cooldown to 5 (it is currently the dominant standing exploit at 85% base + position bonus).
- **`initiate_audit` ← `conduct_inspection`, `propose_administrative_reform`** — near-duplicates; survivor's `initiatesAudit` flag gets wired in Tier D.
- **`issue_state_council_decree` ← `propose_state_council_policy`** — policy is strictly worse (50% vs 80% base, same shape).

**Tier B total: 93 actions removed via 34 merges + 8 outright cuts.**

---

## 4. Tier C — Keep (unique niche or real system depth)

Depth ≥ 3 keeps:
- `gather_intel_rival` — evidence flag + live NetworkContactSystem template + informant spawn; feeds `denounce_rival`.
- `root_out_informant` — family system + global discovery-risk modifier; best state-conditional action in the game.
- `order_show_trial` — deepest purge action: prosecution + full ShowTrialService arc.
- `launch_anticorruption` (merged survivor) — prosecution opener with target framing.
- `abolish_term_limits` — Laws registry + succession clock + tier gating + elite_resentment; the model Tier-C action.
- `appoint_successor` — vacancy detection + roster mutation + faction ripples + PersonalityDrift; second model action.
- `order_shuanggui`, `launch_formal_investigation`, `recommend_prosecution`, `conduct_interrogation` (merged survivors) — the security spine: detention engine, rank-scaled investigation, trials.
- `execute_without_trial` — only direct kill; permanent roster/conspiracy consequences (fix the stat double-dip while touching it).
- `dismiss_subordinate` — only non-lethal removal; real position vacancy.
- `propose_modernization`, `create_enterprise`, `establish_industrial_zone`, `launch_electrification_campaign` — the four real multi-turn economic projects; distinct lengths/costs justify all four.
- `direct_major_project` — sole entry to the ministry project pipeline (rule-protected).
- `recommend_appointments` — only character-targeted ministry action; fix the portal-path nil-target bug.
- `recommend_promotion` (merged) — durable positionIndex change.
- `enforce_discipline`, `block_promotion`, `purge_officer` — graded officer-punishment ladder feeding ConspiracyService grudge bands.
- `negotiate_trade`, `negotiate_aid`, `propose_defense_pact` — the three real treaty creators; distinct treaty types.
- `issue_ultimatum`, `recognize_government` — controlled-hostility and realignment levers with ripple/consequence chains.

Depth-2 keeps with unique niches:
- `launder_wealth` — only counterplay to wealth-visibility/corruption evidence.
- `family_evening` — only positive family-system action.
- `exploit_scandal` — consumes NPCLifeEventsService flag; reactive play.
- `expose_rival_crisis` — state-conditional burst (rivalThreat ≥ 60) with severe discovery downside.
- `denounce_rival` — evidence-flag payoff; capstone of the intel chain.
- `control_narrative`, `suppress_samizdat`, `spread_rumors`, `private_audience`, `cultivate_informants` (merged survivors) — one action per personal niche.
- `launch_ideological_campaign` — military campaign pipeline + chief-agency + NPC behavior.
- `theater_political_directive`, `service_arm_inspection`, `publish_political_report` (merged survivors) — one per military niche.
- `strengthen_central_planning` — only output-for-elite-loyalty trade in economics.
- `abandon_sector` — only guaranteed treasury raise; a desperation lever.
- `price_adjustment` — treasury-vs-popularity dial (Tier D upgrade optional).
- `meet_quota`, `reallocate_budget`, `crisis_mobilization`, `agricultural_reform` (merged survivors).
- `convene_party_plenum`, `organize_party_meeting`, `direct_national_propaganda`, `coordinate_united_front`, `control_central_nomenklatura`, `launch_nationwide_campaign` (merged survivors).
- `summit_diplomacy` — only reliable worldTension reducer.
- `nuclear_posturing` — indirectly feeds nuclear-crisis events via tension.
- `recommend_protest` — cheapest tension lever with ConsequenceEngine follow-up.
- `expand_embassy`, `authorize_backchannel`, `expel_diplomats`, `meet_foreign_official`, `propose_cultural_exchange` (merged survivors).
- `chair_executive_meeting`, `coordinate_commission_work`, `negotiate_budget`, `issue_state_council_decree` (merged survivors).
- `create_security_agency`, `pack_standing_committee`, `modify_constitution` — kept only as Tier D reworks (below); cut them if their hooks aren't built.

---

## 5. Tier D — Rework Candidates (shallow but load-bearing; ONE hook each)

| Action | The one hook that justifies it |
|---|---|
| `falsify_reports` | Wire the `falsified_reports` flag into `initiate_audit`/security investigations: audits within N turns of falsification trigger a scandal (standing −20, prosecution risk vs YOU). Best risk/reward premise in the economy. |
| `five_year_plan` (merged) | Create real plan-target state (per-sector targets checked at cycle end) instead of a flat bundle — the game's defining economic act should not be stat confetti. |
| `command_economy_reform` (merged) | Route through the shipped R1/R2 reform system instead of running a parallel fake reform. |
| `nationalize_sector` | Mark the sector nationalized: permanent +treasury share / −output modifier on that sector's per-turn processing. |
| `purge_faction` | Actually select a faction: worst-disposition member enters ProsecutionPipelineService, faction members take disposition hits → conspiracy fuel. The headline party action is currently fiction. |
| `discipline_inspection` | Emit evidence against a random corrupt official into the prosecution pipeline — makes the party a real investigative organ. |
| `approve_senior_appointments` (merged) | Wire the target picker so `initiatesPromotion` fires — a real positionIndex economy for party patronage. |
| `plant_evidence` | Implement `corruptionRisk`: failed plants make YOU a prosecution target. Also make planted evidence consumable by `launch_formal_investigation` (finally giving the evidence store one reader). |
| `recruit_informant` | Wire to NetworkContactSystem (templates exist for only 2 actions) — spawn a persistent informant NPC with a compromise risk. |
| `fabricate_conspiracy` | Create a real (fake) Conspiracy record via ConspiracyService; exposure of the fabrication becomes a late-game scandal. |
| `investigate_corruption` (military, merged) | Open a ProsecutionPipelineService lane — the name already promises it. |
| `nationwide_military_purge` (merged) | On resolution, actually remove/detain the lowest-loyalty officers (roster consequences, vacancies for `appoint_successor`). |
| `military_political_reform` (merged) | Tie to R1/R2 reform track or a militaryReadiness doctrine state; scrub real-world references. |
| `pack_standing_committee` | Replace one hostile SC member with a loyalist (real roster mutation + vote-engine effect) — otherwise cut. |
| `modify_constitution` | Wire into the Laws registry like `abolish_term_limits` (pick 2-3 amendable laws); make it one-time per law — otherwise cut. |
| `create_security_agency` | Give `parallel_security_created` one reader: +coup-detection chance in ConspiracyService, −militaryLoyalty drift per turn. |
| `abrogate_treaty` | BUG FIX as the hook: actually remove the treaty from `country.treaties` (currently you pay −35 rel and keep the benefits, repeatably). |
| `declare_sanctions` | Give `sanctions_active` one reader: per-turn trade-income penalty for both sides until lifted; add a "lift sanctions" reciprocal. |
| `authorize_intervention` | Give `military_intervention` one reader: N-turn occupation drain (treasury/militaryLoyalty per turn) with a withdrawal decision event. |
| `initiate_audit` (merged) | Wire `initiatesAudit` → evidence against a target official in the prosecution pipeline; pairs with `falsify_reports` counterplay. |
| `reorganize_ministry` | Route `initiatesReform` into R1/R2; keep its distinctive stability-cost-on-success profile. |
| `launch_national_campaign` | Make it the real 4-turn project it claims to be (`initiatesProject=true`) — currently an instant-resolve bug. |

---

## 6. Impact Estimate

| Stage | Action count | Notes |
|---|---|---|
| Today | 214 rows (211 unique) | ~120 of them are depth-1 flat trades |
| After Tier A | 184 | Zero player-visible change; −~2,000 lines of dead definitions + 8 dead engine items |
| After Tier B | 91 | 34 merges + 8 outright cuts |
| After Tier D | 91 (unchanged count) | 22 kept actions gain real hooks; ~5 more become cuts if their hooks are vetoed (pack_standing_committee, modify_constitution, create_security_agency, price_adjustment, nationalize_sector) |

UI surfaces that get shorter:
- **PersonalActionView**: 31 reachable → 19 (and the generator stops iterating 24 dead templates).
- **SecurityPortalView**: 28 → 12 — the single biggest list-scan improvement; also kills two exploit buttons (`control_security_apparatus`, `read_security_briefing`/`file_suspicious_activity` free pumps).
- **PartyPortalView**: 24 → 9. **StateMinistryPortalView**: 21 → 9. **MilitaryPortalView**: 22 → 11. **EconomicPortal**: 31 → 15. **Embassy/Diplomatic**: 21 → 16.
- **DirectivePhaseView / BureauOperationsView**: 8 wrapper tasks (econ_*, party_*) disappear; remaining bureau tasks point at surviving action ids.
- Target-selection sheets that lie (evaluate_officer_loyalty, theater/service-arm pickers, faction pickers on mass actions) disappear or become real via Tier D.

Sequencing recommendation: land Tier A immediately (pure deletion, zero risk), Tier B as one family-per-commit pass with RegressionTests updated, Tier D as individually-scoped features prioritizing `falsify_reports`+`initiate_audit` (one loop), `purge_faction`, and the `abrogate_treaty` bug fix.
