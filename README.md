<div align="center">

# VHOLUME CS 1.6 Knife Mod

**English** | [🇷🇺 Русский](README.ru.md)

The CS 1.6 knife in VHOLUME, with the original animations and sounds.

**[Download](https://github.com/enwulf/VHOLUME-Knife-Mod/releases/latest)** · [Installation](#installation) · [Controls](#controls)

![CS 1.6 knife in VHOLUME](docs/images/knife.gif)

</div>

The mod is visual only: the knife deals no damage, and other players don't see it.

## Installation

1. Download [VHOLUME-Knife-Mod.zip](https://github.com/enwulf/VHOLUME-Knife-Mod/releases/latest/download/VHOLUME-Knife-Mod.zip) and extract it anywhere.
2. Open `INSTALL.cmd` and press **Install**.
3. Start the game and load a level. **F7** opens the mod's menu.

<img src="docs/images/installer.png" width="360" alt="Installer window">

### The knife is gone after a game update

Open `INSTALL.cmd` again and press **Install**. There is nothing to download.

<details>
<summary><strong>Something doesn't work</strong></summary>

- **Windows warns about the file.** It does so for any downloaded script. Click "More info", then "Run anyway". All the code is in this repository.
- **"Extract the whole ZIP first".** The file was started from inside the ZIP. Extract it and start it from there.
- **"Game not found".** Press **Change** and choose the VHOLUME folder. In Steam, **VHOLUME > Manage > Browse local files** shows where it is.
- **"Another mod was installed after the knife".** In Steam, open **VHOLUME > Properties > Installed Files**, verify the game files and install your mods again.
- **The menu doesn't open.** It works only in a level, not in the main menu or on pause.

</details>

## Controls

| Key | Action |
| --- | --- |
| Left mouse button | Slash |
| Right mouse button | Stab |
| F7 | Menu |

To rebind keys, edit `%LOCALAPPDATA%\VHOLUME\Saved\VholumeKnife.ini` and restart the game.

## Settings

![F7 menu](docs/images/menu-crop.png)

Native uses the game's lighting, GoldSrc recreates the CS 1.6 look:

![Native lighting on the left, GoldSrc on the right](docs/images/lighting.png)

## Uninstall

Open `INSTALL.cmd` and press **Uninstall**.

## How it works

The knife is written in AngelScript, like VHOLUME itself. The installer adds the compiled scripts to the game's script file and keeps a copy of the original. Nothing else runs along with the game.

| Folder | Contents |
| --- | --- |
| `script` | The knife, its menu and settings |
| `installer` | Install and uninstall |
| `unreal` | Model, animations, sounds and materials |

`build.ps1` builds everything, `test.ps1` checks the installer. They need Unreal Engine 5.4 and the game, and find their folders themselves.
