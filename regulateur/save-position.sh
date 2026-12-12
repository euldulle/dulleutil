#!/bin/sh
# Saves the clock's current monitor, position and size as the default geometry
# in regulateur.conkyrc, and prints it for use in a launch command.
RC="$HOME/.config/conky/regulateur/regulateur.conkyrc"
WID=$(xdotool search --name '^regulateur$' | head -n1)
[ -z "$WID" ] && { echo "Clock window not found (is conky running?)"; exit 1; }
eval "$(xdotool getwindowgeometry --shell "$WID")"

# which monitor holds the centre of the clock?  (xrandr order = conky's @N)
CX=$((X + WIDTH / 2)); CY=$((Y + HEIGHT / 2))
MON=$(xrandr --listmonitors 2>/dev/null | awk -v cx="$CX" -v cy="$CY" 'NR > 1 {
    n = $1; sub(":", "", n)
    split($3, a, "[/x+]")                       # 1920/527x1080/296+0+0
    if (cx >= a[5] && cx < a[5] + a[1] && cy >= a[6] && cy < a[6] + a[3]) { print n, a[5], a[6]; exit }
}')

if [ -n "$MON" ]; then
    set -- $MON; N=$1; RX=$((X - $2)); RY=$((Y - $3))
    [ "$RX" -lt 0 ] && RX=0; [ "$RY" -lt 0 ] && RY=0
    GEOM="${WIDTH}x${HEIGHT}+${RX}+${RY}@${N}"
else
    GEOM="${WIDTH}x${HEIGHT}+${X}+${Y}"
fi

sed -i "s|\(os.getenv(\"REGULATEUR_GEOMETRY\") or \"\)[^\"]*\"|\1${GEOM}\"|" "$RC"
echo "Saved geometry: $GEOM"
echo "Launch command: REGULATEUR_GEOMETRY=$GEOM conky -c $RC"
