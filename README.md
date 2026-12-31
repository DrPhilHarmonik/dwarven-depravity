# dwarven-depravity

A collection of DFHack Lua scripts for bending (or outright breaking) your dwarven civilization's ethical constraints.

All scripts patch the loaded entity raw at runtime. Changes persist for the current DF session only -- run them once per session or add them to `dfhack-config/init/onMapLoad.init` for automatic operation. `help <script>` in DFHack shows each one's help page.

---

## Scripts

### sapient-butcher

Queue butcher jobs for sapient creature corpses (goblins, elves, troglodytes, etc.).

Patches `EAT_SAPIENT_OTHER`, `EAT_SAPIENT_KILL`, `MAKE_TROPHY_SAPIENT`, and `MAKE_TROPHY_SAME_RACE` to `ACCEPTABLE`. Clears the `dead_dwarf` flag from other sapients' remains so products are usable. Your own dead (your race, and anyone of any race who belonged to your civ or fort) and pets keep it unless you pass `--include-own`. Manually queues `ButcherAnimal` jobs for sapient corpses that the vanilla auto-trigger ignores.

```
sapient-butcher                  queue butcher jobs for eligible sapient corpses
sapient-butcher --include-own    include your own dead, of any race
sapient-butcher --no-unforbid    skip forbidden corpses instead of clearing them
sapient-butcher --quiet          suppress output when nothing to do
sapient-butcher --debug          show all corpses and their status
```

A raw mod for new worlds is included at `mods/sapient_butcher/`.

---

### cannibalism-ok

Make your civilization comfortable eating sapient flesh.

Patches `EAT_SAPIENT_OTHER` and `EAT_SAPIENT_KILL` to `ACCEPTABLE` so dwarves don't get unhappy thoughts from consuming goblin roast, elf stew, etc. Also clears `dead_dwarf` from other sapients' remains so food and materials made from them are hauled and used. Your own dead and pets keep it.

Pairs naturally with `sapient-butcher`: butcher handles getting the corpses processed, cannibalism-ok handles the eating side.

```
cannibalism-ok                   patch ethics and clear dead_dwarf flags
cannibalism-ok --quiet           suppress output when nothing to change
cannibalism-ok --include-own     clear the flag from your own dead too
cannibalism-ok --dry             show what would change without changing it
```

---

### flip-ethics

View and edit your civilization's ethics at runtime, in a window or from the console.

```
gui/flip-ethics                  open the window
flip-ethics                      list your civ's current ethics
flip-ethics --set NAME=VALUE     set a specific ethic (repeatable)
flip-ethics --all VALUE          set every ethic to one response level
flip-ethics --goblinize          copy ethics from the most evil civ in the world
flip-ethics --copy <entity-id>   copy another civ's ethics to yours
flip-ethics --diff <entity-id>   show what differs between your civ and another
flip-ethics --list-civs          list all known civilization entities with IDs
```

In the window, `Left` and `Right` change an ethic and `Enter` picks from a list. `Ctrl+T` takes every ethic of another kind of civ, `Ctrl+E` sets them all to one answer, `Ctrl+D` shows another kind's answers beside yours, and `Ctrl+Z` puts back what you had when you opened it.

Civs of one kind share their ethics, so a change reaches every dwarven civ in the world, not only yours.

Valid response values (case-insensitive):
`NOT_APPLICABLE` `ACCEPTABLE` `PERSONAL_MATTER` `REQUIRED` `JUSTIFIED_IF_NO_REPERCUSSIONS` `JUSTIFIED_IF_GOOD_REASON` `JUSTIFIED_IF_EXTREME_REASON` `JUSTIFIED_IF_SELF_DEFENSE` `ONLY_IF_SANCTIONED` `MISGUIDED` `SHUN` `APPALLING` `UNTHINKABLE` `PUNISH_REPRIMAND` `PUNISH_SERIOUS` `PUNISH_EXILE` `PUNISH_CAPITAL`

Examples:

```
flip-ethics --set EAT_SAPIENT_KILL=ACCEPTABLE
flip-ethics --set TORTURE_FOR_FUN=ACCEPTABLE --set SLAVERY=SHUN
flip-ethics --all ACCEPTABLE
flip-ethics --goblinize
flip-ethics --list-civs
flip-ethics --diff 3
```

`--goblinize` finds the most ethically permissive non-player civilization and copies its ethics wholesale. `--all UNTHINKABLE` turns your dwarves into extreme pacifist vegans. Experiment responsibly.

---

## Installation

Copy the `.lua` files to DFHack's folder for your own scripts, which DFHack updates leave alone:

```
<DF install>/dfhack-config/scripts/
```

`gui/flip-ethics.lua` goes in the `gui` folder there, and needs `flip-ethics.lua` beside that folder.

Don't put them in `hack/scripts/`: that folder belongs to DFHack, and an update can remove them.

For automatic daily operation, add to `dfhack-config/init/onMapLoad.init`:

```
repeat --name sapient-butcher --time 1 --timeUnits days --command [ sapient-butcher --quiet ]
repeat --name cannibalism-ok --time 1 --timeUnits days --command [ cannibalism-ok --quiet ]
```

`flip-ethics` is typically run manually as needed.

### Raw mod (optional, new worlds only)

To bake sapient butchering into worldgen, copy the mod folder:

```
mods/sapient_butcher/ -> ~/.local/share/Bay 12 Games/Dwarf Fortress/mods/sapient_butcher (1)/
```

Enable it in the DF mod manager before worldgen. The DFHack scripts work on any existing world without it.

---

## Notes

- All patches apply to `entity_raw` in memory and do not persist to the save file.
- Ethics that are already at the target value are skipped (idempotent).
- `flip-ethics --goblinize` and `--copy` overwrite all ethics on your civ's entity raw. Use `--diff` first to see what you're getting into.

## Tests

```bash
python -m pytest tests
```

The tests run the real scripts under plain Lua with DF stubbed out.
