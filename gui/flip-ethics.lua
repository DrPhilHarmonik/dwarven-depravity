--@module = true
-- See and change your civ's ethics in a window.
--[====[

gui/flip-ethics
===============

Tags: fort | armok | gameplay | interface

Command: ``gui/flip-ethics``

  See and change your civ's ethics in a window.

Lists what your civ thinks of killing, eating sapients, slavery, theft and so
on. Changes happen at once, and a changed ethic shows what it was.

``Up`` / ``Down``     Pick an ethic.
``Left`` / ``Right``  Change it.
``Enter`` or click    Pick from a list.
``Ctrl+T``            Take every ethic of another kind of civ.
``Ctrl+E``            Set every ethic to one answer.
``Ctrl+D``            Show another kind's answers where they differ from yours.
``Ctrl+Z``            Back to how they were when you opened the window.

Civs of one kind share their ethics, so a change reaches every dwarven civ in
the world, not only yours. DF does not save the changes: make them again each
time you load the fort. Undo is forgotten when the window closes.

]====]

local dialogs = require('gui.dialogs')
local gui = require('gui')
local widgets = require('gui.widgets')
local flip = reqscript('flip-ethics')

local ETHIC_WIDTH = 26
local ANSWER_WIDTH = 31

local PENS = {ACCEPTABLE=COLOR_LIGHTGREEN, REQUIRED=COLOR_LIGHTGREEN, PERSONAL_MATTER=COLOR_LIGHTCYAN,
    NOT_APPLICABLE=COLOR_GREY}

local function answer_pen(value)
    local name = flip.response_name(value)
    if name:find('^JUSTIFIED') or name:find('^ONLY_IF') then return COLOR_YELLOW end
    return PENS[name] or COLOR_LIGHTRED
end

local function answer(value)
    return flip.plain(flip.response_name(value))
end

EthicsWindow = defclass(EthicsWindow, widgets.Window)
EthicsWindow.ATTRS{
    frame_title='Flip Ethics',
    frame={w=96, h=35},
    resizable=true,
    resize_min={w=66, h=16},
}

function EthicsWindow:init()
    self.raw = flip.player_entity().entity_raw
    self.before = flip.snapshot(self.raw)
    self:addviews{
        widgets.Label{view_id='who', frame={t=0, l=0, h=1}, auto_height=false, text=''},
        widgets.Label{frame={t=1, l=0}, text_pen=COLOR_GREY,
            text='DF forgets changes when you reload the fort.'},
        widgets.Label{view_id='head', frame={t=3, l=0, h=1}, auto_height=false, text=''},
        widgets.List{
            view_id='list',
            frame={t=4, l=0, b=4},
            on_submit=function(_, choice) self:pick_answer(choice.ethic) end,
        },
        widgets.Label{
            frame={b=2, l=0},
            text={{text='Left/Right', pen=COLOR_LIGHTGREEN}, ': change   ',
                {text='Enter', pen=COLOR_LIGHTGREEN}, ': pick from a list'},
        },
        widgets.HotkeyLabel{
            frame={b=1, l=0}, key='CUSTOM_CTRL_T', label="Take another kind's ethics",
            on_activate=function() self:pick_kind("Take whose ethics?", function(kind)
                self:edit(function() flip.restore(self.raw, kind.raw.ethic) end)
            end) end,
        },
        widgets.HotkeyLabel{
            frame={b=1, l=36}, key='CUSTOM_CTRL_E', label='Set every one',
            on_activate=function() self:pick_answer() end,
        },
        widgets.HotkeyLabel{
            frame={b=0, l=0}, key='CUSTOM_CTRL_D', label='Compare',
            on_activate=function() self:toggle_compare() end,
        },
        widgets.HotkeyLabel{
            frame={b=0, l=36}, key='CUSTOM_CTRL_Z', label='Undo all',
            on_activate=function() self:edit(function() flip.restore(self.raw, self.before) end) end,
            enabled=function() return flip.differences(self.raw, self.before) > 0 end,
        },
    }
    self:refresh()
end

function EthicsWindow:refresh()
    local raw, other = self.raw, self.other
    for _, kind in ipairs(flip.civ_kinds()) do
        if kind.code == raw.code then
            self.subviews.who:setText{{text=flip.entity_name(flip.player_entity()), pen=COLOR_WHITE},
                kind.civs > 1 and (' and the other civs of %s, %d in all'):format(kind.name, kind.civs) or ''}
        end
    end
    self.subviews.head:setText{{text='Ethic', width=ETHIC_WIDTH, pen=COLOR_GREY},
        {text='Yours', width=ANSWER_WIDTH, pen=COLOR_GREY},
        {text=other and ('Where %s differ'):format(other.name) or 'Changed from', pen=COLOR_GREY}}

    local choices = {}
    for _, ethic in ipairs(flip.ethic_list()) do
        local value = raw.ethic[ethic[2]]
        local beside = (other and other.raw.ethic or self.before)[ethic[2]]
        table.insert(choices, {ethic=ethic, text={
            {text=flip.plain(ethic[1]), width=ETHIC_WIDTH, pen=COLOR_WHITE},
            {text=answer(value), width=ANSWER_WIDTH, pen=answer_pen(value)},
            {text=beside ~= value and answer(beside) or '',
                pen=other and answer_pen(beside) or COLOR_GREY},
        }})
    end
    self.subviews.list:setChoices(choices, self.subviews.list:getSelected())
end

function EthicsWindow:edit(change)
    change()
    self:refresh()
end

-- One ethic, or every one when none is given.
function EthicsWindow:pick_answer(ethic)
    local options = {}
    for _, response in ipairs(flip.response_list()) do
        table.insert(options, {text=flip.plain(response[1]), value=response[2]})
    end
    dialogs.showListPrompt(ethic and flip.plain(ethic[1]) or 'Set every ethic to', nil, COLOR_WHITE, options,
        function(_, option)
            self:edit(function()
                for _, e in ipairs(ethic and {ethic} or flip.ethic_list()) do
                    self.raw.ethic[e[2]] = option.value
                end
            end)
        end, nil, 36, true)
end

function EthicsWindow:pick_kind(title, on_pick)
    local options = {}
    for _, kind in ipairs(flip.civ_kinds()) do
        if kind.code ~= self.raw.code then
            table.insert(options, {kind=kind, text=('%s: allow %d, %d differ from yours'):format(
                kind.name, kind.score, flip.differences(self.raw, kind.raw.ethic))})
        end
    end
    dialogs.showListPrompt(title, nil, COLOR_WHITE, options,
        function(_, option) on_pick(option.kind) end, nil, 50, true)
end

function EthicsWindow:toggle_compare()
    if self.other then
        self.other = nil
        self:refresh()
        return
    end
    self:pick_kind('Compare with', function(kind)
        self.other = kind
        self:refresh()
    end)
end

function EthicsWindow:step(by)
    local _, choice = self.subviews.list:getSelected()
    if not choice then return end
    local responses, at = flip.response_list(), 1
    for i, response in ipairs(responses) do
        if response[2] == self.raw.ethic[choice.ethic[2]] then at = i end
    end
    self:edit(function()
        self.raw.ethic[choice.ethic[2]] = responses[(at - 1 + by) % #responses + 1][2]
    end)
end

function EthicsWindow:onInput(keys)
    local by = keys.KEYBOARD_CURSOR_RIGHT and 1 or keys.KEYBOARD_CURSOR_LEFT and -1
    if by then
        self:step(by)
        return true
    end
    return EthicsWindow.super.onInput(self, keys)
end

EthicsScreen = defclass(EthicsScreen, gui.ZScreen)
EthicsScreen.ATTRS{focus_path='flip-ethics'}

function EthicsScreen:init()
    self:addviews{EthicsWindow{view_id='window'}}
end

function EthicsScreen:onDismiss()
    view = nil
end

if dfhack_flags.module then
    return
end

if not dfhack.isMapLoaded() then
    qerror('gui/flip-ethics needs a loaded map')
end
local player = flip.player_entity()
if not player or not player.entity_raw then
    qerror('gui/flip-ethics could not find your civ')
end

view = view and view:raise() or EthicsScreen{}:show()
