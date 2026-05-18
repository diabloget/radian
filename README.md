# Radian

Gaming sensitivity calibration tool for Linux.

Radian helps gamers match their mouse sensitivity across different games by measuring the raw mouse counts needed for a complete 360-degree rotation, allowing you to maintain consistent aim across any game.

![Project Showcase](./docs/main.png)

## Why Radian exists?

If you play shooters often and you come from Windows, there is a fair chance you know Kovaaks the Aim Trainer. While not so known, Kovaaks also developed Sensitivity Matcher which is essentially what Radian tries to port to Linux. While Radian is slighty simpler, the main functionality is there. :)

Unlike other Linux tools or the original C++ prototype of Radian, this application **does not** require root privileges, `sudo`, or adding your user to dangerous system groups like `input`.

## How It Works

Radian runs fully sandboxed and talks to the host system through two XDG Desktop Portals over D-Bus. For keyboard shortcuts, it registers named actions with `org.freedesktop.portal.GlobalShortcuts`, which means that the compositor handles the actual key listening, so Radian never touches your keyboard input. For mouse movement, it opens a virtual channel via `org.freedesktop.portal.RemoteDesktop`, which your desktop environment explicitly asks you to authorize on first launch. Once approved, Radian can only emit horizontal relative motion and nothing else.

This means no `/dev/input` access, no `/dev/uinput` groups, no root. Just standard portal calls that any sandboxed Linux app is supposed to use.

## Features

* Test 360-degree rotations with a single keypress
* Fine-tune sensitivity with keyboard shortcuts while in game
* Save and manage multiple sensitivity profiles
* Customizable hotkeys
* No root required
* No raw keyboard access
* No `/dev/input/eventX` access
* No `/dev/uinput` access

## Installation

### Flatpak (Recommended)

Radian is designed to run fully sandboxed. You can install it via Flathub:

```bash
flatpak install flathub io.github.diabloget.radian
```

### AppImage

Download the latest `.AppImage` from the [Releases](https://github.com/diabloget/radian/releases) page, make it executable, and run it:

```bash
chmod +x Radian-*.AppImage
./Radian-*.AppImage
```

The AppImage bundles Ruby and all required gems — no system dependencies needed.

### Manual Run (Flatpak Local Build)

If you have the source files and want to test the Flatpak build locally:

```bash
# Install flatpak-builder and runtimes
flatpak-builder --user --install --force-clean \
  --install-deps-from=flathub \
  build-dir io.github.diabloget.radian.yml

# Run the app
flatpak run io.github.diabloget.radian
```

## Usage

### Quick Start

1. Launch Radian
2. Start your game
3. Press **Alt+R** to test a 360° rotation (default keybind)
4. Adjust with **Alt+E** (increase) / **Alt+Q** (decrease) until you get exactly 360°
5. Save the profile with your game name
6. Use the raw count value to match sensitivity across other games

### Default Controls

* **Alt+R** — Test 360° rotation
* **Alt+E** — Increase (+50 counts)
* **Alt+Q** — Decrease (-50 counts)
* **Alt+D** — Fine tune up (+1 count)
* **Alt+A** — Fine tune down (-1 count)
* **Alt+C** — Cancel movement

All keybinds can be customized through your Desktop Environment's Keyboard Shortcuts settings.

## Configuration

Radian follows the XDG Base Directory Specification for configuration storage.

* **Flatpak config location**:
  `~/.var/app/io.github.diabloget.radian/config/radian/`
* **Native config location**:
  `~/.config/radian/`

## Building from Source (Native Development)

If you wish to develop or run Radian outside of Flatpak, you need Ruby and the GObject Introspection bindings for GTK4.

### Dependencies

#### Ubuntu/Debian

```bash
sudo apt install ruby ruby-dev libgtk-4-dev \
                 libgirepository1.0-dev gobject-introspection
```

#### Fedora

```bash
sudo dnf install ruby ruby-devel gtk4-devel \
                 gobject-introspection-devel
```

#### Arch Linux

```bash
sudo pacman -S ruby gtk4 gobject-introspection
```

## Running the App

Clone the repository and install the required gems:

```bash
bundle install
```

Run the application binary:

```bash
ruby bin/radian
```

## Building the AppImage

The build script compiles Ruby from source and bundles everything into a portable AppImage. Run it from the project root:

```bash
bash build-appimage.sh
```

This will:
1. Download and compile Ruby into the AppDir
2. Install all gems (`ruby-dbus`, `gtk4`, `rexml`) isolated inside the AppDir
3. Bundle the app source
4. Package everything into `Radian-<version>-x86_64.AppImage`

The `appimage-build/` directory and any `.AppImage` files are gitignored — only the script is tracked.

## Security & Privacy

* **Fully offline**: Radian does not have any internet connection capabilities.
* **Zero-Trust Input**: No raw keylogging, no root required.
* **Open Source**: The whole code is within the GitHub repo.

## Built With

* **Ruby** - Main programming language
* **GTK4 & GObject Introspection** - Native Wayland GUI
* **ruby-dbus** - D-Bus protocol implementation for proper portal communication
* **XDG Desktop Portals** - Secure Linux application sandboxing

## Contributing

This is a personal project, but contributions are welcome! Feel free to:

* Report bugs via Issues
* Submit pull requests with fixes or improvements
* Suggest features

All contributors will be credited here.

## Authors

* **Diabloget** - *Initial Work* - GitHub: `diabloget`

## License

This project is licensed under the GNU GPLv3 License - see the `LICENSE` file for details.

## Acknowledgments

* Inspired by Kovaak's Sensitivity Matcher
* Built with the idea of bringing missing Windows utilities to Linux users
