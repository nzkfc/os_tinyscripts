# os_tinyscripts

Small, independent scripts for ZexM servers running the ZEX framework, bundled in one resource.

Author: nzkfc. Version: 1.0.0.

## Requirements

- `zexframework`
- `zex_interact`

## Install

1. Put the `os_tinyscripts` folder in your resources.
2. Add `ensure os_tinyscripts` to `server.cfg` (or ensure the category folder it is in).
3. Change settings in `config.lua`. Text is in `locales/en.lua`.

Each script has its own `enabled` setting in `config.lua`.

## Server settings (`config.cfg`)

ZexM keeps some game functions off until the server owner turns them on. Without these lines the scripts still load, but the features below do nothing or only partly work. Add the ones you want to `config.cfg`, then restart the server:

```cfg
set 6m_voiture_script 1
set 6m_animations 1
set 6m_natives_joueur 1
set 6m_attache_personnage 1

# Read the warning below before turning this on
set 6m_natives_jeu 1
```

| Setting | Script | What it turns on |
|---|---|---|
| `6m_voiture_script` | Vehicle menu | Headlights, high beam, indicators and hazards. Also headlights going off when you get out, and getting out with them left on. |
| `6m_animations` | Vehicle push | The pushing animation. Without it you can still push, but your character does not play the pose. |
| `6m_natives_joueur` | Seatbelt | Your character going limp when the script throws you out in a crash. Without it you are still thrown out. |
| `6m_attache_personnage` | Vehicle push | Holding your character against the vehicle. Without it, pushing stops with "Could not grab the vehicle". |
| `6m_natives_jeu` | Vehicle menu, seatbelt, vehicle push | The interior light. Extra protection that helps keep a belted player in the seat, and passing through your own vehicle when thrown out. Releasing the handbrake of a pushed vehicle. |

> **Warning: `6m_natives_jeu` may close the game.** It turns on 193 game functions at once, and ZexM says none of them has been played yet and one of them may close the game. Try it on a test server first, and do not use it on an open server yet. If games start closing, set it to `0`. You lose only the features in its row above.

These settings apply to the whole server, not only to `os_tinyscripts`.

## Vehicle push (`Config.VehiclePush`)

- Push a vehicle from the front or the back.
- Aim at the front or back with Alt and choose **Push Vehicle**, or press **G** on foot.
- Steer while pushing. Speed, acceleration, distance and blocked vehicle classes are configurable.

## Vehicle blacklist (`Config.VehicleBlacklist`)

- Removes listed models that the game spawns in the world.
- Shared (networked) vehicles and the one you are sitting in are left alone.
- Add or remove model names in `config.lua`.

## Seatbelt (`Config.Seatbelt`)

- **J** puts the belt on or takes it off, with a click sound.
- An icon above the speedometer shows green (on) or red (off).
- A hard crash without a belt throws you out of the vehicle and hurts you. Ejection can be turned off.
- A hard crash with a belt keeps you in, or puts you back, with lighter damage.

## Vehicle menu (`Config.VehicleMenu`)

Press **G** in a vehicle to open a top-down control panel. Press **G** or **Escape** to close it. Set `toggle = false` for hold-to-open.

- Engine start/stop
- Doors, hood and trunk
- Windows, one at a time or all together
- Interior light
- Headlights: on, high beam, off
- Left and right indicators, and hazards
- Get out and leave the engine running
- Get out with the headlights left on

Passengers can be limited to their own door and window (`passengersOwnOnly`). Rear buttons are greyed out on vehicles without rear doors.

### Seat moving is disabled

The four seat buttons show **Coming Soon**. Seat moving stays disabled until I figure out how to switch seats without it forcing you out or back to the driver's seat.

## Known limitations

- ZexM is still adding GTA 6 functions, so some features may only partly work.
- Hazards are a workaround: only one indicator side stays on at a time, so the script swaps between them quickly and they may flicker.
- High beam drops to normal beam when nobody is in the driver's seat.
- Headlights and indicators are set in your own game, so other players may not see them.
- Vehicle classes are not reported by ZexM yet, so `blockedClasses` has no effect.
- The mouse can still turn the game camera behind the menu when `toggle = false`.

## Credits

The seatbelt sounds come from `qbx_seatbelt`, which is licensed under GPL-3.0.

## Licence

Free to use and share, never to be sold. See [LICENSE](LICENSE). The seatbelt sounds are not covered by it.
