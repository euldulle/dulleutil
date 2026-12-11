#!/bin/sh
# Writes the clock's current position and size as the default geometry
# in regulateur.conkyrc, and prints it for use in a launch command.
RC="$HOME/.config/conky/regulateur/regulateur.conkyrc"
WID=$(xdotool search --name '^regulateur$' | head -n1)
[ -z "$WID" ] && { echo "Clock window not found (is conky running?)"; exit 1; }
eval "$(xdotool getwindowgeometry --shell "$WID")"
GEOM="${WIDTH}x${HEIGHT}+${X}+${Y}"
sed -i "s|\(os.getenv(\"REGULATEUR_GEOMETRY\") or \"\)[^\"]*\"|\1${GEOM}\"|" "$RC"
echo "Saved geometry: $GEOM"
echo "Launch command: REGULATEUR_GEOMETRY=$GEOM conky -c $RC"
