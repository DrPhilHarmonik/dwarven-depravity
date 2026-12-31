"""The dwarven-depravity scripts, run under a plain Lua interpreter.

DF is stubbed out: a world with three civs (yours, a goblin one and an elf
one), their ethics, and a few corpses and butcher's workshops. Each test runs
the real script and checks what it printed and what it changed.
"""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
LUA = shutil.which("lua") or shutil.which("luajit")
pytestmark = pytest.mark.skipif(LUA is None, reason="lua not installed")

PRELUDE = r"""
local script_path = ...

-- Like a DFHack enum: names and values resolve by indexing, but pairs() only
-- sees the metadata fields, never the items.
local function enum(names)
    local items = {}
    for i, n in ipairs(names) do items[n] = i - 1; items[i - 1] = n end
    return setmetatable({_kind = 'enum-type', _first_item = 0, _last_item = #names - 1},
        {__index = items})
end

df = {
    ethic_type = enum{'KILL_ENTITY_MEMBER', 'EAT_SAPIENT_OTHER', 'EAT_SAPIENT_KILL',
                      'MAKE_TROPHY_SAPIENT', 'MAKE_TROPHY_SAME_RACE', 'TORTURE_AS_POLICY'},
    ethic_response = enum{'NOT_APPLICABLE', 'ACCEPTABLE', 'PERSONAL_MATTER',
                          'JUSTIFIED_IF_NO_REPERCUSSIONS', 'UNTHINKABLE'},
    historical_entity_type = enum{'Civilization', 'Religion'},
    creature_raw = {find = function(id) return ({[10] = {name = {'dwarves'}}, [11] = {name = {'goblins'}}})[id] end},
    job_type = enum{'ButcherAnimal'},
    job_role_type = enum{'Reagent'},
    job_item_vector_id = enum{'ANY', 'CORPSE'},
    global = {
        plotinfo = {civ_id = 1, race_id = 0, group_id = 50},
        world = {
            entities = {all = {}},
            items = {all = {}, other = {CORPSE = {}}},
            buildings = {other = {WORKSHOP_BUTCHER = {}}},
            raws = {creatures = {all = {}}},
        },
    },
}

-- Response values here run 0..4 with ACCEPTABLE = 1, so the goblinize score
-- (count of ethics at ACCEPTABLE or above) favours the more permissive civ
-- only if that test sets values accordingly.
local R = df.ethic_response
function civ(id, name, ethics)
    local raw = {ethic = {}}
    for v = 0, df.ethic_type._last_item do raw.ethic[v] = R.UNTHINKABLE end
    for k, v in pairs(ethics or {}) do raw.ethic[df.ethic_type[k]] = R[v] end
    local e = {id = id, name = name, entity_raw = raw}
    table.insert(df.global.world.entities.all, e)
    return e
end
function ethic(e, name) return df.ethic_response[e.entity_raw.ethic[df.ethic_type[name]]] end

mine = civ(1, 'The Nations of Flight')
goblins = civ(2, 'The Dark Pits', {EAT_SAPIENT_OTHER = 'ACCEPTABLE', TORTURE_AS_POLICY = 'ACCEPTABLE'})
elves = civ(3, 'The Leafy Grove', {KILL_ENTITY_MEMBER = 'PERSONAL_MATTER'})

-- Creature 0 is a dwarf (your race), 1 a goblin, 2 a cow.
local function creature(id, sapient)
    df.global.world.raws.creatures.all[id] = {creature_id = id,
        caste = {{flags = {CAN_SPEAK = sapient, CAN_LEARN = sapient}}}}
end
creature(0, true); creature(1, true); creature(2, false)
df.global.world.raws.creatures.all[0].creature_id = 'DWARF'
df.global.world.raws.creatures.all[1].creature_id = 'GOBLIN'
df.global.world.raws.creatures.all[2].creature_id = 'COW'

-- 7 is of your civ, 8 belonged to your fort, 9 to neither.
local figures = {[7] = {civ_id = 1, entity_links = {}}, [8] = {civ_id = 2, entity_links = {{entity_id = 50}}},
    [9] = {civ_id = 2, entity_links = {{entity_id = 2}}}}
df.historical_figure = {find = function(id) return figures[id] end}
-- Unit 70 lives in your fort; its figure says nothing about it.
df.unit = {find = function(id) return id == 70 and {civ_id = 1} or nil end}
df.item_body_component = {is_instance = function(_, it) return it.race ~= nil end}

function corpse(race, opts)
    opts = opts or {}
    local c = {race = race, hist_figure_id = opts.hf or -1, unit_id = opts.unit or -1,
        pos = opts.pos or {x = 0, y = 0, z = 0},
        flags = {forbid = opts.forbid, in_job = opts.in_job, dead_dwarf = opts.dead_dwarf}}
    table.insert(df.global.world.items.other.CORPSE, c)
    table.insert(df.global.world.items.all, c)
    return c
end
function item(flags, made_of)
    local it = {flags = flags or {}, made_of = made_of}
    table.insert(df.global.world.items.all, it)
    return it
end
function butcher(x, y, z)
    local b = {centerx = x, centery = y, z = z, flags = {exists = true}, jobs = {}}
    table.insert(df.global.world.buildings.other.WORKSHOP_BUTCHER, b)
    return b
end

jobs = {}
local Vec = {}
Vec.__index = Vec
function Vec:insert(_, v) table.insert(self, v) end
df.job_item = {new = function() return {} end}
attach_fails = false
removed = 0
dfhack = {
    script_help = function() return 'HELP' end,
    df2console = function(s) return s end,
    printerr = function(s) print('ERR ' .. s) end,
    translation = {translateName = function(name) return name end},
    matinfo = {decode = function(it) return {creature = df.global.world.raws.creatures.all[it.made_of]} end},
    items = {getPosition = function(it) return it.pos.x, it.pos.y, it.pos.z end},
    job = {
        createLinked = function()
            local j = {job_items = {elements = setmetatable({}, Vec)}, items = {}}
            table.insert(jobs, j)
            return j
        end,
        attachJobItem = function(job, it)
            if attach_fails then return false end
            table.insert(job.items, it); it.flags.in_job = true
            return true
        end,
        assignToWorkshop = function(job, shop) job.shop = shop; table.insert(shop.jobs, job) end,
        removeJob = function(job) removed = removed + 1 end,
    },
}
function xyz2pos(x, y, z) return {x = x, y = y, z = z} end

function run(...)
    local chunk = assert(loadfile(script_path))
    local ok, err = pcall(chunk, ...)
    if not ok then print('error: ' .. tostring(err)) end
end
"""


def lua(tmp_path: Path, script: str, body: str) -> list[str]:
    harness = tmp_path / "harness.lua"
    harness.write_text(PRELUDE + body, encoding="utf-8")
    result = subprocess.run(
        [LUA, str(harness), str(ROOT / script)], capture_output=True, text=True
    )
    assert result.returncode == 0, result.stderr
    assert not any(line.startswith("error:") for line in result.stdout.splitlines()), result.stdout
    return result.stdout.splitlines()


# -- cannibalism-ok ---------------------------------------------------------


def test_cannibalism_ok_patches_eating_and_clears_dead_dwarf(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "cannibalism-ok.lua",
        "local a = item{dead_dwarf = true}; item{}\n"
        "run()\n"
        "print(ethic(mine, 'EAT_SAPIENT_OTHER'), ethic(mine, 'EAT_SAPIENT_KILL'),"
        " ethic(mine, 'TORTURE_AS_POLICY'), tostring(a.flags.dead_dwarf))\n",
    )

    assert "cannibalism-ok: cleared dead_dwarf flag from 1 item(s)" in out
    assert out[-1] == "ACCEPTABLE\tACCEPTABLE\tUNTHINKABLE\tfalse"


def test_cannibalism_ok_dry_changes_nothing(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "cannibalism-ok.lua",
        "local a = item{dead_dwarf = true}\nrun('--dry')\n"
        "print(ethic(mine, 'EAT_SAPIENT_OTHER'), tostring(a.flags.dead_dwarf))\n",
    )

    assert "cannibalism-ok: [dry] patched EAT_SAPIENT_OTHER -> ACCEPTABLE" in out
    assert out[-1] == "UNTHINKABLE\ttrue"


def test_cannibalism_ok_quiet_says_nothing_when_nothing_changes(tmp_path: Path) -> None:
    out = lua(tmp_path, "cannibalism-ok.lua", "run()\nprint('--')\nrun('--quiet')\n")

    assert out[-1] == "--"
    assert "nothing to do" not in "\n".join(out)


# -- flip-ethics ------------------------------------------------------------


def test_flip_ethics_lists_your_civs_ethics_by_name(tmp_path: Path) -> None:
    out = lua(tmp_path, "flip-ethics.lua", "run()\n")

    assert out[0] == "-- The Nations of Flight (your civ) --"
    assert [line.split()[0] for line in out[1:]] == sorted(line.split()[0] for line in out[1:])
    assert len(out) == 7


def test_flip_ethics_lists_civs(tmp_path: Path) -> None:
    out = lua(tmp_path, "flip-ethics.lua", "run('--list-civs')\n")

    assert out[1:] == ["  [   1]  The Nations of Flight", "  [   2]  The Dark Pits", "  [   3]  The Leafy Grove"]


def test_flip_ethics_set_is_case_blind_and_repeatable(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        "run('--set', 'eat_sapient_kill=acceptable', '--set', 'TORTURE_AS_POLICY=PERSONAL_MATTER')\n"
        "print(ethic(mine, 'EAT_SAPIENT_KILL'), ethic(mine, 'TORTURE_AS_POLICY'))\n",
    )

    assert "flip-ethics: EAT_SAPIENT_KILL  UNTHINKABLE -> ACCEPTABLE" in out
    assert out[-1] == "ACCEPTABLE\tPERSONAL_MATTER"


@pytest.mark.parametrize(
    "args, message",
    [
        ("'--set', 'NOPE=ACCEPTABLE'", "ERR flip-ethics: unknown ethic type: NOPE"),
        ("'--set', 'EAT_SAPIENT_KILL=MAYBE'", "ERR flip-ethics: unknown response value: MAYBE"),
        ("'--set', 'EAT_SAPIENT_KILL'", "ERR flip-ethics: --set requires NAME=VALUE, got: EAT_SAPIENT_KILL"),
        ("'--all', 'MAYBE'", "ERR flip-ethics: unknown response value: MAYBE"),
        ("'--copy', 'goblins'", "ERR flip-ethics: --copy requires a numeric entity ID (see --list-civs)"),
        ("'--diff', '99'", "ERR flip-ethics: no entity with id 99 (see --list-civs)"),
    ],
)
def test_flip_ethics_rejects_bad_input_without_changing_anything(tmp_path: Path, args: str, message: str) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        f"run({args})\nprint(ethic(mine, 'EAT_SAPIENT_KILL'))\n",
    )

    assert message in out
    assert out[-1] == "UNTHINKABLE"


def test_flip_ethics_all_sets_every_ethic(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        "run('--all', 'ACCEPTABLE')\n"
        "for _, n in ipairs{'KILL_ENTITY_MEMBER', 'TORTURE_AS_POLICY'} do print(ethic(mine, n)) end\n",
    )

    assert "flip-ethics: set 6 ethics to ACCEPTABLE" in out
    assert out[-2:] == ["ACCEPTABLE", "ACCEPTABLE"]


def test_flip_ethics_diff_shows_only_differences(tmp_path: Path) -> None:
    out = lua(tmp_path, "flip-ethics.lua", "run('--diff', '2')\n")

    rows = [line.split()[0] for line in out[3:]]
    assert rows == ["EAT_SAPIENT_OTHER", "TORTURE_AS_POLICY"]


def test_flip_ethics_copy_takes_another_civs_ethics(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        "run('--copy', '3')\nprint(ethic(mine, 'KILL_ENTITY_MEMBER'))\n",
    )

    assert "flip-ethics: copied 6 ethics from The Leafy Grove to your civ" in out
    assert out[-1] == "PERSONAL_MATTER"


def test_flip_ethics_goblinize_copies_the_most_permissive_civ(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        "run('--goblinize')\nprint(ethic(mine, 'TORTURE_AS_POLICY'), ethic(mine, 'KILL_ENTITY_MEMBER'))\n",
    )

    assert "flip-ethics: copied 6 ethics from The Dark Pits (score 2) to your civ" in out
    assert out[-1] == "ACCEPTABLE\tUNTHINKABLE"


def test_flip_ethics_rejects_an_unknown_argument(tmp_path: Path) -> None:
    out = lua(tmp_path, "flip-ethics.lua", "run('set', 'EAT_SAPIENT_KILL=ACCEPTABLE')\n")

    assert out == ["ERR flip-ethics: unknown argument: set (see --help)"]


# What gui/flip-ethics uses. creature_raw.name counts from 0 in DF, so [1] is the plural.

KINDS = """
mine.type, goblins.type, elves.type = 0, 0, 0
mine.race, goblins.race, elves.race = 10, 11, 12
mine.entity_raw.code, goblins.entity_raw.code, elves.entity_raw.code = 'MOUNTAIN', 'EVIL', 'FOREST'
local second = civ(4, 'The Second Hall'); second.type, second.race, second.entity_raw = 0, 10, mine.entity_raw
local faith = civ(5, 'The Faith'); faith.type, faith.entity_raw.code = 1, 'CULT'
dfhack_flags = {module = true}
run()
"""


def test_flip_ethics_as_a_module_prints_and_changes_nothing(tmp_path: Path) -> None:
    out = lua(tmp_path, "flip-ethics.lua", KINDS + "print(ethic(mine, 'EAT_SAPIENT_KILL'))\n")

    assert out == ["UNTHINKABLE"]


def test_flip_ethics_groups_civs_that_share_ethics(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        KINDS + "for _, k in ipairs(civ_kinds()) do print(k.code, k.name, k.civs, k.score) end\n",
    )

    # Most permissive first; religions and the like are left out.
    assert out == ["EVIL\tgoblins\t1\t2", "FOREST\tForest\t1\t0", "MOUNTAIN\tdwarves\t2\t0"]


def test_flip_ethics_takes_anothers_ethics_and_puts_yours_back(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "flip-ethics.lua",
        KINDS + "local raw = mine.entity_raw; local before = snapshot(raw)\n"
        "restore(raw, goblins.entity_raw.ethic)\nprint(differences(raw, before), ethic(mine, 'TORTURE_AS_POLICY'))\n"
        "restore(raw, before)\nprint(differences(raw, before), ethic(mine, 'TORTURE_AS_POLICY'))\n",
    )

    assert out == ["2\tACCEPTABLE", "0\tUNTHINKABLE"]


def test_flip_ethics_names_read_as_words(tmp_path: Path) -> None:
    assert lua(tmp_path, "flip-ethics.lua", KINDS + "print(plain('EAT_SAPIENT_KILL'))\n") == ["Eat sapient kill"]


# -- sapient-butcher --------------------------------------------------------


def test_sapient_butcher_needs_a_workshop(tmp_path: Path) -> None:
    out = lua(tmp_path, "sapient-butcher.lua", "corpse(1)\nrun()\nprint(#jobs)\n")

    assert "sapient-butcher: no active butcher workshops found" in out
    assert out[-1] == "0"


def test_sapient_butcher_queues_goblins_at_the_nearest_shop(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "local far = butcher(50, 50, 0); local near = butcher(5, 5, 0)\n"
        "corpse(1, {pos = {x = 4, y = 4, z = 0}})\n"
        "run('--quiet')\n"
        "local j = jobs[1]\n"
        "print(#jobs, j.shop == near, j.pos.x, j.pos.y, j.pos.z, j.job_type == df.job_type.ButcherAnimal)\n",
    )

    assert "sapient-butcher: queued 1 job(s)" in out
    assert out[-1] == "1\ttrue\t5\t5\t0\ttrue"


def test_sapient_butcher_leaves_animals_your_dead_and_claimed_corpses(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "butcher(0, 0, 0)\n"
        "local cow = corpse(2, {forbid = true})\n"
        "local dwarf = corpse(0, {forbid = true})\n"
        "local citizen = corpse(1, {hf = 7, forbid = true})\n"
        "corpse(1, {in_job = true})\n"
        "run()\n"
        "print(#jobs, tostring(cow.flags.forbid), tostring(dwarf.flags.forbid), tostring(citizen.flags.forbid))\n",
    )

    assert "sapient-butcher: no eligible sapient corpses found" in out
    # Skipped corpses keep their forbid.
    assert out[-1] == "0\ttrue\ttrue\ttrue"


def test_sapient_butcher_include_own_takes_your_dead(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "butcher(0, 0, 0)\ncorpse(0)\nrun('--include-own', '--quiet')\nprint(#jobs)\n",
    )

    assert out[-1] == "1"


def test_sapient_butcher_unforbids_only_what_it_queues(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "butcher(0, 0, 0)\nlocal g = corpse(1, {forbid = true})\n"
        "run('--quiet')\nprint(#jobs, tostring(g.flags.forbid))\n",
    )

    assert out[-1] == "1\tfalse"


def test_sapient_butcher_no_unforbid_skips_forbidden(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "butcher(0, 0, 0)\nlocal g = corpse(1, {forbid = true})\n"
        "run('--no-unforbid', '--quiet')\nprint(#jobs, tostring(g.flags.forbid))\n",
    )

    assert out[-1] == "0\ttrue"


def test_sapient_butcher_removes_a_job_it_could_not_fill(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "butcher(0, 0, 0)\ncorpse(1)\nattach_fails = true\nrun()\nprint(removed)\n",
    )

    assert "sapient-butcher: failed to queue job for GOBLIN: could not attach corpse to job" in out
    assert out[-1] == "1"


def test_sapient_butcher_patches_butchering_ethics(tmp_path: Path) -> None:
    out = lua(
        tmp_path,
        "sapient-butcher.lua",
        "run()\nprint(ethic(mine, 'MAKE_TROPHY_SAPIENT'), ethic(mine, 'TORTURE_AS_POLICY'))\n",
    )

    assert out[-1] == "ACCEPTABLE\tUNTHINKABLE"


# -- your own dead ----------------------------------------------------------

DEAD = """
butcher(0, 0, 0)
local function dead(opts) opts.dead_dwarf = true; return opts end
bodies = {
    dwarf = corpse(0, dead{}), civ = corpse(1, dead{hf = 7}), fort = corpse(1, dead{hf = 8}),
    resident = corpse(1, dead{unit = 70}), pet = corpse(2, dead{}),
    dwarf_bone = item({dead_dwarf = true}, 0),
    goblin = corpse(1, dead{hf = 9}), goblin_meat = item({dead_dwarf = true}, 1),
}
function marked()
    local names = {}
    for name, it in pairs(bodies) do if it.flags.dead_dwarf then table.insert(names, name) end end
    table.sort(names)
    print(#names == 0 and 'none' or table.concat(names, ' '))
end
"""


@pytest.mark.parametrize("script", ["sapient-butcher.lua", "cannibalism-ok.lua"])
def test_your_own_dead_and_pets_keep_the_mark(tmp_path: Path, script: str) -> None:
    out = lua(tmp_path, script, DEAD + "run()\nmarked()\n")

    assert out[-1] == "civ dwarf dwarf_bone fort pet resident"
    assert any("6 item(s): your own dead, and pets" in line for line in out)


@pytest.mark.parametrize("script", ["sapient-butcher.lua", "cannibalism-ok.lua"])
def test_include_own_clears_the_mark_from_everything(tmp_path: Path, script: str) -> None:
    out = lua(tmp_path, script, DEAD + "run('--include-own')\nmarked()\n")

    assert out[-1] == "none"


def test_sapient_butcher_never_queues_anyone_who_belonged_to_the_fort(tmp_path: Path) -> None:
    out = lua(tmp_path, "sapient-butcher.lua", DEAD + "run('--quiet')\nprint(#jobs, jobs[1].items[1] == bodies.goblin)\n")

    assert out[-1] == "1\ttrue"
