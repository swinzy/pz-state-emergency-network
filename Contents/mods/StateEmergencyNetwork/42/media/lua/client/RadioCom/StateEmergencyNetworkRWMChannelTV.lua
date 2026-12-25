require "RadioCom/RadioWindowModules/RWMChannelTV"
require "StateEmergencyNetworkTV"

-- Adds the station to the channel list of every television. A television stores
-- its own list, made when it is created and limited to 10 channels, and the
-- game's channels already fill it. So the stored list is left alone, and the
-- station is only added to the list in the window.

-- The parts of a Java list and of its entries that RWMChannelTV uses.
local function withExtraPreset(presets, name, frequency)
    local extra = {
        getName = function() return name end,
        getFrequency = function() return frequency end,
    }
    local size = presets:size()
    return {
        size = function() return size + 1 end,
        get = function(_, index)
            if index == size then
                return extra
            end
            return presets:get(index)
        end,
    }
end

local originalReadPresets = RWMChannelTV.readPresets

function RWMChannelTV:readPresets(selected)
    originalReadPresets(self, selected)
    local frequency = StateEmergencyNetworkTV.findFrequency()
    if not (self.deviceData and self.presets and frequency) then
        return
    end
    for i = 0, self.presets:size() - 1 do
        if self.presets:get(i):getFrequency() == frequency then
            return
        end
    end
    self.presets = withExtraPreset(self.presets, StateEmergencyNetworkTV.NAME, frequency)
    self:addComboOption(frequency, StateEmergencyNetworkTV.NAME)
    local index = self.presets:size()
    if selected == index or (not selected and self.deviceData:getChannel() == frequency) then
        self.comboBox.selected = index
    end
end
