# Prototype protocol v2

This describes the implementation, not a production security guarantee.

## Identity and admission

A person is an Ed25519 root public key. Each device has an independent Ed25519
operational key and X25519 agreement key. The root signs a certificate binding
them, with a device label. iroh authenticates the operational device key.
Adding a certificate locally admits that device; the other side must independently
admit yours. An authenticated connection alone does not confer admission.

Enrolment sends a root-signed certificate back to the requesting device, and,
unless the approving person opts out, a copy of the root secret sealed under
their recovery phrase: Argon2id (parameters carried with the copy, 64 MiB and
3 passes by default) keying ChaCha20-Poly1305, with the person's key as
associated data. Any device holding a copy can add and revoke devices once the
phrase opens it, so losing one device no longer freezes the identity. A device
from before phrases holds its root in the clear until it first adds or removes
a device, when it seals it under a phrase or none. A copy sealed without one
(`phrase: false`, lowest cost) opens without asking, so only the device's own
vault protects it. Changing the phrase on one device publishes the new copy
(`sealed_root`, to the person's own devices); each other device keeps its old
copy until the new phrase opens the new one there. Anyone who has both a
device holding a copy and its phrase controls the identity; there is no root
rotation. Root-signed revocations stop future admission and
forwarding locally once received. Revoked devices' evidence, including
historical evidence, is excluded, and a friend never takes or is sent a revoked
device's work. This person's own devices are the exception: a device that sends
`ownRelay` in its inventory is handed, by the person's other devices, what the
person wrote on a device since removed and what reached them only through one,
signatures checked, without a delivery route. Such an object can be handed
on to friends only once it has a route again: inventories for other people
leave out someone else's objects this device holds no receipt for, so a peer
that can route one (its author, or a device holding its own receipt) hands
it over afresh, and one that cannot offers nothing. Other historical validity and
recovery policy are not implemented.

Sync inventories carry root-signed device certificates with address hints.
A person's own devices receive all admitted contacts; friends receive only
that person's other devices, and a friend's certificate for any other person
is ignored. Linked devices therefore list, send and decrypt the same
conversations. Messages encrypted before a device was learned stay unreadable
there until one of the person's other devices grants their keys (below).

## Independent objects

Canonical JSON sorts map keys and admits integer numbers, strings, booleans,
nulls, arrays and maps. Signatures are domain separated. Objects contain their
device certificate, kind, space, creation time, optional expiry, audience, optional
relay audience, payload and signature. Their IDs hash the signed representation.
There is no dependency on an author's unrelated earlier private objects.

Algorithms are named where they are used, so a successor can be added beside
them. Signed data (objects, evidence, device certificates, revocation proofs)
carries `sig: "ed25519"` among the signed fields; encrypted payloads, sealed
roots and sealed backups carry `aead: "chacha20-poly1305"`, which covers a
payload's box, wraps and group seal alike; each wrap names its key agreement
as `kem: "x25519"`. Absent means those same algorithms, as written before the
fields existed. Anything naming another algorithm is refused on its own.

Public objects travel to admitted friends subscribed to their space, and to a
person's own devices when subscribed or when that person wrote them. Which
spaces a person follows is itself personal state replicated between their own
devices, one register per space, so two devices do not disagree about which
forums they keep and pass on. Private
objects travel only to author devices, selected recipient people, or explicitly
named relays. The author encrypts a payload key for each known authorised device
using X25519, HKDF and ChaCha20-Poly1305. A device enrolled later holds no key
for anything written before it, and a friend who has not yet learned of a
device keeps encrypting to that person's other devices alone.

A device that can read such an object grants its payload key to its owner's
other devices: a private `keys` object in space `_keys`, audience only its own
person, whose payload lists up to 400 `{object, key}` pairs. The object itself
is untouched, so its author, signature and time stay as they were. A grant is
believed only from the device's own person and addressed to that person
alone. Each device grants, in the background, keys for objects stored since
its last pass that another admitted device of its own cannot open. Earlier
history is granted only on request: when pairing with history shared, or
from the device list. A grant is encrypted to the owner's devices admitted
when it is written; a device added later is covered by a later grant. Older
builds store and relay `keys` objects and otherwise ignore them.

Enrolment also re-issues what its owner can re-issue, for new devices on
builds without grants: drive revisions, inbox entries, the groups and notes
this person owns, and personal note state. Each note register is copied as an
owner checkpoint that replaces only the version it copies, so concurrent
branches survive, and the note's edit time is restored afterwards. Rooms keep
their epoch: membership has not changed, and bumping it would strand what
other members wrote concurrently. Static recipient
key compromise can expose recorded envelopes: this is not a ratcheting protocol.

Inventory filters object identifiers using the same recipient policy; it does
not advertise unrelated private object IDs. Public profiles and revocations have
special propagation handling. Expired/blocked objects are excluded from views
and forwarding; expiry cannot erase recipients' copies.

Profile pictures are public `avatar` objects in `_identity`, propagated like
`profile`: payload `image` (base64 JPEG or PNG, at most 64 KiB encoded; builds
write a 256 pixel square JPEG under 48 KiB) and `type` (`image/jpeg` or
`image/png`). The newest one by `created` from its author decides; one without
`image` removes the picture. Readers decode only bytes that start with a JPEG
or PNG signature. Builds without it drop the kind on receipt, as any public
object outside the spaces they follow, and do not pass it on.

Linked accounts on other sites are public `ext_account` objects in
`_identity`, propagated like `avatar`: payload `platform` (`[a-z0-9_]{1,32}`:
`github`, `bluesky`, `mastodon`, `reddit` today; unknown ones are kept),
`handle` (at most 300 characters, canonical form per platform) and optional
`removed: true`. The newest per (author, platform, handle) decides; a removal
unlinks the account. A claim is shown as verified only when the account's
profile on that site contains the whole token `ournet:<person>`; the app
fetches public profile APIs for that, and Reddit stays unchecked (see
`ExternalAccounts`). Builds without it drop the kind on receipt.

Friend lists are public `friends` objects in `_identity`, propagated like
`profile`: payload `friends` (person IDs, at most 1000, the people the author's
devices sync with) and `devices` (the author's root-signed device
certificates, at most 32). The newest from its author counts. Two people are
linked when either lists the other and neither, having published a list,
leaves the other out; a chain is the shortest run of links between two people.
Each device publishes when its contacts say more than the newest list, merged
with that list so a person's devices converge rather than alternate.

Asking someone outside one's contacts to connect is a private `connect`
object in space `_connect`, audience the person asked, `via` the people on the
chain between (and, for a friend of a friend, every common friend), expiring
after 30 days. It is encrypted to the devices their list (or profile) names;
the people in `via` store and pass it on unread, as any private object they
relay. Payload: `type` `request`, `devices` (the sender's certificates), `via`
and an optional `text`. Accepting admits those devices and answers with
`type` `accept`, `request` (the request's ID) and the answerer's `devices`,
relayed back the same way. A device admits the devices in an answer only when
it holds the named request, written by its own person to the answerer, and
only once per answer. Nothing is admitted from a request alone.

A direct message to someone outside one's contacts is an ordinary private
`message` in `_messages`, audience that person, sent the way a `connect`
request is: encrypted to the devices their list (or profile) names, `via`
the people on the chain between (or, when the reader knows no chain, the
people who carried the sender's newest message), with no expiry. Its payload
adds `devices` (the sender's certificates, at most 32) so the reader can
answer without the sender's list, and may add `title` (a subject, at most
200 characters) on any message, so it reads as mail. Nothing is admitted:
answers, reactions, edits and deletions travel the same way, and a reader
writes `read` only to its own person, since the sender's devices are not
admitted there; the reader's receipt reaches the sender through the
carriers. A sender writes at most three messages before the other person
first answers, and a device takes at most 200 objects a day from each
author who is neither its own person nor a friend when it is offered them
only as one of the people in `via`. The people in `via` see who wrote to
whom, when, and the size; not what.

A group member who is not its owner asks the owner to add people with a
private `room_add` in the room's space, audience the owner: `epoch`, `people`
(at most 16) and `certificates` (their devices, since the owner may not know
them). The owner's approval is an ordinary membership change; the devices are
admitted as a group's members are, not as friends. Builds without these kinds
store and relay `connect` and `room_add` unread and drop `friends`.

### Group keys and members adding people

A group's room record may carry `groupKey` (`id`, and `key`, 32 bytes in
base64) and `invite` (`members`, or absent for the owner alone). An object
addressed to every reader of a group (a room's whole membership; group notes
in `<room>#<key>` belong to their room) also seals its content key under the
group's current key: the encrypted payload gains `group`, `{id, box}`, the
content key under ChaCha20-Poly1305 with associated data
`ournet/group/2/<id>`. A room record seals itself with the key it carries.
Device wraps are unchanged, so builds without group keys read as before.

Where `invite` is `members`, any member adds people with a private
`room_invite` in the room's space, audience the members and the people added:
`epoch` (the room's), `people` (at most 16), `certificates` (their devices)
and `groupKey` (the room's). The owner may write one too. A group's members
are its owner's record plus the people its invites add, in the order the
invites were written, counting an invite only once its author is a member and
only for people in its audience, up to 64; a leave counts only if written
after its author was last added. Every device reading the same records
derives the same members. Invites keep the epoch and key; the owner folds the
people they add into its next record (same epoch, next generation), so builds
without invites count them then. Any owner membership change starts a new
epoch with a new key and re-shares what the group holds under it; turning
`invite` on is such a change, and is not turned off.

Someone added holds the group's key, from the invite or any record, and so
can open what was written to the group before they joined: the originals,
not copies, with their authors and signatures. Members pass such objects on
as any other: a device offers a private object sealed with a group's current
key to a peer whose person is one of that group's readers, besides the
object's own audience, and takes one it is not addressed to when it holds the
key it is sealed with. An inventory names the group keys the receiver holds
for groups the sender is in with them (`groupKeys`), and only objects sealed
with one of those are offered this way: older builds name none, and are
offered only what is addressed to them.

## Calendar

Events are two private kinds, ignored by builds that do not know them (they
store and pass them on unread, like any unknown kind):

- `cal_event`: an event, a changed occurrence of a repeating event (an
  *override*), or a record that either was deleted. Payload: `event` (stable
  entry ID), `clock` (Lamport counter), optional `deleted`, `title`, `desc`,
  `loc`, `url`, `allDay`, `start`/`end` (milliseconds since the epoch) or
  `day`/`days` for all-day events, `repeat` (`freq`, `interval`, `days`,
  `monthly`, `until`, `count`), `reminders` (minutes before, up to five),
  `color`, `busy`, `sent`, and for an override `series` and `instance`. A voice
  note is the usual `chunks`/`key`/`size`/`name` file fields plus `audio` and
  `transcript`. Entries with the same `event` are versions of one thing: the
  higher `clock` wins and ties break on object ID. An override has the fixed
  entry ID `<series>~<instance>`, where `instance` is the occurrence's original
  start in milliseconds (the date for all-day events), so two people changing
  different occurrences never conflict.
- `cal_rsvp`: `event`, optional `instance`, and `response` (`yes`, `no`,
  `maybe`, `none`). Each person's newest answer counts, and an answer for one
  occurrence overrides their answer for the series.

A person's own calendar is `cal_event` in the space `_calendar`, encrypted to
their own devices only: it counts only when written by that person for that
person alone. A private group's calendar is the same kind in the group's room
space, encrypted to its members, accepted from a member and with every
audience member in the room record. Like the group forum it has no epochs:
whoever is a member now reads what members wrote. History shared with a new
member, and events by someone who has been removed, are republished by the
group's owner as copies carrying `history: true` and `originalAuthor`; copies
count only from the owner. A new device of the owner is handed the group's
events by the same re-issue as its posts, and one of any person's devices
gets their personal calendar from [history sharing](#identity-and-admission).

Which group calendars show in a person's own calendar, calendar colours and
a person's own reminders for an event are personal state (`note_self`
registers `calShow`, `calColor`, `calRemind`), which syncs between their own
devices only.

Event links are `ournet://event/<calendar>/<entry>` with an optional
`?at=<occurrence>`; the calendar is `_calendar` or a room ID, percent-encoded.
They are text, resolved against the events a device holds: a link to an event
a device cannot read shows as unavailable.

## Public chats

A public chat is an open, named conversation anyone can start and anyone
with its address can join (`core/lib/src/public_chats.dart`). Its address is
the space `chat:<creator person>:<random>`. Two public kinds live there:

- `chat` names it: `{name, description?}` (name 1-100 characters,
  description up to 4,000). Only records written by the person in the
  address count, newest first, so nobody else can rename it.
- `chat_msg` is one message: `{text, sent?, reply?, name?}`. `name` is the
  display name the sender chose, at most 100 characters. Nothing checks it,
  so readers show it beside the sender's key and prefer a name they already
  know for that person. Copies with an audience are ignored.
- `chat_hide` is `{object}`: the creator removing a message. Only the
  creator's count.

Chat links are `ournet://chat/<address>` with an optional `?name=`, the
address percent-encoded. They are text, so builds without them show them as
written.

Joining is subscribing to the space, a personal register like a forum's.
Messages travel as other public objects do: to friends subscribed to the
same chat, who pass them on to theirs. Read state and notifying are local to
each device: `chatSeen/<space>` is the creation time of the newest message
read, and `chatNotify/<space>` opts in to notifications. Older builds keep
and pass on these kinds without reading them.

### Public names

Public forums and chats are found by name, as on Reddit: nothing decides who
owns a name, and everyone who types "cooking" is in the same place. A name is
turned into an address by `PublicNames.slug`: lower case, spaces as hyphens,
only letters, digits, `-` and `_`, at most 60 characters, never `files`.

- A public forum's space is the slug itself (`cooking`), the same shape as the
  named forums from before, so older builds read it as they do those.
  `forum2:<owner>:<random>` forums keep their owner-bound moderation.
- A public chat's space is `chat:<slug>`. Chats with `chat:<creator>:<random>`
  keep their creator. A named chat has no creator, so no record names it and
  nobody can remove another person's message; blocking a sender is each
  person's own. Older builds do not know `chat:<slug>` as a chat and list it
  among forums, and do not carry its messages for friends who joined it.
- Two groups that start the same name without knowing of each other end up
  in one forum or chat. That is intended: where it is not wanted a more
  specific name, or a private group (which does not use names), does the job.

All public content is signed by its author's device and not encrypted:
`chat_msg` and forum `post` have an empty audience and a plain payload.

### Listings

A public forum or chat that a person follows is advertised to their friends
with a public `listing` in the internal space `_listing`, so that friends can
browse what exists instead of being sent an address.

- `listing`: `{space, type, name, description?}` or `{space, off: true}`.
  `type` is `forum` or `chat` (`name` 1-100 characters, `description` up to
  500). One per person and space: the newest counts, and `off` takes it down.
  It expires after 30 days and is renewed after 10 while followed.
- Written by default for every public space the person follows except
  `general`, until they turn it off for the space or altogether (personal
  state, `note_self` field `noAdvert`, target the space or `*`).
- Goes from its author to their friends only: a device offers a listing only
  when its person wrote it, and friends do not pass it on. A device follows
  `_listing` as a space, so builds without listings are never offered one.
  Browse counts only listings from the person's own contacts.
- Subscribing to a listed space makes the advertising friend the first source
  of its posts, since they follow it too.

### Links

Links are text, as for chats. Besides `ournet://chat/<name or address>`,
`ournet://forum/<name or address>` is a forum, `ournet://post/<space>/<id>`
(optional `?title=`) a forum post, `ournet://message/<space>/<id>` a message
in a public chat, `ournet://wall/<person>` (optional `/<id>`) a person's
wall or a post on it (see Walls) and `ournet://blocks/<owner>/<list>` a
public block list, which opens a dialog to subscribe to it (see Blocking). A device not yet in the space joins it, then
opens the link (a wall link opens the wall and offers to follow it);
a post not held yet shows once it has synced. Links to things only some people
can read (a note, a group message) are resolved only against what a device
holds and show as unavailable to anyone else, as event links do; they are not
implemented yet.

## Proposals and liquid delegation

A forum's or group's members vote on proposals directly or through
representatives they name per topic (code: `Liquid` in `core/lib/src/liquid.dart`,
module `liquid`). All four kinds live in the forum's space, public, or in the
group's room space, sealed to its members like `room_post`.

| Kind | Payload |
|---|---|
| `proposal` | `{text, title?, topic, options, closes}`: 2-10 options, `closes` ms since epoch or 0 for open. |
| `ballot` | `{proposal, choice}` (option index), `{proposal, abstain: true}`, or `{proposal, clear: true}` to hand the vote back to representatives. |
| `delegation` | `{topic, to, transitive?}`: up to 3 ranked people, `[]` for nobody (stops inheritance); or `{topic, clear: true}` to inherit from the parent topic. |
| `tally` | `{proposal, digest, counts, abstain, voters}`: the proposer's count. |

A topic is a path of up to 6 public-name slugs (`science/physics`); `''` is
the whole space. Each person's newest ballot per proposal and newest delegation
per topic count; with `closes` set, records signed after it are ignored.

A person's vote is their own ballot if any; otherwise the delegation at the
proposal's topic or its nearest set ancestor, whose representatives are
resolved in order on the same proposal (so their own subtopic delegations
apply; with `transitive: false` only their own ballot counts). Anyone already
reached for that person is skipped, so cycles end; nothing found means not
counted. In a group only members count. `digest` is the SHA-256 of the sorted
IDs of the ballots and delegations a count used, so two devices can tell
whether they counted the same records. Older builds store and pass on all four
kinds without reading them.

People this person blocks (everywhere, in the space, or through a block list
in block mode; see Blocking) get no exemption: their proposals, ballots and
delegations are not taken in, passed on or counted on this device, and a
delegation to one of them is skipped like a representative who did not vote
(the next ranked one, else no vote). Each device's count is its own view, so
the tally view says when it left people out.

## Blocking

Code: `BlockPolicy` in `core/lib/src/blocks.dart`, module `blocks`.

A block everywhere is the `contact_state` `blocked` record, unchanged: nothing
of theirs is shown, taken in or passed on, and their devices are not synced
with. Besides it, a person can block, mute or allow someone in some places, and
publish or subscribe to public block lists. A *space* here is a forum's
address, `chat:<name>`, a group's `room2:` space or `wall:<person>`; `*` means
everywhere.

| Kind | Space | Payload |
|---|---|---|
| `block_scope` | `_contacts`, sealed to the author | `{person, spaces, mute?, allow?, removed?}`: block (none set), mute, allow (`spaces: ["*"]` only) or lift, in 1-32 spaces. A block everywhere is a `contact_state` instead. |
| `block_sub` | `_contacts`, sealed to the author | `{owner, list, mode, removed?}`: follow `owner`'s list, `mode` `hide` (default) or `block`. |
| `block_list` | `blocks:<owner>/<list>`, public | `{name, description?}`: a list's name; the newest wins. |
| `block_entry` | `blocks:<owner>/<list>`, public | `{person, scope, reason?, evidence?, removed?}`: `scope` is `*` or 1-32 spaces; `evidence` up to 16 object IDs. The newest per person on the list wins. |

`block_scope` and `block_sub` are kept like `contact_state`: the newest record
per person and space (per list for subscriptions) wins on every one of the
author's devices. Only a list's owner writes to its space; a device drops
anything else there. `<list>` is a public-name slug, and list spaces are never
forums.

What each does:

- **Block in a space**: their objects in it are hidden, not taken in and not
  passed on; everything else of theirs, direct messages included, is
  unchanged. In a group's `room2:` space it only hides, so the device still
  carries their sealed items to the other members.
- **Mute** (everywhere or in a space): hidden only. Their objects are taken
  in, passed on and readable (a muted person's ballot still counts).
- **Subscribing to a list** follows its space (within the 256 followed
  spaces). In `hide` mode the people on it are hidden with a note naming the
  list, which can be opened ("Show anyway") or turned into an allow. In
  `block` mode they are treated as blocked in the entry's spaces. Lists are
  not transitive: an entry never pulls in another list. A list never hides or
  blocks someone with an admitted device (a friend) or someone the subscriber
  allowed; the app shows that they are on it instead.

A change to `block_scope` or `block_sub` changes what is offered, so like
group records it makes two devices compare everything again; the policy
digest a device uses for change syncs covers them. Builds before these kinds
store and relay all four without reading them, and keep only their own
`contact_state` blocks.

## Walls

A person's wall (`core/lib/src/wall.dart`, user view in `docs/WALL.md`) is
the space `wall:<person>`, the owner's person ID. Posts, comments and hides
there have an empty audience and travel like public forum posts, by
subscription, so friends who follow a wall carry it for each other.

| Kind | Who | Payload |
|---|---|---|
| `wall_post` | the owner | Public: `{text, title?, share?}`. Friends-only: `{epoch, box}`. |
| `wall_comment` | anyone | `{post, text, parent?}` on a public post; `{post, epoch, box}` on a sealed one, the post's epoch. |
| `wall_hide` | the owner | `{object}`: hides a comment, or deletes their own post. |
| `wall_key` | the owner | Private: `{epoch, key}`, 32 random bytes in base64. |

Limits: `text` 20,000 characters, `title` 200, `epoch` a non-negative
integer, `box` a string (an optional `aead` may name the cipher, as
elsewhere). A `wall_post`, `wall_hide` or `wall_key` whose author is not the
person in its space, a wall kind outside a `wall:` space, or one with the
wrong audience (keys private, the rest public) is dropped on receipt and
never shown (`Walls.accepted`).

**Sealing.** `box` is ChaCha20-Poly1305 under the wall key for `epoch`,
nonce, ciphertext and tag concatenated and base64url-encoded, over the
canonical JSON of `{text, title?}` for a post and `{text, parent?}` for a
comment. The associated data is `ournet/wall/1/<owner>/<epoch>/<kind>`,
followed by `/<post>` for a comment, so a box cannot be moved to another
wall, epoch, kind or post. A reader tries every key it holds for the epoch.

**Keys.** The owner starts epoch 0 with their first friends-only post, and
hands the current epoch's key to friends lacking it whenever they post to
friends: `wall_key` records in the wall's space, each to at most 63 friends
and 128 devices besides the owner's own (who are always in the audience, so
the key reaches their devices too). A device that cannot open its own
person's keys waits for another of their devices to re-share them
(`WallKeys.shareOwn`, run with key grants) instead of starting an epoch.
A new epoch starts when:

- a friend is removed or blocked (`contact_state` `forgotten` or `blocked`),
  on the device where that was done; their key stays with them, so they keep
  reading what they were given, and nothing new;
- a friend is about to be given the key who was not given the current one
  while others were: someone who became a friend since. They read from then
  on, not what came before.

Two devices that start the same epoch at once write two keys; new posts use
the one from the record with the lower ID, and readers try both.

**Following.** A wall is followed through the subscription set. A device
follows its person's own wall and every friend's, in memory, without storing
them, unless the person stopped following that friend's wall
(`wallUnfollowed/<person>` setting); friends' walls are added only while
fewer than 224 spaces are followed, since peers refuse an inventory listing
more than 256. Anyone else's wall is followed on purpose, by link, and stored
like a forum. Walls are never advertised in `_listing`. A follower who is not
a friend receives sealed posts too and cannot open them: wall followers learn
the timing and size of friends-only posts and comments, and who wrote the
comments (an accepted leak).

**Reshares.** `share` is `{object}`, the full signed object of a public
`wall_post` (itself no reshare, in its author's wall) or forum `post`. It is
verified as an object in its own right; a post whose embedded original does
not verify is not shown. A reshare of a reshare embeds the original.

**Likes** on public posts are forum votes (`vote`, `{object, value}`, public,
in the wall's space). Friends-only posts have none yet: a public vote would
show who reacted to a post its readers alone should know of.

**Read state.** Wall posts and comments use `seen/<id>` marks, carried to a
newly linked device by `read_state` like forum posts.

## Locations

Live position sharing is not an object kind. A position is a request, like a
typing indicator: `{type: "position", fix: {...}}` over the admitted, encrypted
connection to one device, answered with `{}`. It is never signed, stored as an
object, indexed in an inventory or forwarded by a friend, so it cannot grow a
history or travel by relay. The fix is all integers: `lat` and `lng` in
ten-millionths of a degree, `at` (the device's clock, milliseconds), and
optionally `acc` (metres), `hdg` (degrees) and `spd` (centimetres per second).
A receiver ignores a fix that is out of range, more than ten minutes ahead of
its own clock, or not newer than the one it holds for that person.

A device sends its position to every admitted device of its person's friends
and of its own person that it has heard from in the last ten minutes, when it
has moved about 20 m (at most one per device every five seconds, the latest
always sent), and every fifteen minutes while still. A device that has just
synced with it is sent the current position at once, which is how a returning
friend catches up. Builds without the request answer `Unknown request`; the
sender stops asking that device for the run.

Each device keeps one row per person (`positions`: person, fix, device label)
replaced in place, and never expires it. A person's own devices also get a row
each (`device_positions`: device, fix, label), so they can see one another.
Sharing with friends is on unless the person pauses it (`shareLocation`
setting, per device). Only the person's primary device sends to friends: it is
a personal-state register (`note_self` field `locationPrimary`, target `self`,
value a device ID, `''` for none) that syncs between the person's own devices.
While none is chosen every device sends to friends, as builds before it did;
builds that predate the register store it and ignore it. How much each
friend is sent is a register too (`note_self` field `locationLevel`, target the
friend's person ID, value `{level, until?, then?}` with level `precise`,
`approximate` or `off`; a temporary level holds until `until` and is `then`
afterwards). `locationLevelsFrom` (target `self`, a time) records when levels
were set up, with every friend at that time written as `precise`; a friend
with no register is approximate after it and precise before. The sender
applies the level: an approximate fix is an ordinary `position` whose
coordinates are a grid cell's centre (docs/MAPS.md). Nothing about levels goes
on the wire. Sending to the
person's own devices is separate and on unless switched off on that device
(`shareOwnDevices` setting).
The map's tiles are public data and live in a separate file (`-tiles.db`).

## Handoff evidence

Evidence is separate from content. A sender signs a handoff naming the object,
recipient device and a prior receipt (or originates it as an author device).
The receiving device signs a receipt referencing that specific handoff. Admission
verifies the complete supplied path and requires a handoff from the authenticated
immediate peer to this device for newly received objects.

Another person cannot forge an author's handoff by merely claiming receipt.
Signers can still collude, copy outside this protocol or withhold evidence.
Signatures do not establish endorsement, factual accuracy or legal responsibility.

Evidence is kept per path. A device holds the chain of handoffs and receipts
that brought an object to it, back to an author device, and the handoffs it
made itself with the receipts answering them. It is not sent how other copies
travelled, so how far an object can go is bounded by path depth, not by how
many devices it reaches, and no holder learns the whole delivery tree. Tracing
misuse goes hop by hop: each device can prove who handed it an object and whom
it handed it to.

Two devices reconcile the records they should both hold for an object:
handoffs between them and the receipts answering those, and, for a private
object, receipts signed by its readers on their way back to its author. The
latter pass between two devices that are both upstream (the author's devices
and the people in `via`), and between an upstream device and the reader who
signed them, so a sender learns delivery through a carrier or through another
of its own devices; one group member does not learn when another received
something. Of those reader receipts, two devices pass each other the first 32
by ID. An item sends these records with every record they depend on, so the
receiver can verify each to an author device.

Inventory lists each object a device holds with a digest of all its evidence
IDs (`have`), and, from builds with per-path evidence, a digest of the
records it should share with that peer (`paths`: object ID to the first 16
hex digits of the digest, leaving out objects the two share nothing for).
A peer is offered an object it holds only when the two `paths` digests
differ, with the shared records. `have` lists the objects an inventory
covers; its values are empty (builds before 0.2.29 sent a whole-evidence
digest, which no supported build reads). Received evidence is stored after
validation, and one item may carry at most 128 records.

One inventory covers a window of history rather than everything a device holds.
Cursor-capable pulls set `cursorPaging: true` and pass the receiver's previous
`next` token as `after` (null for the first page). Each device walks its own
history in descending `(created, id)` order. A page inspects at most 2,000 routes
plus one lookahead, including routes it cannot share; only offerable objects
appear in `have`. Sparse sharing therefore cannot make an inventory scan the
whole profile. Cursors are `[created, id]` positions, not access capabilities.

Inventories carry `cursorPaging: true` and `from`/`until` timestamp bounds,
which 0.2.27 and 0.2.28 read, and an exclusive `after`
and inclusive `through` position for exact boundaries across timestamp ties.
The first page is open at the newest end and the last at the oldest end.
`more` and `next` describe the next page. An offer considers only its supplied
bounds. A quiet exchange advances each side that has more history; completion
requires both sides' last pages to be quiet. Continuations first reconcile the
newest page, then resume the retained cursors.

Peers must list the capabilities `cursor_paging`, `multi_request` and
`since_sync` (0.2.27 and later) in sync requests and replies; a device refuses
to sync with one that does not, and says why.

Devices that agreed before exchange only what changed since (`delta`, see
PROTOCOL_CHANGELOG.md 0.2.27). With `delta_items`, a `delta` request carries
the objects the asker wrote and never handed to the peer, and the reply
carries them back with the peer's receipts and the peer's own new objects: a
message and its receipt cross in one request. A `push` may list `view`, the
objects whose holdings the reply should describe, so agreement needs no
further pull.

A local change starts a sync only with the devices it concerns: those that may
be offered a changed object, and those whose sharing policy changed since the
two last agreed (or that never have). Up to four syncs run at once, devices
heard from most recently first.

## Transfers and limits

The iroh ALPN is `ournet/2`. Friend relay links use `ournet/fwd/1`
(datagrams only; [FRIEND_RELAY.md](FRIEND_RELAY.md)), and a device that relays
lists the capability `friend_relay`. Requests use bounded JSON QUIC streams. Pull/push
exchange up to 32 objects and about 1 MiB per page, with at most 16 rounds in one
sync. Exhausted pages schedule a continuation after yielding. Changes trigger
debounced sync; failed peers get exponential retry backoff.
The UI exposes manual sync. A backgrounded phone stops idle networking unless
it stays connected (on Android, a foreground service, on by default). After
sending, it stays online for up to 3 minutes while a recipient device has not
returned a receipt. On Android a
periodic task (about every 15 minutes, with network) syncs every admitted device
and answers inbound requests for a further 10 seconds; it can be turned off.
A pull request and its reply may carry an optional `build` string (at most 64
characters) naming the sender's app build; peers ignore it, or show it when it
differs from their own. They may also carry `wake`, the sender device's wake
address for the receiving device: `{url, device, token}`, an https push server
URL, the sender's ID there and a token for this peer alone (see
[CONNECTIVITY.md](CONNECTIVITY.md), "Push wake-up"). A peer stores it for that
device and an exchange without one clears it. Since 0.2.40 a `delta` request
and its reply carry `wake` as well, null for none; a `delta` without the field
(from 0.2.39) leaves the stored address alone. A device with messages a peer's
device has not acknowledged may post `{device, token}` to `<url>/v1/wake`; the
server sends that device an empty push message, and it syncs. A failed inbound
handshake is logged and counted, and the endpoint keeps accepting further
connections.

Local limits: a storage limit on stored objects and files together (setting
`storageLimit`, 20 GiB by default; past it, objects from peers and files are
refused, this device's own objects are not, and the number of objects is not
capped), with a warning shown past `storageWarning` (5 GiB by default),
256 KiB per signed object, 128 evidence records per received item (a path, so
about 60 hops; a device does not offer an item with more), 64 MiB per file,
and eight simultaneous inbound connections (an admitted device beyond them
is answered "busy" and tries again within seconds, without counting it as a
failure). A device hands an object on along the
shortest chain it received it by. These bounds are not a complete DoS resistance strategy.

Files use 128 KiB content-addressed chunks, encrypted separately for private
attachments. The encrypted manifest holds the chunk key and hashes. Sources
check that the requesting friend may receive the referenced object and that the
chunk belongs to it. Downloads verify hashes, authentication tags and final size.
Downloads ask for missing chunks 16 at a time (`blobs`: a JSON line with each
chunk's size, then the raw bytes), with four such requests in flight spread
over the devices that may hold the file, its author's first; chunks one
holder lacks are asked of the next. Peers listing `concurrent_streams`
answer up to four requests on one connection at once. Blind encrypted relay file serving,
garbage collection, retention controls and resumable large-file UX remain work.

## Infrastructure and media

Local mode disables iroh relays. Internet mode uses iroh's default address
lookup, together with the address hints devices exchange (stored, never
fetched; builds from 0.2.44 with OurNet's iroh binding), and a relay list:
relays added in Settings, OurNet's own when deployed, then number0's public
relays. iroh maps a router port (UPnP, NAT-PMP, PCP) where the router allows
it. Nothing on the wire changed.
There is no application account server. Media uses WebRTC, with signalling over
admitted iroh connections. Media uses the user's configured
STUN/TURN servers, or public STUN servers (Google, Cloudflare) when none are
configured; local mode uses none by default. Media does not inherit the iroh
relay path, so networks needing a relay still need TURN.
Planned connectivity work (friend carriers, own relays) and push wake-up are
described in [CONNECTIVITY.md](CONNECTIVITY.md).

A call to a person sends the same offer (one session id) to each of their
admitted devices. The first `answer` binds the call to that device; the caller
sends `hangup` for the session to the others and ignores their later signals.
A `hangup` from any still-ringing device ends the call for all of them.

One to one calls take candidates in batches when both sides say so: an `offer`
or `answer` carrying `v: 2` means the sender accepts `ice` messages with a
`candidates` list (otherwise one `candidate` per message, as before), and a
caller whose connection drops sends `restart` (a new offer with fresh ICE
credentials) and gets the answer in the reply. Builds without these ignore
`v` and refuse `restart` (`Unknown call signal`), which ends in a plain hang up.

A device the offer cannot reach (offline, or a phone asleep) is offered the
same session again every 3 seconds for 30 seconds; it gets every candidate
found so far once the offer arrives. A device that refuses (`Busy`, not
admitted, calling unavailable) is not asked again. Once a call is answered
either side may send `state` (`muted`, `camera`: booleans) when it mutes or
pauses its camera, so the other shows that rather than silence or a black
picture. Builds without it refuse `state` (`Unknown call signal`), which the
sender ignores.

When a one to one call it placed ends, the caller records it in the chat as an
ordinary `message` to the person called: `text` describes it ("Missed call",
"Video call · 12 min") for builds that know nothing of calls, and `call` holds
`video`, `outcome` (`answered`, `missed`, `declined` or `failed`) and, when
answered, `seconds`. Calls between a person's own devices are not recorded.
Only a missed call is notified; the others are marked read on arrival.

### Group calls

A private group's call is a mesh of one to one WebRTC connections, kept
together by a request type `groupcall` over `ournet/2` whose `payload` has an
`op` and the group's `space`. It is live only: nothing is stored, nothing is
relayed, and builds without it answer `Unknown request` (the sender stops
asking that device for the run). Every message is refused unless the sender is
an admitted device of a person in the group's `members` and so is this device.

A call is identified by a random `call` id and has a host: the first device to
join. The host numbers devices as they join (`seq`, 0 for the host) and keeps
the roster. Whoever is lowest in the roster is the host, so when the host
leaves the next device takes over without any exchange. At most 8 devices.

| `op` | From | Meaning |
| --- | --- | --- |
| `ask` | anyone | Is a call going? Reply `{info}`: `{call, host, rev, members:[{d, s, m, v}]}` or null. |
| `join` | joiner → host | Reply `{ok, seq, call, host, rev, members}`, `{ok:false, host}` from a device that is not the host, or `{full}`. |
| `presence` | host → every group device | The roster, `rev` increasing; empty `members` means the call has ended. Sent on every change and every 30 s; a call not renewed for 80 s has lapsed. |
| `offer` | later joiner → earlier | `{call, sdp, seq, muted, video}`; the reply is `{sdp}`, the answer. The device that joined later always offers. |
| `restart` | the offerer | A new offer for the same link with fresh candidates; reply `{sdp}`. |
| `ice` | either | `{call, candidates:[...]}`, in bursts. |
| `state` | participant → the others | `{muted, video}`. |
| `beat` | participant → host | Every 20 s; the host drops a device silent for 80 s. |
| `leave` | participant → the others | The device is out. |

Two calls started at once (neither device had heard of the other's) are
resolved by the lower `call` id winning; the other side leaves and joins it.
Each link carries one audio and one video transceiver from the start, so a
camera is switched on or off by swapping the track, with no renegotiation.

Voice messages are ordinary encrypted `message` attachments whose payload also
carries `audio: {mime, duration}` (milliseconds) and an optional `transcript`,
made on the sending device before the message is signed.

Plugin permissions, moderation/governance, real-world ID hooks, identity backup,
forward-secret messaging and cross-version migrations require subsequent designs.
