# Handoff: Apple Watch → STT → Convex Voice Capture

**Status:** Spec / handoff. Authored in `ios-template` (wrong repo for implementation).
**Target repo for implementation:** the Hui app + its Convex backend (e.g. `huihui-canvas-dealt`, or wherever `convex/` lives).
**Goal in one line:** Press a mode button on Apple Watch → speak a thought → text lands in Convex → every existing Hui view updates instantly.

---

## 1. What we're building

A standalone watchOS app whose home screen is the six **HandsFreeMode** buttons you already have:

| Mode | Icon | Meaning |
|------|------|---------|
| `awake` | ☀️ | First thoughts of the day |
| `shower` | 🚿 | Creative epiphanies / problem-solving |
| `commute` | 🚗 | Transit contemplations |
| `workout` | 🏃 | Exercise-induced clarity |
| `social` | 🍹 | Social setting insights |
| `goodnight` | 🌙 | End-of-day reflections |

Tapping a button opens watch dictation, returns a text chunk, and ships it to Convex tagged with that mode. **The mode is the only thing each button varies.**

The watch is a **write-only producer**. It holds no subscription, renders no list. All reading/classification/display stays in your existing TS/React views — they update for free because Convex is reactive on the read side.

---

## 2. Architecture

```
┌─────────────────────┐     online      ┌──────────────────────┐
│  watchOS app        │  HTTPS POST      │ Convex httpAction    │
│  [☀️🚿🚗🏃🍹🌙]      ├─────────────────►│  /capture            │
│                     │                  │   → internalMutation │
│  dictation → text   │                  │   → db.insert        │
│  local queue (disk) │                  └──────────┬───────────┘
└──────────┬──────────┘                             │ reactive fan-out
           │ offline fallback                       ▼
           │ WCSession.transferUserInfo   ┌──────────────────────┐
           ▼                              │ Existing Hui views    │
┌─────────────────────┐  HTTPS POST       │ (web / phone / TS)   │
│  iPhone companion   ├──────────────────►│  update instantly    │
│  (relays queued)    │                   └──────────────────────┘
└─────────────────────┘
```

Two delivery paths, same endpoint:
1. **Direct (preferred):** watch has WiFi/cellular/relay → `URLSession` POST straight to Convex.
2. **Fallback (resilience):** watch hands payload to paired iPhone via `WCSession.transferUserInfo` (guaranteed background delivery); the phone POSTs when *it* has a connection.

"Instant" = instant when connected; **reliably eventual** when not. The watch is offline exactly when you'll use it most (shower, no phone), so the queue is not optional.

---

## 3. The pivot question, answered

**Can watchOS take a button-down press, do STT, and send it to Convex?** Yes. Two things to keep separate:

- **STT is the easy part.** Use the system dictation UI — you get back a finished `String`, no audio pipeline, no model to ship, no per-token cost. (Long-form continuous capture is possible with the Speech framework but is not needed for "a quick thought.")
- **The real constraint is connectivity, not capture.** Design the queue + fallback first; the dictation is a few lines.

Convex has **no native reactive Swift client — and you don't want one here.** The watch is a producer; it POSTs to an `httpAction`. The reactive magic lives in the existing JS/TS subscribers.

---

## 4. Data contract

`POST https://<deployment>.convex.site/capture`
*(note: HTTP actions are served from `.convex.site`, not `.convex.cloud`)*

Headers:
```
Authorization: Bearer <WATCH_INGEST_TOKEN>
Content-Type: application/json
```

Body:
```json
{
  "clientId": "B0E1...-UUID",   // generated on watch; idempotency key
  "text": "remember to call the framer back",
  "mode": "commute",            // one of the six HandsFreeMode values
  "capturedAt": 1718000000000   // ms epoch, when the user spoke
}
```

Response:
```json
{ "ok": true, "id": "..." }
```

`clientId` makes ingestion **idempotent** — if the watch retries (or both the direct path and the phone fallback fire), you get one row, not two.

---

## 5. Convex side (backend)

### 5.1 Schema addition (`convex/schema.ts`)
```ts
captures: defineTable({
  text: v.string(),
  mode: v.string(),          // keep as string; validate against the enum in the mutation
  clientId: v.string(),
  capturedAt: v.number(),
  receivedAt: v.number(),
  source: v.string(),        // "watch" | "phone-relay"
})
  .index("by_clientId", ["clientId"])
  .index("by_mode", ["mode"]),
```
> Adjust to match your existing thought/note table if you'd rather write into it directly. `captures` as a separate intake table keeps watch writes isolated and easy to reclassify later.

### 5.2 HTTP endpoint (`convex/http.ts`)
```ts
import { httpRouter } from "convex/server";
import { httpAction } from "./_generated/server";
import { internal } from "./_generated/api";

const http = httpRouter();

const MODES = new Set(["awake", "shower", "commute", "workout", "social", "goodnight"]);

http.route({
  path: "/capture",
  method: "POST",
  handler: httpAction(async (ctx, request) => {
    if (request.headers.get("Authorization") !== `Bearer ${process.env.WATCH_INGEST_TOKEN}`) {
      return new Response("Unauthorized", { status: 401 });
    }
    let body: any;
    try { body = await request.json(); }
    catch { return new Response("Bad JSON", { status: 400 }); }

    const { clientId, text, mode, capturedAt } = body ?? {};
    if (typeof clientId !== "string" || typeof text !== "string" ||
        !MODES.has(mode) || typeof capturedAt !== "number") {
      return new Response("Invalid payload", { status: 422 });
    }

    const id = await ctx.runMutation(internal.captures.ingest, {
      clientId, text, mode, capturedAt, source: "watch",
    });
    return new Response(JSON.stringify({ ok: true, id }), {
      status: 200, headers: { "Content-Type": "application/json" },
    });
  }),
});

export default http;
```

### 5.3 Mutation (`convex/captures.ts`)
```ts
import { internalMutation } from "./_generated/server";
import { v } from "convex/values";

export const ingest = internalMutation({
  args: {
    clientId: v.string(),
    text: v.string(),
    mode: v.string(),
    capturedAt: v.number(),
    source: v.string(),
  },
  handler: async (ctx, args) => {
    // idempotency: one row per clientId
    const existing = await ctx.db
      .query("captures")
      .withIndex("by_clientId", (q) => q.eq("clientId", args.clientId))
      .unique();
    if (existing) return existing._id;

    return await ctx.db.insert("captures", {
      ...args,
      receivedAt: Date.now(),
    });
  },
});
```

### 5.4 Backend setup checklist
- [ ] `npx convex env set WATCH_INGEST_TOKEN <long-random-secret>`
- [ ] `npx convex deploy` — note the `*.convex.site` URL for the watch config.
- [ ] (Optional) a scheduled/internal action to reclassify `captures` into your main thought pipeline (zones, hui anchors, etc.).

---

## 6. watchOS side (app)

### 6.1 Mode model
```swift
enum HandsFreeMode: String, CaseIterable, Identifiable {
    case awake, shower, commute, workout, social, goodnight
    var id: String { rawValue }
    var label: String {
        switch self {
        case .awake: "Awake"; case .shower: "Shower"; case .commute: "Commute"
        case .workout: "Workout"; case .social: "Social"; case .goodnight: "Goodnight"
        }
    }
    var emoji: String {
        switch self {
        case .awake: "☀️"; case .shower: "🚿"; case .commute: "🚗"
        case .workout: "🏃"; case .social: "🍹"; case .goodnight: "🌙"
        }
    }
}
```

### 6.2 Button grid + dictation (`TextFieldLink`, watchOS 9+)
`TextFieldLink` presents the full watch text-input UI — **dictation mic, Scribble, emoji** — and hands you the finished string. This is the simplest "press → speak → text" path.
```swift
struct CaptureView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(HandsFreeMode.allCases) { mode in
                    TextFieldLink(prompt: Text("Speak your \(mode.label.lowercased()) thought")) {
                        HStack {
                            Text(mode.emoji)
                            Text(mode.label)
                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                    } onSubmit: { text in
                        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        CaptureQueue.shared.enqueue(text: text, mode: mode)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}
```
> If you want **button-down → immediately recording** (no intermediate field), swap `TextFieldLink` for a custom press-and-hold using the **Speech framework** (`SFSpeechRecognizer` + `AVAudioEngine`, watchOS 10+). That needs `NSSpeechRecognitionUsageDescription` + `NSMicrophoneUsageDescription` and live partial transcripts. Recommend shipping `TextFieldLink` first; treat continuous STT as a v2.

### 6.3 Durable queue + sender
```swift
struct PendingCapture: Codable, Identifiable {
    let id: UUID            // becomes clientId
    let text: String
    let mode: String
    let capturedAt: Date
}

actor CaptureQueue {
    static let shared = CaptureQueue()
    private var pending: [PendingCapture] = []      // persist to disk (see note)
    private let endpoint = URL(string: "https://<deployment>.convex.site/capture")!
    private let token = "<WATCH_INGEST_TOKEN>"       // inject via xcconfig, not literal

    nonisolated func enqueue(text: String, mode: HandsFreeMode) {
        Task { await self._enqueue(text: text, mode: mode) }
    }
    private func _enqueue(text: String, mode: HandsFreeMode) async {
        pending.append(.init(id: UUID(), text: text, mode: mode.rawValue, capturedAt: Date()))
        persist()
        await flush()
    }

    func flush() async {
        for item in pending {
            do { try await post(item); remove(item) }
            catch { await relayViaPhone(item) }      // fallback; keep in queue until confirmed
        }
    }

    private func post(_ item: PendingCapture) async throws {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode([
            "clientId": item.id.uuidString,
            "text": item.text,
            "mode": item.mode,
            "capturedAt": Int(item.capturedAt.timeIntervalSince1970 * 1000),
        ] as [String: Any] /* use a Codable payload struct in real code */)
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    }

    // persist()/remove()/relayViaPhone() left as stubs — see notes
}
```
**Notes for the implementer:**
- Persist `pending` to a JSON file in the app container so a relaunch doesn't lose thoughts. Encode a real `Codable` payload struct rather than the `[String: Any]` shown.
- Call `flush()` on app launch and on `WCSession`/reachability changes.
- For best background delivery use a `URLSession` **background configuration** (so a POST can finish after the app is suspended), or rely on the phone relay.

### 6.4 iPhone relay (fallback)
- Watch: `WCSession.default.transferUserInfo(payloadDict)` when a direct POST fails.
- Phone: implement `session(_:didReceiveUserInfo:)`, POST to the same `/capture` endpoint, same `clientId` → idempotent, so no dupes even if the watch *also* eventually succeeds.

---

## 7. Auth & security

- MVP: a single shared `WATCH_INGEST_TOKEN` (bearer). Store it in an **xcconfig / build setting**, not a string literal; never commit it.
- The endpoint is **write-only** and validates mode + shape; worst case of a leaked token is junk rows, not data exfiltration.
- Hardening (v2): mint a **per-device token** (short onboarding from the phone app), and/or sign payloads. Add a rate limit in the `httpAction` if abuse is a concern.

---

## 8. Project / build setup

- [ ] Add a **watchOS App target** (SwiftUI lifecycle). If the Hui app is React Native/Expo, the watch app is a **native Swift sibling** in the same Xcode workspace — it does not share JS; it only shares the Convex endpoint contract.
- [ ] Capabilities: outbound networking is default; no special entitlement for HTTPS. Add Speech/Mic usage strings **only if** you go the `SFSpeechRecognizer` route.
- [ ] If using XcodeGen (as `ios-template` does), add the watch target to `project.yml` with `platform: watchOS`.
- [ ] Config injection: `CONVEX_SITE_URL` and `WATCH_INGEST_TOKEN` via xcconfig → Info.plist → read at runtime.

---

## 9. Milestones

1. **M0 – Backend intake (½ day).** Schema + `http.ts` + `captures.ingest`, deploy, verify with `curl` POST that a row appears and existing views can read it.
2. **M1 – Watch happy path (1 day).** Six `TextFieldLink` buttons → dictation → direct POST online. No queue yet. Validate end-to-end on a real watch (dictation needs a device, not just the simulator).
3. **M2 – Durability (1 day).** Disk-backed queue, retry, idempotency proven (kill app mid-flush, relaunch, confirm exactly one row).
4. **M3 – Offline relay (1 day).** `WCSession.transferUserInfo` fallback through the phone; test in Airplane Mode on the watch.
5. **M4 – Polish (optional).** Haptic confirmation on success, last-N captures glance, complication shortcut to a default mode, continuous Speech-framework capture.

---

## 10. Open decisions (need your call)

1. **Write target:** new `captures` table (recommended, isolates intake) vs. write directly into the existing thought/note table?
2. **STT mode for v1:** system dictation via `TextFieldLink` (recommended) vs. press-and-hold continuous `SFSpeechRecognizer`?
3. **Auth:** single shared token for MVP vs. per-device tokens from day one?
4. **Reclassification:** do watch captures flow through the same zone/hui-anchor classification pipeline automatically, or sit in an "unsorted" inbox until processed?

---

## 11. Verify-it-works checklist (for the implementer)

- [ ] `curl -X POST .../capture` with valid token → 200 + row in dashboard; existing web view shows it within ~1s.
- [ ] Bad token → 401; bad mode → 422.
- [ ] Watch online: tap each of the six modes → six correctly-tagged rows.
- [ ] Watch in Airplane Mode → speak → row appears only after reconnect (queue holds it; nothing lost).
- [ ] Duplicate-delivery test: force both direct POST and phone relay → exactly one row (idempotency holds).
