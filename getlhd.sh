#!/bin/bash
#################################################
#  getlhd.sh - Last Heard line for the Nextion screen
#
#  Prints one line from the newest MMDVMHost log:
#    DMR:    date|HH:MM|mode|call|name|location|TG|loss|BER
#    others: date|HH:MM|mode|call|name|location|TG|loss
#  or, with nothing heard:
#    na|na|na|Heard|Data|Available|No Last
#
#  VE3RD  2020-05-03, cleaned up 2026-12-03
#################################################
set -o pipefail

LOGS=${LOGS:-/var/log/pi-star}
USERS=${USERS:-/usr/local/etc/stripped.csv}

nodata() {
    echo "na|na|na|Heard|Data|Available|No Last"
    exit 0
}

# Local date and time (dt, tm) from a log line's UTC date and time.
stamp() {
    local d t
    d=$(echo "$1" | cut -d " " -f2)
    t=$(echo "$1" | cut -d " " -f3 | cut -d . -f1)
    dt=$(date -d "$d $t UTC" '+%Y-%m-%d')
    tm=$(date -d "$d $t UTC" '+%R')
}

# Name and "City, Prov, Country" for a callsign (exact match, column 2).
lookup() {
    local row first city prov country part
    row=$(awk -F, -v c="$1" '$2 == c { gsub(/\r/, ""); print; exit }' "$USERS" 2>/dev/null)
    IFS=, read -r _ _ first _ city prov country _ <<< "$row"
    name="$first"
    loc=""
    for part in "$city" "$prov" "$country"; do
        [ -n "$part" ] && loc="${loc:+$loc, }$part"
    done
    [ -n "$loc" ] || loc="N/A"
}

log=$(ls -tr "$LOGS"/MMDVM* 2>/dev/null | tail -1)
[ -n "$log" ] || nodata

last=$(grep 'transmission from' "$log" | tail -1)
[ -n "$last" ] || nodata
mode=$(echo "$last" | cut -d " " -f4 | tr -d ,)

case "$mode" in
DMR)
    line=$(grep 'end of voice transmission from' "$log" | tail -1 | tr -d ,)
    [ -n "$line" ] || nodata
    stamp "$line"
    IFS='|' read -r call tg pl ber <<< "$(echo "$line" | awk '{
        for (i = 1; i <= NF; i++) {
            if ($i == "from")   call = $(i + 1)
            if ($i == "to")     tg = ($(i + 1) == "TG") ? $(i + 2) : $(i + 1)
            if ($i == "packet") loss = $(i - 1)
            if ($i == "BER:")   ber = $(i + 1)
        }
        print call "|" tg "|" (loss == "" ? "N/A" : loss) "|" ber
    }')"
    lookup "$call"
    echo "$dt|$tm|DMR|$call|$name|$loc|$tg|$pl|$ber"
    exit 0
    ;;
D-Star)
    line=$(grep 'received network end of transmission from' "$log" | tail -1 | tr -d ,)
    call=$(echo "$line" | cut -d " " -f11)
    pl=$(echo "$line" | cut -d " " -f19)
    tg=$(grep 'D-Star link status set to' "$log" | tail -1 | tr -d ',"' | cut -d " " -f11,12)
    ;;
YSF)
    line=$(grep 'received network end of transmission from' "$log" | tail -1 | tr -d ,)
    call=$(echo "$line" | cut -d " " -f11)
    pl=$(echo "$line" | cut -d " " -f22)
    tg=$(echo "$line" | cut -d " " -f17,18)
    ;;
NXDN|M17)
    line=$(grep 'received network end of transmission from' "$log" | tail -1 | tr -d ,)
    call=$(echo "$line" | cut -d " " -f11)
    pl=$(echo "$line" | cut -d " " -f19)
    tg=""
    ;;
*)
    exit 0
    ;;
esac

stamp "$last"
lookup "$call"
echo "$dt|$tm|$mode|$call|$name|$loc|$tg|$pl"
