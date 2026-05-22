#!/bin/bash
set -e
cd "$(dirname "$0")"

APP_NAME="ClaudeBar-mini"
APP_DIR="$APP_NAME.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"
cp Info.plist "$APP_DIR/Contents/Info.plist"

swiftc \
    -O \
    -parse-as-library \
    -target arm64-apple-macos14 \
    -o "$APP_DIR/Contents/MacOS/$APP_NAME" \
    ClaudeBar.swift

codesign --force --deep --sign - "$APP_DIR"

echo "Built: $APP_DIR"
