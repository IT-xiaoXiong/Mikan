#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh

# Keep the simulator independent, then verify each additional layer in order.
swiftc "${swift_flags[@]}" -typecheck "${core[@]}"
swiftc "${swift_flags[@]}" -typecheck "${rendering[@]}"
swiftc "${swift_flags[@]}" "${geometry[@]}" Sources/Mac/CatNames.swift Tests/{MotionTests,Contracts,ActivityTests,Companion22Tests,ExplorationTests,WindowPlayTests,RollTests}.swift -o .build/tests
.build/tests
