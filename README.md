# State Emergency Network

<p align="center">
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.uk.md">Українська</a>
</p>

<p align="center">
  <img src="preview.png" alt="State Emergency Network" width="240">
</p>

<p align="center">
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3863207125"><img src="https://img.shields.io/badge/Steam_Workshop-Subscribe-2a475e?style=for-the-badge" alt="Steam Workshop: Subscribe"></a>
</p>

## Get a daily countdown to the power and water shut-off, plus weather forecasts and emergency warnings, on radio and TV.

Uuugh... humans... listen to radio...

## Also includes an original story.

Grrr... new station. State Emergency Network. Voice in box talk. Smell... delicious. No, wait. Smell USEFUL.

## What voice say

- **Weather.** Every morning, 8 AM. Also after power go. Rain... good. Rain hide our footsteps.
- **Countdown.** Every morning, 8 AM. How many days until power go. How many days until water go. We count too. We patient.
- **Reminder.** 8 PM, evening before lights go out or water stop. Fill bathtub. Wash well. Please.
- **Weather alert.** Any hour. Only when very bad storm or blizzard come. Human hide inside then. We know where.
- **Thing from sky.** Only with mod [Supplies4Us](https://steamcommunity.com/sharedfiles/filedetails/?id=3864607331). No have? Voice still say all other things. Thing fall down, voice say where in next full hour. And again 8 AM. Go look. We come too.
- **News.** What day it is. How bad it is. Is bad. Is very good.

## How human listen

- Radio: **100.0 MHz**. If other station already sit there, it move to next free one, and server log say where.
- TV: pick State Emergency Network, bottom of channel list. Old TVs too. We checked all houses.
- Turn volume UP. More. MORE. We like when volume up.

## Brain facts

- For Build 42 (42.23.0 or newer). Single player and multiplayer.
- Multiplayer: server and every human need mod. Bring friends. Bring many friends.
- Works in old saves.
- Countdown follow the real sandbox settings, also when admin change them.
- Voice speak English or Simplified Chinese, same as server language. Other languages hear English.
- Game's own emergency broadcast stay as it was. We no bite it.

Now go outside, human. Find radio. We wait... uuugh...

Me not zombie. But now you can see how studio work. Source code here: [github.com/swinzy/pz-state-emergency-network](https://github.com/swinzy/pz-state-emergency-network). Licence: [MIT](LICENSE). Pictures not. Pictures ours: [LICENSE-ARTWORK.md](LICENSE-ARTWORK.md).

---

## Development

- The frequency and hours are constants at the top of `42/media/lua/server/radio/StateEmergencyNetwork.lua`.
- The station's texts are in `42/media/StateEmergencyNetwork/<language>.txt` (UTF-8, `key=text`). Several lines with the same key are variants, and one is picked at random, except `attack`, whose lines are all aired in order. Missing keys fall back to English. **Spoilers inside.**
- Crashes come from the event `OnOpenSuppliesStarted` of [OpenSupplies](https://steamcommunity.com/sharedfiles/filedetails/?id=3864604039), when its `announce` is `"crash"`. Any story mod for OpenSupplies can use it, and this mod needs neither.
- The towns, and the distances for "near" and "far", are in `42/media/lua/server/radio/StateEmergencyNetworkPlaces.lua`. Places on other maps are only reported as far away.
- `lua tests/tv_channel_list.lua <game media folder>` checks the TV channel list against the game's own window code.

## Links

- [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3863207125)
- Workshop ID: `3863207125`
- Mod ID: `StateEmergencyNetwork`
