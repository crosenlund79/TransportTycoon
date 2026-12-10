#!/usr/bin/env bash
# Captures a fixed set of comparison screenshots of the demo save.
# Usage: tools/shotset.sh PREFIX [RES] [name ...]   -> captures/PREFIX_<name>.png
# Needs the demo save in the manual slot (tests/make_demo_save.gd).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
P=$1; RES=${2:-1600x900}; shift 2 || shift $#
declare -A S=(
  [overview]="--cam=56,70,110,25 --tod=0.42 --nohud"
  [town]="--cam=41,56,34,35 --tod=0.42 --nohud"
  [town_close]="--cam=40,53,14,55 --tod=0.40 --nohud"
  [coal]="--cam=8,84,22,210 --tod=0.45 --nohud"
  [power]="--cam=8,62,18,40 --tod=0.45 --nohud"
  [steel]="--cam=74,81,18,30 --tod=0.45 --nohud"
  [sawmill]="--cam=76,99,24,20 --tod=0.45 --nohud"
  [forest]="--cam=30,100,20,60 --tod=0.45 --nohud"
  [river]="--cam=60,60,40,0 --tod=0.45 --nohud"
  [dusk]="--cam=41,56,30,215 --tod=0.755 --nohud"
  [night]="--cam=41,56,30,35 --tod=0.93 --nohud"
  [night_rail]="--cam=8,80,26,210 --tod=0.93 --nohud"
  [steam]="--follow=4 --cam=8,84,3.4,150 --tod=0.45 --nohud --speed=1 --frames=150"
  [diesel]="--follow=6 --cam=67,113,3.6,120 --tod=0.45 --nohud --speed=1 --frames=150"
  [bus]="--follow=1 --cam=26,24,2.8,60 --tod=0.45 --nohud --speed=1 --frames=150"
  [hud]="--cam=41,56,40,35 --tod=0.42 --open=vehicle:4"
  [hud_ind]="--cam=8,62,24,40 --tod=0.45 --open=industry:0,finances"
  [menu]="--menu --frames=40"
  [i_coal]="--cam=7,93.5,7,200 --tod=0.45 --nohud --frames=60"
  [i_iron]="--cam=22,86.5,7,200 --tod=0.45 --nohud --frames=60"
  [i_forest]="--cam=29,104,7,200 --tod=0.45 --nohud --frames=60"
  [i_sawmill]="--cam=80,96.5,7,200 --tod=0.45 --nohud --frames=60"
  [i_steel]="--cam=75.5,82,8,200 --tod=0.45 --nohud --frames=60"
  [i_factory]="--cam=109,96,7,200 --tod=0.45 --nohud --frames=60"
  [i_power]="--cam=9,62,8,200 --tod=0.45 --nohud --frames=60"
  [i_night]="--cam=75.5,82,10,200 --tod=0.93 --nohud --frames=60"
)
NAMES=("$@"); [ ${#NAMES[@]} -eq 0 ] && NAMES=(overview town town_close coal power steel sawmill forest river dusk night night_rail steam diesel bus hud hud_ind menu)
for n in "${NAMES[@]}"; do
  a=${S[$n]}
  case "$a" in *--menu*) L="";; *) L="--load=manual";; esac
  "$ROOT/tools/shot.sh" "$ROOT/captures/${P}_$n.png" "$RES" $L $a | grep -iE "captured|script error" | head -3
done
