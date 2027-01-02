#!/bin/bash
# Every lint check: swift-format (.swift-format), SwiftLint (.swiftlint.yml) and the library's ComposeLint, on the Swift files git knows
# or would add. Exit 0: no findings. 1: findings. 2: a check could not run.
cd "$(dirname "$0")/.." || exit 2

files=()
while IFS= read -r -d '' file; do
    [ -f "$file" ] && files+=("$file")
done < <(git ls-files -z --cached --others --exclude-standard -- '*.swift')

findings=0
missing=0

echo "== swift-format"
xcrun swift-format lint --strict --parallel --configuration .swift-format "${files[@]}" || findings=1

echo "== SwiftLint"
if command -v swiftlint >/dev/null; then
    swiftlint lint --strict --quiet || findings=1
else
    echo "SwiftLint is not installed, so its rules were not checked: brew install swiftlint" >&2
    missing=1
fi

echo "== ComposeLint"
# The app's CompositionLocals, allowed: what a screen is drawn with (form, window, input, glass, theme)
# and what it hands down the tree. A new one is added here only if a parameter would not do.
locals=""
locals+="LocalAppTypography,LocalBackdrop,LocalBackgroundSeed,LocalBoardStyle,LocalDeviceKind,"
locals+="LocalGlassBackground,LocalGlassFrame,LocalHapticFeedback,LocalHazeState,LocalInputStyle,"
locals+="LocalLayoutStyle,LocalListKeys,LocalNotices,LocalScreenForm,LocalScrollMoving,"
locals+="LocalShortWindow,LocalSystemTopBar,LocalTopBarScroll,LocalWindowClass,"
# The tool of the library version in Package.resolved: from a local copy of the libraries, or from where SwiftPM or Xcode checked it out.
pinned=$(grep -A6 '"identity" : "swift-multiplatform",' Package.resolved | sed -n 's/.*"revision" : "\([0-9a-f]*\)".*/\1/p')
tool=""
if [ -n "$SWIFT_MULTIPLATFORM_LOCAL" ]; then
    tool="$SWIFT_MULTIPLATFORM_LOCAL/swift-multiplatform/Tools/ComposeLint.swift"
else
    for checkout in .build/checkouts/swift-multiplatform \
        "$HOME"/Library/Developer/Xcode/DerivedData/*/SourcePackages/checkouts/swift-multiplatform; do
        if [ -f "$checkout/Tools/ComposeLint.swift" ] && [ "$(git -C "$checkout" rev-parse HEAD 2>/dev/null)" = "$pinned" ]; then
            tool="$checkout/Tools/ComposeLint.swift"
            break
        fi
    done
fi
if [ -f "$tool" ]; then
    swift "$tool" --strict --allow-locals "$locals" "${files[@]}" || findings=1
else
    echo "No checkout of swift-multiplatform at the pinned version $pinned: run 'swift package resolve' first" >&2
    missing=1
fi

[ $missing = 1 ] && exit 2
exit $findings
