-- Says roughly where a position is: the nearest town, the direction from it
-- and how far away.
StateEmergencyNetworkPlaces = {}

-- The squares each town covers in the game's own map: { x1, y1, x2, y2 }.
-- The names are in the text files.
local TOWNS = {
    townBrandenburg = { 1440, 5520, 2580, 6600 },
    townEchoCreek = { 3360, 10860, 3840, 11220 },
    townEkron = { 240, 9300, 1080, 10020 },
    townFallasLake = { 7020, 7920, 7500, 8640 },
    townIrvington = { 1740, 13740, 3180, 14940 },
    townLouisville = { 11940, 1080, 14340, 4020 },
    townMarchRidge = { 9780, 12600, 10500, 13140 },
    townMuldraugh = { 10500, 9300, 11040, 10680 },
    townRiverside = { 5700, 5100, 6840, 5640 },
    townRosewood = { 7860, 11220, 8520, 12060 },
    townValleyStation = { 13000, 4860, 13620, 5500 },
    townWestPoint = { 10860, 6600, 12240, 7200 },
}

-- Outside the game's own map, no town is near.
local MAP_WIDTH = 19968
local MAP_HEIGHT = 16128

-- Squares from the edge of the town.
local NEAR_DISTANCE = 600
local AWAY_DISTANCE = 2000

-- Clockwise from east. In the game, y grows towards the south.
local DIRECTIONS = {
    "directionE", "directionSE", "directionS", "directionSW",
    "directionW", "directionNW", "directionN", "directionNE",
}

-- How far value is outside min to max: negative below, positive above.
local function getOffset(value, min, max)
    if value < min then
        return value - min
    elseif value > max then
        return value - max
    end
    return 0
end

-- Returns the text key for the place, then those for its town and direction.
function StateEmergencyNetworkPlaces.describe(x, y)
    if x < 0 or y < 0 or x >= MAP_WIDTH or y >= MAP_HEIGHT then
        return "areaUnknown"
    end
    local town, distance, offsetX, offsetY
    for key, box in pairs(TOWNS) do
        local dx = getOffset(x, box[1], box[3])
        local dy = getOffset(y, box[2], box[4])
        local length = math.sqrt(dx * dx + dy * dy)
        if not distance or length < distance then
            town, distance, offsetX, offsetY = key, length, dx, dy
        end
    end
    if distance == 0 then
        return "areaTown", town
    end
    local eighth = math.floor(math.atan2(offsetY, offsetX) / (math.pi / 4) + 0.5)
    -- The game's Lua gives a negative remainder for a negative number.
    local direction = DIRECTIONS[(eighth + 8) % 8 + 1]
    if distance <= NEAR_DISTANCE then
        return "areaNear", town, direction
    elseif distance <= AWAY_DISTANCE then
        return "areaAway", town, direction
    end
    return "areaFar", town, direction
end
