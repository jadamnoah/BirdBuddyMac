#!/bin/bash
# Double-click me in Finder: builds BirdBuddyMac.app and opens it.
cd "$(dirname "$0")"
if ./build-app.sh; then
    echo
    echo "Opening Bird Buddy…"
    open "BirdBuddyMac.app"
else
    echo
    echo "Build failed — see the messages above."
    echo "If 'swift' was not found, install the Command Line Tools with:"
    echo "    xcode-select --install"
fi
echo
echo "You can close this window."
