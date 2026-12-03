#!/bin/bash
sleep 1
for i in 1 2 3; do
    timeout 3s hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })'
    sleep 1
done
