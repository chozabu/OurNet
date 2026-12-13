# Messaging and calls

## Group calls

Every private group can have a call, in the manner of a voice channel: nobody
is rung. A call is simply there while anyone is in it. The group's page shows
"Call in progress · 3 people" with the names and a **Join** button (voice) or a
camera button (join with video), and the group list shows a small marker with
the head count. The first person in starts the call from the phone and video
icons at the top of the group. Leaving is the red button; the call carries on
for the others and ends when the last one leaves.

How it works without a server:

- **Mesh, not relay.** Every device connects directly to every other, with
  ordinary WebRTC. A voice stream is about 30 kbit/s, so even eight people cost
  each device about 200 kbit/s up, and nobody's home connection carries the
  whole call. Routing everyone's media through the first person in would put
  all of the group's upload on one phone and add a hop of delay; it would also
  make that person's battery and data plan the group's. Video is the thing a
  mesh cannot do much of, so the camera's bitrate and size to each device are
  cut as the call fills (about 1.2 Mbit/s in total however many are in), and
  a call holds at most 8 devices.
- **A host, as coordinator.** The first device in is the host. It numbers
  devices as they join, keeps the roster and tells the rest of the group (that
  is what makes "3 in call" appear for people who are not in it), and is where a
  joiner asks to be let in. It carries no media. If it leaves (or goes quiet
  for 80 s) the next-lowest device takes over, which every device works out for
  itself.
- **One request per pair.** A device offers to each that was already in; the
  answer is the reply. Candidates go in bursts, not one connection each.
- **Lost links heal.** The device that offered replaces the candidates on the
  same link when the connection drops (a phone moving from Wi‑Fi to mobile
  data), and starts again with a new link if that does not work. The same
  applies to one to one calls.

Limits and what it does not do yet: a pair of devices that cannot reach each
other directly (both behind carrier-grade NAT, no TURN configured) cannot
hear each other, which the screen shows as "Cannot connect" on that tile. The
host is the obvious relay for exactly those pairs (it can see both), and is
the planned fix alongside "call media over iroh" in
[CONNECTIVITY.md](CONNECTIVITY.md). There is no notification for a call
starting, and Android only keeps the microphone while the app is in front or
"Stay connected" is on. See [PROTOCOL.md](PROTOCOL.md#group-calls) for the
messages.

## Messages beyond friends

Anyone reachable through a chain of friends can be messaged, as RetroShare's
distant chat and mail allow. **Message** (and **Write mail**, which adds a
subject) on a person's details sends to them through the friends in between,
who carry it without being able to read it, as a request to connect travels.
Nothing is admitted: the two never sync directly, and calls, files and voice
messages, which need that, are not offered. The conversation header says
"Not a contact · via Sam, Priya".

Messages from someone you have not written to wait under **Message
requests** at the top of the chat list. Reply to accept; **Ignore** hides
the request until they write again; **Block** drops everything from them.
A sender can write three messages before the other person first answers,
and each carrier passes on at most 200 a day from any one non-friend. The
carriers can see who wrote to whom and when: OurNet is not an anonymity
tool. See [PROTOCOL.md](PROTOCOL.md#independent-objects) and
`core/lib/src/distant.dart`.

Not yet: a carrier keeps what it carries until storage rules for carriers
land (CONNECTIVITY.md, friend carriers), and the route is fixed when a
message is signed.

## Direction

Prioritise reliability, ease of use and independence from mandatory servers.
Retain the current encryption; ratcheting and security redesign are deferred.
Groups are outside this phase. Initial platforms are Android and Windows.

Direct connections and local-network operation remain useful on their own.
Optional personal nodes or chosen helpers may retain messages for recipients
who are offline. Without an available holder, a sender that goes offline cannot
deliver to a recipient that comes online later. Media relays and mobile wakeup
also need explicit, replaceable infrastructure choices; they are not implemented
by the sync improvements below.

## Implemented: delivery scheduling

- Requests arriving during an active peer exchange coalesce into a follow-up,
  and callers await that follow-up instead of silently dropping the request.
- Automatic sync, manual refresh, retries and page continuation share a queue
  with at most two active peer exchanges and one queued request per device.
- Local changes batch from the first change within a 400 ms window. Continuous
  editing no longer indefinitely resets the delivery timer.
- Stopping networking clears the batch timer, allowing resume to schedule again.
- Existing persisted message objects remain the durable outgoing source; no
  second copy or separate in-memory-only outbox was introduced.

Regression tests cover coalescing, bounded concurrency, queue recovery after
failure, real QUIC delivery during an otherwise-final exchange, delivery during
continuous changes, and offline messages surviving a sender database restart.
The long-history integration journey now uses the same queue and batching
behaviour while editing and importing a photo.

## Remaining sequence

1. Conversation history and delivery UX: indexed per-conversation pagination,
   incremental latest/unread state, operation-specific errors and retry actions.
   Verify history beyond the existing shared 1,000-message query limit.
2. Attachment recovery: retained partial transfers, restart/resume, availability
   of originals and bounded background processing with usable navigation.
3. Availability: optional forwarding holders, device discovery and mobile
   wakeup. Explicitly distinguish local saving, helper acceptance and recipient
   acknowledgement. Keep direct-only operation usable.
4. Audio: recover from connection changes, audio route controls, native incoming-call
   integration and optional TURN configuration that ordinary users can use.
5. Video and chat polish: camera controls, quality adaptation, voice messages,
   replies, reactions, edits and media navigation. (Ringing every device of a
   person with a single answer, and voice messages with transcripts, are
   implemented.)

## Acceptance

Use temporary profiles and physical devices on separate networks. Exercise
restart, lock/sleep, permission denial, loss and return of connectivity, concurrent
edits/transfers, and long histories. Follow PERFORMANCE.md for timing runs.
Local QUIC tests establish application delivery behaviour, not WAN reachability,
mobile wakeup, call quality or battery performance. Do not claim those from builds.

### Validation of the scheduling increment

- Transport: all 19 tests passed; transport and Flutter app analysis passed.
- Windows profile long-history journey: passed with PERF_ENFORCE=true, including
  the documented p95/p99 frame and maximum event-loop-delay assertions.
- Fixture: 25 notes, 30 edits each, 825 objects. During photo import and editing,
  frame-stage p95 was 1.149 ms, p99 4.538 ms and maximum sampled event-loop delay
  11.526 ms. These are one-machine observations, not comparative speedup claims.
- Report: app/build/messaging-sync-note-history-windows.json (generated output).
- Physical Android timing, WAN delivery and actual voice/video remain untested
  in this increment. The full multi-journey performance suite was not run.

## Conversation history increment

- Added a derived per-person/per-peer SQLite routing index, backfilled for
  existing profiles and maintained transactionally by insert/delete triggers.
  It stores routing metadata only; message encryption and signed objects remain
  unchanged.
- Conversation history uses 50-message keyset pages, ordered by timestamp and
  object ID. Other conversations no longer consume a shared 1,000-message limit.
  Contact previews query the indexed latest message.
- Opened conversations retain their loaded pages. Coalesced refreshes consume
  newly inserted message records in bounded batches and merge them into loaded
  ranges, including late arrivals, without requerying all loaded history in builds.
- Text sending has per-conversation activity and save-error retry. It captures
  the recipient and draft before awaiting publication; other conversations remain
  usable. Existing encrypted drafts are reused.
- Mark-read is explicitly labelled as applying to loaded messages.

Unread counts now use transactional counters maintained as messages arrive,
are marked read/unread, expire or are deleted; blocked contacts are excluded.

### Further delivery and recovery work

- While reading older messages, incoming rows are deferred behind a bounded
  dirty flag and an explicit “Show latest messages” action. Loaded rows and the
  scroll offset stay unchanged during background sync. Choosing latest starts a
  fresh newest page; older pages remain available through pagination.
- Conversation-specific retry uses the existing shared sync scheduler. Failed
  peer exchanges are retained as per-device status and cleared on success.
  A local save, holder receipt and recipient receipt have distinct labels.
- File downloads expose progress and retry without taking the global busy state.
  Verified encrypted chunks survive failures and process restarts. Export partials
  are removed after failure; retries fetch missing chunks and rebuild the export.
  Original cache/export jobs have at most two active and sixteen outstanding jobs
  per node. The UI allows at most two concurrent file exports.
- Optional text forwarding selects an existing contact using the existing signed
  `via` field. Both parties must admit/connect to that helper. Helpers retain
  ciphertext and routing metadata, without message decryption keys. Linked devices
  of the sender already qualify as holders through the existing audience policy.
  New forwarding selections apply only to new text messages; attachment originals
  are not forwarded by this setting. Direct-only use remains the default.

Remaining: bounded retention across many opened conversations; recovery of an
interrupted local attachment import before its message was published; camera/paste
import actions still using shared busy state; automatic mobile wakeup; one-answer
call arbitration across devices, audio routing/recovery, native incoming-call
integration, video controls, voice messages, replies and reactions. No physical
Android device was connected. WAN and real audio/video remain unvalidated.

### Validation, 16 September 2026

- Package analysis passed for core, transport and app. Correctness tests passed:
  58 core, 23 transport and 47 app.
- All four Windows profile journeys passed with `PERF_ENFORCE=true`:
  responsiveness, photo scrolling, note history and conversation history.
- The new conversation journey starts with 1,005 messages, loads an older page,
  scrolls down, then receives 12 messages while typing. It verifies unchanged
  scroll position and draft, opens the latest page and sends the draft.
  The measured 2.4-second phase recorded 116 frames: frame-stage p95 8.938 ms,
  p99 10.596 ms, and maximum sampled event-loop delay 15.338 ms. Initial fixture
  creation and initial sync are outside that measured phase.
- Report: `app/build/conversation_history_test-windows.json`. Other profile
  reports use the same `<test>-windows.json` naming convention under app/build.
- The profile journey uses two local nodes and protocol sync in one process.
  Separate local QUIC tests cover failed exchange retry, restart with partial
  attachment chunks and encrypted helper delivery while the sender is offline.
  These results do not establish WAN, Android sleep/wakeup or call reliability.

## Link previews

The sender makes the preview and sends it inside the encrypted message, as
`link` (see `core/lib/src/link_preview.dart`). People it goes to never contact
the site unless they open the link, so a contact cannot learn when they read a
message or what address they are at by sending a link.

- **Sender's device fetches.** Once typing pauses on a web link in a direct
  message, the app reads the page's head (at most 2 MB) for Open Graph,
  Twitter card and `<title>` tags, and its image (at most 4 MB), which the
  engine decodes at 320 px or less and the avatar encoder fits into 24 KB.
  The site sees the sender's address: Settings, "Link previews", turns this off.
- **Only public hosts.** Loopback, private, link-local and `.local`-style
  hosts are never fetched, checked after DNS and on each of at most three
  redirects, so pasting a router's address does not put its page in a message.
- **Never waits for the sender.** The message is shown at once; delivery waits
  at most 3 s for a preview still being made, then sends without one. The
  sender can remove the preview from above the composer.
- **The preview is the sender's word.** The card names the site by the host
  in `url`, never by the sender's `site`, opens `url` itself, and is only
  shown while `url` is in the message text, so an edit that removes the link
  removes the card. Out-of-bounds fields drop the preview; an unusable image
  is left out. Showing it makes no request.
- First cut: direct messages (including people beyond friends). Group chats,
  public chats and walls can carry the same field later.

## Sharing from other apps (Android)

Android's share sheet offers three ways in (0.2.67):

- **OurNet** asks where it goes in a "Share to…" sheet: Notes, a wall post
  (text only), or any chat, direct or group, most recent first, with a
  search. Dismissing the sheet asks before discarding the share.
- **OurNet → Notes** (the `.ShareToNotes` activity alias) saves straight to
  Notes, as every share did before.
- **Recent chats** (Direct Share): the eight most recent conversations are
  long-lived dynamic shortcuts (`ShareShortcuts.kt`, `res/xml/shortcuts.xml`,
  IDs `person:<id>` and `group:<space>`), published after conversation
  changes settle and removed when a chat is removed, left or blocked. Picking
  one skips the sheet. Settings › "Recent chats in the share menu" (default
  on) turns publishing off and removes them all; tapping one in the launcher
  opens the chat.

`MainActivity` stages each share in `filesDir/share-inbox` with its
destination hint and shortcut ID; `ShareInbox` (`app/lib/services`) routes
it (`routeShare`) and acknowledges it only once its destination has it. A
chat never sends by itself: the text goes into the composer and files wait
above it until the person presses send. Each part is checkpointed, so a
failed send retried, or a share shown again after a restart, sends only
what is left. A share staged in a chat and never sent stays queued and is
asked about again after OurNet restarts.
