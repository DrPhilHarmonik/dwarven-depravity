-- Queue butcher jobs for the corpses of sapient creatures.
--[====[

sapient-butcher
===============

Tags: fort | armok | items | jobs

Dwarves won't butcher goblins, elves, troglodytes and other creatures that can
speak or learn, and DF never queues those jobs. This does, in three steps:

1. It makes eating sapients and making trophies of them ``ACCEPTABLE`` to your
   civ. DF does not save this, so it is gone the next time you load.
2. It clears the "dead dwarf" mark from sapient remains, so dwarves will haul
   and use what comes of them.
3. It queues a butcher job for each sapient corpse at the nearest butcher's
   shop. A forbidden corpse is unforbidden first.

Your own dead are left alone: anyone of your race, and anyone of any race who
belonged to your civ or fort. So are pets.

It queues every corpse it finds; there is no way to pick. Save first. With no
butcher's shop it still does steps 1 and 2. Each run does all of this once.

Usage
-----

    sapient-butcher                 queue a job for every sapient corpse
    sapient-butcher --no-unforbid   leave forbidden corpses alone
    sapient-butcher --include-own   take your own dead and pets' remains too
    sapient-butcher --quiet         print only what was changed or queued
    sapient-butcher --debug         also list every corpse and why it counts

``--debug`` is not a trial run: it queues the jobs as well.

To run it every day, add this to ``dfhack-config/init/onMapLoad.init``::

    repeat --name sapient-butcher --time 1 --timeUnits days --command [ sapient-butcher --quiet ]

It then runs in every fort you load, until you take the line out.

See also ``cannibalism-ok`` and ``flip-ethics``.

]====]

--@ module = false

local raw_args = {...}
if raw_args[1] == '--help' or raw_args[1] == '-h' then
    print(dfhack.script_help())
    return
end

local debug_mode   = false
local auto_unforbid = true
local include_own  = false
local quiet        = false
for _, arg in ipairs(raw_args) do
    if arg == '--debug'       then debug_mode    = true  end
    if arg == '--no-unforbid' then auto_unforbid = false end
    if arg == '--include-own' then include_own   = true  end
    if arg == '--quiet'       then quiet         = true  end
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

-- Find active butcher workshops
local function findButcherWorkshops()
    local shops = {}
    for _, b in ipairs(df.global.world.buildings.other.WORKSHOP_BUTCHER) do
        if b.flags.exists then
            table.insert(shops, b)
        end
    end
    return shops
end

-- Find the closest butcher workshop to a position
local function findNearestButcher(pos, shops)
    local best = nil
    local best_dist = math.huge
    for _, shop in ipairs(shops) do
        local dx = shop.centerx - pos.x
        local dy = shop.centery - pos.y
        local dz = (shop.z - pos.z) * 10
        local dist = math.sqrt(dx*dx + dy*dy + dz*dz)
        if dist < best_dist then
            best_dist = dist
            best = shop
        end
    end
    return best, best_dist
end

-- Queue a ButcherAnimal job on a corpse item at the given workshop
local function queueButcherJob(corpse, workshop)
    -- Clear dead_dwarf on the corpse itself before attaching
    corpse.flags.dead_dwarf = false

    local job = dfhack.job.createLinked()
    job.job_type = df.job_type.ButcherAnimal
    -- A job a script makes needs the workshop's position: without it DF
    -- drops the job silently once a dwarf takes it.
    job.pos = xyz2pos(workshop.centerx, workshop.centery, workshop.z)

    local jitem = df.job_item:new()
    jitem.quantity = 1
    jitem.vector_id = df.job_item_vector_id.CORPSE
    job.job_items.elements:insert('#', jitem)

    if not dfhack.job.attachJobItem(job, corpse, df.job_role_type.Reagent, 0, -1) then
        -- createLinked put the job in the world's job list; deleting it
        -- outright would leave that list pointing at freed memory.
        dfhack.job.removeJob(job)
        return false, "could not attach corpse to job"
    end

    dfhack.job.assignToWorkshop(job, workshop)
    return true
end

-- Patch the player civ's ethics in memory so the engine allows butchering.
-- The raw mod changes ethics for new worlds, but the engine's auto-trigger
-- has a hardcoded sapience check that bypasses ethics entirely. This patch
-- plus manual job creation (below) is always required.
local function patchEthics()
    local civ_id = df.global.plotinfo.civ_id
    for _, entity in ipairs(df.global.world.entities.all) do
        if entity.id == civ_id then
            local acceptable = df.ethic_response.ACCEPTABLE
            local patches = {
                { df.ethic_type.EAT_SAPIENT_OTHER,    'EAT_SAPIENT_OTHER'    },
                { df.ethic_type.EAT_SAPIENT_KILL,     'EAT_SAPIENT_KILL'     },
                { df.ethic_type.MAKE_TROPHY_SAPIENT,  'MAKE_TROPHY_SAPIENT'  },
                { df.ethic_type.MAKE_TROPHY_SAME_RACE,'MAKE_TROPHY_SAME_RACE'},
            }
            for _, p in ipairs(patches) do
                if entity.entity_raw.ethic[p[1]] ~= acceptable then
                    entity.entity_raw.ethic[p[1]] = acceptable
                    print(('sapient-butcher: patched %s -> ACCEPTABLE'):format(p[2]))
                end
            end
            return true
        end
    end
    print('sapient-butcher: WARNING - could not find player civ entity to patch')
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

-- Clear dead_dwarf so dwarves will haul and craft with sapient remains
local function clearDeadDwarfFlag()
    local cleared, kept = 0, 0
    for _, item in ipairs(df.global.world.items.all) do
        if item.flags.dead_dwarf then
            if mayUse(item) then
                item.flags.dead_dwarf = false
                cleared = cleared + 1
            else
                kept = kept + 1
            end
        end
    end
    if cleared > 0 then
        print(('sapient-butcher: cleared dead_dwarf flag from %d item(s)'):format(cleared))
    end
    if kept > 0 and not quiet then
        print(('sapient-butcher: left it on %d item(s): your own dead, and pets'):format(kept))
    end
end

-- Main logic
patchEthics()
clearDeadDwarfFlag()

local shops = findButcherWorkshops()
if #shops == 0 then
    if not quiet then print("sapient-butcher: no active butcher workshops found") end
    return
end

if debug_mode then
    print(('sapient-butcher: found %d butcher workshop(s)'):format(#shops))
end

local total_corpses = 0
local queued = 0

for _, item in ipairs(df.global.world.items.other.CORPSE) do
    total_corpses = total_corpses + 1
    local race_id = item.race
    local creature = df.global.world.raws.creatures.all[race_id]
    local race_name = creature and creature.creature_id or ('race#' .. tostring(race_id))

    if debug_mode then
        local sapient = isSapientRace(race_id)
        local own = isOwnBody(item)
        print(('  corpse: %s  in_job=%s  sapient=%s  own=%s'):format(
            race_name, tostring(item.flags.in_job), tostring(sapient), tostring(own)
        ))
    end

    if item.flags.in_job then goto continue end

    -- Decide first, unforbid after: a corpse that is skipped (your own dead,
    -- or an animal) keeps the forbid you gave it.
    if not include_own and isOwnBody(item) then goto continue end
    if not isSapientRace(race_id) then goto continue end

    if item.flags.forbid then
        if auto_unforbid then
            item.flags.forbid = false
        else
            goto continue
        end
    end

    local pos = xyz2pos(dfhack.items.getPosition(item))
    local shop, dist = findNearestButcher(pos, shops)

    if debug_mode then
        print(('    nearest butcher dist=%.1f'):format(dist))
    end

    if not shop then goto continue end

    local ok, err = queueButcherJob(item, shop)
    if ok then
        if not quiet then
            print(('sapient-butcher: queued butcher job for %s'):format(race_name))
        end
        queued = queued + 1
    else
        print(('sapient-butcher: failed to queue job for %s: %s'):format(race_name, err or "unknown"))
    end

    ::continue::
end

if debug_mode then
    print(('sapient-butcher: %d total corpse(s) scanned'):format(total_corpses))
end

if queued > 0 and quiet then
    print(('sapient-butcher: queued %d job(s)'):format(queued))
elseif queued > 0 then
    print(('sapient-butcher: queued %d job(s)'):format(queued))
elseif not quiet and not debug_mode then
    print('sapient-butcher: no eligible sapient corpses found')
end
