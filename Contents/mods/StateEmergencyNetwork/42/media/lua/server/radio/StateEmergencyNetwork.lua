require "radio/ISWeatherChannel"
require "StateEmergencyNetworkTV"
require "radio/StateEmergencyNetworkPlaces"

local MOD_ID = "StateEmergencyNetwork"
local CHANNEL_NAME = "State Emergency Network"
-- These identify the channels and must never change.
local CHANNEL_UUID = "SEN-100000"
local CHANNEL_UUID_TV = "SEN-TV"

-- Radios tune in steps of 200. If something else already uses the frequency,
-- the next free one is taken.
local FREQUENCY = 100000
local FREQUENCY_MIN = 88000
local FREQUENCY_MAX = 108000
local FREQUENCY_STEP = 200

-- The game turns supplies off at this hour. This only describes it.
local SHUT_HOUR = 7

-- Supplies always go off at 7 AM, and the countdown counts the 7 AMs still to
-- come. Both hours must be from 7 to 23 for "tomorrow" to be right.
local MORNING_HOUR = 8
local EVENING_HOUR = 20

-- From this many days before a shut-off, the station may say it is close.
local SOON_DAYS = 7

-- In this many last days before the power goes off, the host loses hope.
local PANIC_DAYS = 3

-- The host's story, which follows the power.
local PHASE_NORMAL = 1 -- tells everyone to trust the government
local PHASE_PANIC = 2 -- the last days with power
local PHASE_ATTACK = 3 -- the reminder on the last evening
local PHASE_NIGHT = 4 -- the hours from then until the power goes off
local PHASE_FIRST_DAY = 5 -- the first day without power
local PHASE_ZOMBIE = 6 -- every day after that

-- Weather that interrupts the schedule: WeatherPeriod stage ID -> text key.
-- Thunderstorms are left out, because they are common.
local SEVERE_STAGES = {
    [7] = "alertBlizzard",
    [8] = "alertTropicalStorm",
}
-- The alert airs once, at most this many hours before the weather arrives.
local ALERT_HOURS = 3

-- A crash is first reported in the next full hour, not in the one in which it
-- happens: the game may handle both in the same moment, in any order.
local CRASH_MIN_AGE_HOURS = 0.05

-- Text keys for each phase. During the night nobody is in the studio.
local CRASH_KEYS = {
    [PHASE_NORMAL] = { report = "crashNormal", remark = "crashNormalRemark" },
    [PHASE_PANIC] = { report = "crashPanic", remark = "crashPanicRemark" },
    [PHASE_ATTACK] = { report = "crashPanic", remark = "crashPanicRemark" },
    [PHASE_FIRST_DAY] = { report = "crashFirstDay", remark = "crashFirstDayRemark" },
    [PHASE_ZOMBIE] = { report = "crashZombie", remark = "crashZombieRemark" },
}

local MONTH_NAMES = {
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
}

local SHUT_NEVER = 2147483647

local COLOR_WEATHER = { r = 1.0, g = 1.0, b = 1.0 }
local COLOR_STORY = { r = 0.8, g = 0.8, b = 0.8 }
local COLOR_ALERT = { r = 1.0, g = 0.4, b = 0.3 }
local COLOR_OUTAGE = { r = 1.0, g = 0.8, b = 0.4 }

-- Both stay nil on a multiplayer client, where the server runs the radio.
local channel = nil
local channelTV = nil
-- key -> list of variants
local texts = {}
-- key -> index of the variant aired last
local lastVariants = {}
-- Whether the weather period that is running has had its alert. Start times do
-- not tell, because the game moves them when a stage begins.
local hasAlerted = false

-- Reads the texts of one language. Its keys replace the ones already loaded.
-- They are read from UTF-8 files because the usual ways do not work here: a
-- dedicated server reads the translation files before it loads mods, so
-- getText() does not know a mod's keys, and the game's Lua compiler garbles
-- non-ASCII text in Lua files.
-- Each line is key=text. A key given several times has several variants, of
-- which one is picked, except "attack", whose lines are all aired in order.
local function loadTexts(languageName)
    local reader = getModFileReader(MOD_ID, "media/StateEmergencyNetwork/" .. languageName .. ".txt", false)
    if not reader then
        return
    end
    local loaded = {}
    local line = reader:readLine()
    while line do
        local key, text = string.match(line, "^(%w+)=(.+)$")
        if key then
            loaded[key] = loaded[key] or {}
            table.insert(loaded[key], text)
        end
        line = reader:readLine()
    end
    reader:close()
    for key, variants in pairs(loaded) do
        texts[key] = variants
    end
end

-- Picks a random variant, never the same one twice in a row, and fills in
-- its {name} placeholders from values.
local function pickText(key, values)
    local variants = texts[key]
    local index = ZombRand(#variants) + 1
    if index == lastVariants[key] then
        index = index % #variants + 1
    end
    lastVariants[key] = index
    local text = variants[index]
    for name, value in pairs(values or {}) do
        text = string.gsub(text, "{" .. name .. "}", tostring(value))
    end
    return text
end

local function getWorldAgeDays()
    return getGameTime():getWorldAgeHours() / 24 + (getSandboxOptions():getTimeSinceApo() - 1) * 30
end

local function addLine(broadcast, text, color)
    broadcast:AddRadioLine(RadioLine.new(text, color.r, color.g, color.b))
end

local function getDateText(worldAge)
    local gameTime = getGameTime()
    local month = gameTime:getMonth() + 1
    return pickText("date", {
        year = gameTime:getYear(),
        month = month,
        monthName = MONTH_NAMES[month],
        day = gameTime:getDayPlusOne(),
        -- World age starts at 7 AM, but the date changes at midnight.
        count = math.floor(worldAge + 7 / 24) + 1,
    })
end

-- In the functions below, supply is "power" or "water", and shutDay is the
-- world age in days at which it goes off.

local function getDaysLeft(shutDay, worldAge)
    return math.ceil(shutDay - worldAge)
end

local function getCountdownText(supply, shutDay, worldAge)
    if shutDay == SHUT_NEVER then
        return pickText(supply .. "Never")
    end
    local days = getDaysLeft(shutDay, worldAge)
    if days <= 0 then
        return pickText(supply .. "Off")
    elseif days == 1 then
        return pickText(supply .. "Tomorrow")
    end
    return pickText(supply .. "Countdown", { days = days })
end

-- Returns a remark that fits the state of the supply, or nil if it never goes
-- off. withDays allows remarks that give the number of days left.
local function getSupplyStory(supply, shutDay, worldAge, withDays)
    if shutDay == SHUT_NEVER then
        return nil
    end
    local days = getDaysLeft(shutDay, worldAge)
    if days <= 0 then
        return pickText(supply .. (supply == "power" and "Dark" or "Dry"))
    end
    local keys = { supply .. "Story" }
    if days <= SOON_DAYS then
        table.insert(keys, supply .. "Soon")
    end
    if withDays and days > 1 then
        table.insert(keys, supply .. "Days")
    end
    return pickText(keys[ZombRand(#keys) + 1], { days = days })
end

local function getPhase(hour, powerShutDay, worldAge)
    local days = getDaysLeft(powerShutDay, worldAge)
    if days > PANIC_DAYS then
        return PHASE_NORMAL
    elseif days <= 0 then
        return worldAge - powerShutDay < 1 and PHASE_FIRST_DAY or PHASE_ZOMBIE
    elseif days == 1 and hour == EVENING_HOUR then
        return PHASE_ATTACK
    elseif days == 1 and (hour > EVENING_HOUR or hour < SHUT_HOUR) then
        return PHASE_NIGHT
    end
    return PHASE_PANIC
end

-- Returns the text key of the alert due now, or nil.
local function getWeatherAlert()
    local period = getClimateManager():getWeatherPeriod()
    if not period:isRunning() then
        hasAlerted = false
        return nil
    elseif hasAlerted then
        return nil
    end
    local now = getGameTime():getWorldAgeHours()
    local stages = period:getWeatherStages()
    for i = 0, stages:size() - 1 do
        local stage = stages:get(i)
        local key = SEVERE_STAGES[stage:getStageID()]
        local start = stage:getStageStart()
        -- Up to an hour late, for weather that comes without notice.
        if key and start - now <= ALERT_HOURS and now - start <= 1 then
            hasAlerted = true
            return key
        end
    end
    return nil
end

-- The crashes that are still to be reported, oldest first. Saved with the world.
local function getCrashes()
    local data = ModData.getOrCreate(MOD_ID)
    data.crashes = data.crashes or {}
    return data.crashes
end

-- Other mods announce a crash with these events, see OpenSupplies. Only
-- "announce" counts, so that the station knows no more than its listeners.
local function onCrash(event)
    if isClient() or event.announce ~= "crash" then
        return
    end
    table.insert(getCrashes(), { id = event.id, x = event.x, y = event.y, worldHours = event.worldHours })
end

local function onCrashCancelled(event)
    if isClient() or event.announce ~= "crash" then
        return
    end
    local crashes = getCrashes()
    for i = #crashes, 1, -1 do
        if crashes[i].id == event.id then
            table.remove(crashes, i)
        end
    end
end

-- Returns the crashes to report now: those that were not on the air yet, and
-- those to repeat. Every crash airs in the next programme and once more in the
-- morning, after which it is forgotten.
local function takeCrashes(hour, phase)
    local new, repeated = {}, {}
    -- The host is back for the morning programme, an hour after the power goes.
    if phase == PHASE_NIGHT or (phase == PHASE_FIRST_DAY and hour == SHUT_HOUR) then
        return new, repeated
    end
    local isMorning = hour == MORNING_HOUR
    local crashes = getCrashes()
    local now = getGameTime():getWorldAgeHours()
    local i = 1
    while i <= #crashes do
        local crash = crashes[i]
        local isDue = now - crash.worldHours >= CRASH_MIN_AGE_HOURS
        if isDue and not crash.hasAired then
            table.insert(new, crash)
        elseif isDue and isMorning then
            table.insert(repeated, crash)
        end
        if isDue and isMorning then
            table.remove(crashes, i)
        else
            crash.hasAired = isDue
            i = i + 1
        end
    end
    return new, repeated
end

local function getAreaText(x, y)
    local area, town, direction = StateEmergencyNetworkPlaces.describe(x, y)
    return pickText(area, {
        town = town and pickText(town),
        direction = direction and pickText(direction),
    })
end

-- Returns the programme for this hour, or nil if nothing is due. The weather
-- comes late: on short days the next hour can cut a long programme off.
local function createBroadcast(hour)
    local worldAge = getWorldAgeDays()
    -- An admin can change these during the game, so read them every time.
    local powerShutDay = getSandboxOptions():getElecShutModifier()
    local waterShutDay = getSandboxOptions():getWaterShutModifier()

    local isMorning = hour == MORNING_HOUR
    local isEvening = hour == EVENING_HOUR
    local remindPower = isEvening and getDaysLeft(powerShutDay, worldAge) == 1
    local remindWater = isEvening and getDaysLeft(waterShutDay, worldAge) == 1

    local alert = getWeatherAlert()
    local phase = getPhase(hour, powerShutDay, worldAge)
    local newCrashes, repeatedCrashes = takeCrashes(hour, phase)

    if not (isMorning or remindPower or remindWater or alert or #newCrashes > 0) then
        return nil
    end

    local broadcast = RadioBroadCast.new("SEN-" .. tostring(ZombRand(100000, 999999)), -1, -1)

    local function say(key, color)
        addLine(broadcast, pickText(key), color)
    end
    local function groan()
        if phase == PHASE_ZOMBIE then
            say("groan", COLOR_STORY)
        end
    end

    local function reportCrashes()
        if #newCrashes + #repeatedCrashes == 0 then
            return
        end
        local keys = CRASH_KEYS[phase]
        local function report(introKey, crashes)
            if #crashes > 0 then
                say(introKey, COLOR_ALERT)
            end
            for _, crash in ipairs(crashes) do
                addLine(broadcast, pickText(keys.report, { area = getAreaText(crash.x, crash.y) }), COLOR_ALERT)
            end
        end
        report("crashRepeat", repeatedCrashes)
        report("crashNew", newCrashes)
        say(keys.remark, COLOR_WEATHER)
    end

    if phase == PHASE_NIGHT then
        say("night", COLOR_WEATHER)
        say(alert, COLOR_ALERT)
        return broadcast
    end

    -- An alert or a crash on its own is short.
    if not (isMorning or remindPower or remindWater) then
        say("intro", COLOR_WEATHER)
        if alert then
            say(alert, COLOR_ALERT)
        end
        reportCrashes()
        groan()
        say(phase == PHASE_ZOMBIE and "zombieOutro" or "outro", COLOR_WEATHER)
        return broadcast
    end

    say(phase == PHASE_FIRST_DAY and "welcomeBack" or "intro", COLOR_WEATHER)
    addLine(broadcast, getDateText(worldAge), COLOR_WEATHER)
    if alert then
        say(alert, COLOR_ALERT)
    end
    reportCrashes()
    groan()
    say("story", COLOR_STORY)
    if phase == PHASE_ZOMBIE then
        say("notZombie", COLOR_WEATHER)
    end

    if isMorning then
        addLine(broadcast, getCountdownText("power", powerShutDay, worldAge), COLOR_OUTAGE)
        addLine(broadcast, getCountdownText("water", waterShutDay, worldAge), COLOR_OUTAGE)
    end
    if remindPower then
        say("powerReminder", COLOR_OUTAGE)
    end
    if remindWater then
        say("waterReminder", COLOR_OUTAGE)
    end
    groan()

    -- The reminders already say when.
    local withDays = isMorning
    local supplyStory
    if ZombRand(2) == 0 then
        supplyStory = getSupplyStory("power", powerShutDay, worldAge, withDays)
    else
        supplyStory = getSupplyStory("water", waterShutDay, worldAge, withDays)
    end
    if supplyStory then
        addLine(broadcast, supplyStory, COLOR_STORY)
    end

    if isMorning then
        WeatherChannel.AddForecasting(COLOR_WEATHER, broadcast, hour)
    end

    if phase == PHASE_ATTACK then
        for _, text in ipairs(texts.attack) do
            addLine(broadcast, text, COLOR_STORY)
        end
        return broadcast -- nobody is left to sign off
    end

    if phase == PHASE_NORMAL then
        say("trust", COLOR_WEATHER)
    elseif phase == PHASE_PANIC then
        say("panic", COLOR_STORY)
    end
    groan()
    say(phase == PHASE_ZOMBIE and "zombieOutro" or "outro", COLOR_WEATHER)

    return broadcast
end

-- Tries first, then the ones after it, and starts again at min after max.
local function findFreeFrequency(first, min, max, step)
    local radio = getZomboidRadio()
    local frequency = first
    repeat
        if not radio:getChannelName(frequency) then
            return frequency
        end
        frequency = frequency + step
        if frequency > max then
            frequency = min
        end
    until frequency == first
    return nil
end

local function addRadioChannel(scriptManager)
    local frequency = findFreeFrequency(FREQUENCY, FREQUENCY_MIN, FREQUENCY_MAX, FREQUENCY_STEP)
    if not frequency then
        print("StateEmergencyNetwork: no free frequency, not on the radio")
        return
    end
    channel = DynamicRadioChannel.new(CHANNEL_NAME, frequency, ChannelCategory.Emergency, CHANNEL_UUID)
    scriptManager:AddChannel(channel, false)
    print("StateEmergencyNetwork: on air at " .. tostring(frequency / 1000) .. " MHz")
end

local function addTVChannel(scriptManager)
    local tv = StateEmergencyNetworkTV
    local frequency = findFreeFrequency(tv.FREQUENCY_MIN, tv.FREQUENCY_MIN, tv.FREQUENCY_MAX, 1)
    if not frequency then
        print("StateEmergencyNetwork: no free TV channel, not on television")
        return
    end
    channelTV = DynamicRadioChannel.new(tv.NAME, frequency, ChannelCategory.Television, CHANNEL_UUID_TV)
    scriptManager:AddChannel(channelTV, false)
    -- A new television stores at most 10 of the names listed as "Television",
    -- and the game has 10. Listed there, this one could push a game channel
    -- out. The client adds it to the channel list instead.
    local radio = getZomboidRadio()
    radio:removeChannelName(frequency)
    radio:addChannelName(tv.NAME, frequency, "Other")
    print("StateEmergencyNetwork: on TV channel " .. tostring(frequency))
end

-- Runs after the game's own handler, which registers its weather station on a
-- random frequency, so that one is already known here.
local function onLoadRadioScripts(scriptManager)
    loadTexts("EN")
    loadTexts(Translator.getLanguage():name())
    addRadioChannel(scriptManager)
    addTVChannel(scriptManager)
end

-- A broadcast keeps its own position, so two channels cannot share one.
local function copyBroadcast(broadcast)
    local copy = RadioBroadCast.new(broadcast:getID() .. "-TV", -1, -1)
    local lines = broadcast:getLines()
    for i = 0, lines:size() - 1 do
        copy:AddRadioLine(lines:get(i))
    end
    return copy
end

local function onEveryHour()
    if not (channel or channelTV) then
        return
    end
    local broadcast = createBroadcast(getGameTime():getHour())
    if not broadcast then
        return
    end
    if channelTV then
        channelTV:setAiringBroadcast(copyBroadcast(broadcast))
    end
    if channel then
        channel:setAiringBroadcast(broadcast)
    end
end

-- Adding events that exist already does nothing, so the order of mods is free.
LuaEventManager.AddEvent("OnOpenSuppliesStarted")
LuaEventManager.AddEvent("OnOpenSuppliesCancelled")
Events.OnOpenSuppliesStarted.Add(onCrash)
Events.OnOpenSuppliesCancelled.Add(onCrashCancelled)

Events.OnLoadRadioScripts.Add(onLoadRadioScripts)
Events.EveryHours.Add(onEveryHour)
