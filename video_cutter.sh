#!/bin/bash

# Video Multi-Interval Cutter
# Usage: ./video_cutter.sh input.mp4 "0:30-0:45, 15:13-end" [output_prefix] [--fast]

# Parse arguments
FAST_MODE=false
GPU_MODE=true  # GPU is default for speed
INPUT_VIDEO=""
INTERVALS=""
OUTPUT_PREFIX_ARG=""

for arg in "$@"; do
    if [ "$arg" = "--fast" ]; then
        FAST_MODE=true
    elif [ "$arg" = "--cpu" ]; then
        GPU_MODE=false
    elif [ -z "$INPUT_VIDEO" ]; then
        INPUT_VIDEO="$arg"
    elif [ -z "$INTERVALS" ]; then
        INTERVALS="$arg"
    elif [ -z "$OUTPUT_PREFIX_ARG" ]; then
        OUTPUT_PREFIX_ARG="$arg"
    fi
done

if [ -z "$INPUT_VIDEO" ] || [ -z "$INTERVALS" ]; then
    echo "Usage: $0 <input_video> <intervals> [output_prefix] [--fast] [--cpu]"
    echo ""
    echo "Modes:"
    echo "  Default (accurate): Re-encodes with GPU acceleration for frame-perfect cuts (fastest)"
    echo "  --fast: Uses stream copy for instant cuts (may have minor keyframe inaccuracies)"
    echo "  --cpu: Forces software encoding instead of GPU (slower but maximum compatibility)"
    echo ""
    echo "Examples:"
    echo "  $0 input.mp4 \"0:30-0:45, 15:13-2:33:12\""
    echo "  $0 input.mp4 \"0:30-end\" (cuts from 30 sec to end of video)"
    echo "  $0 input.mp4 \"0:30-0:45\" custom_name"
    echo "  $0 input.mp4 \"0:30-0:45\" --fast (instant but keyframe-limited)"
    echo "  $0 input.mp4 \"0:30-0:45\" --cpu (software encoding, slower)"
    echo "  $0 input.mp4 \"0:30-0:45\" custom_name --fast"
    exit 1
fi

# Check if input file exists
if [ ! -f "$INPUT_VIDEO" ]; then
    echo "Error: Input file '$INPUT_VIDEO' not found!"
    exit 1
fi

# Get file extension and basename
EXTENSION="${INPUT_VIDEO##*.}"
BASENAME=$(basename "$INPUT_VIDEO" ".$EXTENSION")

# Set output prefix (default to basename)
OUTPUT_PREFIX="${OUTPUT_PREFIX_ARG:-${BASENAME}}"

# Detect original video properties for accurate mode
if [ "$FAST_MODE" = false ]; then
    echo "Detecting original video properties..."

    # Get video codec
    VIDEO_CODEC=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    # Get video bitrate (in bits/s)
    VIDEO_BITRATE=$(ffprobe -v error -select_streams v:0 -show_entries stream=bit_rate -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    # If bitrate is N/A, try format bitrate
    if [ -z "$VIDEO_BITRATE" ] || [ "$VIDEO_BITRATE" = "N/A" ]; then
        VIDEO_BITRATE=$(ffprobe -v error -show_entries format=bit_rate -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")
    fi

    # Get audio codec (if present)
    AUDIO_CODEC=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    # Get audio bitrate (in bits/s)
    if [ -n "$AUDIO_CODEC" ]; then
        AUDIO_BITRATE=$(ffprobe -v error -select_streams a:0 -show_entries stream=bit_rate -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")
    fi

    # Get frame rate
    FRAME_RATE=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    # Get resolution
    WIDTH=$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")
    HEIGHT=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    # Get pixel format
    PIX_FMT=$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of default=noprint_wrappers=1:nokey=1 "$INPUT_VIDEO")

    echo "  Video: $VIDEO_CODEC, ${WIDTH}x${HEIGHT}, $FRAME_RATE fps, $PIX_FMT"
    echo "  Video bitrate: $VIDEO_BITRATE bits/s"
    if [ -n "$AUDIO_CODEC" ]; then
        echo "  Audio: $AUDIO_CODEC, $AUDIO_BITRATE bits/s"
    else
        echo "  Audio: None"
    fi

    # Map software codec to hardware encoder if GPU mode is enabled
    if [ "$GPU_MODE" = true ]; then
        ORIGINAL_CODEC="$VIDEO_CODEC"

        # Detect platform and map to appropriate hardware encoder
        if [[ "$OSTYPE" == "darwin"* ]]; then
            # macOS - use VideoToolbox
            case "$VIDEO_CODEC" in
                h264|avc)
                    VIDEO_CODEC="h264_videotoolbox"
                    ;;
                hevc|h265)
                    VIDEO_CODEC="hevc_videotoolbox"
                    ;;
                *)
                    echo "  Warning: GPU encoding not available for codec $VIDEO_CODEC, falling back to software"
                    ;;
            esac
        elif command -v nvidia-smi &> /dev/null; then
            # NVIDIA GPU detected - use NVENC
            case "$VIDEO_CODEC" in
                h264|avc)
                    VIDEO_CODEC="h264_nvenc"
                    ;;
                hevc|h265)
                    VIDEO_CODEC="hevc_nvenc"
                    ;;
                *)
                    echo "  Warning: GPU encoding not available for codec $VIDEO_CODEC, falling back to software"
                    ;;
            esac
        elif [[ -d /sys/class/drm/card0 ]]; then
            # Linux with Intel/AMD - try QSV first, then VAAPI
            case "$VIDEO_CODEC" in
                h264|avc)
                    VIDEO_CODEC="h264_qsv"
                    ;;
                hevc|h265)
                    VIDEO_CODEC="hevc_qsv"
                    ;;
                *)
                    echo "  Warning: GPU encoding not available for codec $VIDEO_CODEC, falling back to software"
                    ;;
            esac
        else
            echo "  Warning: No GPU encoder detected, falling back to software encoding"
        fi

        if [ "$VIDEO_CODEC" != "$ORIGINAL_CODEC" ]; then
            echo "  GPU: $ORIGINAL_CODEC -> $VIDEO_CODEC (hardware accelerated)"
        fi
    fi
fi

# Function to normalize time format to HH:MM:SS.mmm
normalize_time() {
    local time="$1"

    # Remove spaces
    time=$(echo "$time" | tr -d ' ')

    # Extract milliseconds if present
    local milliseconds=""
    if [[ "$time" == *.* ]]; then
        milliseconds=$(echo "$time" | cut -d'.' -f2)
        time=$(echo "$time" | cut -d'.' -f1)
        # Pad or truncate to 3 digits
        milliseconds=$(printf "%.3s" "${milliseconds}000")
    fi

    # Count colons to determine format
    local colon_count=$(echo "$time" | tr -cd ':' | wc -c | tr -d ' ')

    local normalized
    case $colon_count in
        0)
            # Just seconds (e.g., "30" or "90")
            normalized=$(printf "%02d:%02d:%02d" 0 0 "$time")
            ;;
        1)
            # MM:SS format (e.g., "1:30")
            IFS=':' read -r min sec <<< "$time"
            normalized=$(printf "%02d:%02d:%02d" 0 "$min" "$sec")
            ;;
        2)
            # HH:MM:SS format (e.g., "1:30:45")
            IFS=':' read -r hour min sec <<< "$time"
            normalized=$(printf "%02d:%02d:%02d" "$hour" "$min" "$sec")
            ;;
        *)
            echo "Error: Invalid time format '$time'"
            exit 1
            ;;
    esac

    # Append milliseconds if present
    if [ -n "$milliseconds" ]; then
        echo "${normalized}.${milliseconds}"
    else
        echo "$normalized"
    fi
}

# Function to convert time to seconds for validation
time_to_seconds() {
    local time="$1"
    # Strip milliseconds if present
    time=$(echo "$time" | cut -d'.' -f1)
    IFS=':' read -r h m s <<< "$time"
    echo $((10#$h * 3600 + 10#$m * 60 + 10#$s))
}

echo "Input video: $INPUT_VIDEO"
echo "Processing intervals: $INTERVALS"
if [ "$FAST_MODE" = true ]; then
    echo "Mode: FAST (stream copy - may have minor keyframe inaccuracies)"
else
    if [ "$GPU_MODE" = true ]; then
        echo "Mode: ACCURATE (GPU hardware-accelerated - frame-perfect)"
    else
        echo "Mode: ACCURATE (CPU software encoding - frame-perfect)"
    fi
fi
echo "---"

# Split intervals by comma
IFS=',' read -ra INTERVAL_ARRAY <<< "$INTERVALS"

counter=1

for interval in "${INTERVAL_ARRAY[@]}"; do
    # Remove spaces and brackets
    interval=$(echo "$interval" | tr -d '[] ')
    
    # Skip empty intervals
    if [ -z "$interval" ]; then
        continue
    fi
    
    # Split by dash to get start and end
    IFS='-' read -r start_time end_time <<< "$interval"
    
    # Normalize start time
    normalized_start=$(normalize_time "$start_time")
    
    # Check if end_time is "end" (case-insensitive)
    end_time_lower=$(echo "$end_time" | tr '[:upper:]' '[:lower:]' | tr -d ' ')
    
    if [ "$end_time_lower" = "end" ]; then
        # Cut to end of video
        use_end=true
        normalized_end="END"
    else
        # Normalize end time
        normalized_end=$(normalize_time "$end_time")
        use_end=false
        
        # Validate that end time is after start time
        start_seconds=$(time_to_seconds "$normalized_start")
        end_seconds=$(time_to_seconds "$normalized_end")
        
        if [ "$end_seconds" -le "$start_seconds" ]; then
            echo "Warning: Skipping invalid interval '$interval' (end time <= start time)"
            continue
        fi
    fi
    
    # Generate output filename
    output_file="${OUTPUT_PREFIX}-${counter}.${EXTENSION}"
    
    echo "Cut #$counter: $start_time to $end_time"
    echo "  Normalized: $normalized_start to $normalized_end"
    echo "  Output: $output_file"

    # Show encoding parameters for verification
    if [ "$FAST_MODE" = false ] && [ "$GPU_MODE" = true ]; then
        echo "  Encoder: $VIDEO_CODEC (GPU accelerated)"
    fi

    # Run ffmpeg
    if [ "$FAST_MODE" = true ]; then
        # FAST MODE: Stream copy (fast but may have minor keyframe inaccuracies)
        # -ss before -i: fast keyframe seeking at input
        # -avoid_negative_ts: prevents timestamp issues that cause black frames
        # -fflags +genpts: regenerates timestamps for smoother playback
        if [ "$use_end" = true ]; then
            ffmpeg -ss "$normalized_start" -i "$INPUT_VIDEO" -c copy -avoid_negative_ts make_zero -fflags +genpts "$output_file" -loglevel error -stats
        else
            ffmpeg -ss "$normalized_start" -i "$INPUT_VIDEO" -to "$normalized_end" -c copy -avoid_negative_ts make_zero -fflags +genpts "$output_file" -loglevel error -stats
        fi
    else
        # ACCURATE MODE: Re-encode with original quality settings for frame-perfect cuts

        # Build audio encoding parameters matching original (if audio exists)
        AUDIO_PARAMS=""
        if [ -n "$AUDIO_CODEC" ]; then
            AUDIO_PARAMS="-c:a $AUDIO_CODEC"
            if [ -n "$AUDIO_BITRATE" ] && [ "$AUDIO_BITRATE" != "N/A" ]; then
                AUDIO_PARAMS="$AUDIO_PARAMS -b:a $AUDIO_BITRATE"
            fi
        else
            AUDIO_PARAMS="-an"  # No audio
        fi

        # Build video encoding parameters based on encoder type
        if [ "$GPU_MODE" = true ]; then
            # GPU ENCODING: Use hardware-optimized parameters
            VIDEO_PARAMS="-c:v $VIDEO_CODEC"

            # For VideoToolbox, use optimized settings
            if [[ "$VIDEO_CODEC" == *"videotoolbox"* ]]; then
                # Use bitrate mode for better reliability
                if [ -n "$VIDEO_BITRATE" ] && [ "$VIDEO_BITRATE" != "N/A" ]; then
                    VIDEO_PARAMS="$VIDEO_PARAMS -b:v $VIDEO_BITRATE"
                fi

                # Enable 10-bit if source is 10-bit
                if [[ "$PIX_FMT" == *"10"* ]]; then
                    VIDEO_PARAMS="$VIDEO_PARAMS -profile:v main10"
                fi

                # Speed optimizations
                VIDEO_PARAMS="$VIDEO_PARAMS -prio_speed 1"  # Prioritize speed over compression
                VIDEO_PARAMS="$VIDEO_PARAMS -tag:v hvc1"     # Better compatibility
            elif [[ "$VIDEO_CODEC" == *"nvenc"* ]]; then
                # NVENC parameters
                VIDEO_PARAMS="$VIDEO_PARAMS -preset p7 -cq 18"
                if [ -n "$VIDEO_BITRATE" ] && [ "$VIDEO_BITRATE" != "N/A" ]; then
                    VIDEO_PARAMS="$VIDEO_PARAMS -b:v $VIDEO_BITRATE"
                fi
            elif [[ "$VIDEO_CODEC" == *"qsv"* ]]; then
                # QuickSync parameters
                VIDEO_PARAMS="$VIDEO_PARAMS -global_quality 18"
                if [ -n "$VIDEO_BITRATE" ] && [ "$VIDEO_BITRATE" != "N/A" ]; then
                    VIDEO_PARAMS="$VIDEO_PARAMS -b:v $VIDEO_BITRATE"
                fi
            fi
        else
            # CPU ENCODING: Use exact bitrate and format matching
            VIDEO_PARAMS="-c:v $VIDEO_CODEC"

            if [ -n "$VIDEO_BITRATE" ] && [ "$VIDEO_BITRATE" != "N/A" ]; then
                VIDEO_PARAMS="$VIDEO_PARAMS -b:v $VIDEO_BITRATE"
            fi

            # Add frame rate, resolution, and pixel format
            VIDEO_PARAMS="$VIDEO_PARAMS -r $FRAME_RATE -s ${WIDTH}x${HEIGHT} -pix_fmt $PIX_FMT"
        fi

        # Add hardware decode for GPU mode
        HWACCEL=""
        if [ "$GPU_MODE" = true ] && [[ "$VIDEO_CODEC" == *"videotoolbox"* ]]; then
            HWACCEL="-hwaccel videotoolbox"
        fi

        # Simple approach - let ffmpeg handle timestamps naturally
        # -ss before -i: fast seeking to keyframe
        # -vsync 0: passthrough mode - preserve exact frame timing from source
        if [ "$use_end" = true ]; then
            ffmpeg $HWACCEL -ss "$normalized_start" -i "$INPUT_VIDEO" -vsync 0 $VIDEO_PARAMS $AUDIO_PARAMS "$output_file" -loglevel error -stats
        else
            ffmpeg $HWACCEL -ss "$normalized_start" -i "$INPUT_VIDEO" -to "$normalized_end" -vsync 0 $VIDEO_PARAMS $AUDIO_PARAMS "$output_file" -loglevel error -stats
        fi
    fi
    
    if [ $? -eq 0 ]; then
        echo "  ✓ Success!"
    else
        echo "  ✗ Failed!"
    fi
    
    echo ""
    
    ((counter++))
done

total_cuts=$((counter - 1))
echo "---"
echo "Completed: $total_cuts cut(s) created"
