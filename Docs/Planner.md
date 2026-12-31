# The planner

Kestrel can run on any model its owner already pays for. The phone listens, looks and checks by itself. The model only writes plans.

```mermaid
flowchart LR
    Mic[Microphone] --> Ears[LocalEars<br/>speech on this iPhone]
    Ears --> Call[PlanCall]
    Call -->|"open Maps", go home| Hands
    Call -->|asked before| Routes[RouteMemory]
    Routes --> Hands[PlanExecutor<br/>find, act, check]
    Call --> Line[ModelLine<br/>chosen AI, then backup]
    Line --> Plan[Plan, one JSON line per step]
    Plan --> Hands
    Hands --> Phone[Local link: taps, keys, apps]
    Phone --> Screen[Picture, text on it, controls]
    Screen --> Hands
    Hands -->|a surprise, or look| Call
```

## Hearing

Each sentence is heard twice, on the device. A quick recognizer follows along, so “stop” works at once and there is text to show. At the first pause a second one starts on the whole sentence, which gets more words right. If it isn't done in time, the quick version is used. When both agree that the sentence is whole, Kestrel waits a little less before it answers.

Names then get a check of their own (`NameRepair`): “Lozada” becomes Lazada if that app is installed and nothing else sounds like it. People's names need **Use names from Contacts** in Settings, which is off until you turn it on.

| | While you speak | The whole sentence |
| --- | --- | --- |
| iPhone, iPad and Mac | Apple's dictation | Apple's `SpeechTranscriber` |
| Windows | Kroko | NVIDIA's Parakeet |

## Why plans

A tap takes a few hundredths of a second. A model takes a second or more. With one step per answer, nearly all of a request is waiting. Here one answer covers every page the model already knows, and steps start while the rest is still being written. The model is asked again only when the screen isn't what the plan expected.

A plan is plain text, one JSON object to a line (`PlanStep`, `PlanPrompt`). No service's tool calls are needed, so anything that streams text can plan.

## Local actions

With Instant commands enabled, the iPhone and iPad can open apps, scroll, repeat a recent scroll and use visible controls locally. Try “Show General settings” or “Open Accessibility settings” on a new device. Each page must pass its screen check. If a step fails, the planner gets the attempted steps and a fresh picture.

Settings pages such as Bluetooth, Wi-Fi, Battery and Siri open directly by their address, without the AI. Say “Open Bluetooth settings” or “Show Battery in Settings”. Kestrel checks for words that only that page shows. If they don’t appear, for example because your region names them differently, the planner carries on from there. The addresses are from Mobile Dive.

On Mac, standalone commands can open an app, scroll, use a supported shortcut in the frontmost browser or press a uniquely matched accessibility control. A repeat scroll expires after 15 seconds or when the foreground app changes.

The bridge can omit an identical JPEG on the next turn of the same live session. A fresh session still receives the picture.

## What keeps it honest

- A place on the picture counts only while that part of the screen still looks the same. After that, a step has to find its words. Two matches without a clear place are refused.
- A switch is read first and left alone if it is already right. If its state can't be read, the plan stops.
- A step that was sent is never sent again. If its check fails, the model is told it was sent but not confirmed.
- A request has no fixed number of steps. It ends when at least twelve answers in a row and a minute changed nothing, when there is no picture for 20 seconds, or after 400 answers.
- “Done” needs a check that came true or a screen that changed. An answer needs a picture from after the last step.
- iPhone, iPad and Mac each remember up to 100 completed workflows, including workflows in third-party apps. When the request matches, Kestrel can replay a verified route that starts by opening a named app and uses checked navigation or explicit switch states. Other workflows give the planner the previous UI steps to adapt to the current screen and request. Saved steps omit coordinates, typed text, URLs and final replies. Two consecutive replay failures retire the automatic route and retain the steps as planner context.

## Services

| Service | Pays | Needs |
| --- | --- | --- |
| ChatGPT plan | Your subscription | [Sign in with ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source/sign-in), OpenAI's way for open source apps |
| Your computer | The Claude Code, Codex and Antigravity accounts signed in to Kestrel there | The bridge below, or [Kestrel for Windows](Windows.md), on the same Wi-Fi or [from anywhere](#from-anywhere) |
| OpenAI, Claude, Gemini, OpenRouter, OpenCode Go | Your API account | A key |
| Other server | Nobody, or its owner | An address that speaks OpenAI's chat completions |

There is no direct Claude subscription sign-in. Anthropic doesn't offer one to other apps, so a Claude plan works through Claude Code on your Mac.

A backup takes over when the first service is out of allowance or can't be reached, and only before any step of the plan arrived.

## The bridge

```
node Bridge/mac.mjs --copy
```

Then open Your AI → Your computer on the iPhone and paste. The link holds a code that works once, for ten minutes: treat it like a password until then. The device trades it for a key of its own. `node Bridge/mac.mjs --devices` lists the devices and `--remove <id>` cuts one off, which Kestrel Settings on the computer can do too. The others don't notice.

Each question and answer is sealed with the device's key (ChaCha20-Poly1305) and good once. Claude Code runs without tools, settings or saved sessions. The bridge uses the newest Codex on the Mac, including the one inside the ChatGPT app, because an old one isn't told about new models. Codex runs with its shell, web search, code runner, other agents and MCP servers off, read-only, and every permission request refused. Codex still reads your global `AGENTS.md`, because it has no switch for that, and is told to ignore it.

**Accounts.** In Kestrel on the Mac or PC, you sign in under **AI accounts** in Settings. Each account gets a folder of Kestrel's own, and the program's own sign-in runs in your browser. Kestrel doesn't use sign-ins you made elsewhere. The iPhone and iPad use the same accounts and never sign in themselves.

A bridge you run by hand uses every Codex, Claude Code and Antigravity sign-in it finds instead.

Your AI lists the accounts and marks the one in use. Pick another there. `node Bridge/accounts.mjs` lists them on the Mac, and `node Bridge/accounts.mjs add codex work` signs in to one more (also `claude` and `antigravity`, with any name). The iPhone gets their names, email addresses and plans, never a token or a folder. An account that has signed out gives an error and is never swapped for another.

### From anywhere

In Kestrel on the Mac or PC, open **Settings → iPhone & iPad** and turn on **Use it away from home**.

1. Choose **Sign in** and sign in to [Tailscale](https://tailscale.com), or make a free account.
2. If it asks for one more page, choose **Allow**. That allows [Funnel](https://tailscale.com/kb/1223/funnel), which gives the computer an internet address.
3. When it says **On**, open Kestrel once on the iPhone or iPad on the same Wi-Fi, so it learns the address.

There is nothing else to install, on the computer or the phone. The app tries the Wi-Fi first and the internet a moment later. Turning it off closes the address. The sign-in stays on the computer, in Kestrel's own folder.

- Anyone can knock at that address, and its name appears in public certificate logs. Without a device's key they get nothing: at most eight unproven connections stay open, for up to 30 seconds each, and the oldest makes room.
- Tailscale's relay passes on TLS it can't read. Inside it every line is sealed with the device's key as well.
- The computer has to be awake and online with Kestrel open. While this is on, a Mac that is plugged in stays awake with the lid open. A PC follows its own sleep settings.
- On cellular alone, iOS needs a brief Airplane Mode switch when a call starts. [A shortcut](CellularShortcut.md) can handle it.

**Without the Mac app**, for a bridge you run yourself, `brew install tailscale` and `bash Tools/anywhere.sh` do the same. `bash Tools/anywhere.sh off` closes the address and `status` shows it. Kestrel's switch then shows that it's on and leaves it alone.

## Shared memory

On iOS, see [Memory on iPhone and iPad](iOS-Memory.md) for device-only storage, manual editing, optional summaries and selective recall. The steps below describe computer sync.

Tell Kestrel something on one device and ask about it on another, in your own words: “my sister's called Mei”, “remember the locker code word is Thor”, “I went bouldering yesterday”, then “who's my sister?” or “what did I do on Sunday?”.

1. On your Mac or PC, open Kestrel’s **Settings** and turn on **Shared memory**. It's off until you do.
2. An iPhone or iPad already connected to that computer needs nothing else. For a new one, choose **Show code** under **iPhone & iPad** and scan it.
3. To see what is saved, open **Settings → Memory → Computer** on the iPhone or iPad. Swipe a line to forget it everywhere.

How it works:

- On iOS, the AI you chose gets selected facts and today’s date with your requests, and has two steps of its own, `remember` and `forget`. No fixed phrases are needed. It also saves lasting things you mention about yourself without being asked to.
- The list is one file on the computer, up to 300 facts. When it is full the oldest go first.
- Each iPhone and iPad keeps a copy. If the Mac is asleep it still knows what it knew, and delivers anything new when the Mac is back. The Mac has to be reachable for another device to hear about it.
- Turning it off on the computer stops every device from reading or saving. The file stays, so turning it on again brings everything back.

## Navigation memory

Kestrel learns individual moves in Clock and Settings, such as which control opens a page and what text verifies that you reached it. When you ask for something different, the planner can combine those moves from the current screen. Exact repeats can still use a guarded route without another planner call.

With Shared memory on, iPhone and iPad exchange learned moves and exact routes through the bridge on your computer. Mac navigation stays on the Mac. Only known app controls and page labels enter the navigation map. A move that fails twice is hidden on that device until it succeeds there again.

## What is shared

Your voice stays on the iPhone. The chosen service gets a picture of the whole screen for each plan, including notifications, your words as text and what was done. So does the backup if it takes over. Keys and sign-ins are in this iPhone's Keychain. With memory on, it also gets selected saved items. Remembered routes stay on your devices.

## Checks

`bash Tests/Flight/Ears.sh` plays recorded sentences through the real listening code on a Mac, silently: near, soft and over a fan. Run it after touching `LiveVoice` or `LocalEars`. It takes half a minute.

Words heard during a request don't replace it. The model gets both and says whether they were meant for it. If not, the request carries on.

`make test` covers the planner, every service's format, the sign-in and both ends of the bridge offline. `bash Tests/Live/run.sh` runs whole requests against Apple's apps in a simulator, with a real model. It uses your plan.

On a real iPhone, whole spoken requests have run through the bridge on Wi-Fi, and the connection test passed over 5G. Not checked there yet: ChatGPT sign-in, API keys, other servers, and a whole request over 5G.
