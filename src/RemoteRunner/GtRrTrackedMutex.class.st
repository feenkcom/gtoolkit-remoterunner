"
GtRrTrackedMutex wraps a {{gtClass:Mutex}} or a {{gtClass:Monitor}} and tracks its individual outermost acquisitions, so that a watchdog in another process, such as {{gtClass:GtRrMutexWatchdog}}, can tell a process stuck holding it from one that re-acquires it many times in quick succession.

Create one with {{gtMethod:GtRrTrackedMutex class>>#on:}}; `new` wraps a new Monitor. {{gtClass:GtRemoteRunner}} uses one over a Monitor as its `sharedAccess`. The wrapped lock must be acquired only through the receiver: an acquisition made directly isn't tracked, and isn't seen as nested by the receiver.

The wrapped lock needs to answer only `critical:`, `size` (the number of waiting processes) and `isNotEmpty`, as both Mutex and Monitor do; `stateString` is used when it answers it, as a Monitor does and a Mutex doesn't. The receiver never enters the lock again while it holds it, so the lock's own re-entrance isn't relied on.

On the outermost entry of {{gtMethod:GtRrTrackedMutex>>#critical:}} the receiver increments `acquisitionCount`, records the `ownerProcess`, then sets `acquiredAt` to `Time millisecondClockValue`. On the outermost release, including when the block raises, returns non-locally or its process is terminated, `acquiredAt` and then `ownerProcess` are set to nil, even if recording a long release raises.

A nested entry is a call to `critical:` by the process that already holds the receiver. The receiver detects it with its own `ownerProcess`, and evaluates the block directly: it changes none of the fields above and doesn't enter the wrapped lock again. {{gtMethod:GtRrTrackedMutex>>#critical:}} explains why this is sound.

When `longHoldMilliseconds` is set, the release of an acquisition held that long or longer is also recorded, before `acquiredAt` is cleared: `lastLongReleasedCount` (its `acquisitionCount`), `lastLongReleasedAt` and `lastLongHeldMilliseconds` (its exact total time). A watchdog sets `longHoldMilliseconds` from its maximum hold while it runs; with several watchdogs on one tracked mutex, the last one to start or stop wins. Only nil or an Integer of 0 or more is accepted. As only long holds are recorded, the short acquisitions that follow a long one under contention don't overwrite its record, and the watchdog can report its exact total, even for a long hold that began and ended between two of its polls. On the hot path this costs one nil test per acquisition without a watchdog, and one clock read and comparison with one; the record is written only for long holds.

`Time millisecondClockValue` (primitive 135) is used as it answers a SmallInteger without allocating, which matters on the hot path. It is the VM's heartbeat-cached gettimeofday since VM start, masked to 29 bits, and is NOT monotonic:
- a forward step of the wall clock passes straight through, inflating the measured time of a hold;
- a backward step stalls the clock rather than reversing it;
- it wraps about every 6.2 days, see {{gtMethod:GtRrTrackedMutexSnapshot class>>#millisecondsFrom:to:}}, which compensates for a single wrap, as does the long-release record of a hold released across the wrap.
A watchdog should treat a measured hold time as approximate, and can confirm a long hold with {{gtMethod:GtRrTrackedMutexSnapshot>>#isSameAcquisitionAs:}} across polls.

Read the hold state from another process with {{gtMethod:GtRrTrackedMutex>>#snapshot}}, which answers a consistent {{gtClass:GtRrTrackedMutexSnapshot}}. Two snapshots of the same acquisition have the same `acquisitionCount`. A snapshot that shows the tracked mutex not held after a long acquisition always includes the record of its release. The number of waiting processes is advisory, it isn't covered by the consistency check.

Only these messages are supported: `critical:`, `isNotEmpty`, `isOwnerProcess` and `assertIsOwner`, which `sharedAccess` receives, and `snapshot` and `longHoldMilliseconds:`, which a watchdog sends. `isOwnerProcess` and `assertIsOwner` are answered from the receiver's own `ownerProcess`, so they work the same over a Mutex, which doesn't answer `isOwnerProcess`. A Monitor's wait and signal messages are not supported: waiting leaves the lock without the release being noted.
"
Class {
	#name : #GtRrTrackedMutex,
	#superclass : #Object,
	#instVars : [
		'acquisitionCount',
		'ownerProcess',
		'acquiredAt',
		'longHoldMilliseconds',
		'lastLongReleasedCount',
		'lastLongReleasedAt',
		'lastLongHeldMilliseconds',
		'lock'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #'instance creation' }
GtRrTrackedMutex class >> new [
	"Answer a tracked mutex over a new Monitor, as GtRemoteRunner's sharedAccess is"

	^ self on: Monitor new
]

{ #category : #'instance creation' }
GtRrTrackedMutex class >> on: aMutexOrMonitor [
	"Answer a tracked mutex over aMutexOrMonitor, a Mutex or a Monitor that is acquired only through it, see the class comment"

	^ self basicNew initializeOn: aMutexOrMonitor
]

{ #category : #accessing }
GtRrTrackedMutex >> acquiredAt [
	"Answer the Time class>>#millisecondClockValue at which the current outermost acquisition began, or nil if the receiver isn't held.
	That clock isn't monotonic and wraps, see the class comment.
	Read from another process, use #snapshot for a consistent view"

	^ acquiredAt
]

{ #category : #accessing }
GtRrTrackedMutex >> acquisitionCount [
	"Answer the number of outermost acquisitions so far.
	Read from another process, use #snapshot for a consistent view"

	^ acquisitionCount
]

{ #category : #asserting }
GtRrTrackedMutex >> assertIsOwner [
	"Assert that the active process holds the receiver.
	The receiver's own owner is checked, as in #isOwnerProcess and #critical:, rather than delegating to the wrapped lock, so that it agrees with them and raises the same AssertionFailure over a Mutex or a Monitor"

	self
		assert: ownerProcess == Processor activeProcess
		description: 'Active process is not the GtRrTrackedMutex owner'
]

{ #category : #asserting }
GtRrTrackedMutex >> assertNotNested [
	"Assert that the caller owns the receiver and that there aren't nested critical sections.
	Only valid for a Monitor"

	lock assertNotNested
]

{ #category : #'mutual exclusion' }
GtRrTrackedMutex >> critical: aBlock [
	"Evaluate aBlock within the wrapped lock, see Mutex>>#critical: and Monitor>>#critical:.
	On the outermost entry only, count the acquisition, then record the owner, then when the acquisition began. On its release, even if aBlock raises or returns non-locally or the process is terminated: if longHoldMilliseconds is set and the acquisition was held that long or longer, record its release (which acquisition, when, and for how long); then clear when it began, then the owner. A nested entry by the owner changes none of them.
	A hold time across the 29-bit wrap of the clock is compensated for, as in GtRrTrackedMutexSnapshot class>>#millisecondsFrom:to:.
	All are written within the lock, in this order, see #snapshot. Clearing is in an ensure block of its own, so that the owner and when it began are cleared even if recording the long release raises: the error is signaled while the lock is still held and the acquisition still recorded, and once its handler ends it, the unwinding clears them, then releases the lock. The long-release record may then be incomplete.
	A nested entry is detected with the receiver's own ownerProcess, which works the same over a Mutex, whose owner is private, and a Monitor, and costs one comparison. It is evaluated directly, without entering the lock again: the caller already holds it. This is sound because ownerProcess is written only by the process that holds the lock, while it holds it: it is set after the lock is acquired, before aBlock runs, and always cleared, by the innermost ensure block, before the lock is released. So ownerProcess is the active process only if the active process holds the lock, and a nested entry is never mistaken for an outermost one, or the reverse:
	- another process never sees itself as the owner, so it always enters the lock, and waits while it is held, also while ownerProcess is not yet set or already cleared;
	- the holder sees ownerProcess unset only in the two windows after acquiring the lock and before setting it, and after clearing it and before releasing the lock. In them it runs only the code of this method and of the lock, never aBlock, so it makes no nested call to the receiver there: a nested call can only come from within aBlock, in the holder's own process.
	A termination that unwinds the holder runs the ensure blocks, wherever the process is, so ownerProcess is cleared before the lock is released"

	ownerProcess == Processor activeProcess ifTrue: [ ^ aBlock value ].
	^ lock
		critical: [ [ acquisitionCount := acquisitionCount + 1.
			ownerProcess := Processor activeProcess.
			acquiredAt := Time millisecondClockValue.
			aBlock value ]
				ensure: [ [ longHoldMilliseconds
						ifNotNil: [ :aLimit | 
							| now held |
							now := Time millisecondClockValue.
							acquiredAt
								ifNotNil: [ held := now - acquiredAt.
									held < 0 ifTrue: [ held := held + 16r20000000 ].
									held >= aLimit
										ifTrue: [ lastLongReleasedCount := acquisitionCount.
											lastLongReleasedAt := now.
											lastLongHeldMilliseconds := held ] ] ] ]
						ensure: [ acquiredAt := nil.
							ownerProcess := nil ] ] ]
]

{ #category : #ui }
GtRrTrackedMutex >> gtSnapshotFor: aView [
	<gtView>
	^ aView forward
		title: 'Hold state';
		priority: 10;
		object: [ self snapshot ];
		view: #gtSummaryFor:
]

{ #category : #initialization }
GtRrTrackedMutex >> initialize [
	super initialize.
	acquisitionCount := 0.
	lastLongReleasedCount := 0
]

{ #category : #initialization }
GtRrTrackedMutex >> initializeOn: aMutexOrMonitor [
	"Track the acquisitions of aMutexOrMonitor, which must be held only through the receiver, see the class comment"

	self initialize.
	lock := aMutexOrMonitor
]

{ #category : #testing }
GtRrTrackedMutex >> isHeld [
	^ acquiredAt notNil
]

{ #category : #testing }
GtRrTrackedMutex >> isNotEmpty [
	"Answer whether other processes are waiting to enter the critical section, as the wrapped lock answers it"

	^ lock isNotEmpty
]

{ #category : #testing }
GtRrTrackedMutex >> isOwnerProcess [
	"Answer whether the active process holds the receiver, from the owner recorded on its outermost entry, see #critical:. This works the same over a Mutex, which doesn't answer it, and a Monitor"

	^ ownerProcess == Processor activeProcess
]

{ #category : #accessing }
GtRrTrackedMutex >> lastLongHeldMilliseconds [
	"Answer how long, in milliseconds, the last long acquisition was held in total, or nil if none was, see #critical:.
	Read from another process, use #snapshot for a consistent view"

	^ lastLongHeldMilliseconds
]

{ #category : #accessing }
GtRrTrackedMutex >> lastLongReleasedAt [
	"Answer the Time class>>#millisecondClockValue at which the last long acquisition was released, or nil if none was, see #critical:.
	Read from another process, use #snapshot for a consistent view"

	^ lastLongReleasedAt
]

{ #category : #accessing }
GtRrTrackedMutex >> lastLongReleasedCount [
	"Answer the acquisitionCount of the last long acquisition released, 0 if none was, see #critical:.
	Read from another process, use #snapshot for a consistent view"

	^ lastLongReleasedCount
]

{ #category : #accessing }
GtRrTrackedMutex >> lock [
	"Answer the wrapped Mutex or Monitor. Acquire it only through the receiver: an acquisition made directly isn't tracked"

	^ lock
]

{ #category : #accessing }
GtRrTrackedMutex >> longHoldMilliseconds [
	"Answer the time, in milliseconds, from which the release of an acquisition is recorded as a long release, or nil if none is, see #critical:"

	^ longHoldMilliseconds
]

{ #category : #accessing }
GtRrTrackedMutex >> longHoldMilliseconds: anIntegerOrNil [
	"Record the release of acquisitions held for anIntegerOrNil milliseconds or longer, see #critical:; nil records none. Anything other than nil or an Integer of 0 or more is rejected here, rather than raising later, while the receiver is released.
	A GtRrMutexWatchdog sets it from its maximumHold when it starts and clears it when it stops: with several watchdogs on the receiver, the last one to start or stop wins"

	(anIntegerOrNil isNil
		or: [ anIntegerOrNil isInteger and: [ anIntegerOrNil >= 0 ] ])
		ifFalse: [ ^ self
				error: 'longHoldMilliseconds must be nil or an Integer of 0 or more, not '
						, anIntegerOrNil printString ].
	longHoldMilliseconds := anIntegerOrNil
]

{ #category : #accessing }
GtRrTrackedMutex >> ownerProcess [
	"Answer the process that holds the receiver, as recorded on its outermost entry, or nil.
	Read from another process, use #snapshot for a consistent view"

	^ ownerProcess
]

{ #category : #printing }
GtRrTrackedMutex >> printOn: aStream [
	super printOn: aStream.
	aStream << '('.
	self snapshot printOn: aStream.
	aStream << ')'
]

{ #category : #'signaling-default' }
GtRrTrackedMutex >> signal [
	"Signal the lock.
	Only valid for a Monitor"

	lock signal
]

{ #category : #accessing }
GtRrTrackedMutex >> snapshot [
	"Answer a GtRrTrackedMutexSnapshot of the hold state, consistent when read from a process other than the owner.
	The owner writes, within the lock: on outermost entry acquisitionCount, then ownerProcess, then acquiredAt; on outermost release, if it was long, lastLongReleasedCount, then lastLongReleasedAt and lastLongHeldMilliseconds, then, always, acquiredAt := nil, then ownerProcess := nil, see #critical:.
	acquisitionCount and lastLongReleasedCount only increase and are written first; acquiredAt only returns to a previous value after acquisitionCount has changed, and the other two fields of the long-release record only change after lastLongReleasedCount has. So if all five are unchanged across the reads, none was written between its first read and its re-check: there was a moment at which they all had the values read, and the ownerProcess read between them is the holder of that acquisition.
	A snapshot may show the receiver not held while an acquisition is starting, or held while its release is being recorded, never held by a process that doesn't hold it, and never not held after a long acquisition without the record of its release, as that is written before acquiredAt is cleared.
	The loop repeats only if the owner runs during the reads. The waiting count is advisory: it is the size of the wrapped lock and not covered by the re-check"

	| count at owner longCount longAt longHeld waiting |
	[ count := acquisitionCount.
	at := acquiredAt.
	owner := at ifNotNil: [ ownerProcess ].
	longCount := lastLongReleasedCount.
	longAt := lastLongReleasedAt.
	longHeld := lastLongHeldMilliseconds.
	waiting := lock size.
	count = acquisitionCount
		and: [ at = acquiredAt
				and: [ longCount = lastLongReleasedCount
						and: [ longAt = lastLongReleasedAt and: [ longHeld = lastLongHeldMilliseconds ] ] ] ] ]
		whileFalse.
	^ GtRrTrackedMutexSnapshot
		ownerProcess: owner
		acquisitionCount: count
		acquiredAt: at
		lastLongReleasedCount: longCount
		lastLongReleasedAt: longAt
		lastLongHeldMilliseconds: longHeld
		waitingCount: waiting
]

{ #category : #accessing }
GtRrTrackedMutex >> stateString [
	"Answer a string that details the internal state of the receiver, e.g. for when reporting errors: its snapshot, then the state of the wrapped lock if it answers one, as a Monitor does and a Mutex doesn't"

	^ String
		streamContents: [ :stream | 
			stream print: self snapshot.
			(lock respondsTo: #stateString)
				ifTrue: [ stream
						lf;
						<< lock stateString ] ]
]

{ #category : #'waiting - basic' }
GtRrTrackedMutex >> waitUntil: aBlock [
	"Conditional waiting for the default event.
	See Monitor>>waitWhile: aBlock.
	Only valid for a Monitor"

	lock waitUntil: aBlock
]

{ #category : #accessing }
GtRrTrackedMutex >> waitingCount [
	"Answer how many processes are waiting to enter the critical section, as the wrapped lock answers its size. Advisory: the count may be off by the processes that enter or leave the queue while it is counted"

	^ lock size
]
