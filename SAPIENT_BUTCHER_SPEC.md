# SAPIENT_BUTCHER — Dwarf Fortress Mod Spec

## Goal
Allow dwarves to butcher sapient creature corpses (troglodytes, goblins, etc.) at the butcher's shop. Currently blocked by the `EAT_SAPIENT_OTHER:UNTHINKABLE` ethic hardcoded into dwarven civilization raws.

## Desired Behavior
- Dwarves treat sapient corpses identically to wild animal corpses for butchering purposes
- "Butcher a dead animal" job triggers on sapient corpses in valid stockpiles near a butcher's shop
- Products (meat, fat, leather, bones, skull) are generated normally
- No ethics-related job cancellation

## Approach Options (investigate and pick best)

### Option A — Raw mod (preferred if sufficient)
Modify the dwarven entity raws to change or remove the `EAT_SAPIENT_OTHER:UNTHINKABLE` ethic tag.
- File location: `data/vanilla/vanilla_entities/objects/entity_default.txt`
- Look for `[ENTITY:MOUNTAIN]` (dwarves) and find the ethics block
- Change `[ETHIC:EAT_SAPIENT_OTHER:UNTHINKABLE]` to `[ETHIC:EAT_SAPIENT_OTHER:ACCEPTABLE]` or remove it
- This may also require changing `[ETHIC:KILL_SAPIENT_OTHER]` if relevant
- Test whether this alone causes the butcher job to trigger on sapient corpses

### Option B — DFHack Lua script
If raw modding alone doesn't fix the job trigger (the butchering logic may be hardcoded in the engine):
- Write a DFHack Lua script that periodically scans for sapient corpses near butcher's shops and manually queues a butcher job on them
- Script should run on a tick interval or be triggerable via DFHack console command
- Reference DFHack's `df.job_type.ButcherAnimal` and relevant job creation APIs
- Place in `hack/scripts/` as `sapient-butcher.lua` with a `[DFHack]` tag for autostart if desired

### Option C — Combined
Apply the raw mod AND the Lua script as a fallback job injector in case the engine still blocks it.

## Constraints
- Target game version: v50 Steam/Premium (v53.x)
- DFHack version: whatever ships with current Steam DF
- Should not break existing butchery of normal animals
- Should not cause loyalty cascade or other unintended side effects if possible
- Mod should be self-contained and easy to enable/disable

## Testing
1. Spawn or capture a troglodyte
2. Kill it cleanly (bleed out preferred — avoid mangling)
3. Confirm corpse is unforbidden and in/near a refuse stockpile within ~43 tiles of a butcher's shop
4. Confirm "Automatically butcher carcasses" is on in standing orders
5. Verify "Butcher a dead animal" job queues and completes
6. Verify products (meat, leather, bones, skull) appear in expected stockpiles

## Notes
- Troglodytes are the primary target but the fix should apply to all sapients generically
- "Dwarf leather" is a desired outcome — dwarf corpses should also be butcherable if ethics allow
- The mangled vs intact corpse distinction matters — only intact/minimally damaged corpses seem to register as butcherable at all, regardless of sapience. This may be a separate issue worth investigating.
