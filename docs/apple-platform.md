# Apple platform and automation architecture

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

The product uses one native multiplatform SwiftUI application target for iPhone,
iPad, and Mac, with a display-centric tvOS client planned for a later phase.
The Mac application is not merely an enlarged phone interface: it should grow
into a powerful library-management and automation environment while sharing the
same recipe domain and import engine.

## Platform roles

The platforms share a recipe domain, but they do not need feature parity.

| Platform | Primary role |
| --- | --- |
| macOS | Full library management, editing, import review, batch work, and automation |
| iPhone | Capture, shopping, quick edits, and cooking |
| iPad | Cooking, planning, and comfortable recipe editing |
| tvOS | Hands-off, display-centric cooking guidance |

## Current shared UI strategy

The [shared SwiftUI shell](recipe-library-organization.md#adaptive-library-shell)
adapts to Mac, iPhone and iPad. The [Session interface](cooking-session-interface.md)
owns reading, progress, restoration and history navigation. Native bridges
handle platform-specific interaction. [ADR 0006](adr/0006-shared-ui-for-foundation-slices.md)
leaves the long-term choice of presentation frameworks open.

## Native product targets and destinations

`KitchenMemory` is one native multiplatform target supporting iPhone, iPad, iOS
Simulator, and native Mac destinations. Destination selection still produces
separate platform binaries, bundles, entitlement surfaces, archives, and launch
behavior. SDK-conditional settings select four platform/configuration-specific
entitlement files; platform filters keep the localized launch storyboard and
launch asset catalog in iOS products only.

Mac Catalyst, Mac Designed for iPhone or iPad, and visionOS Designed for iPhone
or iPad are explicitly unsupported. This keeps Xcode and Xcode Cloud destination
lists aligned with products the project actually builds and accepts. A future
Catalyst, visionOS, or tvOS product requires an explicit decision with its own
interaction, capability, testing, and release contract. See
[ADR 0013](adr/0013-unified-native-multiplatform-app-target.md).

The tvOS client should emphasize legibility at kitchen distance, simple remote
navigation, clear progress through instructions, timers, and reliable access to
recipes selected elsewhere. It is not intended to provide the full recipe editor,
database administration, bulk import, or pantry-management surfaces of the Mac
app.

## Native workflows

[Shortcuts and Spotlight](web-import.md#shortcuts-and-spotlight) use the same
local library and owner checks as the app. The [Safari extension](https://github.com/ctwelve/KitchenMemory/issues/314)
and [separate Recipe windows](https://github.com/ctwelve/KitchenMemory/issues/316)
remain follow-ups. Existing library windows share navigation and retain
window-specific focus and Undo.

Future automation should call the [KitchenKit interfaces](implementation-architecture.md)
used by the app. Mac candidates include batch editing, Quick Look, Services
and an import inbox.

## AppleScript direction

Scriptability should expose a small semantic object model rather than reproduce
every database field.

An eventual vocabulary might read naturally:

```applescript
tell application "Kitchen Memory"
    set importedRecipes to import recipes from folder scansFolder
    repeat with importedRecipe in importedRecipes
        if review status of importedRecipe is needs review then
            add tag "recipe-card scan" to importedRecipe
        end if
    end repeat
end tell
```

Likely scriptable nouns:

- `recipe`
- `ingredient section`
- `ingredient line`
- `instruction section`
- `instruction step`
- `import job`
- `kitchen`

Likely commands:

- `import recipe from URL`
- `import recipes from files`
- `export recipes`
- `find recipes`
- `open recipe`
- `add tag`

The exact terminology should stabilize only after the native UI and use cases
have been exercised. Once published, an AppleScript dictionary becomes a public
API and should change conservatively.

## Recipe-card batch workflow

The motivating advanced workflow is a folder of scans:

```text
folder of scans
 → enumerate supported images/PDFs
 → group front/back or multipage cards
 → preserve the original files
 → OCR text and detect layout
 → infer recipe fields and sections
 → create import drafts
 → automatically save high-confidence drafts
 → place ambiguous drafts in the review inbox
 → emit a machine-readable result for automation
```

Important properties:

- Idempotent: repeating a job should detect already-imported source content.
- Resumable: one bad scan must not fail the whole folder.
- Auditable: every recipe retains its source files and import diagnostics.
- Noninteractive by default: automation returns results rather than opening a
  modal dialog for every uncertainty.
- Reprocessable: improved OCR or parsing may regenerate a draft without
  overwriting user edits.

Content digests and stable import-job identifiers should exist before this
feature ships, even if scanning itself comes much later.

## Automator and Shortcuts

The existing Shortcuts actions let people find, open and import Recipes.
Automator could reuse those actions or a future AppleScript dictionary.
