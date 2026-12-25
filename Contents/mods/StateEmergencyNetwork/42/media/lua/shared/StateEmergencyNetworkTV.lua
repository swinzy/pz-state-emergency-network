-- What the server, which registers the TV channel, and the client, which adds
-- it to the channel list of televisions, both need to know.
StateEmergencyNetworkTV = {
    NAME = "State Emergency Network",
    -- The game's own TV channels are 200 to 210. If the first one is taken,
    -- the next free one is used.
    FREQUENCY_MIN = 211,
    FREQUENCY_MAX = 299,
}

-- Returns nil if the channel is not registered. A multiplayer client gets the
-- channel names from the server.
function StateEmergencyNetworkTV.findFrequency()
    local radio = getZomboidRadio()
    for frequency = StateEmergencyNetworkTV.FREQUENCY_MIN, StateEmergencyNetworkTV.FREQUENCY_MAX do
        if radio:getChannelName(frequency) == StateEmergencyNetworkTV.NAME then
            return frequency
        end
    end
    return nil
end
