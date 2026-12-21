Class {
	#name : #GtRrTimeoutManagerExamples,
	#superclass : #Object,
	#traits : 'TAssertable + TGtRrExampleHelp',
	#classTraits : 'TAssertable classTrait + TGtRrExampleHelp classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrTimeoutManagerExamples >> addedContextsPreserveRetryDelay [
	<gtExample>
	| manager failedAt expiredDeadline |
	manager := self newTestTimeoutManager.
	manager submitBlock: [ :aCheck | self error: 'Submission failed' ].
	failedAt := DateAndTime now.
	expiredDeadline := failedAt - 1 minute.
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: expiredDeadline).
	self
		should: [ manager timerQueue next value ]
		raise: Error
		whoseDescriptionIncludes: 'Submission failed'
		description: 'Submission failure should schedule a delayed retry'.
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: expiredDeadline - 1 second).
	self assert: manager timerQueue size equals: 1.
	self assert: manager timerQueue next scheduledTime >= (failedAt + 1 second).
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> cancelledCheckForksNoErrorProcess [
	"A check cancelled when its promise is cancelled, e.g. by GtRrProcessRegistry on resume, isn't an error: no 'GtRrTimeoutManager check error' process is forked"
	<gtExample>
	| manager errorProcesses before |
	manager := self newTimeoutManager.
	errorProcesses :=
			[GtRrProcessRegistry uniqueInstance processes
				select: [:each | each name = 'GtRrTimeoutManager check error']].
	before := errorProcesses value.
	manager reportCheckError: AsyncFutureCancelled new.
	self
		assert: (errorProcesses value
				reject: [:each | before identityIncludes: each]) isEmpty.
	^manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> coalescesQueuedAndRunningChecks [
	<gtExample>
	| manager checks deadline |
	manager := self newTestTimeoutManager.
	checks := OrderedCollection new.
	manager submitBlock: [ :aCheck | checks add: aCheck ].
	deadline := DateAndTime now + 1 minute.
	manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
	manager timerQueue next value.
	8
		timesRepeat: [ manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
			manager scheduleCheckTimeouts ].
	self assert: checks size equals: 1.
	self assert: manager timerQueue size equals: 0.
	manager
		checkBlock: [ manager scheduleCheckTimeouts.
			self assert: checks size equals: 1 ].
	checks first value.
	self assert: manager size equals: 9.
	self assert: manager timerQueue size equals: 1.
	self assert: manager timerQueue next scheduledTime equals: deadline.
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> consumedTimerWhileInactiveCanBeRearmed [
	<gtExample>
	| manager runner checks deadline |
	manager := self newTestTimeoutManager.
	runner := manager remoteRunner.
	checks := OrderedCollection new.
	manager submitBlock: [ :aCheck | checks add: aCheck ].
	deadline := DateAndTime now + 1 minute.
	manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
	runner critical: [ runner currentlyExecutingJobs removeKey: #testJob ].
	manager timerQueue next value.
	self assert: checks isEmpty.
	self assert: manager timerQueue size equals: 0.
	runner critical: [ runner currentlyExecutingJobs at: #testJob put: Object new ].
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: deadline + 1 minute).
	self assert: manager timerQueue size equals: 1.
	self assert: manager timerQueue next scheduledTime equals: deadline.
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> earlierDeadlineWakesTimer [
	<gtExample>
	| manager queue clock now submitted |
	manager := self newTestTimeoutManager.
	now := DateAndTime now.
	clock := BlSimulatedTime new date: now.
	queue := manager timerQueue.
	queue clock: clock.
	submitted := Semaphore new.
	manager submitBlock: [ :aCheck | submitted signal ].
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: now + 30 seconds).	"Consume the first signal and calculate the reader's initial 30-second wait."
	queue processNextEntry.
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: now + 1 second).
	self assert: queue size equals: 1.
	clock date: now + 1 second.
	[ queue start.
	self deny: (submitted waitTimeoutMilliseconds: 1000) ] ensure: [ queue stop ].
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> failedCheckAllowsAnotherRequest [
	<gtExample>
	| manager checks deadline failedReservation |
	manager := self newTestTimeoutManager.
	checks := OrderedCollection new.
	deadline := DateAndTime now + 1 minute.
	manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
	manager submitBlock: [ :aCheck | self error: 'Submission failed' ].
	self
		should: [ manager scheduleCheckTimeouts ]
		raise: Error
		whoseDescriptionIncludes: 'Submission failed'
		description: 'Synchronous submission failure should propagate'.
	self assert: manager timerQueue size equals: 1.
	manager submitBlock: [ :aCheck | checks add: aCheck ].
	manager checkBlock: [ self error: 'Check failed' ].
	manager timerQueue next value.
	failedReservation := manager checkReservation.
	self
		should: [ checks first value ]
		raise: Error
		whoseDescriptionIncludes: 'Check failed'
		description: 'Execution failure should propagate'.
	self assert: manager timerQueue size equals: 1.
	manager checkBlock: nil.
	manager timerQueue next value.
	manager finishCheck: failedReservation retry: true.
	manager scheduleCheckTimeouts.
	self assert: checks size equals: 2.
	checks second value.
	self assert: manager timerQueue next scheduledTime equals: deadline.
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> getFinishedContexts [
	<gtExample>
	| timeoutManager timeout nextTimeout finishedContexts |

	timeoutManager := self newTimeoutManager.
	timeout := DateAndTime now + 1 day.
	nextTimeout := [ timeout := timeout + 1 second ].
	timeoutManager contexts
		add: (GtRrTestContext finished: true timeoutTime: nextTimeout value);
		add: (GtRrTestContext finished: false timeoutTime: nextTimeout value);
		add: (GtRrTestContext finished: true timeoutTime: nextTimeout value);
		add: (GtRrTestContext finished: false timeoutTime: nextTimeout value);
		add: (GtRrTestContext finished: true timeoutTime: nextTimeout value).
	finishedContexts := timeoutManager contextsForProcessing.
	self assert: finishedContexts isEmpty.
	self assert: timeoutManager contexts size equals: 2.
	self assert: (timeoutManager contexts noneSatisfy: [ :each | each isFinished ]).
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> getTimedoutContexts [
	<gtExample>
	| timeoutManager future nextFuture past nextPast finishedContexts |

	timeoutManager := self newTimeoutManager.
	future := DateAndTime now + 1 day.
	nextFuture := [ future := future + 1 second ].
	past := DateAndTime now - 1 day.
	nextPast := [ past := past + 1 second ].
	timeoutManager contexts
		add: (GtRrTestContext finished: false timeoutTime: nextPast value);
		add: (GtRrTestContext finished: false timeoutTime: nextFuture value);
		add: (GtRrTestContext finished: false timeoutTime: nextPast value);
		add: (GtRrTestContext finished: false timeoutTime: nextFuture value);
		add: (GtRrTestContext finished: false timeoutTime: nextPast value).
	finishedContexts := timeoutManager contextsForProcessing.
	self assert: timeoutManager contexts size equals: 2.
	self assert: finishedContexts size equals: 3.
	self assert: (finishedContexts allSatisfy: [ :each | each contextTimeoutTime < DateAndTime now ]).
]

{ #category : #'instance creation' }
GtRrTimeoutManagerExamples >> newTestTimeoutManager [
	| runner |
	runner := GtRemoteRunner new port: #none.
	runner critical: [ runner currentlyExecutingJobs at: #testJob put: Object new ].
	^ GtRrTestTimeoutManager remoteRunner: runner
]

{ #category : #'private - accessing' }
GtRrTimeoutManagerExamples >> newTimeoutManager [
	"Answer a GtRrTimeoutManager that has enough state for the senders to run"

	^ GtRrTimeoutManager new
		remoteRunner: GtRemoteRunner new.
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> rejectedCheckNotifiesErrorHandler [
	<gtExample>
	| manager errorReported reportedError deadline |
	manager := self newTestTimeoutManager.
	errorReported := Semaphore new.
	manager
		checkErrorBlock: [ :anError | 
			reportedError := anError.
			errorReported signal ].
	manager checkBlock: [ self error: 'Async check failed' ].
	deadline := DateAndTime now + 1 minute.
	manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
	manager timerQueue next value.
	self deny: (errorReported waitTimeoutMilliseconds: 2000).
	self assert: (reportedError isKindOf: AsyncForkedFutureError).
	self assert: manager checkReservation isNil.
	self assert: manager timerQueue size equals: 1.
	self assert: manager timerQueue next scheduledTime equals: deadline.
	^ manager
]

{ #category : #examples }
GtRrTimeoutManagerExamples >> stoppedCheckLeavesTimerStoppedUntilContextAdded [
	<gtExample>
	| manager checks deadline |
	manager := self newTestTimeoutManager.
	checks := OrderedCollection new.
	manager submitBlock: [ :aCheck | checks add: aCheck ].
	deadline := DateAndTime now + 1 minute.
	manager addContext: (GtRrTestContext finished: false timeoutTime: deadline).
	manager timerQueue next value.
	manager checkBlock: [ manager stop ].
	checks first value.
	self assert: manager timerQueue size equals: 0.
	manager scheduleCheckTimeouts.
	self assert: checks size equals: 1.
	manager
		addContext: (GtRrTestContext finished: false timeoutTime: deadline + 1 minute).
	self assert: manager timerQueue size equals: 1.
	self assert: manager timerQueue next scheduledTime equals: deadline.
	^ manager
]
