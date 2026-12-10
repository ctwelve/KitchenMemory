# Web recipe import

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->


## Interoperability target

The first importer targets Schema.org [`Recipe`](https://schema.org/Recipe)
embedded as JSON-LD. It is widely used by recipe publishers and exposes the
fields needed for a strong baseline: title, author, images, yield, times,
ingredients, nutrition metadata, and sectioned instructions.

Schema.org permits `recipeIngredient` as text or more structured values and
permits `recipeInstructions` as text, an ordered list, `HowToStep`, or nested
`HowToSection`. Import code must accept that variability instead of assuming the
single shape shown in search-engine examples.

Microdata, HTML heuristics, and site-specific adapters are later fallbacks. They
must feed the same normalized import pipeline.

## Pipeline

```text
URL
 → fetch document
 → discover JSON-LD blocks
 → expand @graph and locate Recipe candidates
 → select recipe
 → capture immutable source snapshot
 → map recipe metadata
 → normalize instruction hierarchy
 → parse ingredient lines provisionally
 → validate without rejecting partial data
 → atomically retain device-local candidates
 → present resumable import review
 → accept into a device-local editing draft
 → explicitly save an immutable recipe revision
```

Network fetching lives behind a small interface so the same pipeline can later
consume a Safari share extension. The document picker already accepts saved HTML
and JSON-LD in JSON documents through the same bounded parser, without networking.

Candidates and accepted drafts live in the device-local Drafts collection, outside
CloudKit and recipe authority. Closing review retains them; confirmed Discard
removes only the local item. Acceptance atomically changes the same local item's
state and never creates a Recipe. Save Revision freezes and persists a retryable
command before committing shared evidence, then removes the draft only after
success. Reopening or retrying that command preserves its identities.

KitchenKit's `RecipeDrafts` owns that collection, editable contents, import phases,
storage availability, and publication sequence. `RecipeEditingDraft` is the
observable editing interface; native views bind to it without copying mutable
contents. The app supplies the owner-scoped document URL, selection, and dialogs.
Reusable atomic file records and legacy decoding belong to KitchenKit. Typing
persists immediately, including invalid text; a failed write retains the latest
in-memory contents and vetoes leaving. Structural operations roll back their
local collection or phase on failure. Reset purges local drafts before touching
shared contents, and a later shared reset failure never restores those drafts.

For local documents, the immutable capture retains the selected file URL and
bounded JSON-LD transcription; the source title is the filename. A file URL is
never promoted to an active attribution link. Unknown properties, diagnostics,
and provisional ingredient interpretation survive candidate review and acceptance.

`URLSessionRecipeDocumentLoader` now provides that interface for person-entered
URLs. It uses a fresh ephemeral session, accepts only HTTPS, carries no cookies,
URL cache, or credential store, limits redirects and total resource time, and
streams at most 2 MiB into memory. It accepts HTML content only and rejects
credential-bearing URLs,
literal IP addresses, local-looking names, and nonstandard ports. URLSession
owns DNS, connection setup, redirects, response streaming, and cancellation
under one resource deadline; no separate blocking resolver can outlive the
import. The same structural URL policy is applied to every redirect. Loading
cancels when the import surface closes. Each accepted redirect becomes a fresh,
bodyless `GET` carrying only Kitchen Memory's `Accept` and `User-Agent` headers;
Foundation-proposed methods, bodies, cookies, authorization, and arbitrary
headers do not cross that boundary. Parsing then applies independent budgets for
JSON-LD blocks, nesting,
structural tokens, discovered objects, candidates, interpreted field lengths,
ingredients, and instruction items. Structural and item ceilings are enforced
while traversing. An aggregate UTF-8 ceiling bounds the candidate models retained
for review, while the direct-input ceiling and item counts separately bound
transient construction memory.

## Deterministic import boundary

KitchenKit's Import responsibility implements the pipeline from captured HTML
or JSON-LD through reviewable candidates. `SchemaOrgRecipeImporter` has no networking or
persistence dependency. Its result retains a source-faithful UTF-8 transcription
of the containing JSON-LD block plus the selected candidate coordinates, so
later parsing improvements can be applied without fetching the page again or
relying on today's interpretation.

Missing titles and malformed sibling blocks are diagnostics rather than reasons
to discard other meaningful recipe content. Candidate selection, URL fetching,
and concern classification are coordinated by KitchenKit's Logic responsibility
rather than the deterministic parser. SwiftUI presents the resulting import session and
routes an accepted draft through the same `RecipeEditor` used by manual entry.

When a reviewed candidate is saved, the revision retains one bounded JSON-LD
block and the selected candidate coordinates. It does not persist the full HTML
document, download referenced images, or duplicate the normalized candidate
payload. Existing stores use the same optional encoded source field, so this
addition remains compatible with the released V1 SwiftData schema.

The editable source link for a URL import is anchored to the final document URL
that URLSession actually fetched after redirects. A publisher-declared
`url` or `mainEntityOfPage` may describe a different origin, so it remains
available in the captured JSON-LD rather than silently becoming the active
attribution link.

The transcription preserves the decoded JSON text's spelling, whitespace, key
order, unknown properties, and Unicode scalar content. It does not preserve the
HTTP response's original byte encoding, byte-order mark, byte offsets, or the
surrounding HTML. Exact network-byte provenance would require retaining the
bounded response plus encoding metadata; this release deliberately keeps only
the smaller recipe metadata block. The payload remains untrusted opaque data:
Kitchen Memory must not execute it or insert it into an HTML surface.

Both the import sheet and review editor disclose this local retention before a
recipe is saved. They also explain that redirects may be followed during the
initial ephemeral fetch, while review and save do not contact the source again.

`blockIndex` and `objectIndex` describe the traversal performed by the importer
that created the capture. They are not permanent JSON Pointers, and a later
importer may discover candidates differently as Schema.org support improves.

## Candidate discovery

A page may contain:

- one `Recipe` object;
- multiple JSON-LD script blocks;
- a `Recipe` nested inside `@graph`;
- multiple recipes or recipe variants;
- malformed JSON-LD alongside a valid block;
- an `ItemList` that references recipes rather than containing the full recipe.

Discovery should collect all usable candidates. If there is exactly one clear
candidate, select it automatically. Otherwise, the import result should ask the
user which recipe to save.

## Field mapping

| Schema.org | Internal concept | Notes |
| --- | --- | --- |
| `name` | `RecipeRevision.title` | Required for a clean import; user may supply if absent |
| `description` | `RecipeRevision.summary` | Strip unsafe markup, preserve text |
| `author` | `RecipeRevision.authorName` | Accept person, organization, text, or arrays |
| `url`, `mainEntityOfPage` | `RecipeSource.canonicalURL` | Resolve relative URLs; retain only structurally public HTTP(S) metadata; revalidate before activation |
| `datePublished` | Source metadata | Not a local creation date |
| `image` | `RecipeRevision.media` | Accept URL, object, or array |
| `prepTime` | `RecipeRevision.prepDuration` | ISO 8601 duration |
| `cookTime` | `RecipeRevision.cookDuration` | ISO 8601 duration |
| `totalTime` | `RecipeRevision.totalDuration` | Preserve independently |
| `recipeYield` | `RecipeRevision.recipeYield` | Text, number, or quantitative value |
| `recipeCuisine` | `RecipeRevision.cuisines` | Text or array |
| `recipeCategory` | `RecipeRevision.categories` | Text or array |
| `keywords` | `RecipeRevision.keywords` | Comma-separated text or array |
| `tool` | equipment rows | Preserve explicit text or a named/described tool. Keep exact supplied counts or uncertain quantity wording without parsing tool names |
| `recipeIngredient` | ingredient rows | Retain each original value. A parenthesized size attaches to a recognized container, never substitutes for its count |
| `recipeInstructions` | sections and steps | Normalize all legal shapes |
| `nutrition` | Attributed nutrition claims | Retain supplied known fields or freeform wording and an explicit serving basis. Do not calculate nutrition |
| `suitableForDiet` | Attributed dietary claims | Retain the supplied literal text or identifier. Do not infer or verify suitability |

The importer recognizes one bounded publisher extension for per-step
`temperature`. A dedicated value such as `180 °C` or a quantitative object
with an exact value and consistent Celsius/Fahrenheit scale is usable as
structured metadata. This is not a standard [HowToStep](https://schema.org/HowToStep)
field. A unitless scalar, contradictory scales, or multiple/ranged readings
are not converted to a single value. The instruction body and raw source
capture remain available without inferring temperature or interpreting prose.

Unknown properties remain available in the source snapshot. Import does not need
to model every Schema.org property before it can be lossless.

## Ingredient interpretation

Web publishers overwhelmingly provide ingredient display strings even though
Schema.org permits some structured forms. Ingredient parsing is therefore
provisional.

For each line:

1. Save the untouched value as `originalText`.
2. Detect and remove a section heading only when evidence is strong.
3. Parse a leading quantity expression.
4. Parse a unit or container phrase.
5. Separate the likely ingredient name from preparation/modifier text.
6. Attempt to resolve the name to an existing kitchen ingredient.
7. Record parse state and confidence for review.

Examples that must remain valid:

```text
2 cups all-purpose flour
1½–2 tablespoons olive oil
salt and freshly ground black pepper, to taste
one 28-ounce can whole peeled tomatoes
3 eggs, divided
a generous handful of basil
juice of 1 lemon
```

The first importer need not parse all of these perfectly. It must preserve all of
them and clearly distinguish interpreted fields from source text.

## Import review

The review experience is a core product surface, not an error dialog.

- Show the recipe as it will be saved.
- Emphasize only low-confidence or incomplete fields.
- Distinguish machine-parsed ingredients from person-reviewed ingredients.
- Surface malformed sibling blocks, referenced-but-undownloaded images, and
  taxonomy that is preserved even when the current editor cannot change it.
- Allow bulk acceptance of high-confidence rows.
- Let the user edit its structure, choose the original line, or supply an
  explicit custom presentation.
- Never require every ingredient to resolve to a canonical ingredient.
- Retain the source link and attribution visibly.

An import with a good title, intact ingredient lines, and usable instructions is
successful even if every ingredient remains unparsed.

## Security and privacy

- Treat imported HTML and JSON-LD as untrusted input.
- Never execute page scripts.
- Sanitize markup before display.
- Apply response-size and redirect limits.
- Bound post-download expansion as well as transport bytes. JSON nesting,
  collections, candidates, and interpreted strings need limits before model
  allocation.
- Restrict fetch URL schemes, ports, literal address syntax, and every redirect;
  leave DNS and connection policy to URLSession's finite system task.
- Revalidate editable and legacy source metadata immediately before activation.
  Only bounded, credential-free HTTP(S) links become system-browser actions,
  and the destination host remains visible beside any untrusted source title.
- Avoid downloading all media during the initial parse.
- Make external image loading visible and controllable for privacy.

### Destination-validation boundary

String inspection cannot prove that a hostname resolves only to public
addresses. Kitchen Memory rejects literal and ambiguous numeric addresses, but
deliberately leaves hostname resolution to URLSession. A separate `getaddrinfo`
preflight cannot be cancelled reliably, and URLSession cannot pin its later TLS
connection to the answer that preflight inspected. Such a check would therefore
add a hang and time-of-check/time-of-use boundary without creating a dependable
security boundary.

Consequently, a dotted hostname can still resolve to a private address, and the
system's configured proxy, VPN, trusted roots, and managed routing remain part of
the device trust boundary. HTTPS certificate validation, no cookies or
application credentials, a person-initiated `GET`, a small response limit, one
finite URLSession-owned deadline, and no script execution independently limit
the consequence. Server-trust challenges use normal system evaluation; Basic,
Digest, NTLM, client-certificate, proxy, and other credential challenges are
cancelled. That is a deliberate availability-oriented policy for a recipe
importer, not a claim to provide a general SSRF sandbox.

## Test strategy

Maintain checked-in fixtures rather than depending on live websites in tests.
Each fixture should include the source HTML, expected discovered candidates, and
an expected normalized import result.

Initial fixture families:

- Minimal flat JSON-LD recipe.
- Recipe inside `@graph`.
- Multiple JSON-LD blocks.
- Multiple recipe candidates.
- String instructions.
- `HowToStep` instructions.
- Nested `HowToSection` instructions.
- Text and `PropertyValue` ingredients.
- Relative image and canonical URLs.
- Malformed optional fields.
- Fractions, ranges, Unicode fractions, containers, and “to taste.”
- A page with malicious markup in text fields.

Live-site smoke tests may be run manually, but the product must not depend on the
continued markup behavior of particular publishers.

## Non-goals for the first importer

- Executing JavaScript to reveal hidden structured data.
- Circumventing paywalls, authentication, or bot protection.
- Extracting the surrounding article prose.
- Site-specific CSS selectors.
- AI interpretation.
- Claiming perfect semantic ingredient parsing.

## Shortcuts and Spotlight

Kitchen Memory publishes three actions in the Shortcuts editor. Find Recipes
reads the initialized local library, including when offline, and returns
references for current saved Recipes. A new device with no cached Kitchen
owner may need to finish setup first. The text criterion searches title and
summary. Explicit Folder and Tag IDs refer to the underlying organization
even if those controls are hidden. A missing ID is an invalid filter rather
than permission to search more broadly. Open Recipe accepts a Find result or a
retained import reference. It resolves the identifier in current local data
and uses the same draft departure rules as in-app navigation. In a Mac
library with multiple windows, it prefers a key or main library window and
reuses an existing window before opening another. No edit is discarded to
make an external open succeed.

Import Recipe from URL defaults to retaining review candidates and returning an
import reference. Pass it to Open Recipe or open Drafts in the app. Automatic
Save is opt-in and only publishes an unambiguous candidate with a valid title,
ingredient wording, and usable instructions. Provisional ingredient parsing is
not itself a blocker. An ambiguous or incomplete result remains reviewable.
An interrupted publication retains the candidate or the exact first-Save
command. This uses the normal publication boundary and does not add an Undo
entry for an initial Save.

An external request UUID is a delivery identity, not a hash of the page,
candidate, URL, or ETag. Reusing it with the same request inputs retries the
same local admission, including across app relaunch. An identical URL under
a new UUID starts a distinct import. Adapters must retain the UUID across any
retry they manage. Apple does not document a stable execution UUID in
[IntentSystemContext](https://developer.apple.com/documentation/appintents/intentsystemcontext).
Kitchen Memory retains a default UUID for retries that reuse the same intent
instance. A newly constructed Shortcuts invocation without a supplied UUID
is therefore a new request. To retry across instances or invocations, pass
the same UUID variable to its optional Request UUID parameter. Xcode’s metadata
extractor requires literal catalog-key initializers for the App Intents declarations;
the actions use generated localization symbols for runtime messages. The local draft document
records admissions atomically with candidate creation and with freezing an
automatic first Save. It stores opaque IDs and an input fingerprint rather
than an additional copy of the URL or captured content. The device-local
receipt is reset with local authoring and does not deduplicate across devices.

The actions run in the app process and require
[local device authentication](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy/requireslocaldeviceauthentication).
Find and Import can run in the background where the system permits it. A
locked or unavailable library is not an empty result, and an unattended
workflow does not bypass the local unlock requirement. Entity suggestions do
not enumerate private content before the action runs. A known account change
or failed Kitchen ownership reconciliation suspends integration access until
the owner is revalidated. Account rejection is recorded on this device for the
CloudKit container and Kitchen owner. It locks the library and pauses queued
work across relaunches until CloudKit directly confirms that owner again. The
saved work stays with its original Kitchen. An import already waiting for a
page loses permission to retain or publish it when its ownership validation
expires. A temporary network failure still allows offline access with a
previously confirmed, eligible owner.
After authentication,
Find results are available to the user's subsequent Shortcut steps. Kitchen
Memory does not relay them to a service.

A named [Core Spotlight index](https://developer.apple.com/documentation/corespotlight/cssearchableindex)
holds a private, on-device projection of ordinarily visible saved Recipe titles,
summaries, ingredient wording and notes, instruction wording, and source
attribution. No source captures, drafts, or Cooking Session records are
indexed, and source links are not opened by indexing. The searchable identity
is the Recipe's stable UUID, so duplicate titles are independent and a stale
result cannot substitute another Recipe. The index reconciles changes from
authoring, deletion, reset, and external-store refreshes. A temporarily
unreadable library preserves the existing projection while its owner remains
validated. Startup, failed store ownership reconciliation, and unavailable
account verification retire the app's Recipe search domain. The app discards
queued snapshots and finishes any in-flight index operation before clearing
that domain. A rebuild requires both a validated current owner and successful
domain cleanup. The next activation or valid store refresh can retry a failed
clear. Cloud-capable builds verify the current account for indexing, even when
the local library remains available through a cached owner. On iPhone and
iPad the named index uses complete data protection. System indexing and
result availability are asynchronous and remain subject to platform and user
search settings. The app handles an account change while it is stopped at the
next preparation opportunity.

Native acceptance should exercise a cold offline Find, an unavailable library,
an actual locked-device invocation, opening through a draft veto, and rerunning
Import with and without the same request UUID. For Spotlight, search a term
found only in an ingredient, open one of two duplicate titles, then revise,
delete, and reset the library. These system-level checks are distinct from
tests of the shared actions and the index adapter.

## Safari button capability milestone

The app-owned Safari import action already accepts a URL and a caller-supplied
request UUID. A complete, unambiguous candidate follows the normal automatic
first Save, while incomplete or ambiguous candidates remain available to review.
The action does not carry browser cookies or read page contents from Safari.

Settings saves the destination as a Folder identity in the existing personal
preferences store. Where private preferences sync is enabled, the choice
follows the account. Folder renames keep that identity and merges resolve it to
the survivor. Unavailable or deleted destinations yield a successful Unfiled
Save and a destination notice. No existing Recipe moves when the preference
changes.

Initially the app suggests a localized **Imported from Safari** Folder. The
first eligible Save can reuse an unambiguous matching root Folder or create it
together with assignment and Recipe publication in one local transaction.
An incomplete import creates no Folder. Subsequently the setting retains the
selected identity. Two offline devices may independently create folders before
seeing a synced choice. These remain ordinary folders and can be merged using
the existing organization workflow, rather than assigning one shared ID to
different creation events.

Exact retries reuse the retained Recipe identity, placement, and frozen Save
batch. New preferences are not part of a Safari request fingerprint. A new
deliberate click must use a new UUID even for the same URL. This establishes
the common app destination behavior, not a delivered Safari button. Mobile
Safari delivery is deferred and the signed Mac permission/handoff probe remains
outstanding.

[#314](https://github.com/ctwelve/KitchenMemory/issues/314) is a capability
study here, not a shipped Safari entry point. Evidence is from Apple's
documentation and Xcode 27.2 (27B52), using the macOS, iOS device, and iOS
Simulator 27.2 SDKs. No extension was installed or run in Safari.

### Browser action and minimum access

A [Safari Web Extension](https://developer.apple.com/safari/extensions/) is the
common extension type for Mac, iPhone, and iPad. Use a Manifest V3 action
named **Import This Recipe** with no default popup. WebKit supports a direct
action event or a popup, depending on how the action is declared. The smallest
candidate is handling the direct action with `browser.action.onClicked`,
reading the invoking tab's URL, and sending it with one fresh request UUID.
The background listener must tolerate being unloaded between requests. Apple
documents the [WebKit action semantics](https://developer.apple.com/documentation/webkit/wkwebextensioncontext/performaction(for:))
and [Safari's toolbar action and Manifest V3 configuration](https://developer.apple.com/videos/play/wwdc2026/216/).
The installed Xcode templates confirm a shared Manifest V3 and native
`com.apple.Safari.web-extension` handler for macOS and iOS.

The initial browser permissions are `activeTab` and `nativeMessaging`.
[Safari's active-tab grant](https://developer.apple.com/videos/play/tech-talks/110148/?time=935)
follows an interaction with the extension and is restricted to the current
tab and domain. It does not require blanket `tabs` or host access for this
candidate. Do not add `<all_urls>`, `host_permissions`, injected scripts,
cookie or history access, or a webpage-to-extension message entry point.
Verify Safari supplies the invoking URL under just those permissions. If it
does not, or access is denied, do not submit a request or silently broaden
access. Extension enablement, profiles, and site permissions are controlled
by [Safari](https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions).

Mac Safari documents a [toolbar button](https://support.apple.com/guide/safari/sfri32508/27.0/mac/27).
Apple documents the [iPhone Page Menu](https://support.apple.com/guide/iphone/get-extensions-iphab0432bf6/27/ios/27)
and illustrates using the extension action from the
[iPad Safari action menu](https://developer.apple.com/videos/play/wwdc2021/10104/).
One import action means one choice once Safari exposes the extension action
and has granted access. It does not establish a permanently visible,
single-tap button on every mobile layout. A signed check must count the
actual taps from a recipe page on iPhone and iPad, including compact iPad
windows. If that placement is essential to the product promise and Safari
does not provide it, bring the discrepancy back for decision.

### Native delivery and the platform gate

| Destination | Smallest evidenced host path | Limit still to prove |
| --- | --- | --- |
| macOS | The action sends a message to its native handler. The handler can retain the UUID and URL in a signed App Group inbox. An extension-safe AppKit call can deliver an opaque reference to the specific containing app with activation disabled. The app drains the inbox through the shared import action. | Verify delivery and nonactivation in a signed sandbox build with the app both quit and already running. Launch or acceptance is not proof that a Recipe was saved. |
| iOS and iPadOS | The action can send the URL and UUID to its native handler and that handler can retain a durable App Group inbox item. This is an admission path. | No documented Safari handoff guarantees waking a stopped containing app immediately, so the current app-owned import action does not yet establish a one-action save in that state. |

Apple's [native messaging contract](https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension)
routes a `browser.runtime.sendNativeMessage` request from extension
JavaScript to its native extension process, not to the containing app.
App Groups share storage but do not wake the app. Apple provides reverse
messaging from the containing Mac app, not from the containing iOS app.
Using `swiftc -application-extension -typecheck`, the SDK probes accepted
`NSExtensionRequestHandling` with `SFExtensionMessageKey` on Mac and on iOS
device and simulator targets. They accepted App Group container lookup on
iOS and [targeted `NSWorkspace` URL delivery](https://developer.apple.com/documentation/appkit/nsworkspace)
with `OpenConfiguration.activates = false` on Mac. The iOS probe rejected
`UIApplication.shared` as unavailable to application extensions.
[`NSExtensionContext.open`](https://developer.apple.com/documentation/foundation/nsextensioncontext/open(_:completionhandler:))
is extension-point dependent, and Apple does not list support for the
Safari web extension point on iOS. [Background task scheduling](https://developer.apple.com/documentation/backgroundtasks/starting-and-terminating-tasks-during-development)
also does not promise prompt delivery. These are SDK and contract findings,
not signed runtime results.

The smallest implementation candidate with the current ownership model is
an App Group inbox for just the URL and request UUID, with app-owned fetch,
review, and Save. Re-delivery uses the admitted UUID. A new click creates
a new UUID even for the same URL. Status must distinguish durable admission
from a completed Save or reviewable candidate. Do not echo the browser URL
through an app activation link or send browser cookies, page HTML, or
session state. The current importer performs its own bounded, credential-free
fetch. Login-gated or client-rendered pages can therefore fail even when the
person can see a recipe in Safari. The existing importer and draft store
remain the authority for whether enough work was captured for review.

For an inbox-only App Group, verify existing SwiftData store placement before
signing or staging any upgrade. The current schema configuration omits the
`groupContainer` argument, which the installed SDK defaults to `.automatic`.
[Apple documents](https://developer.apple.com/documentation/coredata/adopting-swiftdata-for-a-core-data-app)
that enabling App Groups can change the default store location and copy
an existing store. Keep the Recipe store and draft document app-owned, and
verify upgrade and restore behavior before deploying a new entitlement.
The app's [App Groups entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups)
must match the extension's for the inbox.

**Mobile decision, 2026-12-09.** Immediate Save remains required on iPhone
and iPad, even with Kitchen Memory stopped. Defer mobile delivery until a
signed device probe verifies a supported path. An inbox alone cannot meet
this requirement. Do not equate a queued request with a saved Recipe,
assume a deep link will launch from the native handler, or move publication
into a second process without an explicit ownership decision. That change
would require a separate design and signed evidence for one Recipe authority,
first-Save receipts, current owner and destination preferences, and reset
coordination. No fallback experience or change to the approved scope is
adopted here.

After the delivery path is decided, native acceptance should use a signed
extension on Mac, iPhone, and iPad. Exercise a cold and warm app, a site with
only active-tab access, denied access, changing tabs while processing, a
replayed UUID and a new click for the same URL, public and login-gated or
client-rendered pages, ambiguous or incomplete content, and a deleted
destination. Confirm that only a completed Save reports success and that
any eventual Open uses the existing draft-safe route.
