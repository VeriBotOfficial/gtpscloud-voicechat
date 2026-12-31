local CONFIG = {
    enabled = true,         -- master switch
    defaultChannel = 0,     -- 0 to 2147483647
    defaultRange = 20,      -- tiles; 0 = whole world, max 4096
    allowedRoles = {},      -- role IDs from your server; empty = everyone
    blockedRoles = {},      -- these role IDs can never use voice
    worlds = {
        -- you can add worlds here to customize their voice chat properties
        -- ["LOBBY"] = { range = 0 },
        -- ["QUIETZONE"] = { enabled = false },
        -- ["EVENT"] = { channel = 2, range = 40 },
    },
}

-- These event names must match the client script.
local EVENT_HELLO = "voice_talk:hello"
local EVENT_STATE = "voice_talk:state"
local EVENT_COMMAND = "voice_talk:command"
local MAX_CHANNEL = 2147483647
local MAX_RANGE = 4096

local TEXT = {
    voiceUnavailable = "Voice needs the GrowBuildo app.",
    playerNotFound = "I can't see %s in this world.",
    cannotMuteSelf = "You can't mute yourself.",
    muteUsage = "Use /vmute <player>.",
    unmuteUsage = "Use /vunmute <player>.",
}

local COMMANDS = {
    { command = "voice", roleRequired = 0, description = "Show voice chat status and help." },
    { command = "vmute", roleRequired = 0, description = "Mute a player in voice chat for you only." },
    { command = "vunmute", roleRequired = 0, description = "Unmute a player in voice chat for you." },
    { command = "vmutes", roleRequired = 0, description = "List players you muted in voice chat." },
}

for i = 1, #COMMANDS do
    registerLuaCommand(COMMANDS[i])
end

local function clamp(value, low, high, fallback)
    local number = tonumber(value)
    if not number then return fallback end
    number = math.floor(number)
    if number < low then return low end
    if number > high then return high end
    return number
end

local function trim(value)
    return (tostring(value or ""):match("^%s*(.-)%s*$")) or ""
end

local function stripColors(value)
    return (tostring(value or ""):gsub("`.", ""))
end

local function roleIds(list)
    local ids = {}
    if type(list) ~= "table" then return ids end
    for _, value in ipairs(list) do
        local id = tonumber(value)
        if id then ids[#ids + 1] = math.floor(id) end
    end
    return ids
end

local function worldRules(list)
    local rules = {}
    if type(list) ~= "table" then return rules end
    for name, override in pairs(list) do
        if type(name) == "string" and type(override) == "table" then
            local rule = {}
            if type(override.enabled) == "boolean" then rule.enabled = override.enabled end
            if override.channel ~= nil then rule.channel = clamp(override.channel, 0, MAX_CHANNEL, nil) end
            if override.range ~= nil then rule.range = clamp(override.range, 0, MAX_RANGE, nil) end
            rules[string.upper(name)] = rule
        end
    end
    return rules
end

local ALLOWED = roleIds(CONFIG.allowedRoles)
local BLOCKED = roleIds(CONFIG.blockedRoles)
local WORLDS = worldRules(CONFIG.worlds)
local DEFAULTS = {
    enabled = CONFIG.enabled ~= false,
    channel = clamp(CONFIG.defaultChannel, 0, MAX_CHANNEL, 0),
    range = clamp(CONFIG.defaultRange, 0, MAX_RANGE, 20),
}

local function ruleFor(worldName)
    local rule = { enabled = DEFAULTS.enabled, channel = DEFAULTS.channel, range = DEFAULTS.range }
    local override = WORLDS[string.upper(tostring(worldName or ""))]
    if override then
        if override.enabled ~= nil then rule.enabled = override.enabled end
        if override.channel ~= nil then rule.channel = override.channel end
        if override.range ~= nil then rule.range = override.range end
    end
    return rule
end

local function hasAnyRole(player, roles)
    for i = 1, #roles do
        if player:hasRole(roles[i]) then return true end
    end
    return false
end

local function canUseVoice(player, rule)
    if not DEFAULTS.enabled then return false, "server" end
    if not rule.enabled then return false, "world" end
    if hasAnyRole(player, BLOCKED) then return false, "role" end
    if #ALLOWED > 0 and not hasAnyRole(player, ALLOWED) then return false, "role" end
    return true
end

local function stateFor(world, player)
    local worldName = world:getName()
    local rule = ruleFor(worldName)
    local enabled, reason = canUseVoice(player, rule)
    return {
        enabled = enabled,
        channel = rule.channel,
        range = rule.range,
        world = worldName,
        reason = reason,
    }
end

local function refresh(world, player)
    if not world or not player then return end
    if not player:isGrowBuildo() then return end

    local state = stateFor(world, player)
    if state.enabled then
        player:setVoiceChatEnabled(true)
        player:setVoiceChannel(state.channel)
        player:setVoiceRange(state.range)
    else
        player:setVoiceChatEnabled(false)
    end
    player:sendClientEvent(EVENT_STATE, state)
end

local function findPlayerInWorld(world, name)
    local wanted = string.lower(trim(stripColors(name)))
    if wanted == "" or not world then return nil end

    local players = world:getPlayers()
    if not players then return nil end

    for i = 1, #players do
        local other = players[i]
        local clean = other:getCleanName() or stripColors(other:getName())
        if string.lower(trim(clean)) == wanted then return other end
    end

    for i = 1, #players do
        local other = players[i]
        if string.lower(trim(stripColors(other:getName()))) == wanted then return other end
    end

    return nil
end

local function ensureGrowBuildo(player)
    if player:isGrowBuildo() then return true end
    player:onConsoleMessage(TEXT.voiceUnavailable)
    return false
end

local function sendCommand(player, action, extra)
    local data = { action = action }
    if type(extra) == "table" then
        for key, value in pairs(extra) do data[key] = value end
    end
    return player:sendClientEvent(EVENT_COMMAND, data)
end

onPlayerCommandCallback(function(world, player, fullCommand)
    if not player or type(fullCommand) ~= "string" then return false end

    local verb, rest = fullCommand:gsub("^/", ""):match("^(%S+)%s*(.-)%s*$")
    verb = string.lower(verb or "")
    rest = trim(rest or "")

    if verb == "voice" then
        if not ensureGrowBuildo(player) then return true end
        local targetWorld = world or player:getWorld()
        if not targetWorld then
            player:onConsoleMessage(TEXT.voiceUnavailable)
            return true
        end
        sendCommand(player, "status", { state = stateFor(targetWorld, player) })
        return true
    end

    if verb == "vmute" then
        if not ensureGrowBuildo(player) then return true end
        if rest == "" then
            player:onConsoleMessage(TEXT.muteUsage)
            return true
        end

        local target = findPlayerInWorld(world or player:getWorld(), rest)
        if not target then
            player:onConsoleMessage(string.format(TEXT.playerNotFound, rest))
            return true
        end
        if target == player or tostring(target:getUserID()) == tostring(player:getUserID()) then
            player:onConsoleMessage(TEXT.cannotMuteSelf)
            return true
        end

        local displayName = target:getCleanName() or stripColors(target:getName())
        sendCommand(player, "mute", { uid = tostring(target:getUserID()), name = displayName })
        return true
    end

    if verb == "vunmute" then
        if not ensureGrowBuildo(player) then return true end
        if rest == "" then
            player:onConsoleMessage(TEXT.unmuteUsage)
            return true
        end
        sendCommand(player, "unmute", { name = rest })
        return true
    end

    if verb == "vmutes" then
        if not ensureGrowBuildo(player) then return true end
        sendCommand(player, "list")
        return true
    end

    return false
end)

onPlayerEnterWorldCallback(function(world, player)
    refresh(world, player)
end)

onPlayerRoleChangedCallback(function(player)
    if not player then return end
    local world = player:getWorld()
    if world then refresh(world, player) end
end)

onClientEventCallback(EVENT_HELLO, function(world, player, data)
    if not world or not player or type(data) ~= "table" then return end
    if not player:isGrowBuildo() then return end
    player:sendClientEvent(EVENT_STATE, stateFor(world, player))
end)

-- Push new settings to players who are already online after a script reload.
for _, player in ipairs(getServerPlayers()) do
    local world = player:getWorld()
    if world then refresh(world, player) end
end
