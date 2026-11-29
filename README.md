# LineXinBar

**A console-style Linux desktop for your games, apps and media.**

LineXinBar pairs a lightweight Wayland compositor with a controller-friendly
launcher. Browse your library, open desktop apps and switch between screens
from one interface, using a gamepad, keyboard or mouse.

[Get started](#get-started) · [Documentation](docs/index.md) · [Report a bug](https://github.com/Petexy/LineXinBar/issues)

![LineXinBar’s Games column with Steam and RetroArch on the purple desktop](docs/screenshots/desktop.png)

## Why LineXinBar?

- **A desktop you can use from the couch.** Browse apps, music, videos and
  pictures with a controller, with an on-screen keyboard when you need to type.
- **Your games in one place.** Browse your Steam library and launch games through
  Steam, with optional integrations for your Epic Games library (through Heroic
  Games Launcher), for your own console games (through RetroArch), for
  PlayStation 3 games (through RPCS3) and for Windows games that did not come
  from Steam (through Proton).
- **Multiple displays, independently.** Each screen runs at its own resolution
  and refresh rate, with controls for moving between them.
- **A guide a button away.** Switch apps, adjust volume and brightness, or get
  back to the launcher with the controller’s guide button or the Super key.
- **Make it yours.** Choose an accent, theme and wallpaper, including animated
  wallpapers, and configure displays and sound from Settings.
- **Desktop essentials included.** File browsing, screenshots, screen sharing
  and system updates live alongside your apps.

## Screenshots

| Desktop settings | Guide and quick settings |
| --- | --- |
| ![LineXinBar’s Settings column](docs/screenshots/settings.png) | ![LineXinBar’s guide with quick controls](docs/screenshots/guide.png) |

Captured from a nested session of the project’s local release build.
[View full-size screenshots](docs/screenshots/gallery.md).

## Get started

LineXinBar runs on Linux, and needs a working graphics driver. It also expects
**systemd-logind or seatd**. You can try it in a window on top of the desktop
you already use, without setting any of that up.

**Install a package.** Build recipes are included for
[Arch Linux, Debian/Ubuntu, Fedora and Nix/NixOS](docs/packaging.md). Build one,
install it, and pick **LineXinBar** in your display manager, the login screen
where you choose a session.

**Or let a script do it.** `scripts/install.sh` builds and installs everything
for you in Debian-based, Fedora-based, Arch-based and NixOS distros:

```sh
./scripts/install.sh
```

Then pick **LineXinBar** in your display manager, the login screen where you
choose a session.

**Just want a look?** Install Rust **1.89 or newer** and
[what it needs to build](docs/getting-started.md#building), then run:

```sh
./scripts/run-nested.sh
```

That builds the project and opens LineXinBar in a window, leaving your current
desktop untouched. To build it without opening it:

```sh
cargo build --release --locked
```

[Getting started](docs/getting-started.md) has more detail on all the packages
and everything else.

## Basic controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Browse | Arrow keys | D-pad / left stick |
| Select | Enter | Bottom face button |
| Open the guide | Super / Windows key | Guide / Home button |
| Take a screenshot | Print Screen | Guide + right bumper |
| Quit the session | Ctrl+Alt+Backspace | Guide → power menu → Log out |

[All controls](docs/controls.md) · [Configuration](docs/configuration.md)

## Project status

LineXinBar is in **early development**. Hardware testing has primarily covered
one AMD GPU with two displays; other GPU vendors and multi-GPU setups need more
validation. Steam games require Valve’s Steam client, and the Epic Games,
RetroArch, PlayStation 3 and Windows Apps integrations are optional packages. See [known limitations](docs/overview.md#not-implemented)
before relying on it as your daily desktop.

## Learn more and contribute

The [documentation index](docs/index.md) covers setup, Steam, Epic Games, RetroArch, PlayStation 3,
Windows Apps, settings, desktop features and the technical reference. Bug reports, hardware
testing, translations and code contributions are welcome. When reporting a
problem, include your distribution, GPU, how you started LineXinBar and relevant
logs.

Licensed under [GPL-3.0-only](LICENSE).
