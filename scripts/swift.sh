# Sourced by the three entry points from the repository root.
mkdir -p .build/modules
swift_flags=(-swift-version 5 -module-cache-path "$PWD/.build/modules")
core=(Sources/Core/*.swift)
geometry=("${core[@]}" Sources/Geometry/*.swift)
rendering=("${geometry[@]}" Sources/Rendering/*.swift)
app_sources=("${rendering[@]}" Sources/Mac/*.swift)
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
