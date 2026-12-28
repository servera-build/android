#!/usr/bin/env bash
# Starts an emulator with Google's services on a runner, and waits until it is up.
set -euo pipefail
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm
tools=$ANDROID_HOME/cmdline-tools/latest/bin
image='system-images;android-35;google_apis;x86_64'
yes | "$tools/sdkmanager" --install "$image" emulator platform-tools >/dev/null || true
mkdir -p "$ANDROID_AVD_HOME"
echo no | "$tools/avdmanager" create avd -n look -k "$image" -d pixel_7
nohup "$ANDROID_HOME/emulator/emulator" -avd look -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.log 2>&1 &
timeout 300 "$ANDROID_HOME/platform-tools/adb" wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
