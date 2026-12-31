#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d "${TMPDIR:-/tmp}/flight-plan.XXXXXX")
trap 'rm -r "$work"' EXIT
cp iOS/App/KeyboardLayouts.json "$work/"
# The pure part of the ears, without the microphone.
sed -n '/^struct EarsEnd/,/^}$/p' iOS/App/Planner/LocalEars.swift > "$work/End.swift"
grep -q 'struct EarsEnd' "$work/End.swift"
# The Mac's link needs only the Keychain replaced.
cat > "$work/Vault.swift" <<'S'
import Foundation
enum ProviderVault {
    nonisolated(unsafe) static var kept = [String: Data]()
    static func data(_ name: String) -> Data? { kept[name] }
    static func write(_ data: Data, _ name: String) throws { kept[name] = data }
}
S
sed '/^\/\/\/ Holds the sign-in/,$d' iOS/App/Planner/ChatGPTPlan.swift > "$work/ChatGPTPlan.swift"
swiftc -swift-version 5 -parse-as-library iOS/App/{LaunchName,Channel,TypingLayout,FlightPolicy,PhoneMove,ScreenPatch,ScreenPose,ThermalEnvelope}.swift \
    iOS/App/Planner/{PlanStep,ScreenText,PlanExecutor,RouteMemory,NavigationMemory,PlanPrompt,Provider,Steering,VoiceGate,SpeechSense}.swift \
    "$work/End.swift" "$work/Vault.swift" iOS/App/Planner/{MacLink,DeviceMemory,SharedMemory}.swift "$work/ChatGPTPlan.swift" Tests/Flight/Plan.swift -o "$work/plan"
if command -v node >/dev/null; then
    # Both ends of the bridge have to agree on every byte (legacy line + v2 zero-copy binary).
    line=$(node --input-type=module -e 'import { close } from "./Bridge/seal.mjs"; console.log(close(Buffer.from(JSON.stringify({ text: "from node" })), Buffer.alloc(32, 7), "node:3"))')
    binframe=$(node --input-type=module -e 'import { closeRaw } from "./Bridge/seal.mjs"; console.log(closeRaw(Buffer.from(JSON.stringify({ text: "binary node" })), Buffer.alloc(32, 7), "v2:ans:9:0").toString("hex"))')
    "$work/plan" "$line" "$binframe" > "$work/out" || { cat "$work/out"; exit 1; }
    grep '^ASK ' "$work/out" | cut -c5- | node --input-type=module -e '
        import { Door } from "./Bridge/seal.mjs"; import { readFileSync } from "node:fs"; import assert from "node:assert";
        const line = readFileSync(0, "utf8").trim(), door = new Door(Buffer.alloc(32, 7)), ask = door.read(line);
        assert.equal(ask.messages[0].text, "héllo"); assert.equal(ask.model, "claude:sonnet"); assert.throws(() => door.read(line));'
    grep '^BINASK ' "$work/out" | cut -c8- | node --input-type=module -e '
        import { Door, FRAME_MAGIC, FRAME_REQUEST, FRAME_HEADER_LEN } from "./Bridge/seal.mjs"; import { readFileSync } from "node:fs"; import assert from "node:assert";
        const raw = Buffer.from(readFileSync(0, "utf8").trim(), "hex");
        assert.equal(raw[0], FRAME_MAGIC); assert.equal(raw[1], FRAME_REQUEST);
        const sid = raw.readUInt32BE(2), len = raw.readUInt32BE(6);
        assert.equal(sid, 7); assert.equal(len, raw.length - FRAME_HEADER_LEN);
        const door = new Door(Buffer.alloc(32, 7)), ask = door.readBinary(raw.subarray(FRAME_HEADER_LEN), sid);
        assert.equal(ask.messages[0].text, "héllo");
        assert.ok(Buffer.isBuffer(ask.messages[0].image));
        assert.deepEqual([...ask.messages[0].image], [0xff, 0xd8, 0xff, 0xe0]);
        assert.throws(() => door.readBinary(raw.subarray(FRAME_HEADER_LEN), sid));'
    grep -vE '^(ASK|BINASK) ' "$work/out"
    KESTREL_SWIFT_TEST_CLIENT="$work/plan" node --test Bridge/*.test.mjs >"$work/bridge" 2>&1 || { cat "$work/bridge"; exit 1; }
    echo "Passed the bridge checks"
else "$work/plan"; fi
