-- cannibalism-ok: Make your civilization comfortable eating sapient flesh.
-- Patches EAT_SAPIENT_KILL and EAT_SAPIENT_OTHER to ACCEPTABLE so dwarves
-- don't get unhappy thoughts from consuming goblin roast, elf stew, etc.
-- Also clears the dead_dwarf flag from all items so sapient-derived food
-- and materials are actually usable.
--
-- Works well alongside sapient-butcher, which handles the butchering side.
-- This script handles the eating side.
--
-- Usage:
--   cannibalism-ok               -- run once manually
--   cannibalism-ok --quiet       -- suppress output when nothing to change
--   cannibalism-ok --dry         -- show what would change without changing it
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
for _, arg in ipairs(raw_args) do
    if arg == '--quiet' then quiet = true end
    if arg == '--dry'   then dry   = true end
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

-- Clear dead_dwarf from all items so sapient-derived food and materials
-- are hauled, cooked, and used without restriction
local cleared = 0
for _, item in ipairs(df.global.world.items.all) do
    if item.flags.dead_dwarf then
        if not dry then
            item.flags.dead_dwarf = false
        end
        cleared = cleared + 1
    end
end

if cleared > 0 and not quiet then
    print(('cannibalism-ok: %scleared dead_dwarf flag from %d item(s)'):format(
        dry and '[dry] ' or '', cleared))
end

if patched == 0 and cleared == 0 and not quiet then
    print('cannibalism-ok: nothing to do (ethics already ACCEPTABLE, no dead_dwarf flags)')
end
