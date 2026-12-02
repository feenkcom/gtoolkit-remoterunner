"
GtRrTrackedMutexSnapshot is a consistent view of the hold state of a {{gtClass:GtRrTrackedMutex}}, which wraps a Mutex or a Monitor, at one moment, see {{gtMethod:GtRrTrackedMutex>>#snapshot}}: the owner process, the acquisition count, when the current acquisition began, the record of the last long release (which acquisition, when and for how long), and how many processes were waiting (advisory, the `size` of the wrapped lock).

A watchdog can compare two snapshots with {{gtMethod:GtRrTrackedMutexSnapshot>>#isSameAcquisitionAs:}} to find a single acquisition held for a long time, and measure how long with {{gtMethod:GtRrTrackedMutexSnapshot>>#heldMillisecondsAt:}}. Once that acquisition has ended, a later snapshot answers its exact total time with {{gtMethod:GtRrTrackedMutexSnapshot>>#heldMillisecondsOfLongReleased:}}, provided its long-release record hasn't been overwritten by a later long release, see {{gtMethod:GtRrTrackedMutexSnapshot>>#isLongReleaseOf:}}.
"
Class {
	#name : #GtRrTrackedMutexSnapshot,
	#superclass : #Object,
	#instVars : [
		'ownerProcess',
		'acquisitionCount',
		'acquiredAt',
		'waitingCount',
		'lastLongReleasedCount',
		'lastLongReleasedAt',
		'lastLongHeldMilliseconds'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #utilities }
GtRrTrackedMutexSnapshot class >> millisecondsFrom: aStartMillisecondClockValue to: anEndMillisecondClockValue [
	"Answer the milliseconds from aStartMillisecondClockValue to anEndMillisecondClockValue, both Time class>>#millisecondClockValue.
	The clock is masked to 29 bits, so wraps about every 6.2 days: a single wrap is compensated for. A wrap-corrected delta of more than half the clock's range (about 3.1 days) is taken to be a small negative one instead, e.g. an end sampled just before the start, and answers 0"

	| delta |
	delta := anEndMillisecondClockValue - aStartMillisecondClockValue.
	delta >= 0 ifTrue: [ ^ delta ].
	delta := delta + 16r20000000.
	^ delta > 16r10000000 ifTrue: [ 0 ] ifFalse: [ delta ]
]

{ #category : #'instance creation' }
GtRrTrackedMutexSnapshot class >> ownerProcess: aProcessOrNil acquisitionCount: anInteger acquiredAt: aMillisecondClockValueOrNil lastLongReleasedCount: aLongReleasedInteger lastLongReleasedAt: aLongReleasedMillisecondClockValueOrNil lastLongHeldMilliseconds: aLongHeldIntegerOrNil waitingCount: aWaitingInteger [
	^ self new
		ownerProcess: aProcessOrNil
		acquisitionCount: anInteger
		acquiredAt: aMillisecondClockValueOrNil
		lastLongReleasedCount: aLongReleasedInteger
		lastLongReleasedAt: aLongReleasedMillisecondClockValueOrNil
		lastLongHeldMilliseconds: aLongHeldIntegerOrNil
		waitingCount: aWaitingInteger
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> acquiredAt [
	"Answer the Time class>>#millisecondClockValue at which the current acquisition began, or nil if the monitor wasn't held"

	^ acquiredAt
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> acquisitionCount [
	"Answer the number of outermost acquisitions of the monitor when the snapshot was taken.
	While held, this identifies the current acquisition"

	^ acquisitionCount
]

{ #category : #ui }
GtRrTrackedMutexSnapshot >> gtSummaryFor: aView [
	<gtView>
	^ aView columnedList
		title: 'Summary';
		priority: 10;
		items: [ {'Held' -> self isHeld.
				'Owner' -> ownerProcess.
				'Acquisition count' -> acquisitionCount.
				'Acquired at' -> acquiredAt.
				'Held for (ms)' -> (self heldMillisecondsAt: Time millisecondClockValue).
				'Waiting' -> waitingCount.
				'Last long release count' -> lastLongReleasedCount.
				'Last long release at' -> lastLongReleasedAt.
				'Last long hold (ms)' -> lastLongHeldMilliseconds} ];
		column: 'Property' text: #key;
		column: 'Value'
			text: [ :each | each value ifNil: [ '' ] ifNotNil: [ :value | value printString ] ];
		send: #value
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> heldMillisecondsAt: aMillisecondClockValue [
	"Answer how long, in milliseconds, the acquisition had been held at aMillisecondClockValue (a Time class>>#millisecondClockValue), or nil if the tracked mutex wasn't held.
	The clock is the VM's heartbeat-cached wall clock since VM start, masked to 29 bits: it wraps about every 6.2 days, compensated for here (a single wrap). It isn't monotonic: a forward step of the wall clock inflates the answer, a backward step stalls the clock, so the answer is too small until it catches up"

	acquiredAt ifNil: [ ^ nil ].
	^ self class millisecondsFrom: acquiredAt to: aMillisecondClockValue
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> heldMillisecondsOfLongReleased: aSnapshot [
	"Answer how long, in milliseconds, the acquisition that aSnapshot saw held was held in total, from when it began to when it was released, or nil if the receiver's long-release record isn't of that acquisition, see #isLongReleaseOf:"

	(self isLongReleaseOf: aSnapshot) ifFalse: [ ^ nil ].
	^ lastLongHeldMilliseconds
]

{ #category : #testing }
GtRrTrackedMutexSnapshot >> isHeld [
	^ acquiredAt notNil
]

{ #category : #testing }
GtRrTrackedMutexSnapshot >> isLongReleaseOf: aSnapshot [
	"Answer whether the receiver's long-release record is the release of the acquisition that aSnapshot saw held.
	Only releases of acquisitions held for the tracked mutex's longHoldMilliseconds or longer are recorded, and only the last one: a later long release overwrites it"

	^ aSnapshot isHeld and: [ lastLongReleasedCount = aSnapshot acquisitionCount ]
]

{ #category : #testing }
GtRrTrackedMutexSnapshot >> isSameAcquisitionAs: aSnapshot [
	"Answer whether the receiver and aSnapshot both saw the tracked mutex held by the same outermost acquisition.
	A process that re-acquires the tracked mutex between the two snapshots has a different acquisitionCount, so isn't mistaken for one stuck holding it"

	^ self isHeld
		and: [ aSnapshot isHeld and: [ acquisitionCount = aSnapshot acquisitionCount ] ]
]

{ #category : #testing }
GtRrTrackedMutexSnapshot >> isWaiting [
	"Answer whether other processes were waiting to acquire the tracked mutex. Advisory, see #waitingCount"

	^ waitingCount > 0
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> lastLongHeldMilliseconds [
	"Answer how long, in milliseconds, the last long acquisition was held in total, or nil if none was, see #lastLongReleasedCount"

	^ lastLongHeldMilliseconds
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> lastLongReleasedAt [
	"Answer the Time class>>#millisecondClockValue at which the last long acquisition was released, or nil if none was, see #lastLongReleasedCount"

	^ lastLongReleasedAt
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> lastLongReleasedCount [
	"Answer the acquisitionCount of the last outermost acquisition released after being held for longHoldMilliseconds or longer, 0 if none was, see GtRrTrackedMutex>>#critical:"

	^ lastLongReleasedCount
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> ownerProcess [
	"Answer the process that held the monitor when the snapshot was taken, or nil if it wasn't held"

	^ ownerProcess
]

{ #category : #initialization }
GtRrTrackedMutexSnapshot >> ownerProcess: aProcessOrNil acquisitionCount: anInteger acquiredAt: aMillisecondClockValueOrNil lastLongReleasedCount: aLongReleasedInteger lastLongReleasedAt: aLongReleasedMillisecondClockValueOrNil lastLongHeldMilliseconds: aLongHeldIntegerOrNil waitingCount: aWaitingInteger [
	ownerProcess := aProcessOrNil.
	acquisitionCount := anInteger.
	acquiredAt := aMillisecondClockValueOrNil.
	lastLongReleasedCount := aLongReleasedInteger.
	lastLongReleasedAt := aLongReleasedMillisecondClockValueOrNil.
	lastLongHeldMilliseconds := aLongHeldIntegerOrNil.
	waitingCount := aWaitingInteger
]

{ #category : #printing }
GtRrTrackedMutexSnapshot >> printOn: aStream [
	super printOn: aStream.
	aStream
		<< '(#';
		print: acquisitionCount.
	self isHeld
		ifTrue: [ aStream
				<< ' held by ';
				print: ownerProcess;
				<< ' since ';
				print: acquiredAt ]
		ifFalse: [ aStream << ' not held' ].
	lastLongReleasedAt
		ifNotNil: [ aStream
				<< ', long #';
				print: lastLongReleasedCount;
				<< ' held ';
				print: lastLongHeldMilliseconds;
				<< ' ms' ].
	self isWaiting
		ifTrue: [ aStream
				<< ', ';
				print: waitingCount;
				<< ' waiting' ].
	aStream << ')'
]

{ #category : #accessing }
GtRrTrackedMutexSnapshot >> waitingCount [
	"Answer how many processes were waiting to acquire the tracked mutex. Advisory: it isn't covered by the consistency check of GtRrTrackedMutex>>#snapshot"

	^ waitingCount
]
