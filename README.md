# LosslessCut Extended CLI

A bash script that automates video cutting at multiple time intervals using [LosslessCut](https://github.com/mifi/lossless-cut). This tool creates a LosslessCut project file with your specified segments, allowing you to quickly cut videos without re-encoding.

> **⚠️ IMPORTANT**: This script requires [LosslessCut](https://github.com/mifi/lossless-cut) to be installed on your system. The script will not work without it. Download and install LosslessCut before using this tool.

## Features

- Cut videos at multiple time intervals in one command
- Lossless cutting (no quality loss or re-encoding)
- Support for various time formats (seconds, MM:SS, HH:MM:SS)
- Support for milliseconds precision
- Use `end` keyword to cut to the end of the video
- Interactive LosslessCut path configuration
- Automatic project file generation

## Prerequisites

### Required

- **LosslessCut** (REQUIRED): This script is a wrapper around LosslessCut and cannot function without it.
  - Download: [https://github.com/mifi/lossless-cut](https://github.com/mifi/lossless-cut)
  - GitHub: [mifi/lossless-cut](https://github.com/mifi/lossless-cut)
  - Available for macOS, Windows, and Linux
  - Install it before running this script

### Additional Requirements

- **ffprobe**: Required for video duration detection (usually comes with ffmpeg)
- **bash**: Unix shell (pre-installed on macOS/Linux)
- **bc**: Basic calculator for time calculations (pre-installed on most systems)

## Installation

1. Clone or download this repository
2. Make the script executable:
   ```bash
   chmod +x video_cutter.sh
   ```

## Usage

### Basic Syntax

```bash
./video_cutter.sh <input_video> <intervals> [output_prefix]
```

### Parameters

- `<input_video>`: Path to your video file
- `<intervals>`: Comma-separated list of time intervals (e.g., "0:30-0:45, 15:13-2:33:12")
- `[output_prefix]`: Optional custom prefix for output files (defaults to input filename)

### Time Format Examples

The script supports flexible time formats:

- **Seconds**: `30` (30 seconds)
- **Minutes:Seconds**: `1:30` (1 minute 30 seconds)
- **Hours:Minutes:Seconds**: `1:30:45` (1 hour 30 minutes 45 seconds)
- **With milliseconds**: `1:30.500` (1 minute 30.5 seconds)
- **End keyword**: `0:30-end` (from 30 seconds to end of video)

### Examples

#### Cut a single segment
```bash
./video_cutter.sh input.mp4 "0:30-0:45"
```
Cuts from 30 seconds to 45 seconds.

#### Cut multiple segments
```bash
./video_cutter.sh input.mp4 "0:30-0:45, 15:13-16:20, 1:00:00-1:05:30"
```
Cuts three segments at different times.

#### Cut from a point to the end
```bash
./video_cutter.sh input.mp4 "0:30-end"
```
Cuts from 30 seconds to the end of the video.

#### Use custom output prefix
```bash
./video_cutter.sh input.mp4 "0:30-0:45" my_custom_name
```
Output files will be named: `my_custom_name-001.mp4`, `my_custom_name-002.mp4`, etc.

#### Complex example with multiple formats
```bash
./video_cutter.sh footage.mp4 "30-45, 1:30-2:00, 15:30-end"
```
- Segment 1: 30s to 45s
- Segment 2: 1m30s to 2m00s
- Segment 3: 15m30s to end of video

## How It Works

1. **Validation**: The script checks for:
   - Input video file existence
   - LosslessCut installation (prompts for custom path if needed)
   - Valid time intervals

2. **Processing**:
   - Parses all time intervals
   - Converts times to seconds
   - Validates that end times are after start times
   - Detects video duration for "end" keyword support

3. **Project Generation**:
   - Creates a `.llc` project file with all segments
   - The project file is saved alongside the input video

4. **LosslessCut Launch**:
   - Opens LosslessCut with the generated project
   - All segments are pre-marked on the timeline

5. **Manual Export**:
   - You click "Export" in LosslessCut
   - Choose export settings
   - LosslessCut saves the segments losslessly

## Output Files

After exporting from LosslessCut, files are saved as:
```
input-001.mp4
input-002.mp4
input-003.mp4
...
```

Or with custom prefix:
```
custom_name-001.mp4
custom_name-002.mp4
...
```

## Troubleshooting

### LosslessCut not found

If the script can't find LosslessCut at the default path, it will prompt you to enter the correct path. Common locations:

- **macOS**: `/Applications/LosslessCut.app/Contents/MacOS/LosslessCut`
- **Linux**: `/usr/bin/losslesscut` or `/opt/LosslessCut/losslesscut`
- **Windows**: `C:\Program Files\LosslessCut\LosslessCut.exe`

### ffprobe not found

Install ffmpeg (which includes ffprobe):

- **macOS**: `brew install ffmpeg`
- **Linux**: `sudo apt install ffmpeg` or `sudo yum install ffmpeg`
- **Windows**: Download from [ffmpeg.org](https://ffmpeg.org/download.html)

### Invalid time format error

Make sure your time intervals follow one of these formats:
- `30` (seconds only)
- `1:30` (minutes:seconds)
- `1:30:45` (hours:minutes:seconds)
- Add `.500` for milliseconds

### Segment validation warnings

If you see "Skipping invalid interval", check that:
- End time is after start time
- Time format is correct
- No negative values

## Why Use This Script?

- **Speed**: Set up multiple cuts in seconds instead of manually marking each segment
- **Accuracy**: Use precise timestamps from your notes or subtitle files
- **Lossless**: No quality degradation or long re-encoding times
- **Batch Processing**: Cut multiple segments from the same video in one go
- **Flexibility**: Support for various time formats and the "end" keyword

## License

MIT License - Feel free to use and modify as needed.

## Contributing

Issues and pull requests are welcome!

## Credits

This script automates the workflow for [LosslessCut](https://github.com/mifi/lossless-cut) by Mikael Finstad.

**LosslessCut** is the core tool that performs all video cutting operations. This bash script simply provides a convenient command-line interface to generate LosslessCut project files with multiple segments. All credit for the actual video processing goes to the LosslessCut project.

- LosslessCut GitHub: [https://github.com/mifi/lossless-cut](https://github.com/mifi/lossless-cut)
- LosslessCut is required for this script to function
