"
Examples of {{gtClass:GtRrMutexWatchdog}}: reporting a long hold of a {{gtClass:GtRrTrackedMutex}}, over a Monitor and over a Mutex, again at each further multiple of the maximum hold, and its completion; ignoring short holds; starting and stopping its process, also with a {{gtClass:GtRemoteRunner}}; and carrying on after an error.
Most examples check deterministically with {{gtMethod:GtRrMutexWatchdog>>#checkAt:}}, giving a clock value relative to when the acquisition began, instead of waiting for the watchdog's process.
"
Class {
	#name : #GtRrMutexWatchdogExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #private }
GtRrMutexWatchdogExamples >> assertSignal: aSignal readAs: aReadSignal equalIn: aCollectionOfSelectors [
	"Assert that aReadSignal, read back from the JSON log, is of the class of aSignal and has the same values for aCollectionOfSelectors"

	self assert: aReadSignal class identicalTo: aSignal class.
	aCollectionOfSelectors
		do: [ :each | self assert: (aReadSignal perform: each) equals: (aSignal perform: each) ]
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> checkErrorReported [
	"An error in a check is emitted as a GtRrMutexWatchdogErrorSignal, with its description and stack as strings, and the watchdog's process carries on with its next check. Starting the watchdog doesn't raise either.
	The tracked mutex is broken on purpose: with a SmallInteger in place of its lock, counting the waiting processes while taking a snapshot raises"

	<gtExample>
	<return: #GtRrMutexWatchdogErrorSignal>
	| monitor watchdog logger signals signal |
	monitor := GtRrTrackedMutex on: 3.
	watchdog := (self watchdogOn: monitor)
			pollInterval: 5 milliSeconds;
			yourself.
	logger := MemoryLogger new.
	signals := [ self signalsOf: watchdog in: logger ].
	[ logger startFor: GtRrMutexWatchdogSignal.
	self shouldnt: [ watchdog checkGuarded ] raise: Error.
	self assert: signals value size equals: 1.
	signal := signals value first.
	self assert: signal class identicalTo: GtRrMutexWatchdogErrorSignal.
	self assert: (signal errorDescription includesSubstring: 'not indexable').
	self assert: (signal errorStack lines includes: 'GtRrTrackedMutex>>snapshot').
	self shouldnt: [ watchdog start ] raise: Error.
	self
		waitFor: [ signals value size >= 3 ]
		description: 'The watchdog did not carry on after an error'.
	self assert: watchdog isRunning ]
		ensure: [ watchdog stop.
			logger stop ].
	self assert: watchdog isRunning not.
	^ signal
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> defaultWatchdog [
	"A new watchdog checks every 10 seconds for holds of 60 seconds or longer, reports up to 100 frames of the owner's stack, and runs just above lowIOPriority; it isn't running until started"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| watchdog |
	watchdog := GtRrMutexWatchdog
			monitor: GtRrTrackedMutex new
			name: 'GtRrMutexWatchdogExamples default'.
	self assert: watchdog name equals: 'GtRrMutexWatchdogExamples default'.
	self assert: watchdog pollInterval equals: 10 seconds.
	self assert: watchdog maximumHold equals: 60 seconds.
	self assert: watchdog stackFrameLimit equals: 100.
	self assert: watchdog priority equals: Processor lowIOPriority + 1.
	self assert: watchdog priority < Processor highIOPriority.
	self assert: watchdog isEnabled.
	self assert: watchdog canWatch.
	self assert: watchdog isRunning not.
	self assert: watchdog process isNil.
	self assert: watchdog isReporting not.
	self assert: watchdog reportCount equals: 0.
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> disabledWatchdog [
	"Disabling a watchdog stops it, and it doesn't start again until it has a maximum hold. A nil poll interval or maximum hold also disables it"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| watchdog process |
	watchdog := self watchdogOn: GtRrTrackedMutex new.
	[ watchdog start.
	process := watchdog process.
	self assert: watchdog isRunning.
	watchdog disable.
	self assert: process isTerminated.
	self assert: watchdog isEnabled not.
	self assert: watchdog maximumHold isNil.
	watchdog start.
	self assert: watchdog isRunning not.
	watchdog maximumHold: 100 milliSeconds.
	self assert: watchdog isEnabled.
	watchdog pollInterval: nil.
	self assert: watchdog isEnabled not.
	watchdog start.
	self assert: watchdog isRunning not ] ensure: [ watchdog stop ].
	^ watchdog
]

{ #category : #private }
GtRrMutexWatchdogExamples >> forkHolderOn: aMonitor until: aReleaseSemaphore [
	"Answer a process that holds aMonitor until aReleaseSemaphore is signaled, see #holdOn:signalling:until:.
	It runs at a higher priority than the caller, so it releases aMonitor as soon as aReleaseSemaphore is signaled"
	| acquired holder |
	acquired := Semaphore new.
	holder := GtRrProcessRegistry
				forkAt: Processor activeProcess priority + 1
				named: 'GtRrMutexWatchdogExamples holder'
				do: [self holdOn: aMonitor signalling: acquired until: aReleaseSemaphore].
	self deny: (acquired waitTimeoutMilliseconds: 1000)
		description: 'The holder did not acquire the monitor'.
	^holder
]

{ #category : #private }
GtRrMutexWatchdogExamples >> holdOn: aMonitor signalling: anAcquiredSemaphore until: aReleaseSemaphore [
	"Hold aMonitor until aReleaseSemaphore is signaled. The watchdog finds this method in the stack of the holder"

	aMonitor
		critical: [ anAcquiredSemaphore signal.
			aReleaseSemaphore wait ]
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> longHoldCompletedApproximately [
	"If the monitor has no long-release record of a reported acquisition once it has ended, e.g. its release wasn't recorded, the completion reports the longest time the watchdog saw it held, flagged as approximate.
	The watchdog checks as at chosen clock values: the real hold is too short for the armed monitor to record"

	<gtExample>
	<return: #GtRrMutexLongHoldCompletedSignal>
	| monitor watchdog logger release holder acquiredAt signals completed |
	monitor := GtRrTrackedMutex new.
	watchdog := self watchdogOn: monitor.
	watchdog armMonitor.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	holder := self forkHolderOn: monitor until: release.
	acquiredAt := monitor snapshot acquiredAt.
	watchdog checkAt: acquiredAt + 100.
	watchdog checkAt: acquiredAt + 150.
	release signal.
	self assert: monitor lastLongReleasedCount equals: 0.
	watchdog checkAt: acquiredAt + 200.
	signals := self signalsOf: watchdog in: logger.
	self
		assert: (signals collect: #class) asArray
		equals: {GtRrMutexHeldTooLongSignal.
				GtRrMutexLongHoldCompletedSignal}.
	completed := signals last.
	self assert: completed acquisitionCount equals: 1.
	self assert: completed heldMilliseconds equals: 150.
	self assert: completed isApproximate.
	self assert: completed ownerName equals: 'GtRrMutexWatchdogExamples holder'.
	self assert: completed reportCount equals: 1.
	self assert: watchdog isReporting not ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ completed
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> longHoldCompletedExactly [
	"Once a reported acquisition has ended, its completion is reported once, with the exact total time it was held, from the long-release record of the armed monitor"

	<gtExample>
	<return: #GtRrMutexLongHoldCompletedSignal>
	| monitor watchdog logger release holder held released signals completed |
	monitor := GtRrTrackedMutex new.
	watchdog := (self watchdogOn: monitor)
			maximumHold: 20 milliSeconds;
			yourself.
	watchdog armMonitor.
	self assert: monitor longHoldMilliseconds equals: 20.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	holder := self forkHolderOn: monitor until: release.
	held := monitor snapshot.
	(Delay forMilliseconds: 30) wait.
	watchdog checkNow.
	self assert: watchdog isReporting.	"The holder runs at a higher priority, so it releases the monitor at once"
	release signal.
	released := monitor snapshot.
	self assert: released isHeld not.
	self assert: (released isLongReleaseOf: held).
	watchdog checkNow.
	watchdog checkNow.
	signals := self signalsOf: watchdog in: logger.
	self
		assert: (signals collect: #class) asArray
		equals: {GtRrMutexHeldTooLongSignal.
				GtRrMutexLongHoldCompletedSignal}.
	completed := signals last.
	self assert: completed monitorName equals: watchdog name.
	self assert: completed acquisitionCount equals: 1.
	self
		assert: completed heldMilliseconds
		equals: released lastLongHeldMilliseconds.
	self assert: completed heldMilliseconds >= signals first heldMilliseconds.
	self assert: completed isApproximate not.
	self assert: completed ownerName equals: 'GtRrMutexWatchdogExamples holder'.
	self assert: completed reportCount equals: 1.
	self assert: watchdog isReporting not.
	self assert: watchdog reportCount equals: 0 ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ completed
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> longHoldReported [
	"A long hold of a tracked mutex over a Monitor, as GtRemoteRunner's sharedAccess is, is reported, see #longHoldReportedOn:"

	<gtExample>
	<return: #GtRrMutexHeldTooLongSignal>
	^ self longHoldReportedOn: GtRrTrackedMutex new
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> longHoldReportedAgain [
	"While the same acquisition is held, it is reported again, with the next report number and a fresh stack, each time it is held for another multiple of the maximum hold. A check that finds several multiples crossed reports once, and the next report is at the following multiple.
	The stack is limited to stackFrameLimit frames, followed by a line saying more aren't shown"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog logger release holder acquiredAt signals |
	monitor := GtRrTrackedMutex new.
	watchdog := (self watchdogOn: monitor)
			stackFrameLimit: 3;
			yourself.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	holder := self forkHolderOn: monitor until: release.
	acquiredAt := monitor snapshot acquiredAt.
	#(100 199 200 250 520 599 600)
		do: [ :each | watchdog checkAt: acquiredAt + each ].
	signals := self signalsOf: watchdog in: logger.
	self assert: (signals collect: #reportNumber) asArray equals: #(1 2 3 4).
	self
		assert: (signals collect: #heldMilliseconds) asArray
		equals: #(100 200 520 600).
	self
		assert: (signals allSatisfy: [ :each | each class == GtRrMutexHeldTooLongSignal ]).
	self assert: (signals allSatisfy: [ :each | each acquisitionCount = 1 ]).
	self
		assert: (signals
				allSatisfy: [ :each | 
					| lines |
					lines := each ownerStack lines.
					lines size = 4
						and: [ (lines first
								includesSubstring: 'GtRrMutexWatchdogExamples>>holdOn:signalling:until:')
								and: [ lines last = '-- and more not shown --' ] ] ]).
	self
		assert: (signals collect: #ownerStack) asIdentitySet size
		equals: signals size.
	self assert: watchdog reportCount equals: 4 ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ watchdog
]

{ #category : #private }
GtRrMutexWatchdogExamples >> longHoldReportedOn: aTrackedMutex [
	"An acquisition of the unheld aTrackedMutex held for the maximum hold is reported once, with the holder's name and priority, how many processes are waiting, and a stack, as a string, that includes the method holding it. The signal keeps no live Process or Context and serializes to JSON with the stack"

	| watchdog logger release holder acquiredAt signals signal json |
	watchdog := self watchdogOn: aTrackedMutex.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	holder := self forkHolderOn: aTrackedMutex until: release.
	acquiredAt := aTrackedMutex snapshot acquiredAt.	"Held for just under the maximum: not reported"
	watchdog checkAt: acquiredAt + 99.
	self assert: (self signalsOf: watchdog in: logger) isEmpty.
	watchdog checkAt: acquiredAt + 100.
	signals := self signalsOf: watchdog in: logger.
	self assert: signals size equals: 1.
	signal := signals first.
	self assert: signal class identicalTo: GtRrMutexHeldTooLongSignal.
	self assert: signal monitorName equals: watchdog name.
	self assert: signal acquisitionCount equals: 1.
	self assert: signal heldMilliseconds equals: 100.
	self assert: signal reportNumber equals: 1.
	self assert: signal ownerName equals: 'GtRrMutexWatchdogExamples holder'.
	self assert: signal ownerPriority equals: holder priority.
	self assert: signal waitingCount equals: 0.
	self assert: signal isWaiting not.
	self assert: signal ownerStack isString.
	self
		assert: signal ownerStack lines first
		equals: '[] in GtRrMutexWatchdogExamples>>holdOn:signalling:until:'.
	self
		assert: (signal ownerStack lines
				includes: 'GtRrMutexWatchdogExamples>>holdOn:signalling:until:').
	self assert: (signal ownerStack lines includes: 'GtRrTrackedMutex>>critical:').
	self assert: watchdog isReporting.	"Held for less than twice the maximum: not reported again"
	watchdog checkAt: acquiredAt + 199.
	self assert: (self signalsOf: watchdog in: logger) size equals: 1 ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	json := GtBeaconJsonSignalSerializer new serializeSignal: signal logger: nil.
	self assert: (json includesSubstring: '"ownerStack"').
	self
		assert: (json includesSubstring: '"ownerName":"GtRrMutexWatchdogExamples holder"').
	self assert: (json includesSubstring: 'GtBeaconLeJsonEncodingErrorSignal') not.
	^ signal
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> longHoldReportedOnMutex [
	"A long hold of a tracked mutex over a Mutex is reported just as one over a Monitor, see #longHoldReportedOn:"

	<gtExample>
	<return: #GtRrMutexHeldTooLongSignal>
	| tracked |
	tracked := GtRrTrackedMutex on: Mutex new.
	self assert: tracked lock class identicalTo: Mutex.
	^ self longHoldReportedOn: tracked
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> manyShortAcquisitionsNotReported [
	"Many short acquisitions by one process, for more than three times the maximum hold in total, are not reported, checked while each is held for just under the maximum and between them: each is a different acquisition. They are too short for the armed monitor to record a long release.
	The watchdog checks as at chosen clock values"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog logger |
	monitor := GtRrTrackedMutex new.
	watchdog := self watchdogOn: monitor.
	watchdog armMonitor.
	self assert: monitor longHoldMilliseconds equals: 100.
	logger := MemoryLogger new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	10
		timesRepeat: [ monitor critical: [ watchdog checkAt: monitor acquiredAt + 99 ].
			watchdog checkAt: Time millisecondClockValue + 100000 ].
	self assert: monitor acquisitionCount equals: 10.
	self assert: 10 * 99 > (3 * 100).
	self assert: monitor lastLongReleasedCount equals: 0.
	self assert: (self signalsOf: watchdog in: logger) isEmpty.
	self assert: watchdog isReporting not ] ensure: [ logger stop ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> plainMonitorIgnored [
	"A watchdog on a plain Monitor, which doesn't answer a snapshot, e.g. the sharedAccess of an old runner, doesn't start and its checks do nothing, rather than raising"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog logger |
	monitor := Monitor new.
	watchdog := self watchdogOn: monitor.
	logger := MemoryLogger new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	self assert: watchdog canWatch not.
	watchdog start.
	self assert: watchdog isRunning not.
	self assert: watchdog process isNil.
	monitor critical: [ watchdog checkAt: Time millisecondClockValue + 1000 ].
	watchdog checkNow.
	watchdog checkGuarded.
	self assert: (self signalsOf: watchdog in: logger) isEmpty ]
		ensure: [ logger stop.
			watchdog stop ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> restartedImageReplacesProcess [
	"A process left from before an image restart doesn't count as running, and starting the watchdog again replaces it, leaving no process behind.
	The restart is simulated by changing the session the watchdog started in"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| watchdog oldProcess newProcess |
	watchdog := (self watchdogOn: GtRrTrackedMutex new)
			pollInterval: 10 seconds;
			yourself.
	[ watchdog start.
	oldProcess := watchdog process.
	watchdog instVarNamed: #session put: Object new.
	self assert: oldProcess isTerminated not.
	self assert: watchdog isRunning not.
	watchdog start.
	newProcess := watchdog process.
	self assert: watchdog isRunning.
	self assert: newProcess ~~ oldProcess.
	self assert: oldProcess isTerminated.
	watchdog stop.
	self assert: newProcess isTerminated ]
		ensure: [ watchdog stop.
			oldProcess ifNotNil: [ oldProcess terminate ] ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> runnerStartFailureStopsWatchdog [
	"If the runner's startup fails, the watchdog it started is stopped again, leaving no process.
	The job startup is removed on purpose, so that starting the runner raises"

	<gtExample>
	<return: #GtRemoteRunner>
	| runner watchdog jobStartupAndShutdown |
	runner := GtRemoteRunner new port: #none.
	watchdog := runner sharedAccessWatchdog.
	jobStartupAndShutdown := runner jobStartupAndShutdown.
	[ runner instVarNamed: #jobStartupAndShutdown put: nil.
	self should: [ runner start ] raise: MessageNotUnderstood.
	self assert: watchdog isRunning not.
	self assert: watchdog process isNil.
	self assert: runner sharedAccess longHoldMilliseconds isNil ]
		ensure: [ runner instVarNamed: #jobStartupAndShutdown put: jobStartupAndShutdown.
			runner stop ].
	^ runner
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> runnerStartsAndStopsWatchdog [
	"A runner watches its sharedAccess: starting the runner starts the watchdog, which arms sharedAccess with its maximum hold; stopping the runner stops the watchdog's process and disarms sharedAccess.
	The runner has no port, so it starts no server and no worker"

	<gtExample>
	<return: #GtRemoteRunner>
	| runner watchdog process |
	runner := GtRemoteRunner new port: #none.
	watchdog := runner sharedAccessWatchdog.
	self assert: runner sharedAccessWatchdog identicalTo: watchdog.
	self assert: watchdog monitor identicalTo: runner sharedAccess.
	self assert: watchdog name equals: 'GtRemoteRunner sharedAccess'.
	self assert: watchdog isRunning not.
	[ runner start.
	self assert: watchdog isRunning.
	process := watchdog process.
	self assert: process priority equals: GtRrMutexWatchdog defaultPriority.
	self assert: runner sharedAccess longHoldMilliseconds equals: 60000 ]
		ensure: [ runner stop ].
	self assert: watchdog isRunning not.
	self assert: process isTerminated.
	self assert: runner sharedAccess longHoldMilliseconds isNil.
	^ runner
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> runningWatchdogReportsLongHold [
	"The watchdog's process checks the monitor every poll interval: it reports a long hold while it is held, then its exact completion once released"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog logger release holder signals |
	monitor := GtRrTrackedMutex new.
	watchdog := (self watchdogOn: monitor)
			pollInterval: 5 milliSeconds;
			maximumHold: 20 milliSeconds;
			yourself.
	logger := MemoryLogger new.
	release := Semaphore new.
	signals := [ self signalsOf: watchdog in: logger ].
	[ logger startFor: GtRrMutexWatchdogSignal.
	watchdog start.
	holder := self forkHolderOn: monitor until: release.
	self
		waitFor: [ signals value notEmpty ]
		description: 'The long hold was not reported'.
	release signal.
	self
		waitFor: [ signals value
				anySatisfy: [ :each | each class == GtRrMutexLongHoldCompletedSignal ] ]
		description: 'The completion of the long hold was not reported'.
	watchdog stop.
	self assert: signals value first class identicalTo: GtRrMutexHeldTooLongSignal.
	self assert: signals value first reportNumber equals: 1.
	self assert: signals value first heldMilliseconds >= 20.
	self
		assert: signals value last class
		identicalTo: GtRrMutexLongHoldCompletedSignal.
	self assert: signals value last isApproximate not.
	self assert: signals value last heldMilliseconds >= 20.
	self assert: watchdog isRunning not ]
		ensure: [ watchdog stop.
			logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> shortHoldNotReported [
	"An acquisition that ends before it is held for the maximum hold is reported neither while held nor once it has ended"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog logger release holder acquiredAt |
	monitor := GtRrTrackedMutex new.
	watchdog := self watchdogOn: monitor.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	holder := self forkHolderOn: monitor until: release.
	acquiredAt := monitor snapshot acquiredAt.
	watchdog checkAt: acquiredAt + 50.
	watchdog checkAt: acquiredAt + 99.
	release signal.
	self assert: monitor isHeld not.
	watchdog checkAt: acquiredAt + 1000.
	self assert: (self signalsOf: watchdog in: logger) isEmpty.
	self assert: watchdog isReporting not ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ watchdog
]

{ #category : #private }
GtRrMutexWatchdogExamples >> signalsOf: aWatchdog in: aMemoryLogger [
	"Answer the signals of aWatchdog recorded by aMemoryLogger: other watchdogs, e.g. of running runners, may emit some meanwhile"

	^ aMemoryLogger recordings
		select: [ :each | each monitorName = aWatchdog name ]
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> signalsReadBackFromJson [
	"Each signal of the watchdog, written to the JSON log, reads back as a signal of the same class with the same fields: the numbers and booleans keep their type, and the stacks are restored"

	<gtExample>
	<return: #Array>
	| originals read |
	originals := {self longHoldReported.
			self longHoldCompletedApproximately.
			self checkErrorReported}.
	read := originals
			collect: [ :each | 
				| json |
				json := GtBeaconJsonSignalSerializer new serializeSignal: each logger: nil.
				each class fromGtJsonDictionary: (NeoJSONReader fromString: json) ].
	self
		assertSignal: originals first
		readAs: read first
		equalIn: #(processId monitorName acquisitionCount heldMilliseconds reportNumber ownerName ownerPriority waitingCount isWaiting ownerStack).
	self assert: read first heldMilliseconds isInteger.
	self assert: read first ownerStack lines size > 1.
	self
		assertSignal: originals second
		readAs: read second
		equalIn: #(processId monitorName acquisitionCount heldMilliseconds isApproximate ownerName reportCount).
	self assert: read second isApproximate identicalTo: true.
	self
		assertSignal: originals third
		readAs: read third
		equalIn: #(processId monitorName errorDescription errorStack).
	self assert: read third errorStack lines size > 1.
	^ read
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> signalsReadBackFromOneLine [
	"A HeldTooLong or LongHoldCompleted signal read back from its one-line form alone, e.g. a log entry without the JSON keys of its fields, has the same fields, with the numbers and booleans converted from their strings. The stack isn't in the one-line form"

	<gtExample>
	<return: #Array>
	| originals read |
	originals := {self longHoldReported.
			self longHoldCompletedApproximately}.
	read := originals
			collect: [ :each | 
				| dictionary oneLine |
				dictionary := NeoJSONReader
						fromString: (GtBeaconJsonSignalSerializer new serializeSignal: each logger: nil).
				oneLine := Dictionary new.
				#('signalClass' 'timestamp' 'processId' 'message')
					do: [ :key | oneLine at: key put: (dictionary at: key) ].
				each class fromGtJsonDictionary: oneLine ].
	self
		assertSignal: originals first
		readAs: read first
		equalIn: #(processId monitorName acquisitionCount heldMilliseconds reportNumber ownerName ownerPriority waitingCount isWaiting).
	self assert: read first heldMilliseconds isInteger.
	self assert: read first ownerStack isNil.
	self
		assertSignal: originals second
		readAs: read second
		equalIn: #(processId monitorName acquisitionCount heldMilliseconds isApproximate ownerName reportCount).
	self assert: read second isApproximate identicalTo: true.
	self assert: read second reportCount isInteger.
	self
		assert: (read
				allSatisfy: [ :each | (each properties includesKey: #messageProcessingError) not ]).
	^ read
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> startAndStop [
	"Starting forks the watchdog's process, at the watchdog's priority; starting again keeps it. Stopping wakes the process, so it ends at once rather than after its 10 second wait, and leaves no process behind"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| watchdog process stopStart |
	watchdog := (self watchdogOn: GtRrTrackedMutex new)
			pollInterval: 10 seconds;
			yourself.
	[ watchdog start.
	self assert: watchdog isRunning.
	process := watchdog process.
	self assert: process priority equals: watchdog priority.
	self assert: process name equals: 'GtRrMutexWatchdog: ' , watchdog name.
	watchdog start.
	self assert: watchdog process identicalTo: process.
	stopStart := Time millisecondClockValue.
	watchdog stop.
	self
		assert: (GtRrTrackedMutexSnapshot
				millisecondsFrom: stopStart
				to: Time millisecondClockValue) < 1000.
	self assert: process isTerminated.
	self assert: watchdog isRunning not.
	self assert: watchdog process isNil.	"Stopping again does nothing"
	watchdog stop.
	self assert: watchdog isRunning not ] ensure: [ watchdog stop ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> stopFromWithinWatchdogProcess [
	"Stopping the watchdog from its own process, here from a subscriber to its signal, which runs in that process, doesn't wait for the process: the process ends once its check is done, leaving no process behind, and the monitor is disarmed"

	<gtExample>
	<return: #GtRrMutexWatchdog>
	| monitor watchdog release holder process stoppedFrom subscriber |
	monitor := GtRrTrackedMutex new.
	watchdog := (self watchdogOn: monitor)
			pollInterval: 5 milliSeconds;
			maximumHold: 20 milliSeconds;
			yourself.
	release := Semaphore new.
	subscriber := Object new.
	[ Beacon instance announcer
		when: GtRrMutexHeldTooLongSignal
		do: [ :aSignal | 
			aSignal monitorName = watchdog name
				ifTrue: [ stoppedFrom := Processor activeProcess.
					watchdog stop ] ]
		for: subscriber.
	watchdog start.
	process := watchdog process.
	holder := self forkHolderOn: monitor until: release.
	self
		waitFor: [ process isTerminated ]
		description: 'The watchdog process did not end after stopping itself'.
	self assert: stoppedFrom identicalTo: process.
	self assert: watchdog isRunning not.
	self assert: watchdog process isNil.
	self assert: monitor longHoldMilliseconds isNil ]
		ensure: [ Beacon instance announcer unsubscribe: subscriber.
			watchdog stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ watchdog
]

{ #category : #examples }
GtRrMutexWatchdogExamples >> unseenLongHoldReported [
	"A long hold that begins and ends between two checks is never seen held, but the armed monitor records its release: the next check reports its completion, with its exact total time, a report count of 0 and an unknown owner, once"

	<gtExample>
	<return: #GtRrMutexLongHoldCompletedSignal>
	| monitor watchdog logger release holder signals completed |
	monitor := GtRrTrackedMutex new.
	watchdog := (self watchdogOn: monitor)
			maximumHold: 20 milliSeconds;
			yourself.
	watchdog armMonitor.
	logger := MemoryLogger new.
	release := Semaphore new.
	[ logger startFor: GtRrMutexWatchdogSignal.
	watchdog checkNow.
	holder := self forkHolderOn: monitor until: release.
	(Delay forMilliseconds: 30) wait.
	release signal.
	self assert: monitor lastLongReleasedCount equals: 1.
	watchdog checkNow.
	watchdog checkNow.
	signals := self signalsOf: watchdog in: logger.
	self assert: signals size equals: 1.
	completed := signals first.
	self assert: completed class identicalTo: GtRrMutexLongHoldCompletedSignal.
	self assert: completed acquisitionCount equals: 1.
	self
		assert: completed heldMilliseconds
		equals: monitor lastLongHeldMilliseconds.
	self assert: completed heldMilliseconds >= 20.
	self assert: completed isApproximate not.
	self assert: completed reportCount equals: 0.
	self assert: completed ownerName equals: 'unknown'.
	self assert: watchdog isReporting not ]
		ensure: [ logger stop.
			release signal.
			holder ifNotNil: [ holder terminate ] ].
	^ completed
]

{ #category : #private }
GtRrMutexWatchdogExamples >> waitFor: aBlock description: aString [
	"Wait up to 2 seconds for aBlock to answer true, fail with aString otherwise"

	| deadline |
	deadline := DateAndTime now + 2 seconds.
	[ aBlock value ]
		whileFalse: [ DateAndTime now > deadline
				ifTrue: [ ^ self assert: false description: aString ].
			5 milliSeconds wait ]
]

{ #category : #private }
GtRrMutexWatchdogExamples >> watchdogOn: aMonitor [
	"Answer a watchdog on aMonitor with a maximum hold of 100 milliseconds, not started.
	Its name is unique, so that only its own signals are collected, see #signalsOf:in:"

	^ (GtRrMutexWatchdog
		monitor: aMonitor
		name: 'GtRrMutexWatchdogExamples ' , aMonitor identityHash printString)
		pollInterval: 10 milliSeconds;
		maximumHold: 100 milliSeconds;
		yourself
]
