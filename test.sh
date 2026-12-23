#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --lifecycle ) ]]; then
    echo "Usage: ./test.sh [--lifecycle]" >&2
    exit 2
fi
dir="$(mktemp -d -t XiaoXieV5Tests)"
trap 'rm -rf "$dir"' EXIT
source Tools/macos-sdk.sh
mkdir -p Checks
export XIAOXIE_DISABLE_HAPTICS=1 XIAOXIE_DISABLE_AUDIO=1
flags=(-warnings-as-errors -swift-version 5 -target arm64-apple-macosx14.0 -sdk "$SDKROOT")

swiftc "${flags[@]}" Sources/MimiQuota.swift Sources/RhythmEngine.swift Tests/RhythmEngineTests.swift -o "$dir/RhythmEngineTests"
swiftc "${flags[@]}" -D TESTING Sources/MimiQuota.swift Sources/RhythmEngine.swift Sources/Sensors.swift Sources/MimiLife.swift Sources/MimiInteraction.swift Sources/MimiAgents.swift Sources/DeskStore.swift Sources/ArcadeAudio.swift Tests/StoreAndSensorTests.swift -o "$dir/StoreAndSensorTests"
swiftc "${flags[@]}" -O -D TESTING Sources/MoonPond.swift Tests/PondTests.swift -o "$dir/PondTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/{MimiQuota,RhythmEngine,Sensors,MimiLife,MimiInteraction,MimiAgents,DeskStore,MimiMovement}.swift Tests/MimiMovementTests.swift -o "$dir/MimiMovementTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/{MimiQuota,RhythmEngine,Sensors,MimiLife,MimiInteraction,MimiAgents,DeskStore,MimiMovement,MimiStroll}.swift Tests/MimiStrollTests.swift -o "$dir/MimiStrollTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/*.swift Tests/MimiContactTests.swift -o "$dir/MimiContactTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING -D INTEGRATION Sources/*.swift Tests/{IntegrationSuite,MimiDesktopTests}.swift -o "$dir/MimiDesktopTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D INTEGRATION Sources/*.swift Tests/IntegrationSuite.swift -o "$dir/IntegrationApp"

swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/MimiAgents.swift Tests/MimiAgentsTests.swift -o "$dir/MimiAgentsTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/*.swift Tests/MimiLinkTests.swift -o "$dir/MimiLinkTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING -D INTEGRATION Sources/*.swift Tests/{IntegrationSuite,MimiDragTests}.swift -o "$dir/MimiDragTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING -D INTEGRATION Sources/*.swift Tests/{IntegrationSuite,MimiStandTests}.swift -o "$dir/MimiStandTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING -D INTEGRATION Sources/*.swift Tests/{IntegrationSuite,MimiQuotaPreview}.swift -o "$dir/MimiQuotaPreview"

swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/MimiQuota.swift Tests/MimiQuotaTests.swift -o "$dir/MimiQuotaTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING Sources/*.swift Tests/MimiQuotaLinkTests.swift -o "$dir/MimiQuotaLinkTests"

core=(Sources/{MimiQuota,RhythmEngine,Sensors,MimiLife,MimiInteraction,MimiAgents,DeskStore,ArcadeAudio}.swift)
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING "${core[@]}" Tests/ReleaseSafetyTests.swift -o "$dir/ReleaseSafetyTests"
swiftc "${flags[@]}" -whole-module-optimization -Onone -D TESTING "${core[@]}" Sources/{MimiAgentLink,MimiQuotaLink}.swift Tools/VerifyQuotaPrivacy.swift -o "$dir/VerifyQuotaPrivacy"
if [[ "${1:-}" == --lifecycle ]]; then
    swiftc "${flags[@]}" -whole-module-optimization -Onone -D INTEGRATION Sources/*.swift Tools/VerifyStandLifecycle.swift -o "$dir/VerifyStandLifecycle"
fi
swift -sdk "$SDKROOT" Tests/VerifyPetPack.swift "Assets/咪咪.codex-pet"

for zone in America/Los_Angeles Asia/Shanghai; do
    echo "[TZ=$zone] Running unit, sensor, reward, and full-system integration suites..."
    TZ="$zone" "$dir/ReleaseSafetyTests"
    TZ="$zone" "$dir/VerifyQuotaPrivacy"
    TZ="$zone" "$dir/RhythmEngineTests"
    TZ="$zone" "$dir/StoreAndSensorTests"
    TZ="$zone" "$dir/MimiMovementTests"
    TZ="$zone" "$dir/MimiStrollTests"
    TZ="$zone" "$dir/MimiContactTests"
    TZ="$zone" "$dir/MimiDesktopTests"
    TZ="$zone" "$dir/MimiAgentsTests"
    TZ="$zone" "$dir/MimiQuotaTests"
    TZ="$zone" "$dir/MimiQuotaLinkTests"
    TZ="$zone" "$dir/MimiLinkTests"
    TZ="$zone" "$dir/MimiDragTests"
    TZ="$zone" "$dir/MimiStandTests"
    TZ="$zone" "$dir/MimiQuotaPreview"
    TZ="$zone" "$dir/PondTests"
    TZ="$zone" "$dir/IntegrationApp"
    if [[ -x "$dir/VerifyStandLifecycle" ]]; then
        TZ="$zone" "$dir/VerifyStandLifecycle" preview
        TZ="$zone" "$dir/VerifyStandLifecycle"
    fi
done
