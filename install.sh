#!/bin/zsh
# One-time setup: checks your Xcode, builds the helpers and puts `simcarplay` on your PATH.
# Safe to rerun (do so after every Xcode update).
set -euo pipefail
ROOT=${0:A:h}

ok()   { print "✓ $*"; }
warn() { print "! $*"; }
die()  { print -u2 "✗ $*"; exit 1; }

# 0. Apple silicon (the iOS simulators Xcode 27 runs, and the fix library built for them, are arm64)
[[ $(uname -m) == arm64 ]] || die "simcarplay needs an Apple silicon Mac (this one is $(uname -m))."
ok "Apple silicon Mac"

# 1. Xcode
DEV=$(xcode-select -p 2>/dev/null) || die "Xcode isn't selected. Install Xcode, open it once, then: sudo xcode-select -s /Applications/Xcode.app"
[[ $DEV == *.app/Contents/Developer ]] || die "xcode-select points at $DEV (Command Line Tools). Run: sudo xcode-select -s /Applications/Xcode.app (or wherever your Xcode is)"
XV=$(xcodebuild -version | awk 'NR==1{print $2}')
case $XV in
  27.*) ok "Xcode $XV" ;;
  *)    warn "Xcode $XV — simcarplay was built and tested with Xcode 27.3; it may not work" ;;
esac
[[ -e /Library/Developer/PrivateFrameworks/CoreSimulator.framework ]] || die "CoreSimulator isn't installed. Open Xcode once so it finishes installing its components."

# 2. iOS simulator runtime
if xcrun simctl list runtimes | grep -q "^iOS "; then
  ok "iOS simulator runtimes: $(xcrun simctl list runtimes | awk '/^iOS /{printf "%s%s", sep, $2; sep=", "}')"
else
  die "No iOS simulator runtime. Install one in Xcode → Settings → Components."
fi

# 3. Build
"$ROOT/build.sh" | tail -1
ok "Built helpers"

# 4. Put `simcarplay` on PATH
link_into() { ln -sf "$ROOT/simcarplay" "$1/simcarplay" && ok "Linked $1/simcarplay"; }
if [[ -w /usr/local/bin ]]; then
  link_into /usr/local/bin
else
  mkdir -p "$HOME/.local/bin"
  link_into "$HOME/.local/bin"
  if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    warn "Add ~/.local/bin to your PATH, then open a new Terminal window:"
    print "    echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
  fi
fi

print "\nDone. Boot an iPhone simulator, then run:  simcarplay on"
