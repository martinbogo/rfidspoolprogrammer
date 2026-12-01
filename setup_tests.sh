#!/bin/bash
#
# Runs the unit tests. The ACE_RFID_iOSTests target is part of the project,
# so there is nothing to set up.
#
# Usage: ./setup_tests.sh [simulator name]

set -e

DEVICE="${1:-iPhone 17 Pro}"

xcodebuild test \
  -project ACE_RFID_iOS.xcodeproj \
  -scheme ACE_RFID_iOS \
  -destination "platform=iOS Simulator,name=${DEVICE}"
