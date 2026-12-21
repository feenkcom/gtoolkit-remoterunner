"
Examples of {{gtClass:GtRrTrackedMutex}}: the tracking of outermost acquisitions, nesting, release on exceptions, non-local returns and termination, and snapshots, over a Monitor and over a Mutex.
Each scenario is a helper that takes an unheld tracked mutex, such as {{gtMethod:GtRrTrackedMutexExamples>>#acquisitionOn:}}, and the examples run it over a Monitor, as GtRemoteRunner's sharedAccess is, see {{gtMethod:GtRrTrackedMutexExamples>>#unheldMonitor}}, and, in the ones ending in OnMutex, over a Mutex, see {{gtMethod:GtRrTrackedMutexExamples>>#unheldMutex}}. Both are made by {{gtMethod:GtRrTrackedMutexExamples>>#unheldMutexOn:}}.
"
Class {
	#name : #GtRrTrackedMutexExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrTrackedMutexExamples >> acquisition [
	"An outermost acquisition of a tracked mutex over a Monitor, see #acquisitionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self acquisitionOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> acquisitionOn: tracked [
	"An outermost acquisition of the unheld tracked mutex increments the count and sets the owner and acquiredAt while held, and clears them on release. Without a longHoldMilliseconds, the release isn't recorded"

	| held result |
	result := tracked
			critical: [ held := tracked snapshot.
				self assert: tracked isOwnerProcess.
				tracked assertIsOwner.
				42 ].
	self assert: result equals: 42.
	self assert: held isHeld.
	self assert: held acquisitionCount equals: 1.
	self assert: held ownerProcess identicalTo: Processor activeProcess.
	self assert: held acquiredAt notNil.	"Wrap-safe: heldMillisecondsAt: compensates for the 29-bit wrap of the clock"
	self
		assert: ((held heldMillisecondsAt: Time millisecondClockValue) between: 0 and: 1000).
	self assert: held isWaiting not.
	self assert: tracked isHeld not.
	self assert: tracked acquiredAt isNil.
	self assert: tracked ownerProcess isNil.
	self assert: tracked isOwnerProcess not.
	self should: [ tracked assertIsOwner ] raise: AssertionFailure.
	self assert: tracked acquisitionCount equals: 1.
	self assert: tracked lastLongReleasedCount equals: 0.
	self assert: (tracked snapshot isLongReleaseOf: held) not.
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> acquisitionOnMutex [
	"An outermost acquisition of a tracked mutex over a Mutex, see #acquisitionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self acquisitionOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> holderTerminatedWhileHolding [
	"Terminating the holder of a tracked mutex over a Monitor, see #holderTerminatedWhileHoldingOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self holderTerminatedWhileHoldingOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> holderTerminatedWhileHoldingOn: tracked [
	"Terminating the holder within the critical section of the unheld tracked mutex releases it and records a long release (every release is long here): it isn't held, the termination doesn't change the count, and another process can acquire it, incrementing the count"
	| acquired priority holder acquirer held after next |
	tracked longHoldMilliseconds: 0.
	acquired := Semaphore new.
	priority := Processor activeProcess priority + 1.
	
	[holder := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples holder'
				do: [tracked critical: 
							[acquired signal.
							Semaphore new wait]].
	self deny: (acquired waitTimeoutMilliseconds: 1000)
		description: 'The holder did not acquire the tracked mutex'.
	held := tracked snapshot.
	self assert: held isHeld.
	self assert: held ownerProcess identicalTo: holder.
	self assert: held acquisitionCount equals: 1.
	self assert: tracked isOwnerProcess not.
	holder terminate.
	self assert: holder isTerminated.
	after := tracked snapshot.
	self assert: after isHeld not.
	self assert: after ownerProcess isNil.
	self assert: after acquisitionCount equals: 1.
	self assert: (after isLongReleaseOf: held).
	self assert: (after heldMillisecondsOfLongReleased: held) >= 0.
	self assert: tracked isNotEmpty not.	"Another process can acquire the tracked mutex, it runs to completion as soon as it is forked"
	acquirer := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples acquirer'
				do: [tracked critical: [next := tracked snapshot]].
	self assert: next notNil
		description: 'The tracked mutex could not be acquired after the holder was terminated'.
	self assert: next isHeld.
	self assert: next ownerProcess identicalTo: acquirer.
	self assert: next acquisitionCount equals: 2.
	self assert: tracked isHeld not.
	self assert: tracked acquisitionCount equals: 2.
	self assert: (tracked snapshot isLongReleaseOf: held) not]
			ensure: 
				[holder ifNotNil: [holder terminate].
				acquirer ifNotNil: [acquirer terminate]].
	^after
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> holderTerminatedWhileHoldingOnMutex [
	"Terminating the holder of a tracked mutex over a Mutex, see #holderTerminatedWhileHoldingOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self holderTerminatedWhileHoldingOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> invalidLongHoldRejected [
	"longHoldMilliseconds: accepts nil or an Integer of 0 or more, and rejects anything else when it is set, leaving the current value"

	<gtExample>
	<return: #GtRrTrackedMutex>
	| tracked |
	tracked := self unheldMonitor.
	tracked longHoldMilliseconds: 0.
	self assert: tracked longHoldMilliseconds equals: 0.
	#('x' -1 1.5)
		do: [ :each | self should: [ tracked longHoldMilliseconds: each ] raise: Error ].
	self assert: tracked longHoldMilliseconds equals: 0.
	tracked longHoldMilliseconds: nil.
	self assert: tracked longHoldMilliseconds isNil.
	tracked critical: [  ].
	self assert: tracked lastLongReleasedCount equals: 0.
	^ tracked
]

{ #category : #examples }
GtRrTrackedMutexExamples >> longRelease [
	"The long-release record of a tracked mutex over a Monitor, see #longReleaseOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self longReleaseOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> longReleaseOn: tracked [
	"With a longHoldMilliseconds, the release of an acquisition of the unheld tracked mutex held that long or longer is recorded with its exact total time; a later shorter acquisition doesn't overwrite the record.
	A longHoldMilliseconds of 0 makes every acquisition long, a second makes the next one short"

	| held released later |
	tracked longHoldMilliseconds: 0.
	tracked critical: [ held := tracked snapshot ].
	released := tracked snapshot.
	self assert: released isHeld not.
	self assert: released lastLongReleasedCount equals: 1.
	self assert: released lastLongReleasedAt notNil.
	self assert: (released isLongReleaseOf: held).
	self
		assert: (released heldMillisecondsOfLongReleased: held)
		equals: released lastLongHeldMilliseconds.
	self
		assert: released lastLongHeldMilliseconds
		equals: (GtRrTrackedMutexSnapshot
				millisecondsFrom: held acquiredAt
				to: released lastLongReleasedAt).
	self assert: (released lastLongHeldMilliseconds between: 0 and: 1000).
	tracked longHoldMilliseconds: 1000.
	tracked critical: [  ].
	later := tracked snapshot.
	self assert: later acquisitionCount equals: 2.
	self assert: later lastLongReleasedCount equals: 1.
	self assert: (later isLongReleaseOf: held).
	self assert: later lastLongReleasedAt equals: released lastLongReleasedAt.
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> longReleaseOnMutex [
	"The long-release record of a tracked mutex over a Mutex, see #longReleaseOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self longReleaseOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> manyShortAcquisitions [
	"Each of many short acquisitions of a tracked mutex over a Monitor by one process has its own count, so a watchdog comparing snapshots doesn't mistake them for one long hold"

	<gtExample>
	<return: #GtRrTrackedMutex>
	| tracked snapshots |
	tracked := self unheldMonitor.
	snapshots := (1 to: 100)
			collect: [ :each | tracked critical: [ tracked snapshot ] ].
	self
		assert: (snapshots collect: #acquisitionCount) asArray
		equals: (1 to: 100) asArray.
	self assert: (snapshots allSatisfy: #isHeld).
	self
		assert: ((1 to: 99)
				noneSatisfy: [ :index | (snapshots at: index) isSameAcquisitionAs: (snapshots at: index + 1) ]).
	self assert: tracked acquisitionCount equals: 100.
	self assert: tracked isHeld not.
	^ tracked
]

{ #category : #examples }
GtRrTrackedMutexExamples >> nestedAcquisition [
	"A nested entry by the owner of a tracked mutex over a Monitor, see #nestedAcquisitionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self nestedAcquisitionOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> nestedAcquisitionOn: tracked [
	"A nested entry by the owner of the unheld tracked mutex neither counts as an acquisition nor changes acquiredAt, and its release leaves the outer acquisition held and isn't recorded as a release, even when every release is long"

	| outer nested afterNested |
	tracked longHoldMilliseconds: 0.
	tracked
		critical: [ outer := tracked snapshot.
			tracked critical: [ nested := tracked snapshot ].
			afterNested := tracked snapshot.
			self assert: tracked isOwnerProcess ].
	self assert: outer acquisitionCount equals: 1.
	self assert: nested acquisitionCount equals: 1.
	self assert: afterNested acquisitionCount equals: 1.
	self assert: nested acquiredAt equals: outer acquiredAt.
	self assert: afterNested isHeld.
	self assert: afterNested acquiredAt equals: outer acquiredAt.
	self assert: afterNested ownerProcess identicalTo: Processor activeProcess.
	self assert: afterNested lastLongReleasedCount equals: 0.
	self assert: (nested isSameAcquisitionAs: outer).
	self assert: tracked isHeld not.
	self assert: tracked ownerProcess isNil.
	self assert: tracked acquisitionCount equals: 1.
	self assert: tracked lastLongReleasedCount equals: 1.
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> nestedAcquisitionOnMutex [
	"A nested entry by the owner of a tracked mutex over a Mutex, see #nestedAcquisitionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self nestedAcquisitionOn: self unheldMutex
]

{ #category : #private }
GtRrTrackedMutexExamples >> nonLocalReturnFrom: aTrackedMutex recordingIn: aCollection [
	"Return from this method from within aTrackedMutex's critical section"

	aTrackedMutex
		critical: [ aCollection add: aTrackedMutex snapshot.
			^ #returned ].
	^ #completed
]

{ #category : #examples }
GtRrTrackedMutexExamples >> releaseOnBookkeepingError [
	"An error while recording the long release of a tracked mutex over a Monitor, see #releaseOnBookkeepingErrorOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnBookkeepingErrorOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> releaseOnBookkeepingErrorOn: tracked [
	"An error while recording the long release of the unheld tracked mutex is raised to the caller, still within the lock, and once handled, the owner and acquiredAt are cleared and the lock is released: the owner's next entry is an outermost one, which really acquires the lock, so another process waits for it.
	The recording is made to raise by replacing acquiredAt, from within the critical section, with an object that isn't a clock value. The error is handled here, so no debugger opens"
	| error duringHandler afterError priority contender entered later |
	tracked longHoldMilliseconds: 0.
	entered := false.
	priority := Processor activeProcess priority + 1.
	
	[[tracked critical: [tracked instVarNamed: #acquiredAt put: Object new]]
		on: Error
		do: 
			[:ex |
			error := ex.
			duringHandler := tracked ownerProcess.
			ex return: nil].
	self assert: error notNil.
	self assert: duringHandler identicalTo: Processor activeProcess.
	afterError := tracked snapshot.
	self assert: afterError isHeld not.
	self assert: afterError ownerProcess isNil.
	self assert: tracked ownerProcess isNil.
	self assert: tracked acquiredAt isNil.
	self assert: tracked isOwnerProcess not.
	self assert: tracked isNotEmpty not.
	self assert: afterError lastLongReleasedCount equals: 0.	"The next entry by the same process acquires the lock: a contender forked at a higher priority waits for it"
	tracked critical: 
			[later := tracked snapshot.
			contender := GtRrProcessRegistry
						forkAt: priority
						named: 'GtRrTrackedMutexExamples contender'
						do: [tracked critical: [entered := true]].
			self assert: entered not.
			self assert: tracked waitingCount equals: 1].
	self assert: later acquisitionCount equals: 2.
	self assert: later ownerProcess identicalTo: Processor activeProcess.
	self assert: entered.
	self assert: tracked acquisitionCount equals: 3.
	self assert: tracked isHeld not.
	self assert: tracked isNotEmpty not]
			ensure: [contender ifNotNil: [contender terminate]].
	^tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> releaseOnBookkeepingErrorOnMutex [
	"An error while recording the long release of a tracked mutex over a Mutex, see #releaseOnBookkeepingErrorOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnBookkeepingErrorOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> releaseOnException [
	"An exception that unwinds the critical section of a tracked mutex over a Monitor, see #releaseOnExceptionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnExceptionOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> releaseOnExceptionOn: tracked [
	"An exception that unwinds the outermost critical section of the unheld tracked mutex releases it and clears acquiredAt, also from a nested entry"

	| held |
	[ tracked
		critical: [ tracked
				critical: [ held := tracked snapshot.
					Error signal: 'example' ] ] ] on: Error do: [ :ex | ex return: nil ].
	self assert: held isHeld.
	self assert: held acquisitionCount equals: 1.
	self assert: tracked isHeld not.
	self assert: tracked acquiredAt isNil.
	self assert: tracked ownerProcess isNil.	"The tracked mutex can be acquired again"
	tracked critical: [ held := tracked snapshot ].
	self assert: held acquisitionCount equals: 2.
	self assert: tracked isHeld not.
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> releaseOnExceptionOnMutex [
	"An exception that unwinds the critical section of a tracked mutex over a Mutex, see #releaseOnExceptionOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnExceptionOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> releaseOnNonLocalReturn [
	"A non-local return out of the critical section of a tracked mutex over a Monitor, see #releaseOnNonLocalReturnOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnNonLocalReturnOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> releaseOnNonLocalReturnOn: tracked [
	"A non-local return out of the critical section of the unheld tracked mutex releases it and clears acquiredAt"

	| held result |
	held := OrderedCollection new.
	result := self nonLocalReturnFrom: tracked recordingIn: held.
	self assert: result equals: #returned.
	self assert: held size equals: 1.
	self assert: held first isHeld.
	self assert: held first acquisitionCount equals: 1.
	self assert: tracked isHeld not.
	self assert: tracked acquiredAt isNil.
	self assert: tracked ownerProcess isNil.
	self assert: tracked isOwnerProcess not.	"The tracked mutex can be acquired again"
	self assert: (tracked critical: [ tracked acquisitionCount ]) equals: 2.
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> releaseOnNonLocalReturnOnMutex [
	"A non-local return out of the critical section of a tracked mutex over a Mutex, see #releaseOnNonLocalReturnOn:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	^ self releaseOnNonLocalReturnOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> remoteRunnerSharedAccess [
	"GtRemoteRunner's sharedAccess is a tracked mutex over a Monitor, acquired by GtRemoteRunner>>#critical:"

	<gtExample>
	<return: #GtRrTrackedMutex>
	| runner sharedAccess held |
	runner := GtRemoteRunner new.
	sharedAccess := runner sharedAccess.
	self assert: (sharedAccess isKindOf: GtRrTrackedMutex).
	self assert: sharedAccess lock class identicalTo: Monitor.
	self assert: sharedAccess acquisitionCount equals: 0.
	runner
		critical: [ runner critical: [ held := sharedAccess snapshot ].
			sharedAccess assertIsOwner ].
	self assert: held isHeld.
	self assert: held acquisitionCount equals: 1.
	self assert: held ownerProcess identicalTo: Processor activeProcess.
	self assert: sharedAccess isHeld not.
	self should: [ sharedAccess assertIsOwner ] raise: Error.
	^ sharedAccess
]

{ #category : #examples }
GtRrTrackedMutexExamples >> snapshotFromAnotherProcess [
	"A snapshot of a tracked mutex over a Monitor taken by another process, see #snapshotFromAnotherProcessOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self snapshotFromAnotherProcessOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> snapshotFromAnotherProcessOn: tracked [
	"A snapshot of the unheld tracked mutex taken by another process shows the holder, its acquisition and how many processes are waiting; it stays the same acquisition until the holder releases the tracked mutex"
	| acquired release holder waiters entered held later priority |
	acquired := Semaphore new.
	release := Semaphore new.
	entered := 0.
	priority := Processor activeProcess priority + 1.
	
	[holder := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples holder'
				do: [tracked critical: 
							[acquired signal.
							release wait]].
	self deny: (acquired waitTimeoutMilliseconds: 1000)
		description: 'The holder did not acquire the tracked mutex'.
	held := tracked snapshot.
	self assert: held isHeld.
	self assert: held ownerProcess identicalTo: holder.
	self assert: held acquisitionCount equals: 1.
	self assert: held waitingCount equals: 0.
	self assert: held isWaiting not.
	self assert: tracked isOwnerProcess not.
	self should: [tracked assertIsOwner] raise: AssertionFailure.
	waiters := (1 to: 2) collect: 
					[:each |
					GtRrProcessRegistry
						forkAt: priority
						named: 'GtRrTrackedMutexExamples waiter'
						do: [tracked critical: [entered := entered + 1]]].
	later := tracked snapshot.
	self assert: later waitingCount equals: 2.
	self assert: later isWaiting.
	self assert: tracked waitingCount equals: 2.
	self assert: tracked isNotEmpty.
	self assert: later ownerProcess identicalTo: holder.
	self assert: (later isSameAcquisitionAs: held).
	self assert: (later heldMillisecondsAt: Time millisecondClockValue) >= 0.
	release signal.
	self assert: entered equals: 2.
	self assert: tracked acquisitionCount equals: 3.
	self assert: tracked isHeld not.
	self assert: tracked isNotEmpty not.
	self assert: tracked waitingCount equals: 0.
	self assert: tracked ownerProcess isNil]
			ensure: 
				[release signal.
				holder ifNotNil: [holder terminate].
				waiters ifNotNil: [waiters do: [:each | each terminate]]].
	^later
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> snapshotFromAnotherProcessOnMutex [
	"A snapshot of a tracked mutex over a Mutex taken by another process, with the processes waiting counted from the Mutex, see #snapshotFromAnotherProcessOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self snapshotFromAnotherProcessOn: self unheldMutex
]

{ #category : #examples }
GtRrTrackedMutexExamples >> unheldMonitor [
	"A new tracked mutex wraps a new Monitor: it isn't held, hasn't been acquired, records no long releases and has no long-release record. Its state string includes the Monitor's"

	<gtExample>
	<return: #GtRrTrackedMutex>
	| tracked |
	self assert: GtRrTrackedMutex new lock class identicalTo: Monitor.
	tracked := self unheldMutexOn: Monitor new.
	self assert: (tracked stateString includesSubstring: 'ownerProcess:').
	^ tracked
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> unheldMutex [
	"A new tracked mutex over a Mutex isn't held, hasn't been acquired, records no long releases and has no long-release record. As a Mutex has no state string, the receiver's is its snapshot alone"

	<gtExample>
	<return: #GtRrTrackedMutex>
	| tracked |
	tracked := self unheldMutexOn: Mutex new.
	self assert: tracked lock class identicalTo: Mutex.
	self assert: tracked stateString equals: tracked snapshot printString.
	^ tracked
]

{ #category : #private }
GtRrTrackedMutexExamples >> unheldMutexOn: aMutexOrMonitor [
	"Answer a new tracked mutex over aMutexOrMonitor, checking that it isn't held, hasn't been acquired, records no long releases and has no long-release record"

	| tracked snapshot |
	tracked := GtRrTrackedMutex on: aMutexOrMonitor.
	self assert: tracked lock identicalTo: aMutexOrMonitor.
	self assert: tracked isHeld not.
	self assert: tracked acquisitionCount equals: 0.
	self assert: tracked acquiredAt isNil.
	self assert: tracked ownerProcess isNil.
	self assert: tracked longHoldMilliseconds isNil.
	self assert: tracked lastLongReleasedCount equals: 0.
	self assert: tracked lastLongReleasedAt isNil.
	self assert: tracked lastLongHeldMilliseconds isNil.
	self assert: tracked isOwnerProcess not.
	self should: [ tracked assertIsOwner ] raise: AssertionFailure.
	self assert: tracked isNotEmpty not.
	self assert: tracked waitingCount equals: 0.
	snapshot := tracked snapshot.
	self assert: snapshot isHeld not.
	self assert: snapshot ownerProcess isNil.
	self assert: snapshot acquisitionCount equals: 0.
	self assert: snapshot lastLongReleasedCount equals: 0.
	self assert: snapshot lastLongReleasedAt isNil.
	self assert: snapshot lastLongHeldMilliseconds isNil.
	self assert: snapshot waitingCount equals: 0.
	self assert: snapshot isWaiting not.
	self assert: (snapshot heldMillisecondsAt: Time millisecondClockValue) isNil.
	self assert: (tracked stateString beginsWith: snapshot printString).
	^ tracked
]

{ #category : #examples }
GtRrTrackedMutexExamples >> waiterTerminatedWhileWaiting [
	"Terminating a process waiting to enter a tracked mutex over a Monitor, see #waiterTerminatedWhileWaitingOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self waiterTerminatedWhileWaitingOn: self unheldMonitor
]

{ #category : #private }
GtRrTrackedMutexExamples >> waiterTerminatedWhileWaitingOn: tracked [
	"Terminating a process waiting to enter the unheld tracked mutex doesn't change the count nor the holder's acquisition, and leaves the tracked mutex usable once the holder releases it"
	| acquired release priority holder waiter acquirer waiterEntered acquirerEntered held waiting after |
	acquired := Semaphore new.
	release := Semaphore new.
	waiterEntered := false.
	acquirerEntered := false.
	priority := Processor activeProcess priority + 1.
	
	[holder := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples holder'
				do: [tracked critical: 
							[acquired signal.
							release wait]].
	self deny: (acquired waitTimeoutMilliseconds: 1000)
		description: 'The holder did not acquire the tracked mutex'.
	held := tracked snapshot.
	waiter := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples waiter'
				do: [tracked critical: [waiterEntered := true]].
	waiting := tracked snapshot.
	self assert: waiting isWaiting.
	waiter terminate.
	self assert: waiter isTerminated.
	self assert: waiterEntered not.
	after := tracked snapshot.
	self assert: after isWaiting not.
	self assert: after acquisitionCount equals: 1.
	self assert: after ownerProcess identicalTo: holder.
	self assert: after acquiredAt equals: held acquiredAt.
	self assert: (after isSameAcquisitionAs: held).
	release signal.
	self assert: tracked isHeld not.
	self assert: tracked acquisitionCount equals: 1.	"The tracked mutex is still usable, the acquirer runs to completion as soon as it is forked"
	acquirer := GtRrProcessRegistry
				forkAt: priority
				named: 'GtRrTrackedMutexExamples acquirer'
				do: [tracked critical: [acquirerEntered := true]].
	self assert: acquirerEntered
		description: 'The tracked mutex could not be acquired after the waiter was terminated'.
	self assert: tracked acquisitionCount equals: 2]
			ensure: 
				[release signal.
				
				{holder.
				waiter.
				acquirer}
						do: [:each | each ifNotNil: [each terminate]]].
	^after
]

{ #category : #'examples - mutex' }
GtRrTrackedMutexExamples >> waiterTerminatedWhileWaitingOnMutex [
	"Terminating a process waiting to enter a tracked mutex over a Mutex, see #waiterTerminatedWhileWaitingOn:"

	<gtExample>
	<return: #GtRrTrackedMutexSnapshot>
	^ self waiterTerminatedWhileWaitingOn: self unheldMutex
]
