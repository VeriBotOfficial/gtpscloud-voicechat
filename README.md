# Voice Talk

Push-to-talk voice chat for GTPS Cloud servers, built on GrowBuildo's client voice API.

Players hold the **TALK** button in the world side menu to talk. The server script adds proximity range, channels, role access, per-world rules, and the `/voice`, `/vmute`, `/vunmute`, and `/vmutes` commands.

## What's included

| File | What it does |
| --- | --- |
| `ui/RightMenuPanel.rml` | The full world side-menu file with the button added and the red unread-chat badge removed. Use this if you don't want to edit your existing file. |
| `ui/voice-button.snippet.rml` | Just the **TALK** button, for pasting into an existing `RightMenuPanel.rml`. |
| `client/voice-talk.lua` | GrowBuildo client script: push-to-talk, microphone permission help, speaking bubble, local mute actions, and status display. |
| `server/voice-talk.lua` | GTPS Cloud server script: default range and channel, role allow/block lists, per-world overrides, and the chat commands. |

## Setup

### 1. Add the HUD button

1. Open **GrowBuildo Assets** and edit `UI/WorldUI/RightMenuPanel.rml`.
2. Find the `main_buttons` container and paste the `<div ...>` from `ui/voice-button.snippet.rml` inside it.
3. Save the asset.

If you can't or don't want to edit the file, replace the whole `UI/WorldUI/RightMenuPanel.rml` with `ui/RightMenuPanel.rml` instead. That copy also removes the red unread-chat badge by deleting the `notification_circle` element inside `CHAT`.

### 2. Add the client script

1. Open **GrowBuildo Scripts** and create a script named `voice-talk`.
2. Paste the contents of `client/voice-talk.lua`.
3. Enable the script.

### 3. Add the server script (required for commands)

1. Open **GTPS Cloud → Lua Scripts** and create a script named `voice-talk`.
2. Paste the contents of `server/voice-talk.lua`.
3. Enable the script.

Skipping this step still lets voice use the game's defaults, but the chat commands and server voice rules will not be registered.

### 4. Test it

1. Fully close and reopen GrowBuildo, then join a world.
2. Hold **TALK** once and approve the microphone prompt.
3. Hold it again to talk. The button shows **LIVE** while held. Release to stop.

> Voice uses GrowBuildo's native app and is unavailable in the browser version of GrowBuildo.

## Commands

These are registered and handled by `server/voice-talk.lua`. Install and enable the server script or the commands will not exist. The commands are available to everyone by default, so no role is required.

| Command | What it does |
| --- | --- |
| `/voice` | Shows help, your voice channel and range, and microphone state. |
| `/vmute <player>` | Mutes a player in voice chat for you only. |
| `/vunmute <player>` | Unmutes a player in voice chat for you. Works by name even if they left the world. |
| `/vmutes` | Lists the players you muted. |

Mutes are saved on each player's device, and playback volume is applied locally. The server only tells your client which player to mute or unmute; other players never see your mute list.

## Configure the server

Edit `CONFIG` at the top of `server/voice-talk.lua`, then reload the script.

| Setting | Default | Notes |
| --- | --- | --- |
| `enabled` | `true` | Master switch. `false` turns voice off for everyone. |
| `defaultChannel` | `0` | `0` to `2147483647`. Players must share a world and channel to hear each other. |
| `defaultRange` | `20` | Tiles, `0` to `4096`. `0` means the whole world. The shorter nonzero range wins. |
| `allowedRoles` | `{}` | Empty means everyone. Otherwise only players with one of these role IDs can talk. |
| `blockedRoles` | `{}` | Players with these role IDs can never talk. Blocked wins over allowed. |
| `worlds` | `{}` | Per-world overrides. World names are case-insensitive. |

Example:

```lua
local CONFIG = {
    enabled = true,
    defaultChannel = 0,
    defaultRange = 20,
    allowedRoles = { 1, 2, 3 }, -- use your server's role IDs
    blockedRoles = { 5 },
    worlds = {
        ["LOBBY"] = { range = 0 },          -- whole-world voice
        ["QUIETZONE"] = { enabled = false },
        ["EVENT"] = { channel = 2, range = 40 },
    },
}
```

How access is decided, in order:

1. `enabled = false` turns voice off for everyone (`server`).
2. A world's `enabled = false` turns voice off there (`world`).
3. `blockedRoles` and `allowedRoles` decide who may talk (`role`).

If voice is off, the client shows the matching message on the button press and in `/voice`.

## Configure the client

Edit `CONFIG` at the top of `client/voice-talk.lua`, then restart GrowBuildo. Client scripts run on each player's device when they log in, so you do not need to send files to players.

| Setting | Default | Notes |
| --- | --- | --- |
| `button` | `"voice_button"` | Must match the button `id` in `RightMenuPanel.rml`. |
| `idleText` | `"TALK"` | Button text while not held. |
| `idleColor` | `"#2F86B3"` | Button color while not held. |
| `talkingText` | `"LIVE"` | Button text shown while you hold it. |
| `talkingColor` | `"#2E9E5B"` | Button color while you hold it. |
| `microphoneGain` | `4` | `1` to `4`. `4` is the loudest. |
| `playbackVolume` | `1` | `0` to `1` for other players' voices. `1` is the loudest. |
| `rememberMutes` | `true` | Keep local mutes after reconnecting. |
| `bubble` | style table | Speaking icon above players. Set `bubble = false` to hide it. |

The client `TEXT` table holds the voice and local mute messages. The server `TEXT` table holds command usage and lookup errors, so reword both if you translate them.

Event names (`voice_talk:hello`, `voice_talk:state`, `voice_talk:command`) must match in both scripts. If you rename them, change both files.

## Troubleshooting

- **The button is missing.** Make sure the `<div>` is inside `main_buttons` in `UI/WorldUI/RightMenuPanel.rml`, save it, and fully restart GrowBuildo.
- **The TALK text is missing.** GrowBuildo's RML does not render text inside a `display: flex` element. Keep the button styled as a block with `text-align: center` and `line-height: 76dp`, as in the included RML and snippet.
- **Red boxes while holding TALK.** GrowBuildo itself draws two native voice indicators: a small badge above the voice control while pressed and a `MIC ON - Release` banner at the top center while transmitting. In the current GrowBuildo build those draw as solid red rectangles with no visible label. They come from the app, not from this package, and cannot be styled or disabled from RML or Lua; the TALK button itself contains no red color.
- **The button clicks but nothing happens.** Type `/voice` in chat. If the script does not reply, make sure `server/voice-talk.lua` is enabled under **GTPS Cloud → Lua Scripts** and `client/voice-talk.lua` is enabled under **GrowBuildo Scripts**, then reload/restart both.
- **Voice doesn't start on the first press.** It is asking for microphone access. Approve the prompt, then hold the button again.
- **Microphone blocked.** Allow microphone access for GrowBuildo in your device settings, then reconnect.
- **Still too quiet.** `microphoneGain` and `playbackVolume` are already at their maximums. Raise GrowBuildo's volume in your device settings too.
- **"Voice chat is turned off..."** Check `CONFIG.enabled`, the world override, `allowedRoles`, and `blockedRoles` in the server script. `/voice` shows the reason the client received.
- **Nobody hears you.** Both players need to be in the same world and channel, within range, with the client script enabled. If you use the server script, make sure it is enabled too.
- **Older client build.** Voice Chat needs a GrowBuildo build that includes the 2026-12-31 GrowBuildo Scripting Update.