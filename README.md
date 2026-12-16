# Azeroth Taxi Forever - Easy Summons & Portals

A World of Warcraft addon for **WoW Forever** (client 1.60.1): like a taxi, but in Azeroth.
Pick a place on the map, click once, and a warlock summons you there or a mage opens a portal. Far from a
battlemaster? A player standing at one queues you for a battleground. Hosts set their own price and earn gold;
any player can help with summons and get a share. Includes every dungeon and raid, the capitals, the
battlegrounds and the Cozy Sleeping Bag quest chain.

- Download: [CurseForge](https://www.curseforge.com/wow/addons/azeroth-taxi)
- Videos: [YouTube @AzerothTaxi](https://www.youtube.com/@AzerothTaxi)
- License: [MIT](LICENSE) - use it, fork it, continue it.

## Status

0.6.8 is the last big update from the original author (PanSamoZlo). The addon is complete and works; it is open
source so the community can keep it alive. Pull requests and forks are welcome.

## How it works

- **Network:** hidden addon messages over the custom channel `AzerothTaxiNet` and whispers (prefix `AzerothTaxi`,
  protocol `AT1`, fields separated by `;`). Nothing is ever posted to public chat; the player presses Enter on
  every chat line the addon prepares.
- **Your side only:** every status carries faction and realm (`GetRealmID()`), because custom channels reach every
  ruleset of the region.
- **Rules code:** `AT.RulesCode()` in `Config.lua` hashes a few constants; copies with another code ignore each
  other's offers. Do not change those constants unless every player updates.
- **Prices:** no limits since 0.6.8; the suggested price is the median of what other taxis asked in 14 days.

## Files

| File | What it holds |
|---|---|
| `Config.lua` | Economy and tuning, `DEV_BUILD` (keep `false` in releases) |
| `Locale.lua`, `Locales/` | Translations (de, fr, es, it, pt, ru, pl) and the language picker |
| `Core.lua` | Network protocol, rides, hosting, helpers, payments, ratings, journal |
| `MainFrame.lua` | The main window: map, list, host tab, ratings, earnings, network status |
| `BgQueue.lua` | Battleground queue rides: a player at a battlemaster group-queues you, you tip by mail |
| `AskNearby.lua` | "Ask a player nearby": a warlock invites helpers without the addon, one whisper per click |
| `UI.lua` | The ride bar, mini bar, options pages |
| `Welcome.lua` | Welcome screen, roles, "How it works" guides |
| `Beacon.lua` | The light above taxi drivers (nameplates) |
| `Skin.lua`, `Errors.lua`, `Data.lua` | Look, error log, stops |

## Translating

Every text goes through `AT.L["English text"]`. Add or fix a translation in `Locales/Locale_<code>.lua`;
missing keys fall back to English.

## Releasing

1. Bump `## Version` in `AzerothTaxi.toc`.
2. Set `DEV_BUILD = false` in `Config.lua`.
3. Zip the `AzerothTaxi` folder and upload it to CurseForge.

## Rules the addon keeps

No protected actions without a click, no automatic public chat, no mass whispers, no commission. Payment is a
normal trade the player accepts.
