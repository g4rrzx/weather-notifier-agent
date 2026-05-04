#!/bin/bash
# 🌤️ Auto Weather Notifier Agent
# Main script for checking weather and sending notifications

set -e

# Configuration
CONFIG_FILE="$(dirname "$0")/config.json"
HISTORY_DIR="$(dirname "$0")/history"
LEARNINGS_DIR="$(dirname "$0")/../../.learnings"

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default values
LOCATION="Jakarta"
NOTIFY=false
VERBOSE=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -l|--location)
            LOCATION="$2"
            shift 2
            ;;
        -n|--notify)
            NOTIFY=true
            shift
            ;;
        -v|--verbose)
            VERBOSE=true
            shift
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Helper functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Create history directory if not exists
mkdir -p "$HISTORY_DIR"

log_info "Starting Weather Agent for: $LOCATION"
log_info "Timestamp: $(date -Iseconds)"

# Fetch weather data from wttr.in
WEATHER_JSON=$(curl -s "wttr.in/${LOCATION}?format=j1" 2>/dev/null)

if [ -z "$WEATHER_JSON" ]; then
    log_error "Failed to fetch weather data"
    exit 1
fi

# Extract current conditions
CURRENT_TEMP=$(echo "$WEATHER_JSON" | jq -r '.current_condition[0].temp_C')
CURRENT_FEELS=$(echo "$WEATHER_JSON" | jq -r '.current_condition[0].FeelsLikeC')
CURRENT_DESC=$(echo "$WEATHER_JSON" | jq -r '.current_condition[0].weatherDesc[0].value')
CURRENT_HUMIDITY=$(echo "$WEATHER_JSON" | jq -r '.current_condition[0].humidity')
CURRENT_WIND=$(echo "$WEATHER_JSON" | jq -r '.current_condition[0].windspeedKmph')

# Extract today's forecast
TODAY_MAX_TEMP=$(echo "$WEATHER_JSON" | jq -r '.weather[0].maxtempC')
TODAY_MIN_TEMP=$(echo "$WEATHER_JSON" | jq -r '.weather[0].mintempC')
TODAY_UV=$(echo "$WEATHER_JSON" | jq -r '.weather[0].uvIndex')

# Get hourly data for next 12 hours
HOURLY_RAIN_CHANCE=$(echo "$WEATHER_JSON" | jq '[.weather[0].hourly[0:6][].chanceofrain | tonumber] | max')

log_success "Weather data fetched successfully"

# Generate recommendations
RECOMMENDATIONS=()
ALERTS=()

# Rain check
if [ "$HOURLY_RAIN_CHANCE" -gt 70 ] 2>/dev/null; then
    ALERTS+=("⚠️ HIGH RAIN CHANCE: ${HOURLY_RAIN_CHANCE}%")
    RECOMMENDATIONS+=("☔ Bawa payung/jas hujan!")
fi

# UV check
if [ "$TODAY_UV" -gt 8 ] 2>/dev/null; then
    ALERTS+=("☀️ HIGH UV INDEX: $TODAY_UV")
    RECOMMENDATIONS+=("🧴 Pakai sunscreen SPF 30+")
fi

# Temperature check
if [ "$CURRENT_FEELS" -gt 32 ] 2>/dev/null; then
    RECOMMENDATIONS+=("🥵 Panas banget! Bawa air minum & hindari matahari langsung")
fi

if [ "$CURRENT_TEMP" -lt 24 ] 2>/dev/null; then
    RECOMMENDATIONS+=("🧥 Sejuk dingin, bawa jaket!")
fi

# Humidity check
if [ "$CURRENT_HUMIDITY" -gt 85 ] 2>/dev/null; then
    RECOMMENDATIONS+=("💧 Kelembaban tinggi ($CURRENT_HUMIDITY%) - bakal gerah!")
fi

# Wind check
if [ "$CURRENT_WIND" -gt 20 ] 2>/dev/null; then
    RECOMMENDATIONS+=("💨 Angin kencang ($CURRENT_WIND km/h) - hati-hati di jalan")
fi

# Generate notification message
MESSAGE="🌤️ *Cuaca $LOCATION - $(date +%H:%M)* WIB"

📊 *Kondisi Saat Ini:*
🌡️ Suhu: ${CURRENT_TEMP}°C (terasa ${CURRENT_FEELS}°C)
☁️ ${CURRENT_DESC}
💧 Kelembaban: ${CURRENT_HUMIDITY}%
💨 Angin: ${CURRENT_WIND} km/h

📈 *Forecast Hari Ini:*
🔥 Max: ${TODAY_MAX_TEMP}°C | 🌙 Min: ${TODAY_MIN_TEMP}°C
☀️ UV Index: ${TODAY_UV} ($( [ $TODAY_UV -gt 8 ] && echo 'EKSTREM' || echo 'Normal'))
🌧️ Chance Hujan (6 jam): ${HOURLY_RAIN_CHANCE}%"

# Add alerts if any
if [ ${#ALERTS[@]} -gt 0 ]; then
    MESSAGE+="

⚠️ *ALERTS:*"
    for alert in "${ALERTS[@]}"; do
        MESSAGE+="
- $alert"
    done
fi

# Add recommendations
if [ ${#RECOMMENDATIONS[@]} -gt 0 ]; then
    MESSAGE+="

💡 *Rekomendasi:*"
    for rec in "${RECOMMENDATIONS[@]}"; do
        MESSAGE+="
- $rec"
    done
fi

MESSAGE+="

---
_Auto Weather Notifier | Built with OpenClaw_"

# Save to history
HISTORY_FILE="$HISTORY_DIR/$(date +%Y%m%d_%H%M).json"
echo "$WEATHER_JSON" | jq --arg loc "$LOCATION" --arg ts "$(date -Iseconds)" '. + {"location": $loc, "timestamp": $ts}' > "$HISTORY_FILE"

log_success "History saved to: $HISTORY_FILE"

# Output to terminal
if [ "$VERBOSE" = true ]; then
    echo ""
    echo "========================================="
    echo "$MESSAGE" | sed 's/\*//g'
    echo "========================================="
fi

# Send notification if requested
if [ "$NOTIFY" = true ]; then
    log_info "Sending notification..."
    
    # Try to send via OpenClaw message tool (Telegram)
    # This would be called by the OpenClaw agent
    cat <<EOF
{
    "action": "send",
    "channel": "telegram",
    "message": "$MESSAGE",
    "parse_mode": "Markdown"
}
EOF
    
    log_success "Notification queued for delivery"
fi

# Log to learnings if there were significant conditions
if [ ${#ALERTS[@]} -gt 0 ]; then
    log_info "Logging significant weather event to learnings..."
    
    LEARNING_DATE=$(date +%Y%m%d)
    LEARNING_ENTRY="## [WX-${LEARNING_DATE}-$(date +%H%M)] weather_alert

**Logged**: $(date -Iseconds)
**Priority**: medium
**Status**: pending
**Area**: config

### Summary
Weather alert triggered for $LOCATION

### Conditions
- Temperature: ${CURRENT_TEMP}°C (feels ${CURRENT_FEELS}°C)
- Condition: ${CURRENT_DESC}
- Rain Chance: ${HOURLY_RAIN_CHANCE}%
- UV Index: ${TODAY_UV}

### Alerts Generated
$(printf -- '- %s\n' "${ALERTS[@]}")

---
"
    
    # Append to learnings if directory exists
    if [ -d "$LEARNINGS_DIR" ]; then
        echo "$LEARNING_ENTRY" >> "$LEARNINGS_DIR/LEARNINGS.md" 2>/dev/null || true
        log_success "Learning logged"
    fi
fi

log_success "Weather Agent completed"

# Return JSON for agent consumption
cat <<EOF

{
    "location": "$LOCATION",
    "timestamp": "$(date -Iseconds)",
    "current": {
        "temp_c": $CURRENT_TEMP,
        "feels_like_c": $CURRENT_FEELS,
        "condition": "$CURRENT_DESC",
        "humidity": $CURRENT_HUMIDITY,
        "wind_kmph": $CURRENT_WIND
    },
    "forecast": {
        "max_temp_c": $TODAY_MAX_TEMP,
        "min_temp_c": $TODAY_MIN_TEMP,
        "uv_index": $TODAY_UV,
        "rain_chance_pct": $HOURLY_RAIN_CHANCE
    },
    "alerts_count": ${#ALERTS[@]},
    "recommendations_count": ${#RECOMMENDATIONS[@]}
}
EOF
