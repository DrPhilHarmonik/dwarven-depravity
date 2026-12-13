-- flip-ethics: View and edit your civilization's ethics at runtime.
-- Changes apply to the loaded entity raw and persist for the session only
-- (not written to save files). Run each session or add to init.d/.
--
-- Usage:
--   flip-ethics                       -- list your civ's current ethics
--   flip-ethics --set NAME=VALUE      -- set one or more specific ethics (repeatable)
--   flip-ethics --all VALUE           -- set every ethic to a single response level
--   flip-ethics --goblinize           -- copy ethics from the most evil civ in the world
--   flip-ethics --copy <entity-id>    -- copy another civ's ethics to yours
--   flip-ethics --diff <entity-id>    -- show ethics that differ between your civ and another
--   flip-ethics --list-civs           -- list all known civilization entities with IDs
--   flip-ethics --help                -- show this help
--
-- Response values (case-insensitive):
--   NOT_APPLICABLE  ACCEPTABLE  PERSONAL_MATTER  REQUIRED
--   JUSTIFIED_IF_NO_REPERCUSSIONS  JUSTIFIED_IF_GOOD_REASON
--   JUSTIFIED_IF_EXTREME_REASON    JUSTIFIED_IF_SELF_DEFENSE
--   ONLY_IF_SANCTIONED  MISGUIDED  SHUN  APPALLING  UNTHINKABLE
--   PUNISH_REPRIMAND  PUNISH_SERIOUS  PUNISH_EXILE  PUNISH_CAPITAL
--
-- Examples:
--   flip-ethics --set EAT_SAPIENT_KILL=ACCEPTABLE
--   flip-ethics --set TORTURE_AS_POLICY=ACCEPTABLE --set SACRIFICE_SAPIENT=ACCEPTABLE
--   flip-ethics --all ACCEPTABLE
--   flip-ethics --goblinize
--   flip-ethics --list-civs
--   flip-ethics --diff 3

--@ module = false

local raw_args = {...}
if raw_args[1] == '--help' or raw_args[1] == '-h' then
    print(dfhack.script_help())
    return
end

-- pairs() on a DFHack enum yields only its metadata, so walk it by value.
local function enumItems(enum)
    local items = {}
    for val = enum._first_item, enum._last_item do
        local name = enum[val]
        if val >= 0 and name then items[#items + 1] = {name, val} end
    end
    return items
end

local ethics = enumItems(df.ethic_type)

local ethic_by_name = {}
for _, e in ipairs(ethics) do ethic_by_name[e[1]:upper()] = e[2] end

local resp_by_name = {}
local resp_by_val  = {}
for _, r in ipairs(enumItems(df.ethic_response)) do
    resp_by_name[r[1]:upper()] = r[2]
    resp_by_val[r[2]]          = r[1]
end

-- Parse arguments
local mode       = 'list'
local sets       = {}     -- {ethic_val, resp_val, ethic_name, resp_name}
local all_val    = nil
local target_id  = nil

local i = 1
while i <= #raw_args do
    local arg = raw_args[i]
    if arg == '--list' then
        mode = 'list'
    elseif arg == '--list-civs' then
        mode = 'list-civs'
    elseif arg == '--goblinize' then
        mode = 'goblinize'
    elseif arg == '--set' then
        i = i + 1
        local spec = raw_args[i] or ''
        local ename, rname = spec:match('^([^=]+)=(.+)$')
        if not ename then
            dfhack.printerr('flip-ethics: --set requires NAME=VALUE, got: ' .. spec)
            return
        end
        local eval = ethic_by_name[ename:upper()]
        if not eval then
            dfhack.printerr('flip-ethics: unknown ethic type: ' .. ename)
            return
        end
        local rval = resp_by_name[rname:upper()]
        if not rval then
            dfhack.printerr('flip-ethics: unknown response value: ' .. rname)
            return
        end
        table.insert(sets, {eval, rval, ename:upper(), rname:upper()})
        mode = 'set'
    elseif arg == '--all' then
        i = i + 1
        local rname = raw_args[i] or ''
        all_val = resp_by_name[rname:upper()]
        if not all_val then
            dfhack.printerr('flip-ethics: unknown response value: ' .. rname)
            return
        end
        mode = 'all'
    elseif arg == '--copy' then
        i = i + 1
        target_id = tonumber(raw_args[i])
        if not target_id then
            dfhack.printerr('flip-ethics: --copy requires a numeric entity ID (see --list-civs)')
            return
        end
        mode = 'copy'
    elseif arg == '--diff' then
        i = i + 1
        target_id = tonumber(raw_args[i])
        if not target_id then
            dfhack.printerr('flip-ethics: --diff requires a numeric entity ID (see --list-civs)')
            return
        end
        mode = 'diff'
    else
        dfhack.printerr('flip-ethics: unknown argument: ' .. arg .. ' (see --help)')
        return
    end
    i = i + 1
end

-- Helpers

local function getPlayerEntity()
    local civ_id = df.global.plotinfo.civ_id
    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.id == civ_id then return entity end
    end
    return nil
end

local function getEntityById(id)
    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.id == id then return entity end
    end
    return nil
end

local function entityName(entity)
    if entity.name then
        -- dfhack.TranslateName moved to dfhack.translation.translateName.
        local translate = (dfhack.translation and dfhack.translation.translateName)
            or dfhack.TranslateName
        local n = translate(entity.name, true)
        if n and n ~= '' then return n end
    end
    return ('entity#%d'):format(entity.id)
end

-- Print all ethics for an entity raw, sorted by name
local function printEthics(eraw, label)
    local rows = {}
    for _, e in ipairs(ethics) do
        local rval = eraw.ethic[e[2]]
        table.insert(rows, {e[1], resp_by_val[rval] or tostring(rval)})
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    print(('-- %s --'):format(label))
    for _, row in ipairs(rows) do
        print(('  %-40s %s'):format(row[1], row[2]))
    end
end

-- Print ethics that differ between two entity raws
local function printDiff(eraw_a, label_a, eraw_b, label_b)
    local rows = {}
    for _, e in ipairs(ethics) do
        local ra = eraw_a.ethic[e[2]]
        local rb = eraw_b.ethic[e[2]]
        if ra ~= rb then
            table.insert(rows, {e[1], resp_by_val[ra] or tostring(ra), resp_by_val[rb] or tostring(rb)})
        end
    end
    if #rows == 0 then
        print('No ethics differences found.')
        return
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    print(('-- Ethics diff: %s vs %s --'):format(label_a, label_b))
    print(('  %-40s %-30s %s'):format('ETHIC', label_a, label_b))
    print(('  %-40s %-30s %s'):format(string.rep('-', 38), string.rep('-', 28), string.rep('-', 20)))
    for _, row in ipairs(rows) do
        print(('  %-40s %-30s %s'):format(row[1], row[2], row[3]))
    end
end

-- Mode: list-civs
if mode == 'list-civs' then
    print('-- Known civilization entities --')
    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.entity_raw then
            print(('  [%4d]  %s'):format(entity.id, entityName(entity)))
        end
    end
    return
end

local player = getPlayerEntity()
if not player then
    dfhack.printerr('flip-ethics: could not find player civ entity')
    return
end

-- Mode: list
if mode == 'list' then
    printEthics(player.entity_raw, entityName(player) .. ' (your civ)')
    return
end

-- Mode: diff
if mode == 'diff' then
    local target = getEntityById(target_id)
    if not target or not target.entity_raw then
        dfhack.printerr(('flip-ethics: no entity with id %d (see --list-civs)'):format(target_id))
        return
    end
    printDiff(player.entity_raw, 'yours', target.entity_raw, entityName(target))
    return
end

-- Mode: set
if mode == 'set' then
    for _, s in ipairs(sets) do
        local etype, rval, ename, rname = s[1], s[2], s[3], s[4]
        local old = resp_by_val[player.entity_raw.ethic[etype]] or '?'
        player.entity_raw.ethic[etype] = rval
        print(('flip-ethics: %s  %s -> %s'):format(ename, old, rname))
    end
    return
end

-- Mode: all
if mode == 'all' then
    local rname = resp_by_val[all_val] or tostring(all_val)
    local count = 0
    for _, e in ipairs(ethics) do
        player.entity_raw.ethic[e[2]] = all_val
        count = count + 1
    end
    print(('flip-ethics: set %d ethics to %s'):format(count, rname))
    return
end

-- Mode: goblinize
-- Finds the most "ethically permissive" non-player civilization and copies
-- their ethics onto yours. In most worlds this will be goblins or dark elves.
if mode == 'goblinize' then
    local best       = nil
    local best_score = -1
    local player_id  = df.global.plotinfo.civ_id
    local ACCEPTABLE = df.ethic_response.ACCEPTABLE
    local REQUIRED   = df.ethic_response.REQUIRED

    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.id ~= player_id and entity.entity_raw then
            -- Score: count ethics that are ACCEPTABLE or REQUIRED. The other
            -- values are not a scale (UNTHINKABLE is above ACCEPTABLE).
            local score = 0
            for _, e in ipairs(ethics) do
                local r = entity.entity_raw.ethic[e[2]]
                if r == ACCEPTABLE or (REQUIRED and r == REQUIRED) then
                    score = score + 1
                end
            end
            if score > best_score then
                best_score = score
                best = entity
            end
        end
    end

    if not best then
        dfhack.printerr('flip-ethics: could not find a suitable evil civ to copy from')
        return
    end

    -- Copy ethics
    local count = 0
    for _, e in ipairs(ethics) do
        player.entity_raw.ethic[e[2]] = best.entity_raw.ethic[e[2]]
        count = count + 1
    end
    print(('flip-ethics: copied %d ethics from %s (score %d) to your civ'):format(
        count, entityName(best), best_score))
    return
end

-- Mode: copy
if mode == 'copy' then
    local target = getEntityById(target_id)
    if not target or not target.entity_raw then
        dfhack.printerr(('flip-ethics: no entity with id %d (see --list-civs)'):format(target_id))
        return
    end
    local count = 0
    for _, e in ipairs(ethics) do
        player.entity_raw.ethic[e[2]] = target.entity_raw.ethic[e[2]]
        count = count + 1
    end
    print(('flip-ethics: copied %d ethics from %s to your civ'):format(
        count, entityName(target)))
    return
end
