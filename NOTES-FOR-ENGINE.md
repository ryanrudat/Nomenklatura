# Notes for the engine session (from the content pass, lane C)

Things the content pass could not do because the file belongs to the P0/P1
session, or because they are mechanics rather than content. Each line names the
design section and the file.

## Files the content pass did not touch

- `Services/GameEngine.swift:1739` switches on `StrategicResource.steel`. The
  case therefore keeps its name `steel` as the logic key; its raw value is now
  `"components"` and `StrategicResource.components` is an alias. When the engine
  file is free, rename the case to `components` and drop the alias.
- `Config/BalanceConfig.swift:1745` `stakhanoviteSuccessChancePercent` should
  become `pacesetterSuccessChancePercent` (§1.5). The reader is
  `Services/GoalDrivenAgencyService.swift:2030`.
- `Views/Directive/DirectivePhaseView.swift:214` calls
  `RevolutionaryCalendar.formatTurnWithMonth`. That name is kept as an alias of
  `formatTurnWithQuarter`; switch the call when the view is free.
- `BalanceConfig.openingFiveYearPlan = 20` (§1.5) could not be added, so the
  opening plan number lives in `RevolutionaryCalendar.openingFiveYearPlan`.
  Move it if you prefer it in BalanceConfig.

## Mechanics §1.5 names that are engine work, not content

- Focus four-cost hooks: `fabOutputPerEra`, `industrial_robotics` grievance
  shock, `hydroelectric` Marzovia tension, and the corruption/false-positive
  hooks on `surveillance_systems`, `security_installations`,
  `security_equipment`, `digital_infrastructure`.
- `surveillance_systems` now has empty `effects` and a components-1 input, as
  §1.5 specifies; its benefit (§3 rollout discount, §6 exports) is engine work.
- Emergency decree four-cost hooks (skims, exposure rolls, `timedTerms`,
  `korvath_energy_leverage`, `state_reserve_empty`) in
  `Services/EmergencyDecreeService.swift`. The six cases are renamed and keep
  their slots' gates and numbers.
- `TechEra` cases are renamed (`networked` … `autonomous`); progress still
  follows `TechEra.era(forCompletedPlans:pacesetterPlans:)` from
  `Game.completeFiveYearPlan`. `processControlTech`, `control_tech_progress`,
  the adoption document and the era caps are engine work.
- `PlayerStrategy.chooseSectorFocus`, `chooseEmergencyDecree`,
  `computeProgramDecision` (harness hooks) are not added.

## Text the content pass could not reach (owned files)

- `Services/GameEngine.swift:121, :1215, :1250` say "BPS" / "BPS handlers";
  the in-world name is now the State Security Commission ("State Security").
- `Services/BureauOperationsService.swift:79` has "shuanggui" in a display
  string; the display text is "Special Measures".
- `Services/NomenklaturaService+Plenum.swift:484` says "Party Control
  Commission"; the post is the Central Discipline Commission.
- `Services/StateMinistryActionService.swift:65` says "State Council"; the body
  is the Council of Ministers.
- `Services/PolicyService.swift:610` ("nationalist_focus") looks up
  `"soviet_union"`, which no longer exists; it should lower `korvath` (§1.3).
- `Services/EconomyService.swift:2394-2399` keeps a stale comment about the
  deleted `LoanSource` catalog.
- `NomenklaturaTests/SimulationHarness.swift:681` still calls
  `getColdWarCampaign()`; the alias stays until it is switched to
  `currentCampaign()`.
