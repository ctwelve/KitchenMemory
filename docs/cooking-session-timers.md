# Device-local Cooking Session timers

<!--
Kitchen Memory
Copyright © 2026 the Kitchen Memory contributors.
SPDX-License-Identifier: MIT
-->

[#304](https://github.com/ctwelve/KitchenMemory/issues/304) adds explicit
countdowns while preserving the [Cooking Session](cooking-sessions.md)
evidence boundary.

## Native capability and delivery

The macOS and iPhoneOS 27.2 SDKs provide UserNotifications. AlarmKit is
present in the iPhoneOS and iPhoneSimulator SDKs, not macOS. The Mac SDK
contains ActivityKit definitions but marks local `Activity.request`
unavailable for macOS. On iPhone and iPad, AlarmKit has its own consent
and usage-description requirements, and an ActivityKit countdown needs
widget presentation infrastructure. Kitchen Memory does not add that
infrastructure here. A standard local notification is the common alert
path. It is not a critical or Focus-bypassing alarm, Live Activity,
Dynamic Island countdown, Siri command, or cross-device timer.

Apple documents that local notifications are handled by the system when
the app is in the background or not running, and delivered to a delegate
while it is active. Kitchen Memory requests alert and sound access only
when the person deliberately chooses **Allow timer alerts**. Denial,
quiet settings, or scheduling errors are explained in the setup and
timer list without blocking a countdown. Foreground delivery requests a
banner, a list entry, and sound where system settings allow them. The
external notification uses generic completion copy, not the person's
timer name or Recipe. The in-app list retains authored timer names and
announces elapsed timers to assistive technology while active.

Sources: [Scheduling local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app),
[Scheduling with AlarmKit](https://developer.apple.com/documentation/AlarmKit/scheduling-an-alarm-with-alarmkit),
and [ActivityKit request availability](https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:)).
The checked SDK declaration, not the existence of a framework directory,
established native Mac API unavailability.

## Timing and scope

Timer setup starts from the Session or explicitly from an instruction.
An instruction's optional duration is a suggestion, not an automatic
start or scaled timing commitment. The person can edit the name, minutes
and seconds. Each countdown has its own identity, with a stable Session
ID and, when relevant, the copied instruction's Session-owned ID.

Pause freezes the remaining interval. Resume continues that interval.
Restart explicitly begins the original duration. Cancellation removes
the timer, and dismissing an elapsed timer removes its held completion.
Until handled, elapsed time is derived from the persisted deadline. A
library-level panel remains reachable after leaving the Session or losing
its live navigation context.

The app accepts changes to an atomic device-local file before reconciling
the corresponding local system notifications. The timer file belongs to one
Kitchen Owner, store, and Kitchen. Each scope uses a digest of that tuple for
its local directory and notification namespace. Store identity comes from the
durable store UUID, so changing iCloud transport does not select another timer
collection. The model reopens that scope's
file and computes remaining or elapsed time. Paused timers stay paused.
Earlier unscoped or transport-keyed development files remain on disk for manual
recovery after their original ownership is established.

On activation, the app reconciles scheduled requests by namespace, stable
timer ID, and deadline. Cancellation and foreground presentation also use
the active namespace. The system can still deliver a previously queued generic
alert while the app is inactive. A read failure leaves the file and pending
alerts untouched. Scheduling rejection leaves accepted timer state visible for
retry. Termination between the file write and notification reconciliation
can leave an old alert or omit a replacement until the next reconciliation.
Relaunch skips expired timer notifications. Wall-clock changes, system restart,
notification limits, and delivery settings can affect what the system presents.
The persisted deadline determines the recovered in-app display.

Progress and navigation never own timer state. Instruction completion,
Stop, Resume, a remote Finish, and a Session disappearing from the view do
not change the timer. A local Finish with active countdowns offers **Keep
timers running** or **Cancel running timers**. An explicit cancel applies
locally to that Session's still-running timers before attempting Finish,
even if the accepted Finish needs a retry. Paused timers, elapsed
completions and timers in other Sessions remain untouched. The reset contract
requires clearing the active scope's timer collection before committing the
shared Kitchen reset. A local read or write failure blocks the shared reset
and leaves it available for retry. Progress, Facts, Entries, and closure stay
under Session authority. Timer state stays in the local file, which is excluded
from ordinary backup.

## Verification and remaining evidence

The 27.2 Mac and iPhone build checks verified the shared implementation
and public API availability without contacting a real notification center
at runtime. A standalone Mac harness exercised a disposable timer file
across reopen, pause/resume, competing timer identities, elapsed state,
restart, and selective cancellation. Hosted model tests use the same
real-file boundary for owner, store, and Kitchen isolation on reopen and
local clear. An injected alert probe exercises denied and allowed
reconciliation, corruption recovery, and timer preservation across
instruction progress, navigation, and external Finish. System notification
permission and presentation remain part of native acceptance.

Still required for native acceptance: signed Mac and physical iPhone/iPad
walkthroughs with permission denied and allowed, sound off, with Focus,
while locked, while backgrounded and terminated, and after system restart.
Check multiple scheduled alerts, late expiry recovery, stale request removal
after pause/cancel/restart, local Finish choices and remote Finish, assistive
speech, and access to timer controls at larger text sizes. Record the device,
OS, delivery settings and actual outcomes. SDK checks and an injected alert
probe do not prove OS-level presentation or wake behavior.
