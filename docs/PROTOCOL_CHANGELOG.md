# Protocol and storage changelog

What each release added to what OurNet writes, and what it still reads. Store
rollouts are staged, so friends run mixed versions for days: every change is
additive, and anything older builds cannot read is **read in one release and
written in a later one** (see "Rollout switches").

Versions are app versions (`app/pubspec.yaml`).

## Unreleased: Linked accounts on other sites

Additive: public kind `ext_account` in `_identity` (`platform`, `handle`,
optional `removed`), travelling like `avatar` (PROTOCOL.md; `ExternalAccounts`
in core; design in the trust-graph-web note). Older builds drop it on receipt
and do not pass it on. No capability or ALPN change.

## 0.2.65: Link previews

Additive: an optional `link` field in `message` payloads, a preview of the
first web link in the text made on the sending device (`url`, `title`,
`description`, `site`, base64 `image` of at most 24 KB; `LinkPreview` in
core, design in `docs/MESSAGING.md`, "Link previews"). Older builds ignore it
and show the text as before. No capability or ALPN change.

## 0.2.62: Blocking in places, mutes and block lists

Additive: kinds `block_scope` and `block_sub` (in `_contacts`, sealed to the
author, newest wins like `contact_state`) and public `block_list` and
`block_entry` in new `blocks:<owner>/<list>` spaces (PROTOCOL.md, "Blocking").
Links gain `ournet://blocks/<owner>/<list>`. Older builds store and relay the
kinds without reading them and never follow list spaces; a block everywhere is
still the `contact_state` they know. A device that blocks someone in a forum,
chat or wall no longer takes in or passes on their objects there (in a private
group it only hides them), and its counts of proposals leave out people it
blocks. No capability or ALPN change.

## 0.2.62: Proposals and liquid delegation

Additive: kinds `proposal`, `ballot`, `delegation` and `tally` (PROTOCOL.md,
"Proposals and liquid delegation"). Older builds store and relay them without
showing them. The Voting page now shows proposals; the earlier `vote` and
`delegate` kinds are unchanged and still used for forum post votes.

## 0.2.61: Call media over iroh

Additive: a new ALPN `ournet/media/1` carrying a call's WebRTC packets as
datagrams between the two devices' call shims, when ICE finds no other path
(format in `vendor/iroh_mobile/rust/src/call_media.rs`, CONNECTIVITY.md
piece 6). Older builds refuse the ALPN, and nothing in signalling changes:
each side offers its own shim to its own WebRTC. Call entries in `message`
payloads gain an optional `route` (`local`, `direct`, `friend` or `relay`),
which older builds ignore. No capability change.

## 0.2.60: Addresses from friends

Additive: friend relay links (`ournet/fwd/1`) gain datagram kind 5, the
address a friend sees the link come from (FRIEND_RELAY.md, "Public addresses
from friends"). 0.2.59 ignores unknown kinds. No ALPN or capability change.

## 0.2.59: Friend relays

Additive: a new ALPN `ournet/fwd/1` for friend relay links (datagrams only;
format in `vendor/iroh_mobile/rust/src/friend_relay.rs`) and a new peer
capability `friend_relay`, listed while a device relays. Older builds refuse
the ALPN and ignore the capability, and they are never sent friend-relay
addresses. iroh is pinned to exactly 1.0.0 for its unstable custom transport
API. See [FRIEND_RELAY.md](FRIEND_RELAY.md). No change to `ournet/2`,
existing kinds, or required capabilities.

## Unreleased: Messages beyond friends

Additive: `message` payloads may carry `title` (a subject, at most 200
characters) and `devices` (the sender's certificates, at most 32); builds
without them ignore both, though a `title` longer than 200 or a malformed
`devices` is now refused. Messages to someone not a friend set `via` to the
chain between, as `connect` does (PROTOCOL.md, Friend lists). Older builds
already relay such objects when named in `via` and store them when addressed
to them; their chat lists show only friends, so they hide the conversation.
Readers write `read` for such messages to their own person only. Devices now
take at most 200 objects a day per non-friend author they are offered only as
a carrier. No ALPN or peer capability changes.

## Unreleased: Walls

Additive: new kinds `wall_post`, `wall_comment`, `wall_hide` (public) and
`wall_key` (private) in `wall:<person>` spaces (PROTOCOL.md, Walls). No ALPN,
field meaning or required peer capability changes. Older builds store and
relay the public kinds for spaces they follow (they follow no walls, so in
practice they are offered none) and drop `wall_key` like any private object
not for them. Subscriptions now include `wall:` spaces, so inventories list
the walls a device follows; their number is capped (224 by default, 256 in
all) under the limit every build enforces. The activity arrival trigger is
renamed `arrival_added_2` (wall posts and comments added); the old one is
dropped. New links: `ournet://wall/<person>[/<post>]`.

## Unreleased: Git plugin 0.4 range-backed browsing

Additive local host API 0.4: `file-ranges` and `index-store`, both covered by the
existing objects grant. Git pack offsets are 64-bit in a new derived cache; no
signed Git push fields, attachment payloads, ALPN or peer capabilities change.
Git 0.4 rebuilds old local indexes, including pushes 0.3 could not browse. Old
apps refuse the 0.4 plugin manifest individually; old plugins still link on the
new host. Large ref updates are batched into existing signed push records.

## Unreleased: Git plugin 0.3 repository deletion and streamed local packs

Additive plugin change; no ALPN, application version or required peer capability
changes. `x.git.delete` carries `repo`; its signed creation time retires that
repository's earlier metadata and pushes in the same space. Its push permission
rule matches `x.git.push`. Later `x.git.repo` records may recreate the name;
earlier pushes remain retired. Older plugins ignore deletion and can still show
old history. This is logical deletion, not host-object or blob erasure.

Authenticated desktop bridge attachment endpoints stream existing file payloads
(including chunk trees) around the guest's whole-file memory API. No file payload
field changes. Existing `push` requests remain accepted; the updated helper uses
`push-file` with a host-created attachment handle and pack metadata. Older apps
refuse the new endpoint/request individually. Large packs can be cloned even
when the guest cannot browse them within its whole-file memory budget.

## 0.2.48: derived-nonce marker; synced folders keep no chunk copies

Additive. A file payload may carry `nonces: "derived"`: its chunks were
sealed with nonces from the file key and plaintext (as every 0.2.47 build
does), so a device holding the same plaintext can tell it is the same file
by sealing it with that key and comparing chunk names, with nothing fetched.
Older builds ignore the field. A synced folder's files keep no copy of their
data chunks on the device that holds the folder: chunks are made from the
folder when asked for, and a build that kept copies frees them once the
folder is shown to make them. Conflict copies, and a local file the drive's
copy replaces, still keep theirs.

## 0.2.47: chunk-list trees for files over 64 MiB

Additive. A file of more than 512 chunks (over 64 MiB at 128 KiB chunks) lists
its chunks in a tree instead of inline, so files have no fixed size limit.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `chunkTree` | any payload carrying a file (`file`, `message`, `drive`, `post`, …) | Hashes of up to 512 list chunks. A list chunk is stored, encrypted and fetched like any chunk; its plaintext is the raw 32-byte hashes of the level below (up to `chunkBytes / 32`), data chunks at depth 1. `chunks` is then empty. | Refuse the payload (size over 64 MiB), so the file stays hidden rather than appearing empty. |
| `chunkDepth` | with `chunkTree` | Levels of list chunks, 1 to 6, the same for every data chunk. | As above. |

Files up to 512 chunks keep the inline `chunks` list, readable by every build.
Writing trees at once breaks the read-before-write rule on purpose: no older
build could make or accept a file this large, so nothing it could read before
becomes unreadable. Devices serve a tree file's chunks once they hold the whole
tree and have indexed it (`tree_chunks`, a local table rebuilt from the list
chunks); the `blobs` request is unchanged.

Encrypted chunks now take their nonce from the file key and the plaintext
(HMAC-SHA-256, cut to 12 bytes) instead of at random, so a device holding a
file's plaintext in a synced folder can make its chunks again and serve them
without keeping them. Readers take the nonce from the chunk as before, so
nothing changes for them. Large-file chunks are kept as files beside the
database (`blob_files`, a local table) and backups carry them as
`chunks/<hash>` entries, which older builds ignore when restoring.

## Unreleased: per-friend location levels

Additive. No new request, kind or wire field: the `position` request is
unchanged, and approximate positions are ordinary fixes at a grid cell's
centre. Two new personal-state registers sync between a person's own devices.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `locationLevel` | `note_self` register, target a friend's person ID, value `{level, until?, then?}` | How much of this person's position that friend is sent: `precise`, `approximate` or `off`; temporary until `until`, then `then`. | Stored and ignored: an older primary device sends every friend the precise position. |
| `locationLevelsFrom` | `note_self` register, target `self`, value a time | When levels were set up; friends then were written as `precise`, later ones default to approximate. | Stored and ignored. |

An older build that is the primary device ignores levels, so mixed devices
share precisely until the primary one is updated.

## Unreleased: round-trip pings

A `ping` request, answered at once with `{}`, measures the round trip to a
connected device while its row is on screen. Builds that answer it list the
`ping` capability; a peer that has announced capabilities without it is not
asked, and an older build that has not said yet refuses it as an unknown
request, whose reply times the round trip just the same. Pings go only over
an open (or pooled) connection and never dial a device. Nothing is stored and
the minimum peer capability is unchanged.

## 0.2.41: device plugins and folder deletions

Bundled Device Dashboard and Remote Input plugins use additive plugin host API
0.3 interfaces for resource monitoring, process control, mouse/keyboard input
and write-only clipboard transfer. Their live messages use the existing
`plugin` request envelope; no stored object kinds or peer minimum change.
Older apps refuse the API 0.3 packages individually. The 0.2 plugin
messages add optional fields only (`v`, `processRows`, `status`, `gpu`), and
the host refuses device capabilities to requests from devices not certified
to the same identity.

A `drive` folder revision with `deleted: true` written by folder sync may carry
`removed`, the entry IDs of its children deleted in the same pass (at most
1,000). Readers use it only while that folder is deleted; older builds ignore
it. The minimum peer capability is unchanged.

## 0.2.40: wake addresses in quick exchanges

`delta` requests and replies carry `wake` (the address, or null for none),
learnt like the full exchange's. In 0.2.39 only full exchanges carried it, and
devices that had synced before use `delta`, so existing friends never learnt
each other's wake addresses. A `delta` without the field keeps what is stored.
The minimum peer capability is unchanged.

## 0.2.39: push wake-up

Pull requests and replies may carry an optional `wake` object
(`{url, device, token}`); older builds ignore it. Local settings: `pushWake`
(off when false), `wakeServer`, `wakeRegistration`, `wakeGranted`, and
`wake/<device>` for each peer's address. The minimum peer capability is
unchanged.

## 0.2.39: saved map places and lists

Additive kinds over `ournet/2`: `map_place`, `map_list`, `map_link` and
`map_note`. Older builds store and relay them without presenting them. The
minimum peer capability is unchanged. Private records are encrypted to their
author's own devices in `_places`; shared records use the existing group
space and membership/key machinery. `map_note` is presented only in the
personal space. IDs and Lamport clocks identify independent registers;
deletions are tombstones, ties use signed object ID. Group owners carry
current records forward through existing history-sharing flows.

`ournet://place/<latitude>/<longitude>?name=...&emoji=...` is a self-contained
user-shared point, never a note or a capability to read a private record.
Live `position` and legacy `location` semantics are unchanged.

Local setting `mapView` stores `[latitudeE7, longitudeE7, zoomMilli]` as
integers, fixing camera persistence through canonical storage. Legacy
`mapCamera` values remain readable and retain their original interpretation.

## 0.2.38: optional, changeable recovery phrase

Additive; no change to `requiredCaps` or the ALPN.

- A sealed root (`ournet/root/2`) may carry `phrase: false`: it was sealed
  with an empty phrase, at the lowest Argon2id cost, and opens without
  asking. Older builds ignore the field and open it with an empty phrase.
  Phrases have no minimum length any more, nor do backup passphrases; the
  app rates them instead.
- New kind `sealed_root` in `_identity`, sealed to the author's own devices
  only: `{sealedRoot, changed}`, the copy of the root the authoring device
  now holds. `changed: true` marks a phrase set there; the person's other
  devices keep their own copy until the new phrase opens the new one, or
  they decline it. Each device announces its copy once, so others can show
  which devices still use another phrase. Older builds store and relay it
  like any unknown kind.

## Unreleased: forum votes

Additive; no change to `requiredCaps` or the ALPN.

- Forums show up and down votes using the existing `vote` kind (`object`,
  `value` 1, -1, or 0 to withdraw); each person's latest vote counts. Public
  forum posts get public votes in the forum's space, which travel to its
  subscribers. Group forum posts get votes sealed to the group like
  `room_post`, pointing at the post's `copyOf` for shared history copies.
  Older builds store and relay them; their Voting page counts only the public
  ones.
- A post's author counts as upvoting it until they vote on it themselves;
  nothing is published for that.

## Unreleased: plugins

See PLUGINS.md. All additive; no change to `requiredCaps` or the ALPN.

- Plugin kinds `x.<plugin>.<name>`: every build checks them only against a
  64 KiB payload cap and the generic field rules, then stores and relays them
  like any unknown kind. Older builds already did the same.
- Optional signed envelope field `app` (`<plugin>@<version>`, at most 64
  characters) on objects a plugin publishes. Older builds ignore it; this
  build refuses an object whose `app` is not such a string.
- Live request `plugin` (`{plugin, payload}`), refused by builds or devices
  without that plugin running.
- Live request `datagrams`, held open while QUIC datagrams framed
  `[1][channel length][channel][data]` flow on its connection. Older builds
  refuse it.
- Capabilities `p:<plugin>` for running plugins that take live messages.

## Unreleased: public names, friend listings, forum and message links

- Public forums and chats are called by name (`PublicNames`): a forum's space
  is its slug, a chat's is `chat:<slug>`. Older owner-bound spaces keep working.
  An older build lists `chat:<slug>` among its forums and does not carry its
  messages for friends.
- New public kind `listing` in the internal space `_listing`, and personal
  state `noAdvert`. Only builds that follow `_listing` are offered listings,
  and listings are offered only by their author, so older builds see nothing
  new on the wire. No change to `requiredCaps`.
- New text links `ournet://forum/...`, `ournet://post/...`,
  `ournet://message/...`; builds without them show the text as written.

## 0.2.30: public chats, scopes

- New public kinds `chat`, `chat_msg` and `chat_hide` in spaces
  `chat:<creator>:<random>`, and text links `ournet://chat/...`
  (see "Public chats" in `PROTOCOL.md`). Additive: older builds store and pass
  them on without reading them. Joining a chat subscribes to its space, and
  subscriptions replicate between a person's own devices, so an older build
  of that person lists a joined chat among its forums, under its address and
  with no posts, until it is updated.
- `Calendar` refuses to write an event with an empty audience. Reading
  already ignored such events, and no build writes them.
- The scope switcher (`SCOPES.md`) changes only the UI: no new fields.
- Local settings, not synced: `lastScope`; read floors `roomFloor/<space>`
  and `floor/<kind>/<space>` (worked out from the read marks on first use).
  Group unread counts start from the floor, so an entry that arrives dated
  below it counts as read.

## 0.2.29: 0.2.27 is the oldest peer; fewer requests

**Breaking for old peers.** Sync requests and replies must list the
capabilities `cursor_paging`, `multi_request` and `since_sync`; a device
refuses `pull`, `push` and `delta` from a peer that does not (0.2.26 and
older, including the Store's 0.2.9) with the error "The other device runs an
older OurNet: both need 0.2.27 or later", and stops a sync whose `pull` or
`delta` reply lacks them. Release this to the Store and Play together.
Numbered `window` inventories and whole-evidence offers are gone.

| Field | Where | Meaning | 0.2.27 and 0.2.28 |
| --- | --- | --- | --- |
| `have` values | inventory | Empty strings; only the keys are read. | Read only the keys, since every inventory carries `paths`. |
| `caps: [..., 'delta_items']` | as `caps` | Takes `items` in `delta`, and answers with `items` and `more`. | Ignore it. |
| `items` | `delta` request | Objects the asker wrote and never handed over (a page as in `push`), stored before answering. | Never sent to them. |
| `items`, `more` | `delta` reply | The request's items with this device's receipts, and its own new objects. | Never asked of them. |
| `view: [ids]` | `push` request | The reply's `view` is an inventory of these objects as held after the push. | Ignore it. |
| `caps: [..., 'concurrent_streams']` | as `caps` | Answers up to four requests on one connection at once. | Ignore it; sent one at a time. |
| `caps: [..., 'blob_batch']` | as `caps` | Answers `blobs`. | Ignore it; asked with `blob`. |
| `{type: 'blobs', object, hashes}` | request | Up to 16 chunks of the file `object` carries. The reply is a JSON line `{sizes: [n or null, ...]}`, a newline, then the chunks' bytes in order. | Never sent to them. |

Other changes, without a wire field: a local change syncs only with the
devices it concerns; four syncs run at once, devices heard from most recently
first; an admitted device that finds all eight inbound connections in use is
answered with the error "Busy: try again shortly" and retries within seconds;
empty pushes are not sent.

**Rollout switches.** `WireFormat.saltedWraps` and `WireFormat.versionedBlobs`
are on: every supported peer reads both (since 0.2.4).

## 0.2.28: faster local writes

No wire change. The profile database and the map tile cache use
`PRAGMA synchronous=NORMAL` (WAL mode): commits no longer wait for storage, and
only a power cut or an OS crash can undo the last moments of them; the
database is never corrupted. Nothing new is stored.

## 0.2.27: syncing only what changed; native crypto

Additive. Devices that list the capability `since_sync` keep a change log
and, once they have agreed, exchange only what changed since.

**Database.** A new table `sync_changes(seq AUTOINCREMENT, object_id)` gets
a row from triggers for every object and evidence record stored; the newest
50 000 are kept. Settings `syncEpoch` (random, per database) and `syncMarks`
(per peer: `mine`, `theirs` change numbers and `myPolicy`, `theirPolicy`
digests). Backups leave both settings out, so a restored profile starts a new
epoch. Older builds ignore the table (its triggers keep filling it).

**Marks.** A device records a mark for a peer when a full sync walks to the
end of history with nothing changing on either side, or when a `delta`
exchange ends with both agreeing. A side's *policy digest*
(`Node.policyDigest`) covers its epoch, subscriptions, revoked devices, the
certificates and group keys it shares with that peer, and whom it blocks.

**Exchange.** With a mark, a device sends `delta` (`since`: the peer's change
number in the mark, `policy`: the peer's digest in the mark, `changes`: an
inventory of its own objects changed since its number). The peer answers
`full: true` when its digest differs, its log no longer reaches `since`, more
than 512 objects changed, or one of them is of kind `room`, `room_invite` or
`revoke`; the asker also syncs in full when its own digest or log says so.
Otherwise the reply carries `seq`, `policy`, `changes` (the peer's own changed
objects) and `view` (what it holds of the asker's). When either side lacks
something, `pull` with `only: [ids]` and `push` move those objects alone,
until both agree. Unchanged devices exchange one request of about 2 KB, in
place of up to 16 inventories of 2000 entries each way.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `caps: [..., 'since_sync']` | as `caps` | Answers `delta` and limited `pull`. | Ignore it; they are never sent either. |
| `{type: 'delta', since, policy, changes}` | request | See above. | Refuse it (never sent to them). |
| `seq`, `policy` | `pull` reply | Where the replying device's log stood, and its digest for the asker. | Ignore them. |
| `only: [ids]` | `pull` request | Offer just these objects; the reply's `inventory` covers them and `more` says the page was full. | Never sent to them. |

`delta` joins the requests that share a pooled connection.

**Native crypto.** Ed25519, X25519, ChaCha20-Poly1305, SHA-256 and Argon2id
run in a Rust library (`native/`) where it is built, with byte-identical
results; anything it does not confirm (a signature, a box that does not open)
is decided by the Dart code as before. Nothing on the wire changes.

## 0.2.26: several requests per connection

Additive, no database change. A device that lists the new capability
`multi_request` answers several requests on one connection, one stream each,
in turn, and waits up to 5 s for the next before closing. A device sends
`pull`, `push`, `blob`, `position` and `typing` requests to such a peer on one
pooled connection, closed 3 s after its last request; other requests, and
every request to a peer without the capability, still take a connection each.
A sync session or a file's chunks therefore need one handshake instead of one
per request. When all four inbound slots are taken, a connection waiting
between requests is closed to admit a new one; its caller resends on a new
connection.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `caps: [..., 'multi_request']` | as `caps` | Serves several requests per connection. | Ignore it; they close after one request, and are only ever sent one. |

## 0.2.25: algorithm identifiers

Additive. Everything new builds sign or seal names its algorithm, so a
successor (a post-quantum signature, say) can be added later without
guessing at old data. Nothing already stored is re-signed or re-hashed.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `sig: 'ed25519'` | signed object `data`, evidence `data`, device certificate `data`, revocation `proof` | The signature algorithm, covered by the signature itself so it cannot be swapped. Absent means Ed25519. Data naming another algorithm fails verification. | Ignore it; the signature covers it. |
| `aead: 'chacha20-poly1305'` | encrypted payloads (beside `box` and `wraps`) | The cipher of the box, every wrap and the group seal. Absent means ChaCha20-Poly1305. A payload naming another cipher is refused. | Ignore it. |
| `aead: 'chacha20-poly1305'` | sealed roots, sealed backups (beside `kdf`) | As above. A sealed root naming another cipher is invalid; such a backup asks for a newer version. | Ignore it. |

Blobs already carry a version byte, and wraps `kem`; local preview caches are
never exchanged and are unchanged.

## 0.2.24: per-path handoff evidence, one storage limit

Additive. Evidence was one set per object, merged between every holder and
capped at 128 records, so an object stopped being offered after about 63
device deliveries in total: forum posts past that many subscribers, messages
in groups of about 32 people with two devices each, and profiles, friend lists
and revocations in any network of more than about 60 devices. Every holder
also saw every delivery, with device names and times.

Now a device keeps the chain that brought an object to it and its own
deliveries, and reconciles with each peer only what the two should share
(see [Handoff evidence](PROTOCOL.md#handoff-evidence)). The per-object cap is
gone; 128 records now bounds one received item, which is a path.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `paths` | inventory | Object ID to the first 16 hex digits of the digest of the evidence this device should share with the peer; objects with none are left out | Ignored. They compare `have` and are sent all evidence, as before, except an object with more than 126 records, which they would refuse: sent only when they lack it, with its path |

Builds without it keep merging what they are sent, so while one of them
holds an object, evidence passed through it still spreads, and still stops at
their 128 records. A device hands an object on along the shortest chain it received it by, and
does not offer an item carrying more than 128 records, which a receiver would
refuse on every sync.

Storage: the 512 MiB bound on objects received from peers and the 512 MiB
bound on files are replaced by one limit on both together, `storageLimit` in
settings (20 GiB by default), with a warning past `storageWarning` (5 GiB by
default). `receivedBudget` is no longer read. Older builds keep their own
512 MiB checks.

Local storage: a derived table, `evidence_routes`, records
each evidence record's signer and what it names. It is filled from the stored
evidence when a profile is first opened by this build, and kept by trigger.

## 0.2.23: re-shared group entries shown at their original time

No protocol change. Local storage only: each device remembers, in settings
(`everyday/first/<author>/<entry>`, cursor `everyday/firstCursor`), when a
group entry written without `sent` was first written, from versions its author
signed. A re-shared copy without `sent` (as 0.2.21 and earlier made them) is
shown at that time when this device holds the original. Profiles from earlier
builds read their group items once more to fill it in.

## 0.2.22: group entries always carry when they were sent

Additive: no new fields. `sent` on `room_item` (optional since 0.2.12) is now
written on every new group entry, kept by edits, and kept by copies made when
history is re-shared. A copy of an entry from before `sent` takes the earliest
time the owner's device holds for it, from the entry's author or from an
earlier owner copy. Earlier builds left it out of copies, so such entries
moved to the newest place after a membership change; the next change by an
owner on this build puts them back. Copies are written oldest first so the
stored order follows `sent`. Older builds already read `sent`; builds before
0.2.12 ignore it.

## 0.2.21: group keys, members adding people to groups

Additive. Device wraps are unchanged, so builds without it read everything
they read before. They do not count people added by a member until the
owner's device folds them into a room record, and until then neither write
to them nor show what they write. What a member on such a build writes before
then is not sealed with the group's key, so people added later do not see it.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `groupKey` | room record | The group's key (`id`, `key`): new with every owner membership change. See PROTOCOL.md, Group keys. | Ignored. |
| `invite` | room record | `members`: any member may add people. Absent: the owner alone. | Ignored. |
| `group` | encrypted payload of private objects addressed to a whole group | The content key sealed under the group's key (`id`, `box`). | Ignored; they open their device wrap. |
| `room_invite` | new private object kind (room space, audience the members and those added) | A member adds `people` with their `certificates`, handing them `groupKey`; `epoch` is the room's. | Store and relay it unread. |
| `groupKeys` | sync inventory | The group keys the sender holds for groups shared with the receiver. Objects sealed with them are offered to the sender even when not addressed to it. | Not sent, so they are offered only what is addressed to them. |

## 0.2.19: friend lists, connecting through friends, asking to add to a group

Additive. Builds without it drop `friends`, and store and relay `connect`
and `room_add` unread, so a request still travels through friends on older
builds.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `friends` | new public object kind (space `_identity`) | Who the author is connected to (`friends`, person IDs) and their devices (`devices`, certificates). Newest wins. Offered to every peer, like `profile`. See PROTOCOL.md, Independent objects. | Refuse it on receipt and do not relay it. |
| `connect` | new private object kind (space `_connect`, `via` the people between) | `type` `request` (sender's `devices`, `via`, optional `text`) or `accept` (`request`, answerer's `devices`). Expires after 30 days. | Store and relay it unread. |
| `room_add` | new private object kind (room space, audience the owner) | A member asks the owner to add `people`, carrying their `certificates`; `epoch` is the room's. | Store and relay it unread; the owner sees nothing. |
| `connectIgnored/<id>`, `connectApplied/<id>`, `roomAdd/<id>` | settings | Requests hidden, answers applied, add requests settled, on this device. | Ignored. |

## 0.2.17: profile pictures, blocking on every device

Additive. Builds without it drop the new kinds, show initials as before and
keep their own block list.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `avatar` | new public object kind (space `_identity`) | A profile picture: `image` (base64 JPEG/PNG, ≤ 64 KiB encoded) and `type`. Newest wins; no `image` removes it. Offered to every peer, like `profile`. See PROTOCOL.md, Independent objects. | Refuse it on receipt (a public object outside the spaces they follow) and do not relay it. |
| `contact_state` | new private object kind (space `_contacts`, audience only the author) | Blocking, unblocking or disconnecting from `person` (`state`: `friend`, `blocked`, `unblocked`, `forgotten`), applied on all the author's devices; newest per choice wins. | Store and pass it on unread; their block list stays local. |
| `approvedBy`, `approved` | device certificate data | Which device added this one, and when. Covered by the root's signature like any other field. | Verify the signature as before; not shown. |
| `forgotten`, `contactStates`, `clearedRemoved` | settings | People disconnected from, when each choice was made, removed devices no longer listed. | Ignored. |

## 0.2.14: call history, retrying unreachable devices, call state

Additive. Builds without it show call entries as plain messages.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `call` | `message` payload (space `_messages`) | A one to one call entry: `video`, `outcome` (`answered`, `missed`, `declined`, `failed`), `seconds` when answered. Written by the caller when the call ends. | Show the message's `text` ("Missed call", "Call · 4 min"). |
| `state` | new one to one call signal | `muted` and `camera` booleans, sent after an answer when either changes. | `Unknown call signal`; the sender ignores the refusal. |
| repeated `offer` | one to one call signal | The same session offered again to a device that could not be reached, for up to 30 s. | Rings when it arrives, as any offer. |

## Unreleased: group calls and call robustness

Additive. Builds without it never see the new traffic.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `groupcall` | new request type over `ournet/2`, to one device | Group call presence, joining and signalling. Live only, never stored. See PROTOCOL.md, Group calls. | Answer `Unknown request`; the sender stops asking that device for the run. |
| `v: 2` | `offer` / `answer` signals of one to one calls | The sender accepts `ice` messages carrying a `candidates` list. | Ignored; candidates then go one to a message as before. |
| `restart` | new one to one call signal | A new offer with fresh candidates after a network change; the answer is in the reply. | `Unknown call signal`; the call ends when the connection is lost, as before. |

## Unreleased: maps and live location

Additive. No new object kind and no change to existing ones.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `position` | new request type over `ournet/2`, to one device | A live position: integer `lat`, `lng` (1e-7 degrees), `at`, optional `acc`, `hdg`, `spd`. Never stored as an object or forwarded. See PROTOCOL.md, Locations. | Answer `Unknown request`; the sender stops asking that device for the run. |
| `positions` | new table in the profile database | The last known position of each person, one row, replaced in place. | Never read; not part of the schema version. |
| `shareLocation`, `mapOnline`, `mapStyle`, `mapFriends`, `mapCamera` | settings | Pause sharing, allow map downloads, map type, show friends, last view. | Ignored. |
| `<profile>-tiles.db` | new file beside the profile | Cached and saved map tiles. Safe to delete. | Not present. |
| `device_positions` | new table in the profile database | The last known position of each of this person's own devices. | Never read. |
| `locationPrimary` | `note_self` register (field), value a device ID or `''` | The device that sends this person's position to friends. Syncs between their own devices. | Stored and ignored: every device keeps sending to friends until the build is updated. |
| `shareOwnDevices` | setting | Whether this device sends its position to the person's other devices. | Ignored. |

## Unreleased: calendar

Additive. Builds without it store and relay these unread.

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `cal_event` | new object kind, space `_calendar` (personal) or a group's room ID | An event, an override of one occurrence of a repeating event, or a deletion. See PROTOCOL.md, Calendar. | Store, relay and ignore. |
| `cal_rsvp` | new object kind, a group's room ID | A member's answer to an event. | Store, relay and ignore. |
| `calShow`, `calColor`, `calRemind` | `note_self` registers (target: calendar or event) | Which calendars the personal view shows, their colours, a person's own reminders. | Keep, replicate and do not display (unknown registers are accepted). |
| `ournet://event/...` | text in messages and posts | A link to an event. | Shown as written, not tappable. |

Repeats are expanded on the reader's side from one record, so a series costs one
object however long it runs. Nothing is stored per occurrence except changes.

## 0.2.11

No wire or database change. A blocked person is labelled "(blocked)" wherever their
name shows, unblocking syncs at once, diagnostics list blocked people, and file
chunks written on a removed device can be fetched by the person's own devices.

## 0.2.10

No wire or database change. Copy diagnostics failed on decimal numbers (frame
timings) because it used the signing encoder; it now uses plain JSON.

## 0.2.9

No wire or database change. Copy diagnostics gains a `history` section: counts of
private objects held and readable, what is unreadable and why, and which people
lack a profile. No content or keys.

## 0.2.8

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `ownRelay: true` | sync inventory | The sender takes relayed objects from this person's other devices. | Ignore it, so are never sent any. |

A device sends it to all peers; it is acted on only between two devices of the
same person. Such a device may then hand on, and accept without a handoff:
objects this person wrote on a device since removed, and other people's objects
whose delivery receipt was lost when a device on the route was removed. Every
signature is still checked. A removed device is still refused as a source by
friends, and a friend is never sent a removed device's work.

Reactions, edits and deletions that arrive before their message is readable are
now kept and applied once it is (`messageUpdates/<kind>/waiting`).

## 0.2.7

No wire or database change. App fixes only: the share-history dialogs open, and
Android widgets and shared files start after the connection service has run
the app before its screen existed.

## 0.2.5

No wire or database change. A device now offers its history to each of its
owner's other devices once (setting `historyOffered`), and the history button
beside a device hands over files, inbox, groups and notes as well as chats.

## 0.2.4

### Wire formats

| Field | Where | Meaning | Older builds |
| --- | --- | --- | --- |
| `v: 2` | signed object `data`, beside `domain` | Object format. Absent means the format before it. A build refuses an object whose `v` is neither absent nor 2. | Ignore it; the signature covers it. |
| `caps: [...]` | `pull` request and reply, `push` request | What the sender can do: `cursor_paging`, `blob_inline`. A feature is used only if the peer lists it. Unknown names are ignored. | Ignore it. |
| `reg: 1` | `note_op` payload | Register format. | Ignore it. |
| `driveFormat: 1` | `drive` payload | Drive revision format. | Ignore it. |
| `chunkBytes` | file manifests (`message`, `file`, `drive`, `inbox`, `room_item`, note `file:*:meta`) | Size of each plaintext chunk, currently 131072. Any power of two from 1 KiB to 1 MiB is accepted on read; anything else makes the payload invalid. | Ignore it. |
| `kem: 'x25519'` | each entry of `wraps` in an encrypted payload | How the content key was agreed. A wrap naming another scheme is refused. Room for a hybrid post-quantum scheme. | Ignore it. |
| `{type: 'pairing', v: 1, ...}` | Add device invitation (was `{pairing: 1, ...}`) | The invitation names its type and version. | **Reject it.** New builds still read the old form. |
| `{type: 'friend', v: 1, ...}` | Friend invitation (was `{friend: 1, ...}`) | As above. | **Reject it.** New builds still read the old form. |

`expires == 0` still means "never expires" on the wire. `SignedObject.hasExpiry`
names it in code; nothing changed on the wire.

### Confirmation code

Pairing and friend codes are 12 hex characters (48 bits) shown as
`ABCD-EFGH-IJKL`, up from 8 (32 bits). The first eight characters are the
earlier code, so a new and an older build still show matching prefixes.

### Cryptography

- New recovery-phrase seals use Argon2id at 128 MiB and 3 passes (was 64 MiB).
  Existing seals keep the parameters recorded in them; opening accepts up to
  256 MiB and 10 passes as before.
- Wrap key derivation gains a salt, `utf8('ournet/wrap/2')`, in HKDF. Readers
  try the salted derivation first and fall back to the unsalted one, so wraps
  from every earlier build still open. **Writing the salted form is off** (see
  below).

### Blobs

Encrypted chunks may lead with a version byte, `0x01`, followed by the nonce,
ciphertext and tag; the byte is authenticated as AEAD associated data. Readers
accept both forms. A blob from before versioning starts with its random nonce,
so its first byte is `0x01` one time in 256: such a blob is tried as versioned
and, failing authentication, as legacy. Because of that a future version byte
cannot be told from a legacy nonce, so an unknown version fails authentication
rather than being named. Unencrypted chunks carry no version byte. **Writing
the version byte is off** (see below).

### Database (`user_version` 2)

`Store._migrate` steps a database one version at a time, each in a transaction.
Version 2 moves three lists out of the settings blob:

- `device_contacts(device PRIMARY KEY, person, label, wire)`
- `device_revoked(device PRIMARY KEY)`
- `space_subscriptions(space PRIMARY KEY, since)`

and deletes the `contacts`, `revoked` and `subscriptions` settings. A profile
that never chose subscriptions starts on `general`, as before. An 0.2.3 build
refuses a version 2 database ("needs a newer OurNet version"), so a profile
cannot be moved back.

### Rollout switches

`WireFormat.saltedWraps` and `WireFormat.versionedBlobs` (`core/lib/src/model.dart`)
are both **false** in 0.2.4: this release reads the new forms and writes the old
ones. A build older than 0.2.4 cannot open a salted wrap or a versioned blob, so
turning them on before those builds are gone would make friends' private
messages and attachments unreadable to them. Turn each on in a later release,
once 0.2.4 or newer is what friends run, and record it here.

### Backup files

Settings can save a profile to one zip and restore it (`core/lib/src/backup.dart`).
This is a local file format, not something sent to peers:

- `manifest.json` (plain): `format: "ournet-backup"`, `version: 1`, `schema`
  (the database `user_version`), app version, person, device, label, time, item
  count.
- `identity.json`: the identity secrets sealed with Argon2id (default 128 MiB,
  3 passes; opening accepts 8-256 MiB, 1-10 passes) and ChaCha20-Poly1305 under
  a passphrase of at least 12 characters, bound to the person.
- `ournet.db`: a `VACUUM INTO` snapshot of the database, blobs included.

A build refuses a backup whose `version` or `schema` is newer than it knows, and
refuses to open one with the wrong passphrase or a damaged database before it
touches the profile. Restoring keeps the replaced database and keys aside until
the restored profile has opened, and puts them back if it does not.

### Not done

Device labels are inside the root-signed certificate, so a label cannot be
blanked when a certificate is shared with a friend: the signature would fail,
and every object carries its author's certificate anyway. Hiding labels needs a
certificate format whose signature covers the label separately.
## Git collaboration and native browser widgets (25 October 2026)

Git plugin 0.5 adds optional `parent`/`parentCreated` repository fields and
`copiedFrom` push provenance. Fork contents remain ordinary signed push records
with the same encrypted attachment format. New `x.git.pull` and
`x.git.pull_event` kinds describe pinned proposals, review/discussion records and
authorized state changes. Proposals bind to a target repository creation epoch;
reviews name the proposed commit. Merge publication checks the displayed head
and target ref and uses the existing push conflict semantics. Public proposals
are published in the author's public Git space; private proposals keep the
target's sharing audience. Older plugins ignore the new kinds/fields.

Host API 0.5 declares the native `CodeBrowser`, `CommitNetwork` and
`GitLocationInput` UI widgets. It retains all older WIT interfaces; no peer ALPN
or required network capability/version floor changes.
