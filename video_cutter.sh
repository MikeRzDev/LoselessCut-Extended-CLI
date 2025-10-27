#!/bin/bash

# Video Multi-Interval Cutter using LosslessCut
# Usage: ./video_cutter.sh input.mp4 "0:30-0:45, 15:13-end" [output_prefix]

# Configuration
LOSSLESSCUT_PATH="/Applications/LosslessCut.app/Contents/MacOS/LosslessCut"

# Parse arguments
INPUT_VIDEO=""
INTERVALS=""
OUTPUT_PREFIX_ARG=""

for arg in "$@"; do
    if [ -z "$INPUT_VIDEO" ]; then
        INPUT_VIDEO="$arg"
    elif [ -z "$INTERVALS" ]; then
        INTERVALS="$arg"
    elif [ -z "$OUTPUT_PREFIX_ARG" ]; then
        OUTPUT_PREFIX_ARG="$arg"
    fi
done

if [ -z "$INPUT_VIDEO" ] || [ -z "$INTERVALS" ]; then
    echo "Usage: $0 <input_video> <intervals> [output_prefix]"
    echo ""
    echo "This script uses LosslessCut for lossless video cutting."
    echo "It will create segment markers and open LosslessCut for you."
    echo "You then manually click 'Export' to save the segments."
    echo ""
    echo "Examples:"
    echo "  $0 input.mp4 \"0:30-0:45, 15:13-2:33:12\""
    echo "  $0 input.mp4 \"0:30-end\" (cuts from 30 sec to end of video)"
    echo "  $0 input.mp4 \"0:30-0:45\" custom_name"
    exit 1
fi

# Check if input file exists
if [ ! -f "$INPUT_VIDEO" ]; then
    echo "Error: Input file '$INPUT_VIDEO' not found!"
    exit 1
fi

# Check if LosslessCut is installed
if [ ! -f "$LOSSLESSCUT_PATH" ]; then
    echo "Warning: LosslessCut not found at default path:"
    echo "  $LOSSLESSCUT_PATH"
    echo ""
    echo "Please provide the full path to your LosslessCut installation."
    echo "Common locations:"
    echo "  • macOS: /Applications/LosslessCut.app/Contents/MacOS/LosslessCut"
    echo "  • Linux: /usr/bin/losslesscut or /opt/LosslessCut/losslesscut"
    echo "  • Windows: C:\\Program Files\\LosslessCut\\LosslessCut.exe"
    echo ""
    echo "If not installed, download from: https://github.com/mifi/lossless-cut"
    echo ""
    read -p "Enter LosslessCut path (or press Enter to exit): " CUSTOM_PATH

    # Trim whitespace
    CUSTOM_PATH=$(echo "$CUSTOM_PATH" | xargs)

    # Check if user provided a path
    if [ -z "$CUSTOM_PATH" ]; then
        echo ""
        echo "Error: A valid LosslessCut path is required to continue."
        echo "Please install LosslessCut and run this script again."
        exit 1
    fi

    # Validate the custom path
    if [ ! -f "$CUSTOM_PATH" ]; then
        echo ""
        echo "Error: LosslessCut not found at provided path:"
        echo "  $CUSTOM_PATH"
        echo ""
        echo "A valid LosslessCut path is required to continue."
        exit 1
    fi

    # Use the custom path
    LOSSLESSCUT_PATH="$CUSTOM_PATH"
    echo ""
    echo "✓ LosslessCut found at: $LOSSLESSCUT_PATH"
    echo ""
fi

# Get absolute path of input video
INPUT_VIDEO_ABS=$(cd "$(dirname "$INPUT_VIDEO")" && pwd)/$(basename "$INPUT_VIDEO")
INPUT_DIR=$(dirname "$INPUT_VIDEO_ABS")
INPUT_BASENAME=$(basename "$INPUT_VIDEO_ABS")

# Get file extension and basename
EXTENSION="${INPUT_VIDEO##*.}"
BASENAME=$(basename "$INPUT_VIDEO" ".$EXTENSION")

# Set output prefix (default to basename)
OUTPUT_PREFIX="${OUTPUT_PREFIX_ARG:-${BASENAME}}"

echo "╔════════════════════════════════════════════════════════════╗"
echo "║        LosslessCut Video Cutter - Automated Workflow       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "Input video: $INPUT_VIDEO"
echo "Processing intervals: $INTERVALS"
echo "Output prefix: $OUTPUT_PREFIX"
echo ""

# Function to normalize time format to seconds
normalize_time_to_seconds() {
    local time="$1"

    # Remove spaces
    time=$(echo "$time" | tr -d ' ')

    # Extract milliseconds if present
    local milliseconds="0"
    if [[ "$time" == *.* ]]; then
        milliseconds=$(echo "0.$(echo "$time" | cut -d'.' -f2)" | bc -l)
        time=$(echo "$time" | cut -d'.' -f1)
    fi

    # Count colons to determine format
    local colon_count=$(echo "$time" | tr -cd ':' | wc -c | tr -d ' ')

    local seconds
    case $colon_count in
        0)
            # Just seconds (e.g., "30" or "90")
            seconds="$time"
            ;;
        1)
            # MM:SS format (e.g., "1:30")
            IFS=':' read -r min sec <<< "$time"
            seconds=$((10#$min * 60 + 10#$sec))
            ;;
        2)
            # HH:MM:SS format (e.g., "1:30:45")
            IFS=':' read -r hour min sec <<< "$time"
            seconds=$((10#$hour * 3600 + 10#$min * 60 + 10#$sec))
            ;;
        *)
            echo "Error: Invalid time format '$time'"
            exit 1
            ;;
    esac

    # Add milliseconds
    echo "$seconds + $milliseconds" | bc -l
}

# Get video duration in seconds
get_video_duration() {
    ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$1" 2>/dev/null
}

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 1: Parsing intervals and generating LosslessCut project"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Get video duration for "end" handling
VIDEO_DURATION=$(get_video_duration "$INPUT_VIDEO_ABS")

if [ -z "$VIDEO_DURATION" ] || [ "$VIDEO_DURATION" = "N/A" ]; then
    echo "Warning: Could not determine video duration. 'end' keyword may not work correctly."
    VIDEO_DURATION="999999"  # Fallback large number
fi

echo "Video duration: ${VIDEO_DURATION}s"
echo ""

# Parse intervals and build cutSegments array
CUT_SEGMENTS=""
SEGMENT_COUNT=0

# Split intervals by comma
IFS=',' read -ra INTERVAL_ARRAY <<< "$INTERVALS"

for interval in "${INTERVAL_ARRAY[@]}"; do
    # Remove spaces and brackets
    interval=$(echo "$interval" | tr -d '[] ')

    # Skip empty intervals
    if [ -z "$interval" ]; then
        continue
    fi

    # Split by dash to get start and end
    IFS='-' read -r start_time end_time <<< "$interval"

    # Normalize start time to seconds
    start_seconds=$(normalize_time_to_seconds "$start_time")

    # Check if end_time is "end" (case-insensitive)
    end_time_lower=$(echo "$end_time" | tr '[:upper:]' '[:lower:]' | tr -d ' ')

    if [ "$end_time_lower" = "end" ]; then
        end_seconds="$VIDEO_DURATION"
    else
        end_seconds=$(normalize_time_to_seconds "$end_time")
    fi

    # Validate that end time is after start time
    if (( $(echo "$end_seconds <= $start_seconds" | bc -l) )); then
        echo "⚠ Warning: Skipping invalid interval '$interval' (end time <= start time)"
        continue
    fi

    # Add to segments array (with proper formatting)
    if [ -n "$CUT_SEGMENTS" ]; then
        CUT_SEGMENTS="${CUT_SEGMENTS},"
    fi

    CUT_SEGMENTS="${CUT_SEGMENTS}
    { start: ${start_seconds}, end: ${end_seconds}, name: 'Segment $((SEGMENT_COUNT + 1))' }"

    echo "✓ Segment $((SEGMENT_COUNT + 1)): ${start_time} → ${end_time} (${start_seconds}s → ${end_seconds}s)"

    ((SEGMENT_COUNT++))
done

if [ $SEGMENT_COUNT -eq 0 ]; then
    echo ""
    echo "Error: No valid intervals to process!"
    exit 1
fi

echo ""
echo "Total segments: $SEGMENT_COUNT"
echo ""

# Generate .llc project file (must be named exactly as video + .llc extension)
LLC_FILE="${INPUT_VIDEO_ABS}.llc"

cat > "$LLC_FILE" << EOF
{
  version: 1,
  mediaFileName: '${INPUT_BASENAME}',
  cutSegments: [${CUT_SEGMENTS}
  ]
}
EOF

echo "✓ Created LosslessCut project file: $(basename "$LLC_FILE")"
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 2: Opening LosslessCut"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Open the .llc project file (which will automatically load the video)
echo "Opening project file in LosslessCut..."
"$LOSSLESSCUT_PATH" "$LLC_FILE" > /dev/null 2>&1 &

# Wait for file to load
echo -n "Waiting for LosslessCut to load"
sleep 3

for i in {1..5}; do
    echo -n "."
    sleep 0.5
done

echo " ✓ Ready!"
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Step 3: Manual Export Instructions"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "✓ Your $SEGMENT_COUNT segment(s) have been loaded in LosslessCut!"
echo ""
echo "📹 To export your segments:"
echo ""
echo "  1. In the LosslessCut window, verify your segments are marked"
echo "     (you should see $SEGMENT_COUNT blue segment(s) on the timeline)"
echo ""
echo "  2. Click the 'Export' button (or press Cmd+E)"
echo ""
echo "  3. In the export dialog:"
echo "     • Choose 'Segments to separate files' (default)"
echo "     • Configure any other settings as needed"
echo "     • Click 'Export' to start processing"
echo ""
echo "  4. Wait for export to complete"
echo ""
echo "Output files will be saved in the same directory as your input:"
echo "  ${INPUT_BASENAME}-001.${EXTENSION}"
echo "  ${INPUT_BASENAME}-002.${EXTENSION}"
echo "  ... (one file per segment)"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "✓ Script completed!"
echo ""
echo "Note: The .llc project file has been kept for reference:"
echo "  $(basename "$LLC_FILE")"
echo ""
echo "You can keep it to re-open the project later, or delete it manually."
echo ""
echo "═══════════════════════════════════════════════════════════════"
