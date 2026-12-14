#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
cut_icon(){
 local a=assets/relics/$1.png
 magick "source/$2.png" -crop "$3" +repage -trim +repage -resize 452x452 -background none -gravity center -extent 512x512 "$a"
 magick "$a" -resize 96x96 "assets/small/$1.png"
}
cut_icon last_argument supplies-original 550x512+0+0
cut_icon time_tear supplies-original 474x512+550+0
cut_icon second_tree supplies-original 512x512+1024+0
cut_icon giant_ashes supplies-original 512x512+0+512
cut_icon twin_coin supplies-original 512x512+512+512
cut_icon pouch supplies-original 512x512+1024+512
cut_icon blind_mirror mirror-master 512x555+0+0
