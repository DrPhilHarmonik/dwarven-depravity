-- cannibalism-ok: Make your civilization comfortable eating sapient flesh.
-- Patches EAT_SAPIENT_KILL and EAT_SAPIENT_OTHER to ACCEPTABLE so dwarves
-- don't get unhappy thoughts from consuming goblin roast, elf stew, etc.
-- Also clears the dead_dwarf flag from sapient remains and products so they are
-- actually usable. Your own dead, of any race, and pets keep the flag.
--
-- Works well alongside sapient-butcher, which handles the butchering side.
-- This script handles the eating side.
--
-- Usage:
--   cannibalism-ok               -- run once manually
--   cannibalism-ok --quiet       -- suppress output when nothing to change
--   cannibalism-ok --dry         -- show what would change without changing it
--   cannibalism-ok --include-own -- clear the flag from your own dead too
--   cannibalism-ok --help        -- show this help
--
-- For automatic operation, add to dfhack-config/init.d/:
--   repeat --time 1 --timeunit days --command [ cannibalism-ok --quiet ]

--@ module = false

local raw_args = {...}
if raw_args[1] == '--help' or raw_args[1] == '-h' then
    print(dfhack.script_help())
    return
end

local quiet = false
local dry   = false
local include_own = false
for _, arg in ipairs(raw_args) do
    if arg == '--quiet' then quiet = true end
    if arg == '--dry'   then dry   = true end
    if arg == '--include-own' then include_own = true end
end

-- Whether a corpse or body part is one of ours: our race, or anyone of any
-- race who belonged to our civ or fort, such as an elf who became a citizen.
local function isOwnBody(item)
    local ours = df.global.plotinfo
    if item.race == ours.race_id then return true end
    local unit = df.unit.find(item.unit_id)
    if unit and unit.civ_id == ours.civ_id then return true end
    local hf = df.historical_figure.find(item.hist_figure_id)
    if not hf then return false end
    if hf.civ_id == ours.civ_id then return true end
    for _, link in ipairs(hf.entity_links) do
        if link.entity_id == ours.civ_id or link.entity_id == ours.group_id then return true end
    end
    return false
end

-- Check if a creature race is sapient (CAN_SPEAK or CAN_LEARN on any caste)
local function isSapientRace(race_id)
    local creature = df.global.world.raws.creatures.all[race_id]
    if not creature then return false end
    for _, caste in ipairs(creature.caste) do
        if caste.flags.CAN_SPEAK or caste.flags.CAN_LEARN then return true end
    end
    return false
end

-- Whether the dead_dwarf mark may come off: the remains of someone else's
-- sapient, or meat, leather, bone and so on made from one. Our own dead and
-- pets keep it; the mark is what stops dwarves using them as material.
local function mayUse(item)
    if df.item_body_component:is_instance(item) then
        return include_own or (isSapientRace(item.race) and not isOwnBody(item))
    end
    local mat = dfhack.matinfo.decode(item)
    local own = df.global.world.raws.creatures.all[df.global.plotinfo.race_id]
    return include_own or not (mat and mat.creature and mat.creature.creature_id == own.creature_id)
end

local ACCEPTABLE = df.ethic_response.ACCEPTABLE

local TARGET_ETHICS = {
    { df.ethic_type.EAT_SAPIENT_OTHER, 'EAT_SAPIENT_OTHER' },
    { df.ethic_type.EAT_SAPIENT_KILL,  'EAT_SAPIENT_KILL'  },
}

-- Find the player civ entity
local function getPlayerEntity()
    local civ_id = df.global.plotinfo.civ_id
    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.id == civ_id then return entity end
    end
    return nil
end

local entity = getPlayerEntity()
if not entity then
    dfhack.printerr('cannibalism-ok: could not find player civ entity')
    return
end

-- Patch eating ethics on the entity raw
local patched = 0
for _, spec in ipairs(TARGET_ETHICS) do
    local etype, ename = spec[1], spec[2]
    if entity.entity_raw.ethic[etype] ~= ACCEPTABLE then
        if not dry then
            entity.entity_raw.ethic[etype] = ACCEPTABLE
        end
        if not quiet then
            print(('cannibalism-ok: %spatched %s -> ACCEPTABLE'):format(
                dry and '[dry] ' or '', ename))
        end
        patched = patched + 1
    end
end

-- Clear dead_dwarf so sapient-derived food and materials are hauled, cooked,
-- and used without restriction
local cleared, kept = 0, 0
for _, item in ipairs(df.global.world.items.all) do
    if item.flags.dead_dwarf then
        if mayUse(item) then
            if not dry then item.flags.dead_dwarf = false end
            cleared = cleared + 1
        else
            kept = kept + 1
        end
    end
end

if cleared > 0 and not quiet then
    print(('cannibalism-ok: %scleared dead_dwarf flag from %d item(s)'):format(
        dry and '[dry] ' or '', cleared))
end

if kept > 0 and not quiet then
    print(('cannibalism-ok: left the flag on %d item(s): your own dead, and pets'):format(kept))
end

if patched == 0 and cleared == 0 and not quiet then
    print('cannibalism-ok: nothing to do (ethics already ACCEPTABLE, no flags to clear)')
end
