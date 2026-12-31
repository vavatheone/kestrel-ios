# Memory on iPhone and iPad

This fork adds a device-only memory store, optional conversation summaries and a memory editor to the **planner**. It keeps the existing Windows and Mac bridge. The app does not import your ChatGPT saved memories or chat history.

## Set it up on iOS

1. Open Kestrel → Settings → Your AI and select the planner if you are using a different mode.
2. Open **Settings → Memory → This device**. No computer is needed for memory storage. If you choose a computer-hosted AI, it still needs a connection for inference.
3. Tap **Add memory**, enter a short fact such as “I prefer answers in Italian”, then tap **Save**.
4. Start a new call and ask what language you prefer. You can also ask to remember or forget a fact in a call when **Let AI add and forget facts** is on.
5. Search saved text, tap an item to edit it, or swipe left to delete. Clear the search to see the option to delete everything in the selected store. Bulk deletion in Settings asks first.

For manual management, switch off both **Let AI add and forget facts** and **Save conversation summaries**. Your saved items are still used in planning. Choose **Off** to stop using them.

| Mode | Storage and effects |
| --- | --- |
| Off | Keeps both stores intact, stops new memory lookups and updates, and skips bridge memory exchanges. This does not disable Kestrel’s separate local action shortcuts. |
| This device | Uses a separate file on the iPhone or iPad. Supports up to 1,000 facts and 100 recent summaries. Pairing or switching modes does not import or upload these items. |
| Computer | Uses the existing shared list, up to 300 facts, with a cached copy and pending changes on the phone. Changes affect paired devices. This mode also enables existing route sharing when the computer permits it. |

Unpaired devices start with memory off. Existing computer pairings default to Computer mode to preserve the previous behavior. The computer must also have Shared memory enabled. The last mode you select is remembered. The two stores are independent, so choose where to save a fact before adding it.

## Optional Windows or Mac sync

Open **Settings → Shared memory** on the computer and turn it on. Select **Computer** on iOS and use the existing pairing, or paste a pairing link from **iPhone & iPad** on the computer. Pull down to refresh. If the computer is temporarily unavailable, Kestrel uses its existing shared cache and retries pending updates on a later exchange. Deleting a shared fact offline may take time to reach other devices. Turning sync off does not erase the computer’s file.

## What goes to the AI

- Storage on the phone does not make model requests offline. The selected provider, including a computer acting as the AI provider or a configured fallback, can receive recalled text along with the usual planner input. Start a fresh call after changing or deleting memories. Nothing here retracts content already sent.
- For each request, the phone compares words locally, ignoring case and accents. Rarer matches rank higher, with recency breaking ties. A few recent items can fill gaps. Each new selection has a budget of 10 items and 2,200 characters. Previous turns in a call can still contain earlier selections. Use Settings for a complete list.
- **Save conversation summaries** starts off. When enabled in This device mode, the planner asks for a short recap in the same model response. Only completed single-step answers or results are eligible. Multi-step actions and memory changes are skipped. There is no separate AI request, transcript archive or screenshot in the device memory file. A model can omit a recap or make a mistake. Switching summaries off stops new ones. Delete existing summaries separately if you no longer want them recalled.
- The device file uses iOS complete file protection and atomic writes. An unreadable store is preserved. Filtering common secret patterns is best effort. Never enter passwords, codes or other secrets. Owner-entered text is stored as supplied.
- Storage is limited to 500 UTF-16 units per item. Once device facts reach capacity, delete a fact before adding another. The oldest summary rolls off when a new one exceeds the summary limit.

## Implementation and verification

| Source | Responsibility |
| --- | --- |
| [DeviceMemory.swift](../iOS/App/Planner/DeviceMemory.swift) | Protected persistence, editing, recap validation and local ranking |
| [SharedMemory.swift](../iOS/App/Planner/SharedMemory.swift) | Mode selection, planner context, shared sync and isolated local writes |
| [PlanCall.swift](../iOS/App/Planner/PlanCall.swift) | Request-specific retrieval, mode changes and successful reply handling |
| [ProviderDesk.swift](../iOS/App/Planner/ProviderDesk.swift) and [ProviderPage.swift](../iOS/App/Planner/ProviderPage.swift) | iOS controls, editor, search and pairing |
| [Plan.swift](../Tests/Flight/Plan.swift) and [Check.swift](../Tests/Flight/Check.swift) | Offline behavior tests and Settings UI scenarios |

On a Mac, run `bash Tests/Flight/Plan.sh` for the planner and bridge integration checks. Run `bash Tests/Flight/run.sh --build` to compile the test app, or `bash Tests/Flight/run.sh` to exercise the simulator UI. The [branch workflow](../.github/workflows/iphone-memory.yml) uses one Mac job to build and upload the unsigned IPA, run the planner and bridge checks and compile the UI test app without running the simulator. For pushes to `feat/iphone-memory` touching iOS, Flight tests or that workflow, include `[publish ipa]` in the head commit message to publish after the checks pass. A Linux job in that same run verifies the archive and attaches `Kestrel.ipa` and its SHA-256 checksum to a GitHub prerelease. It uses the Mac artifact without rebuilding. If only publication fails, rerun the failed Linux job. The unsigned IPA needs signing before installation. See [Development](Development.md) for requirements.

For a real-device check, save a unique fact in This device, quit and reopen Kestrel, verify recall, then switch to Computer and confirm the fact is absent. Add a different shared fact, check it from the computer, then return to This device. Check that deleting a local item leaves the shared one intact. Use harmless test data.
