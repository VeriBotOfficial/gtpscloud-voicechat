local CONFIG = {
    button = "voice_button", -- id of the HUD button in RightMenuPanel.rml
    idleText = "TALK",       -- button text while not held
    idleColor = "#2F86B3",   -- button color while not held
    talkingText = "LIVE",    -- button text while held
    talkingColor = "#2E9E5B",
    microphoneGain = 4,      -- 1 to 4, 4 is loudest
    playbackVolume = 1,      -- 0 to 1, 1 is loudest
    rememberMutes = true,    -- keep local mutes after reconnecting
    bubble = {               -- speaking icon above players
        icon = "microphone",
        color = 0x55FF88FF,
        pulse = true,
        talking = true,
        suppressTyping = true,
    },
}

local TEXT = {
    voiceUnavailable = "Voice needs the GrowBuildo app.",
    voiceOffServer = "Voice chat is off on this server.",
    voiceOffWorld = "Voice chat is off in this world.",
    voiceOffRole = "Your role can't use voice chat.",
    voiceStartFailed = "Couldn't start voice chat.",
    microphoneDenied = "Microphone access is blocked in device settings.",
    microphoneUnavailable = "No microphone found.",

    help = "Hold TALK to talk. Use /vmute <name> to mute someone for yourself, /vunmute <name> to unmute, and /vmutes to see your list.",
    statusReady = "Voice: channel %d, range %s. Microphone: %s.",
    statusReadyNoServer = "Voice is available. Microphone: %s.",
    rangeWholeWorld = "whole world",
    rangeTiles = "%d tiles",

    alreadyMuted = "%s is already muted for you.",
    muted = "Muted %s for you.",
    notMuted = "%s isn't muted for you.",
    unmuted = "Unmuted %s for you.",
    muteListEmpty = "You haven't muted anyone.",
    muteList = "Muted for you: %s.",
    muteListMore = ", plus %d more",
}

-- These event names must match the server script.
local EVENT_HELLO = "voice_talk:hello"
local EVENT_STATE = "voice_talk:state"
local EVENT_COMMAND = "voice_talk:command"
local MUTE_KEY = "voice_talk.mutes.v1"

local PERMISSION_TEXT = {
    granted = "allowed",
    undetermined = "not requested yet",
    pending = "waiting for approval",
    denied = "blocked",
    unavailable = "unavailable",
}

local function clamp(value, low, high, fallback)
    value = tonumber(value)
    if not value then return fallback end
    if value < low then return low end
    if value > high then return high end
    return value
end

local GAIN = clamp(CONFIG.microphoneGain, 1, 4, 1)
local PLAYBACK = clamp(CONFIG.playbackVolume, 0, 1, 1)

local muted = {}
if CONFIG.rememberMutes then
    local saved = loadDataFromClient(MUTE_KEY)
    if type(saved) == "table" then
        for uid, name in pairs(saved) do
            if type(name) == "string" and name ~= "" then
                muted[tostring(uid)] = name
            end
        end
    end
end

local serverState = nil

local function notify(text)
    sendVariant({ "OnTextOverlay", text })
end

local function say(text)
    sendVariant({ "OnConsoleMessage", text })
end

local function offMessage(reason)
    if reason == "world" then return TEXT.voiceOffWorld end
    if reason == "role" then return TEXT.voiceOffRole end
    return TEXT.voiceOffServer
end

local function permissionMessage(permission)
    if permission == "denied" then return TEXT.microphoneDenied end
    if permission == "unavailable" then return TEXT.microphoneUnavailable end
    return TEXT.voiceStartFailed
end

local function saveMutes()
    if CONFIG.rememberMutes then
        saveDataToClient(MUTE_KEY, muted)
    end
end

local function findPlayerById(uid)
    local players = getPlayers()
    if not players then return nil end
    for _, player in ipairs(players) do
        if tostring(player:getUserID()) == uid then return player end
    end
    return nil
end

local function applyPlayer(player)
    if not player or player:isLocalPlayer() then return end
    if PLAYBACK < 1 then player:setVoiceVolume(PLAYBACK) end
    if muted[tostring(player:getUserID())] then player:setMuted(true) end
end

local function requestState()
    if isServerEventAvailable() then
        sendServerEvent(EVENT_HELLO, {})
    end
end

local function findMutedId(name)
    local wanted = string.lower(resetColor(name or ""))
    for uid, savedName in pairs(muted) do
        if string.lower(resetColor(savedName)) == wanted then
            return uid
        end
    end
    return nil
end

local function muteTarget(uid, displayName)
    if (type(uid) ~= "string" and type(uid) ~= "number")
        or type(displayName) ~= "string" or displayName == "" then
        return
    end
    uid = tostring(uid)
    if uid == "" then return end

    if muted[uid] then
        say(string.format(TEXT.alreadyMuted, displayName))
        return
    end

    muted[uid] = displayName
    local target = findPlayerById(uid)
    if target then target:setMuted(true) end
    saveMutes()
    say(string.format(TEXT.muted, displayName))
end

local function unmuteByName(name)
    name = name:match("^%s*(.-)%s*$")
    if name == "" then return end

    local target = getPlayerByName(name)
    local uid = target and tostring(target:getUserID()) or findMutedId(name)
    if not uid or not muted[uid] then
        say(string.format(TEXT.notMuted, name))
        return
    end

    local displayName = muted[uid]
    muted[uid] = nil
    if target then target:setMuted(false) end
    saveMutes()
    say(string.format(TEXT.unmuted, displayName))
end

local function listMutes()
    local names = {}
    for _, name in pairs(muted) do
        names[#names + 1] = name
    end
    if #names == 0 then
        say(TEXT.muteListEmpty)
        return
    end

    table.sort(names, function(a, b)
        return string.lower(a) < string.lower(b)
    end)

    local shown = {}
    for i = 1, math.min(#names, 10) do
        shown[i] = names[i]
    end

    local text = table.concat(shown, ", ")
    if #names > #shown then
        text = text .. string.format(TEXT.muteListMore, #names - #shown)
    end
    say(string.format(TEXT.muteList, text))
end

local function setButtonTalking(talking)
    if type(getRMLDocument) ~= "function" then return end
    local rml = getRMLDocument()
    local button = rml and rml:getElementByID(CONFIG.button)
    if not button then return end

    button:setText(talking and CONFIG.talkingText or CONFIG.idleText)
    button:setStyle("background-color", talking and CONFIG.talkingColor or CONFIG.idleColor)
end

local function showStatus()
    say(TEXT.help)

    local permission = getMicrophonePermission() or "unavailable"
    local permissionText = PERMISSION_TEXT[permission] or permission

    if serverState and not serverState.enabled then
        say(offMessage(serverState.reason))
    elseif not isVoiceChatAvailable() then
        say(TEXT.voiceUnavailable)
    elseif serverState then
        local range = serverState.range == 0 and TEXT.rangeWholeWorld or string.format(TEXT.rangeTiles, serverState.range)
        say(string.format(TEXT.statusReady, serverState.channel, range, permissionText))
    else
        say(string.format(TEXT.statusReadyNoServer, permissionText))
    end
end

local function setServerState(world, data)
    if not world or type(data) ~= "table" then return false end

    local worldName = world:getName() or ""
    if type(data.world) == "string" and string.lower(data.world) ~= string.lower(worldName) then
        return false
    end

    serverState = {
        enabled = data.enabled == true,
        channel = math.floor(tonumber(data.channel) or 0),
        range = math.floor(tonumber(data.range) or 0),
        reason = type(data.reason) == "string" and data.reason or nil,
    }
    return true
end

if CONFIG.bubble then
    setVoiceStatusIcon(CONFIG.bubble)
else
    setVoiceStatusIcon(false)
end

onRMLPressCallback(function(world, document, elementID, x, y, finger)
    if elementID ~= CONFIG.button then return false end

    if serverState and not serverState.enabled then
        notify(offMessage(serverState.reason))
        return true
    end
    if not isVoiceChatAvailable() then
        notify(TEXT.voiceUnavailable)
        return true
    end

    setMicrophoneVolume(GAIN)
    if startVoiceChat() then
        setButtonTalking(true)
        return true
    end

    local permission = getMicrophonePermission()
    if permission == "undetermined" then
        requestMicrophonePermission()
    elseif permission ~= "pending" then
        notify(permissionMessage(permission))
    end
    return true
end)

onRMLReleaseCallback(function(world, document, elementID, x, y, finger)
    if elementID ~= CONFIG.button then return false end
    if isVoiceChatActive() then stopVoiceChat() end
    setButtonTalking(false)
    return true
end)

onRMLCancelCallback(function(world, document, elementID, x, y, finger)
    if elementID ~= CONFIG.button then return end
    if isVoiceChatActive() then stopVoiceChat() end
    setButtonTalking(false)
end)

if type(onAppBackgroundCallback) == "function" then
    onAppBackgroundCallback(function()
        setButtonTalking(false)
    end)
end

onWorldLoadCallback(function(world)
    local players = getPlayers()
    if not players then return end
    for _, player in ipairs(players) do
        applyPlayer(player)
    end
end)

onPlayerEnterWorldCallback(function(world, player)
    applyPlayer(player)
end)

onWorldEnterCallback(function(world, player)
    serverState = nil
    requestState()
end)

onWorldOffloaded(function(world)
    serverState = nil
end)

onServerEventCallback(EVENT_STATE, function(world, data)
    setServerState(world, data)
end)

onServerEventCallback(EVENT_COMMAND, function(world, data)
    if type(data) ~= "table" then return end

    local action = data.action
    if action == "status" then
        if data.state ~= nil then setServerState(world, data.state) end
        showStatus()
    elseif action == "mute" then
        muteTarget(data.uid, data.name)
    elseif action == "unmute" then
        if type(data.name) == "string" then unmuteByName(data.name) end
    elseif action == "list" then
        listMutes()
    end
end)
