# App::MonitorManager

A Raku-based monitor configuration manager using xrandr for Linux systems.

## Features

- **List displays**: Show connected displays and their available modes via popup notifications and console output
- **Refresh configuration**: Restart display configuration to fix connection issues  
- **Multi-monitor setup**: Configure displays side-by-side at their native resolutions
- **Mirror displays**: Set up mirrored displays using the largest common resolution available to all displays
- **Single display mode**: Use only one display (prioritizes laptop displays)
- **DPI optimization**: Automatically detect and optimize DPI settings for high-resolution displays

## Installation

1. Clone or copy this project to your local machine
2. Make sure you have `raku` and `xrandr` installed on your system
3. Install `notify-send` (usually part of `libnotify-bin` or `libnotify` package) for desktop notifications
4. Make the script executable: `chmod +x bin/monitor-manager.raku`

## Usage

```bash
# Show usage help
./bin/monitor-manager.raku

# List all connected displays and their information  
./bin/monitor-manager.raku list

# Refresh the current monitor configuration
./bin/monitor-manager.raku refresh

# Set up multi-monitor split configuration (each at native resolution)
./bin/monitor-manager.raku multi

# Set up mirrored display configuration  
./bin/monitor-manager.raku mirror

# Set up single display configuration (laptop display primary)
./bin/monitor-manager.raku mono

# Analyze current DPI settings and get optimization recommendations
./bin/monitor-manager.raku dpi

# Apply automatic DPI optimization based on detected display characteristics
./bin/monitor-manager.raku dpi apply

# Apply specific DPI setting manually
./bin/monitor-manager.raku dpi apply 144
```

## Requirements

- **Raku**: Version 6.d or later
- **xrandr**: X RandR extension command-line tool
- **notify-send**: For desktop notifications (optional but recommended)

## How It Works

The application uses `xrandr` to:
1. Query connected displays and their available modes
2. Parse display information including resolution, position, and capabilities
3. Execute `xrandr` commands to configure displays according to the selected mode

### Display Modes

- **list**: Parses `xrandr --query` output and shows display information
- **refresh**: Runs `xrandr --auto` to refresh all displays
- **multi**: Places displays side-by-side at their preferred resolutions
- **mirror**: Sets all displays to the largest common resolution (shared by all displays) at position 0x0, with fallback to lowest resolution if no common resolution found
- **mono**: Turns off all displays except the primary one (prefers laptop displays)
- **dpi**: Analyzes connected displays and provides DPI optimization recommendations based on physical dimensions and resolution
- **dpi apply**: Applies optimal DPI settings automatically or accepts manual DPI specification

## Project Structure

```
App::MonitorManager/
├── bin/
│   └── monitor-manager.raku      # Main executable script
├── lib/
│   └── App/
│       └── MonitorManager/
│           └── Monitor.rakumod   # Core module with xrandr interaction
├── META6.json                    # Project metadata and dependencies
└── README.md                     # This documentation
```

## Development

The core functionality is contained in the `App::MonitorManager::Monitor` module, which provides:

- `Display` class for representing monitor information (including physical dimensions and calculated DPI)
- Functions for querying display status (`get-displays`, `get-connected-displays`, etc.)
- Functions for configuring displays (`set-multi-monitor-config`, `set-mirror-config`, etc.)
- DPI calculation and optimization functions (`calculate-display-dpi`, `get-dpi-optimization-info`, `apply-dpi-optimization`)
- Notification support via `send-notification`

## License

Artistic License 2.0

## Contributing

Feel free to submit issues, feature requests, or pull requests to improve the functionality.
