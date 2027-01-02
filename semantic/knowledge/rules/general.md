# Business rules

Add custom rules or guidelines for LLM-based query generation here.
# Dota patch meta: rules for answering questions

- Rates are stored as fractions (0.677 = 67.7%). Show them as percentages.
- Patches are named like '7.41' (patch_name). The live patch is the one where dim_patches.is_current is true;
  its numbers are provisional, so say so.
- Compare win rates and performance only where is_reliable is true (100+ picks). Say when a hero has too few games.
- Never average rates across patches. Rebuild them from counts: sum(wins) / sum(picks), sum(picks) / sum(matches_in_patch).
- For hero pick, ban, contest and win rates per patch, use rpt_hero_patch_meta. For game length, kills and side
  balance, use rpt_patch_gameplay. Use the fact tables only for questions the reports can't answer.
- Tormentor kills aren't comparable before 7.39 (missing from early parsed data).
- Radiant wins 51-54% in every patch; the data can't say whether that's the map or side selection.