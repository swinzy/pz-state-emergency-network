-- Runs the mod's channel list against the game's own RWMChannelTV.lua with a
-- stubbed engine. Usage: lua tests/tv_channel_list.lua <game media folder>
local media = assert(arg[1], "usage: lua tests/tv_channel_list.lua <game media folder>")
local mod = arg[0]:gsub("tests/[^/]*$", "") .. "Contents/mods/StateEmergencyNetwork/42/media/lua/"

function require() end
UIFont = { Small = 1 }
function getTextManager()
    return {
        getFontHeight = function() return 10 end,
        MeasureStringX = function(_, _, text) return #text * 5 end,
    }
end
local queued
ISTimedActionQueue = { add = function(action) queued = action end }
ISRadioAction = { new = function(_, mode, _, _, frequency) return { mode = mode, frequency = frequency } end }
RWMPanel = {
    derive = function() return setmetatable({}, { __index = RWMPanel }) end,
    clear = function(self) self.deviceData = nil end,
    readFromObject = function(self, player, device, deviceData)
        self.player, self.device, self.deviceData = player, device, deviceData
    end,
}
local channelNames
function getZomboidRadio()
    return { getChannelName = function(_, frequency) return channelNames[frequency] end }
end

dofile(media .. "/lua/client/RadioCom/RadioWindowModules/RWMChannelTV.lua")
dofile(mod .. "shared/StateEmergencyNetworkTV.lua")
dofile(mod .. "client/RadioCom/StateEmergencyNetworkRWMChannelTV.lua")

local function open(frequencies, tuned)
    local list = {}
    for i, frequency in ipairs(frequencies) do
        list[i] = {
            getFrequency = function() return frequency end,
            getName = function() return "TV " .. frequency end,
        }
    end
    local presets = {
        size = function() return #list end,
        get = function(_, i) return assert(list[i + 1]) end,
    }
    local window = setmetatable({}, { __index = RWMChannelTV })
    window.comboBox = {
        getWidth = function() return 400 end,
        addOption = function(self, text) table.insert(self.options, text) end,
    }
    window:readFromObject({}, {}, {
        getIsTelevision = function() return true end,
        getDevicePresets = function() return { getPresets = function() return presets end } end,
        getChannel = function() return tuned end,
        canPlayerRemoteInteract = function() return true end,
    })
    assert(presets.size() == #frequencies, "the stored list must not change")
    return window
end

local full = { 208, 209, 210, 200, 201, 203, 204, 205, 206, 207 }

-- A full list gets the station as entry 11, and it can be tuned in.
channelNames = { [211] = "State Emergency Network" }
local window = open(full, 204)
assert(#window.comboBox.options == 11 and window.comboBox.options[11] == "State Emergency Network")
assert(window.comboBox.selected == 7)
window.comboBox.selected = 11
window:comboChange()
window:doTuneInButton()
assert(queued.mode == "SetChannel" and queued.frequency == 211)

-- The game's own channels still tune in.
window.comboBox.selected = 1
window:doTuneInButton()
assert(queued.frequency == 208)

-- It is selected when the television is tuned to it.
assert(open(full, 211).comboBox.selected == 11)

-- Another channel number, if 211 was taken.
channelNames = { [211] = "Other", [212] = "State Emergency Network" }
assert(open(full, 212).comboBox.selected == 11)

-- Not listed twice.
assert(#open({ 200, 212 }, 200).comboBox.options == 2)

-- Without the station on the server, the list is as before.
channelNames = {}
assert(#open(full, 200).comboBox.options == 10)

print("ok")
