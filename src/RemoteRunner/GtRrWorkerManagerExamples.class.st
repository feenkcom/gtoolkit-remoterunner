Class {
	#name : #GtRrWorkerManagerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#classInstVars : [
		'busyTaskRelease'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #accessing }
GtRrWorkerManagerExamples class >> busyTaskRelease [
	"Answer the semaphore that the busy task of #poolShrinkKeepsBusyWorkers waits on"

	^ busyTaskRelease
]

{ #category : #accessing }
GtRrWorkerManagerExamples class >> busyTaskRelease: aSemaphore [
	"Set the semaphore that the busy task of #poolShrinkKeepsBusyWorkers waits on"

	busyTaskRelease := aSemaphore
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> attribute: aString in: aCollection [
	"Answer the { label. value. object to send } row of the supplied attributes whose label is aString, a label may be a String or a Symbol"

	^ aCollection detect: [ :each | each first asString = aString ]
]

{ #category : #examples }
GtRrWorkerManagerExamples >> cleanupErrorIsReportedOutsideSharedAccess [
	"A worker process that can't be terminated (e.g. its handle went stale) when the watchdog cleans up doesn't suspend the watchdog nor leave sharedAccess owned: the error is reported as a GtRrWorkerManagerCleanupErrorSignal, outside sharedAccess.
	Here the worker manager is shut down while the watchdog starts the worker, so the watchdog terminates it instead of recording it.
	Only the signals of this example's error are counted, another worker manager may emit some meanwhile"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawned release runner workerManager failing watchdog logger cleanupWithinSharedAccess watchdogErrors acquired |
	spawned := Semaphore new.
	release := Semaphore new.
	cleanupWithinSharedAccess := OrderedCollection new.
	watchdogErrors := OrderedCollection new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			watchdog := Processor activeProcess.
			failing := GtRrWorkerManagerFailingExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawned signal.
			release wait.
			failing ].
	logger := MemoryLogger new.
	logger announcer
		when: GtRrWorkerManagerErrorSignal
		do: [ :each | 
			(failing notNil and: [ each exception == failing terminateError ])
				ifTrue: [ (each isKindOf: GtRrWorkerManagerCleanupErrorSignal)
						ifTrue: [ cleanupWithinSharedAccess add: runner sharedAccess isOwnerProcess ]
						ifFalse: [ watchdogErrors add: each ] ] ]
		for: self.
	[ logger startFor: GtRrWorkerManagerErrorSignal.
	runner start.
	self
		deny: (spawned waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	workerManager shutdownLocalWorkers.
	release signal.
	self
		waitFor: [ cleanupWithinSharedAccess notEmpty ]
		description: 'The cleanup error was not reported'.
	self
		waitFor: [ watchdog isTerminated ]
		description: 'The watchdog did not end after the cleanup error'.
	self assert: cleanupWithinSharedAccess asArray equals: #(false).
	self assert: watchdogErrors isEmpty.
	acquired := Semaphore new.
	[ runner critical: [ acquired signal ] ] fork.
	self
		deny: (acquired waitTimeoutSeconds: 5)
		description: 'The cleanup error left sharedAccess owned'.
	self assert: failing terminateError notNil.
	self assert: workerManager processes isEmpty.
	self assert: (runner critical: [ workerManager startingCount ]) equals: 0 ]
		ensure: [ logger stop.
			release signal.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> concurrentAnnouncementsKeepTheirOrder [
	"Two processes making the pending announcements at the same time keep the order they were decided in: while one makes them, the other waits, and the first makes the announcements decided meanwhile too, after its own"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager runner made other otherWaits |
	workerManager := self workerManagerWithPoolSize: 1.
	runner := workerManager remoteRunner.
	made := OrderedCollection new.
	otherWaits := false.
	[ runner
		critical: [ workerManager
				defer: [ | deadline |
					made add: 1.
					"Another process decides an announcement and makes the pending ones while this one is still making them"
					other := [ runner critical: [ workerManager defer: [ made add: 3 ] ].
						workerManager announcePending ]
							forkNamed: 'GtRrWorkerManagerExamples other announcer'.
					deadline := DateAndTime now + 10 seconds.
					[ otherWaits or: [ DateAndTime now > deadline ] ]
						whileFalse: [ otherWaits := other suspendingList isKindOf: Semaphore.
							otherWaits ifFalse: [ 20 milliSeconds wait ] ] ];
				defer: [ made add: 2 ] ].
	workerManager announcePending.
	self
		assert: otherWaits
		description: 'The other process did not wait to make its announcements'.
	self
		waitFor: [ other isTerminated ]
		description: 'The other process did not end'.
	self assert: made asArray equals: #(1 2 3) ]
		ensure: [ (other notNil and: [ other isTerminated not ]) ifTrue: [ other terminate ] ].
	^ workerManager
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> connectionWithWorkerIndex: aString [

	^ GtRrWorkerConnection new
		attributes: (GtStringContentDictionary new
			at: #gtRrWorkerIndex put: aString;
			yourself)
]

{ #category : #examples }
GtRrWorkerManagerExamples >> deferredAnnouncementErrorKeepsTheOthers [
	"An error in one deferred announcement is emitted as a GtRrWorkerManagerAnnouncementErrorSignal, the other announcements are still made, in order.
	Called within sharedAccess, the announcements are left pending for the next call outside it.
	Only the signal of this example's error is counted, another worker manager may emit some meanwhile"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager made logger raised |
	workerManager := self workerManagerWithPoolSize: 1.
	made := OrderedCollection new.
	raised := Error new
			messageText: 'An announcement failed';
			yourself.
	logger := MemoryLogger new.
	[ logger startFor: GtRrWorkerManagerAnnouncementErrorSignal.
	workerManager remoteRunner
		critical: [ workerManager
				defer: [ made add: 1 ];
				defer: [ raised signal ];
				defer: [ made add: 3 ].
			workerManager announcePending.
			self assert: made isEmpty ].
	workerManager announcePending.
	self assert: made asArray equals: #(1 3).
	self
		assert: (logger recordings select: [ :each | each exception == raised ]) size
		equals: 1.
	workerManager announcePending.
	self assert: made asArray equals: #(1 3) ] ensure: [ logger stop ].
	^ workerManager
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> deny: aBlock becomesTrueWithin: aDuration description: aString [
	"Check aBlock every 10 milliseconds until aDuration has passed, fail with aString as soon as it answers true. It is checked once more after the last wait.
	Used to check that nothing more happens: it can only show that nothing happened within aDuration"

	| deadline |
	deadline := DateAndTime now + aDuration.
	[ self deny: aBlock value description: aString.
	DateAndTime now > deadline ] whileFalse: [ 10 milliSeconds wait ]
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> ensureLockFileOf: aWorkerManager isDeletedAfter: aBlock [
	"Evaluate aBlock and answer its value.
	If aBlock made aWorkerManager assign its log prefix (e.g. the restarts stopped announcement resolves the log file of the last failed worker), delete the lock file that #logPrefix created for it, so that the example leaves no file behind.
	The path is built as #logPrefix builds it: the lock file must exist, otherwise the two no longer match and nothing would be deleted"

	| prefixBefore |
	prefixBefore := aWorkerManager instVarNamed: #logPrefix.
	^ aBlock
		ensure: [ prefixBefore
				ifNil: [ (aWorkerManager instVarNamed: #logPrefix)
						ifNotNil: [ :aPrefix | 
							| lockFile |
							lockFile := ('workerLogs/' , aPrefix , '.lock') asFileReference.
							self
								assert: lockFile exists
								description: 'The lock file path of #ensureLockFileOf:isDeletedAfter: no longer matches GtRrWorkerManager>>#logPrefix: '
										, lockFile fullName.
							lockFile delete ] ] ]
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> exit: aCount workersOf: aRunner tasked: aBoolean spawns: spawns replaced: replaced [
	"Let aCount workers of the started runner aRunner, whose pool has 1 worker, exit one after the other, each after being assigned a task if aBoolean.
	Wait for each worker to be recorded, make its process exit, then wait for the watchdog pass that notes the exit, i.e. until it announced the worker replaced, by a new worker or by nil once the restarts are stopped.
	spawns and replaced are recorded by the caller, see #runnerWithExampleProcessesRecordingIn:"

	| workerManager |
	workerManager := aRunner managerStartupAndShutdown workerManager.
	1
		to: aCount
		do: [ :exit | 
			| process |
			self
				waitFor: [ aRunner critical: [ workerManager processes size = 1 ] ]
				description: 'The watchdog did not start worker ' , exit printString.
			process := aRunner critical: [ workerManager processes first ].
			self assert: spawns size equals: exit.
			self assert: spawns last second identicalTo: process.
			aBoolean
				ifTrue: [ aRunner
						critical: [ aRunner
								noteWorkerAssignedTask: (self connectionWithWorkerIndex: spawns last first) ] ].
			process isRunning: false.
			self
				waitFor: [ replaced size = exit ]
				description: 'The watchdog did not note the exit of worker ' , exit printString.
			self assert: replaced last oldProcess identicalTo: process ]
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> exitedProcesses: anInteger [

	^ (1 to: anInteger) collect: [ :each |
		GtRrWorkerManagerExampleProcess new
			id: each;
			isRunning: false;
			yourself ]
]

{ #category : #examples }
GtRrWorkerManagerExamples >> failedStartsAreFailures [
	"A worker whose process can't even be started is a failure, the error doesn't reach the watchdog: it is emitted as a GtRrWorkerStartErrorSignal.
	A watchdog pass that should start several workers stops at the first failure, so that it is counted once, and its reservation is released.
	Only the signals of this example's errors are counted, another runner may emit some meanwhile"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager logger raised |
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager settings
		serverExecutable: FileLocator temp / 'GtRrNoSuchExecutable.exe'.
	raised := OrderedCollection new.
	workerManager
		processFactory: [ :index | 
			[ workerManager newWorkerLocalProcessIndex: index ]
				on: Error
				do: [ :ex | 
					raised add: ex.
					ex pass ] ].
	logger := MemoryLogger new.
	[ logger startFor: GtRrWorkerStartErrorSignal.
	runner start.
	self
		waitFor: [ workerManager failures size = 1 ]
		description: 'The first watchdog pass did not count one failure'.
	workerManager signalWatchdog.
	self
		waitFor: [ workerManager failures size = 2 ]
		description: 'The second watchdog pass did not count one failure'.
	workerManager signalWatchdog.
	self
		waitFor: [ workerManager restartsStopped ]
		description: 'The restarts were not stopped'.
	self assert: workerManager processes isEmpty.
	self assert: workerManager failures size equals: 3.
	self assert: (runner critical: [ workerManager startingCount ]) equals: 0.
	self assert: raised size equals: 3.
	self
		assert: (logger recordings select: [ :each | raised identityIncludes: each exception ])
				size
		equals: 3 ]
		ensure: [ logger stop.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> failuresAtTheWindowBoundary [
	"While the restarts are not stopped, a failure exactly one failure window old still counts, one a millisecond older doesn't: the test of #checkFailuresAt:.
	Once the restarts are stopped all failures count.
	The times are fixed, no runner is needed"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager now window atBoundary older failures |
	workerManager := GtRrWorkerManager new.
	now := DateAndTime
			year: 2026
			month: 11
			day: 30
			hour: 12
			minute: 0
			second: 0.
	window := 10 minutes.
	atBoundary := now - window -> '1'.
	older := now - window - (Duration milliSeconds: 1) -> '2'.
	failures := { atBoundary. older }.
	self
		assert: (workerManager
				failuresCountedIn: failures
				restartsStopped: false
				window: window
				at: now) asArray
		equals: {atBoundary}.
	self
		assert: (workerManager
				failuresCountedIn: failures
				restartsStopped: true
				window: window
				at: now) asArray
		equals: failures.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> failuresOutsideTheWindowAreNotCounted [
	"While the restarts are not stopped, only the failures within the failure window count against the restart budget.
	The manager prunes older failures only when a worker exits: noted last, the old failure is pruned relative to its own exit time, so both are kept, but only the recent one is counted and shown"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager now attributes failuresRow |
	workerManager := self workerManagerWithPoolSize: 2.
	now := DateAndTime now.
	self
		note: 1
		exitsOf: workerManager
		at: now.
	self
		note: 1
		exitsOf: workerManager
		at: now - 1 hour.
	self assert: workerManager failures size equals: 2.
	self deny: workerManager restartsStopped.
	attributes := workerManager restartsAttributes.
	failuresRow := self attribute: 'Failures' in: attributes.
	self assert: failuresRow second equals: '1 / 3 within 10 minutes'.
	self assert: (failuresRow third collect: #key) asArray equals: {now}.
	self
		assert: (self attribute: 'Failures' in: workerManager summaryAttributes) second
		equals: '1 / 3'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> failuresStopRestarts [
	"Workers that exit on their own before running a task are failures.
	Restarts stop, and this is announced, once the failures within the failure window reach the limit"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager announcements now |
	workerManager := self workerManagerWithPoolSize: 2.
	announcements := OrderedCollection new.
	workerManager remoteRunner
		when: GtRrWorkerRestartsStoppedAnnouncement
		do: [ :each | announcements add: each ]
		for: self.
	self assert: workerManager maxFailures equals: 3.
	now := DateAndTime now.
	self
		note: 2
		exitsOf: workerManager
		at: now.
	self deny: workerManager restartsStopped.
	self assert: workerManager canStartWorkers.
	self
		note: 1
		exitsOf: workerManager
		at: now + 30 seconds.
	self assert: workerManager restartsStopped.
	self deny: workerManager canStartWorkers.
	self assert: announcements size equals: 1.
	self assert: announcements first failures size equals: 3.
	self
		assert: announcements first reason
		equals: workerManager restartsStoppedDescription.
	self
		assert: announcements first description
		equals: 'worker restarts were stopped after 3 workers exited on their own within 10 minutes, before running a task, 0 of 2 workers were still running'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> growthStartIsNotCreditedToATaskedExit [
	"Without automatic restart an exited worker is not replaced, even one that was assigned a task: a worker started in the same pass for pool growth is not announced as its replacement"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager replaced |
	spawns := OrderedCollection new.
	replaced := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager autoRestart: false.
	runner
		when: GtRrWorkerReplacedAnnouncement
		do: [ :each | replaced add: each ]
		for: self.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the worker'.
	"The watchdog can't start its pass while the example owns sharedAccess"
	runner
		critical: [ runner
				noteWorkerAssignedTask: (self connectionWithWorkerIndex: spawns first first).
			runner managerStartupAndShutdown poolSize: 2.
			spawns first second isRunning: false ].
	self waitFor: [ replaced notEmpty ] description: 'The exit was not announced'.
	self assert: replaced size equals: 1.
	self assert: replaced first oldProcess identicalTo: spawns first second.
	self assert: replaced first newProcess isNil.
	self assert: spawns size equals: 2.
	self assert: workerManager processes asArray equals: {spawns second second} ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> jobWithoutPortWaitsForInImageWorker [
	"A job submitted to a runner without a port waits for a worker instead of being cancelled.
	An in-image worker started afterwards runs it"

	<gtExample>
	<return: #GtRrTasksJob>
	| runner completed job |
	runner := self runnerWithoutPortPoolSize: 2.
	completed := Semaphore new.
	job := self simpleJob.
	job
		when: GtRrJobCompletedAnnouncement
		do: [ :each | completed signal ]
		for: self.
	[ runner start.
	runner submitJob: job.
	self assert: job state equals: #started.
	runner managerStartupAndShutdown startInImageWorker.
	self
		deny: (completed waitTimeoutSeconds: 20)
		description: 'The job did not complete on the in-image worker'.
	self assert: job state equals: #completed.
	self assert: job errorDetails isNil.
	self assert: runner managerStartupAndShutdown workerManager processes isEmpty ]
		ensure: [ runner stop ].
	^ job
]

{ #category : #examples }
GtRrWorkerManagerExamples >> jobsRunOnRemainingWorkers [
	"Stopping the worker restarts keeps the registered workers: jobs still run on them"

	<gtExample>
	<return: #GtRrTasksJob>
	| runner workerManager registered completed job |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	registered := Semaphore new.
	completed := Semaphore new.
	runner
		when: GtRrWorkerRegisteredAnnouncement
		do: [ :each | registered signal ]
		for: self.
	[ runner start.
	runner managerStartupAndShutdown startInImageWorker.
	self
		deny: (registered waitTimeoutSeconds: 20)
		description: 'The in-image worker did not register'.
	self note: 3 exitsOf: workerManager at: DateAndTime now.
	self assert: workerManager restartsStopped.
	job := self simpleJob.
	job
		when: GtRrJobCompletedAnnouncement
		do: [ :each | completed signal ]
		for: self.
	runner submitJob: job.
	self
		deny: (completed waitTimeoutSeconds: 20)
		description: 'The job did not complete on the in-image worker'.
	self assert: job state equals: #completed.
	self assert: job errorDetails isNil ]
		ensure: [ runner stop ].
	^ job
]

{ #category : #examples }
GtRrWorkerManagerExamples >> maxFailuresDependsOnPoolSize [
	"Half the pool may fail before restarts are stopped, at least three workers"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager |
	workerManager := self workerManagerWithPoolSize: 1.
	self assert: workerManager maxFailures equals: 3.
	workerManager poolSize: 20.
	self assert: workerManager maxFailures equals: 10.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> noLocalWorkersWithoutPort [
	"A local worker manager whose runner has no port (#none) starts neither worker processes nor the watchdog: the workers couldn't connect.
	It doesn't cancel jobs either, a worker may still register on its own (in-image, or connected manually)"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager |
	runner := self runnerWithoutPortPoolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	self assert: workerManager processes isEmpty.
	self deny: workerManager isRunning.
	self assert: (runner critical: [ workerManager noWorkersExpectedReason ]) isNil ]
		ensure: [ runner stop ].
	self assert: workerManager processes isEmpty.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> noWorkersExpected [
	"Jobs are cancelled only when no worker is registered, no worker process is running and no worker can be started"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager runningProcess |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	self assert: workerManager noWorkersExpectedReason isNil.
	workerManager autoRestart: false.
	self
		assert: (workerManager noWorkersExpectedReason
				includesSubstring: 'automatic restart is disabled').
	runningProcess := GtRrWorkerManagerExampleProcess new
			id: 1;
			isRunning: true;
			yourself.
	workerManager processes add: runningProcess.
	self assert: workerManager noWorkersExpectedReason isNil.
	runningProcess isRunning: false.
	workerManager autoRestart: true.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	self
		assert: (workerManager noWorkersExpectedReason
				includesSubstring: 'restarts were stopped') ] ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> noWorkersTerminationKeepsErrorDetails [
	"Cancelling the jobs that no worker can run keeps the error details a job already has, the job is still cancelled.
	The error details created for the other jobs give the reason, without a trace: the stack of the caller tells the user nothing"

	<gtExample>
	<return: #GtRemoteRunner>
	| spawns runner workerManager earlier first second |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	earlier := GtRrErrorDetails new
			errorMessage: 'An earlier error';
			yourself.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the worker'.
	first := runner submitJob: self simpleJob.
	second := runner submitJob: self simpleJob.
	self assert: first state equals: #started.
	self assert: second state equals: #started.
	first errorDetails: earlier.
	runner
		critical: [ workerManager autoRestart: false.
			spawns first second isRunning: false ].
	runner terminateJobsOnNoWorkers.
	self assert: first state equals: #cancelled.
	self assert: second state equals: #cancelled.
	self assert: first errorDetails identicalTo: earlier.
	self
		assert: second errorDetails errorMessage
		equals: 'No worker can run this job: all workers exited and automatic restart is disabled'.
	self assert: second errorDetails trace isNil ] ensure: [ runner stop ].
	^ runner
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> note: anInteger exitsOf: aWorkerManager at: aDateAndTime [
	"Let the supplied worker manager note anInteger worker processes that exited on their own, then make the announcements it decided"

	| replaceable |
	replaceable := aWorkerManager remoteRunner
			critical: [ aWorkerManager
					noteExitedProcesses: (self exitedProcesses: anInteger)
					at: aDateAndTime ].
	aWorkerManager announcePending.
	^ replaceable
]

{ #category : #examples }
GtRrWorkerManagerExamples >> oldFailuresAreForgotten [
	"Only the failures within the failure window count"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager now |
	workerManager := self workerManagerWithPoolSize: 2.
	now := DateAndTime now.
	self note: 2 exitsOf: workerManager at: now.
	self note: 2 exitsOf: workerManager at: now + workerManager failureWindow + 1 minute.
	self assert: workerManager failures size equals: 2.
	self deny: workerManager restartsStopped.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> passWaitingDuringRestartLeavesTheNewRunItsPool [
	"A watchdog pass of the previous run that waits for sharedAccess while the worker manager is shut down and started again does nothing once it gets it: it neither reserves the new run's workers nor clears its requested starts.
	Without automatic restart nothing would start them later: the new run starts its whole pool"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager pass |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager autoRestart: false.
	[ runner start.
	runner
		critical: [ pass := [ workerManager watchDogCheck ]
					forkNamed: 'GtRrWorkerManagerExamples previous run pass'.
			"The only semaphore the pass can wait on is sharedAccess's, a ready list isn't a Semaphore"
			self
				waitFor: [ pass suspendingList isKindOf: Semaphore ]
				description: 'The watchdog pass did not wait for sharedAccess'.
			workerManager
				workerCountCalculator: (GtRrWorkerCountCalculator fixedCount: 2).
			workerManager
				shutdownLocalWorkers;
				startLocalWorkers ].
	self
		waitFor: [ pass isTerminated ]
		description: 'The watchdog pass did not end'.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 2 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The new run did not start its whole pool'.
	workerManager watchDogCheck.
	self assert: spawns size equals: 2.
	self assert: (spawns noneSatisfy: [ :each | each fourth == pass ]).
	self assert: (runner critical: [ workerManager startingCount ]) equals: 0 ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> passWaitingDuringShutdownStartsNothing [
	"A watchdog pass that waits for sharedAccess while the worker manager shuts down does nothing once it gets it: it doesn't start a pool of workers after the shutdown"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager pass |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	runner
		critical: [ pass := [ workerManager watchDogCheck ]
					forkNamed: 'GtRrWorkerManagerExamples watchdog pass'.
			"The only semaphore the pass can wait on is sharedAccess's, a ready list isn't a Semaphore"
			self
				waitFor: [ pass suspendingList isKindOf: Semaphore ]
				description: 'The watchdog pass did not wait for sharedAccess'.
			workerManager
				workerCountCalculator: (GtRrWorkerCountCalculator fixedCount: 2).
			workerManager shutdownLocalWorkers ].
	self
		waitFor: [ pass isTerminated ]
		description: 'The watchdog pass did not end'.
	self assert: spawns isEmpty.
	self assert: workerManager processes isEmpty ] ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> pluggableManagerRestartsStoppedInRunnerSummary [
	"A runner whose pluggable manager has a worker manager shows in its summary that the worker restarts of that worker manager are stopped.
	The exited processes were never recorded, so no log prefix should be assigned; the lock file is deleted if one is"

	<gtExample>
	<return: #GtRemoteRunner>
	| workerManager runner |
	workerManager := GtRrWorkerManager new
			poolSize: 1;
			yourself.
	runner := GtRemoteRunner new
			managerStartupAndShutdown: (GtRrPluggableManager new
					workerManager: workerManager;
					yourself);
			yourself.
	self assert: workerManager remoteRunner identicalTo: runner.
	self
		deny: (self attribute: 'Worker restarts stopped' in: runner summaryAttributes) second.
	self
		ensureLockFileOf: workerManager
		isDeletedAfter: [ self
				note: 3
				exitsOf: workerManager
				at: DateAndTime now ].
	self assert: workerManager restartsStopped.
	self assert: runner workerRestartsStopped.
	self
		assert: (self attribute: 'Worker restarts stopped' in: runner summaryAttributes) second.
	^ runner
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolGrowthStartsWorkersOnTheNextPass [
	"Growing the pool doesn't start workers in the caller: the watchdog starts the missing workers on its next pass, outside sharedAccess.
	Stopping the runner terminates them"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	runner managerStartupAndShutdown poolSize: 2.
	self
		waitFor: [ workerManager processes size = 2 ]
		description: 'The watchdog did not start the missing workers'.
	self assert: spawns size equals: 2.
	self
		assert: (spawns noneSatisfy: [ :each | each third ])
		description: 'A worker was started within sharedAccess'.
	self
		assert: (spawns noneSatisfy: [ :each | each fourth == Processor activeProcess ])
		description: 'A worker was started by the caller instead of the watchdog' ]
		ensure: [ runner stop ].
	self assert: (spawns noneSatisfy: [ :each | each second isRunning ]).
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolGrowthThenShrinkBeforeThePass [
	"Growing then shrinking the pool before the watchdog's next pass first cancels workers not started yet: the pass starts only what the final pool size needs"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	"The watchdog can't start its pass while the example owns sharedAccess"
	runner
		critical: [ runner managerStartupAndShutdown poolSize: 2.
			runner managerStartupAndShutdown poolSize: 1.
			self assert: workerManager processes isEmpty ].
	self
		waitFor: [ workerManager processes size = 1 ]
		description: 'The watchdog did not start the missing worker'.
	workerManager watchDogCheck.
	self assert: workerManager processes size equals: 1.
	self assert: spawns size equals: 1 ] ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolGrowthThenShrinkWithoutAutoRestart [
	"Without automatic restart the watchdog only starts the workers requested since its last pass.
	Growing then shrinking the pool before the pass first cancels requested workers not started yet: when the only worker has exited meanwhile, the pass starts just the one worker still requested"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager autoRestart: false.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the worker'.
	"The watchdog can't start its pass while the example owns sharedAccess"
	runner
		critical: [ runner managerStartupAndShutdown poolSize: 3.
			runner managerStartupAndShutdown poolSize: 2.
			spawns first second isRunning: false ].
	self
		waitFor: [ spawns size = 2
				and: [ runner
						critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ] ]
		description: 'The watchdog did not start exactly the worker still requested'.
	workerManager watchDogCheck.
	self assert: spawns size equals: 2.
	self assert: workerManager processes asArray equals: {spawns second second} ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolShrinkKeepsBusyWorkers [
	"Shrinking the pool while one worker runs a task and another is idle stops only the idle one, on purpose.
	In-image workers stand in for the local workers of the example processes; the task waits until the example releases it"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager workers job completed busyIndex idleIndex |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workers := OrderedCollection new.
	completed := Semaphore new.
	job := GtRrTasksJob new
			tasks: {GtRrScriptTask script: 'GtRrWorkerManagerExamples busyTaskRelease wait. #done'}.
	job
		when: GtRrJobCompletedAnnouncement
		do: [ :each | completed signal ]
		for: self.
	[ self class busyTaskRelease: Semaphore new.
	runner start.
	self
		waitFor: [ workerManager processes size = 2 ]
		description: 'The watchdog did not start the workers'.
	spawns
		do: [ :each | 
			| worker |
			worker := GtRrInImageWorker new
					remoteRunner: runner;
					yourself.
			worker attributes at: #gtRrWorkerIndex put: each first.
			workers add: worker.
			worker start ].
	self
		waitFor: [ runner critical: [ runner availableWorkers size = 2 ] ]
		description: 'The workers did not become idle'.
	runner submitJob: job.
	self
		waitFor: [ runner critical: [ runner availableWorkers size = 1 ] ]
		description: 'No worker started the task'.
	busyIndex := runner
			critical: [ | available |
				available := runner availableWorkers collect: [ :each | each connection ].
				(runner registeredWorkers values
					detect: [ :each | (available includes: each) not ]) attributes
					at: #gtRrWorkerIndex ].
	idleIndex := (spawns detect: [ :each | each first ~= busyIndex ]) first.
	runner managerStartupAndShutdown poolSize: 1.
	self assert: runner registeredWorkers size equals: 1.
	self
		assert: (runner registeredWorkers anyOne attributes at: #gtRrWorkerIndex)
		equals: busyIndex.
	self
		assert: (runner critical: [ workerManager stoppedWorkerIndices asArray ])
		equals: {idleIndex}.
	self class busyTaskRelease signal.
	self
		deny: (completed waitTimeoutSeconds: 20)
		description: 'The job did not complete on the busy worker'.
	self assert: job state equals: #completed ]
		ensure: [ self class busyTaskRelease ifNotNil: [ :aSemaphore | aSemaphore signal ].
			workers do: [ :each | each stop ].
			runner stop.
			self class busyTaskRelease: nil ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolShrinkStopsIdleWorkersOnly [
	"Shrinking the pool stops idle workers, on purpose: when their process exits it is neither a failure nor replaced.
	In-image workers stand in for the local workers of the example processes"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager workers remainingIndex |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workers := #().
	[ runner start.
	self
		waitFor: [ workerManager processes size = 2 ]
		description: 'The watchdog did not start the workers'.
	workers := spawns
			collect: [ :each | 
				| worker |
				worker := GtRrInImageWorker new
						remoteRunner: runner;
						yourself.
				worker attributes at: #gtRrWorkerIndex put: each first.
				worker start ].
	self
		waitFor: [ runner critical: [ runner availableWorkers size = 2 ] ]
		description: 'The workers did not become idle'.
	runner managerStartupAndShutdown poolSize: 1.
	self assert: runner registeredWorkers size equals: 1.
	remainingIndex := runner registeredWorkers anyOne attributes
			at: #gtRrWorkerIndex.
	"The process of the stopped worker exits"
	(spawns detect: [ :each | each first ~= remainingIndex ]) second
		isRunning: false.
	workerManager watchDogCheck.
	self
		assert: workerManager processes asArray
		equals: {(spawns detect: [ :each | each first = remainingIndex ]) second}.
	self assert: spawns size equals: 2.
	self assert: workerManager failures isEmpty ]
		ensure: [ workers do: [ :each | each stop ].
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> poolShrinkWhileWorkersAreBusyConverges [
	"Shrinking the pool while all workers are busy stops none of them.
	The pool converges later: a busy worker that exits isn't replaced, the pool already has enough workers"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	self
		waitFor: [ workerManager processes size = 2 ]
		description: 'The watchdog did not start the workers'.
	runner
		critical: [ spawns
				do: [ :each | runner noteWorkerAssignedTask: (self connectionWithWorkerIndex: each first) ] ].
	runner managerStartupAndShutdown poolSize: 1.
	self assert: workerManager processes size equals: 2.
	spawns first second isRunning: false.
	workerManager watchDogCheck.
	self assert: workerManager processes asArray equals: {spawns second second}.
	self assert: spawns size equals: 2.
	self assert: workerManager failures isEmpty ] ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> registeredWorkerExitIsAFailure [
	"A worker that registered but was never assigned a task, then exits, is a failure.
	This is the case of a worker that fails while applying the code changes at startup"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager replaceable |
	process := (self exitedProcesses: 1) first.
	runner := self runnerWithProcess: process index: '1'.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		critical: [ runner managerStartupAndShutdown
				registerWorker: (self connectionWithWorkerIndex: '1').
			self deny: (workerManager isReplacedOnExit: process).
			replaceable := workerManager
					noteExitedProcesses: {process}
					at: DateAndTime now ].
	self assert: replaceable isEmpty.
	self assert: workerManager failures size equals: 1.
	self assert: workerManager failures first value equals: '1'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> repeatedTaskedWorkerExitsNeverStopRestarts [
	"Workers that keep exiting after being assigned a task never stop the restarts, however many exit within the failure window"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager now |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	now := DateAndTime now.
	1
		to: 10
		do: [ :index | 
			| process |
			process := (self exitedProcesses: 1) first.
			runner
				critical: [ workerManager recordProcess: process index: index printString.
					runner
						noteWorkerAssignedTask: (self connectionWithWorkerIndex: index printString).
					workerManager noteExitedProcesses: {process} at: now + index seconds ] ].
	self assert: workerManager maxFailures equals: 3.
	self assert: workerManager failures isEmpty.
	self deny: workerManager restartsStopped.
	self assert: workerManager canStartWorkers.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> replacedAnnouncementCreditsTheReplacement [
	"With automatic restart, the replaced announcement of an exited worker names the process that replaced it"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager replaced |
	spawns := OrderedCollection new.
	replaced := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		when: GtRrWorkerReplacedAnnouncement
		do: [ :each | replaced add: each ]
		for: self.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 2 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the workers'.
	spawns first second isRunning: false.
	workerManager watchDogCheck.
	self assert: spawns size equals: 3.
	self assert: replaced size equals: 1.
	self assert: replaced first oldProcess identicalTo: spawns first second.
	self assert: replaced first newProcess identicalTo: spawns third second.
	self assert: (workerManager processes includes: spawns third second) ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> replacementsKeepThePoolSize [
	"The watchdog only starts the workers missing to reach the pool size.
	A worker stopped on purpose to shrink the pool is not replaced, and a pool of 0 never starts a worker"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager running |
	workerManager := self workerManagerWithPoolSize: 1.
	running := GtRrWorkerManagerExampleProcess new
		id: 1;
		isRunning: true;
		yourself.
	workerManager remoteRunner critical: [ 
		workerManager processes add: running.
		self assert: (workerManager missingWorkerCountReplacing: 1) equals: 0.
		workerManager poolSize: 0.
		workerManager processes removeAll.
		self assert: (workerManager missingWorkerCountReplacing: 1) equals: 0.
		workerManager poolSize: 2.
		self assert: (workerManager missingWorkerCountReplacing: 0) equals: 2 ].
	self note: 3 exitsOf: workerManager at: DateAndTime now.
	workerManager remoteRunner critical: [ 
		self assert: (workerManager missingWorkerCountReplacing: 0) equals: 0.
		self assert: (workerManager missingWorkerCountReplacing: 1) equals: 1 ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartWhileAnOldRunStartsAWorkerKeepsThePool [
	"Restarting the worker manager while the watchdog of the previous run is starting a worker: the new run starts the full pool, ignoring the old run's reservations, and the old run terminates the worker it started.
	Without automatic restart nothing would make up for missing workers later"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns blocked release runner workerManager blockedProcess oldWatchdog |
	spawns := OrderedCollection new.
	blocked := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager autoRestart: false.
	workerManager
		processFactory: [ :index | 
			| process |
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawns add: process.
			spawns size = 1
				ifTrue: [ oldWatchdog := Processor activeProcess.
					blocked signal.
					release wait ].
			process ].
	[ runner start.
	self
		deny: (blocked waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	blockedProcess := spawns first.
	"Restart while the watchdog of the first run is starting a worker"
	workerManager
		shutdownLocalWorkers;
		startLocalWorkers.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 2 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The new run did not start the full pool'.
	release signal.
	self
		waitFor: [ oldWatchdog isTerminated ]
		description: 'The watchdog of the first run did not end'.
	self deny: blockedProcess isRunning.
	runner
		critical: [ self assert: workerManager processes size equals: 2.
			self deny: (workerManager processes includes: blockedProcess).
			self assert: workerManager startingCount equals: 0.
			self assert: workerManager noWorkersExpectedReason isNil ].
	workerManager watchDogCheck.
	self assert: spawns size equals: 3 ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartsAreNotStoppedWithoutAutoRestart [
	"Without automatic restart no worker is restarted, so there are no restarts to stop.
	Jobs are cancelled once all workers exited"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager autoRestart: false.
	[ runner start.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	self deny: workerManager restartsStopped.
	self
		assert: workerManager noWorkersExpectedReason
		equals: 'No worker can run this job: all workers exited and automatic restart is disabled' ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartsAttributesAfterRestartsStopped [
	"The restart attributes show that the restarts are stopped and the failures that stopped them.
	The exited processes of the fixture were never recorded, so the failures have no worker index and there is no last failed worker"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager attributes failuresRow summary |
	workerManager := self failuresStopRestarts.
	attributes := workerManager restartsAttributes.
	self assert: (self attribute: 'Restarts stopped' in: attributes) second.
	self assert: (self attribute: 'Auto restart' in: attributes) second.
	failuresRow := self attribute: 'Failures' in: attributes.
	self assert: failuresRow second equals: '3 / 3 within 10 minutes'.
	self assert: failuresRow third size equals: 3.
	self deny: failuresRow third == workerManager failures.
	self assert: (self attribute: 'Max failures' in: attributes) second equals: 3.
	self
		assert: (self attribute: 'Last failed worker' in: attributes) second
		equals: '-'.
	self
		assert: (self attribute: 'Tasked workers' in: attributes) second
		equals: '-'.
	self assert: (self attribute: 'Starting' in: attributes) second equals: 0.
	summary := workerManager summaryAttributes.
	self assert: (self attribute: 'Restarts stopped' in: summary) second.
	self assert: (self attribute: 'Failures' in: summary) second equals: '3 / 3'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartsAttributesOfANewManager [
	"A worker manager that was never started, nor given a runner, has no failures and its restarts are not stopped; retrying does nothing without a runner.
	Its pool size is set, the default depends on the machine, see #maxFailures.
	The runner summary shows that the worker restarts are not stopped for every kind of manager, also without a worker manager"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager attributes summary runners |
	workerManager := GtRrWorkerManager new
			poolSize: 1;
			yourself.
	attributes := workerManager restartsAttributes.
	self deny: (self attribute: 'Restarts stopped' in: attributes) second.
	self
		assert: (self attribute: 'Failures' in: attributes) second
		equals: '0 / 3 within 10 minutes'.
	self
		assert: (self attribute: 'Failure window' in: attributes) second
		equals: '10 minutes'.
	self
		assert: (self attribute: 'Failure window' in: attributes) third
		equals: 10 minutes.
	self
		assert: (self attribute: 'Stopped workers' in: attributes) second
		equals: '-'.
	self assert: (self attribute: 'Pending starts' in: attributes) second equals: 0.
	self
		assert: (self attribute: 'Last failed worker' in: attributes) second
		equals: '-'.
	summary := workerManager summaryAttributes.
	self deny: (self attribute: 'Restarts stopped' in: summary) second.
	self assert: (self attribute: 'Failures' in: summary) second equals: '0 / 3'.
	self
		assert: workerManager retryWorkerStartupFromView
		equals: 'No remote runner'.
	runners := {GtRemoteRunner new.
			GtRemoteRunner new
				managerStartupAndShutdown: GtRrManualManagerStartupAndShutdown new;
				yourself.
			self runnerWithoutWorkers.
			GtRemoteRunner new
				managerStartupAndShutdown: GtRrPluggableManager new;
				yourself.
			GtRemoteRunner new
				managerStartupAndShutdown: (GtRrPluggableManager new
						workerManager: (GtRrWorkerManager new
								poolSize: 1;
								yourself);
						yourself);
				yourself}.
	runners
		do: [ :each | 
			self
				deny: (self attribute: 'Worker restarts stopped' in: each summaryAttributes) second ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartsStopWhenWorkersCannotStart [
	"Start a real worker process that cannot start (its worker class does not exist), each exits during startup.
	The watchdog restarts it until too many failed, then stops the restarts and cancels the waiting job.
	A short watchdog period and a failure limit of 2 keep it short, about 2 seconds: each failure costs the startup of a worker image, about a second. With the default 30 second period it took 90 seconds or more"

	<gtExample>
	<timeLimit: 60000>
	<return: #GtRemoteRunner>
	| runner workerManager stopped ended job |
	runner := GtRemoteRunner new port: 0.
	runner managerStartupAndShutdown: GtRrLocalManagerStartupAndShutdown new.
	runner managerStartupAndShutdown
		changesSync: false;
		poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		workerClassName: 'GtRrNoSuchWorkerClass';
		watchdogPeriod: 200 milliSeconds;
		maxFailures: 2;
		failureWindow: 5 minutes.
	stopped := Semaphore new.
	ended := Semaphore new.
	runner
		when: GtRrWorkerRestartsStoppedAnnouncement
		do: [ :each | stopped signal ]
		for: self.
	job := self simpleJob.
	"A terminated job announces its completion, its state is #cancelled"
	job
		when: GtRrJobCompletedAnnouncement
		do: [ :each | ended signal ]
		for: self.
	[ runner start.
	runner submitJob: job.
	self
		deny: (stopped waitTimeoutSeconds: 45)
		description: 'The worker restarts were not stopped'.
	self deny: (ended waitTimeoutSeconds: 10) description: 'The job did not end'.
	self assert: job state equals: #cancelled.
	self assert: workerManager failures size equals: 2.
	self
		assert: (workerManager failures allSatisfy: [ :each | each value notNil ])
		description: 'A failure was a worker that could not be spawned, not a worker process that exited'.
	self assert: workerManager processes isEmpty.
	self
		assert: job errorDetails errorMessage
		equals: 'No worker can run this job: worker restarts were stopped after 2 workers exited on their own within 5 minutes, before running a task' ]
		ensure: [ runner stop ].
	^ runner
]

{ #category : #examples }
GtRrWorkerManagerExamples >> restartsStoppedCancelJobs [
	"When the worker restarts are stopped and no worker is left, a job is cancelled with the reason instead of waiting forever.
	Its termination is announced outside sharedAccess.
	Retrying the worker startup announces it, after that jobs wait for workers again"

	<gtExample>
	<return: #GtRemoteRunner>
	| runner workerManager cancelledJob waitingJob resumed terminatedWithinSharedAccess |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	resumed := OrderedCollection new.
	terminatedWithinSharedAccess := OrderedCollection new.
	runner
		when: GtRrWorkerRestartsResumedAnnouncement
			do: [ :each | resumed add: each ]
			for: self;
		when: GtRrJobTerminatedAnnouncement
			do: [ :each | terminatedWithinSharedAccess add: runner sharedAccess isOwnerProcess ]
			for: self.
	[ runner start.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	self assert: runner workerRestartsStopped.
	cancelledJob := runner submitJob: self simpleJob.
	self assert: cancelledJob state equals: #cancelled.
	self
		assert: (cancelledJob errorDetails errorMessage
				includesSubstring: 'No worker can run this job: worker restarts were stopped').
	self assert: terminatedWithinSharedAccess asArray equals: #(false).
	runner retryWorkerStartup.
	self deny: runner workerRestartsStopped.
	self assert: workerManager failures isEmpty.
	self assert: resumed size equals: 1.
	waitingJob := runner submitJob: self simpleJob.
	self assert: waitingJob state equals: #started.
	self assert: waitingJob errorDetails isNil ] ensure: [ runner stop ].
	^ runner
]

{ #category : #examples }
GtRrWorkerManagerExamples >> retryClearsRestartsAttributes [
	"Retrying the worker startup, as the retry button of the restarts view does, clears the stop and the failures shown by the restart attributes.
	The button retries only while the worker manager is running and its restarts are stopped, it describes what it did.
	The attributes of the stopped worker manager can still be shown"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager attributes |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	self
		assert: workerManager retryWorkerStartupFromView
		equals: 'The worker manager is not running'.
	[ runner start.
	self
		assert: workerManager retryWorkerStartupFromView
		equals: 'Worker restarts are not stopped'.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	self
		assert: (self attribute: 'Restarts stopped' in: workerManager restartsAttributes) second.
	self
		assert: workerManager retryWorkerStartupFromView
		equals: 'Worker startup retried'.
	attributes := workerManager restartsAttributes.
	self deny: (self attribute: 'Restarts stopped' in: attributes) second.
	self
		assert: (self attribute: 'Failures' in: attributes) second
		equals: '0 / 3 within 10 minutes'.
	self
		deny: (self attribute: 'Worker restarts stopped' in: runner summaryAttributes) second ]
		ensure: [ runner stop ].
	attributes := workerManager restartsAttributes.
	self deny: (self attribute: 'Restarts stopped' in: attributes) second.
	self
		assert: (self attribute: 'Failures' in: workerManager summaryAttributes) second
		equals: '0 / 3'.
	self
		assert: workerManager retryWorkerStartupFromView
		equals: 'The worker manager is not running'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> retryForgetsExitedWorkers [
	"Retrying forgets the worker processes that already exited, the watchdog doesn't count them as new failures"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager exited |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	exited := self exitedProcesses: 1.
	runner critical: [ 
		workerManager recordProcess: exited first index: '1'.
		workerManager processes addAll: exited ].
	self note: 3 exitsOf: workerManager at: DateAndTime now.
	runner retryWorkerStartup.
	self assert: workerManager processes isEmpty.
	workerManager watchDogCheck.
	self assert: workerManager failures isEmpty.
	self deny: workerManager restartsStopped ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> runnerSummaryAfterRestartsStopped [
	"The runner summary shows that the worker restarts are stopped.
	The restart attributes of its worker manager show the last failed worker and the tasked workers, in numeric order. No worker log was written, so the last failed worker sends the failures.
	The restarts stopped announcement resolves the log file of the last failed worker, which assigns the log prefix of the worker manager: its lock file is deleted afterwards"

	<gtExample>
	<return: #GtRemoteRunner>
	| runner workerManager exited tasked attributes lastRow |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	exited := self exitedProcesses: 3.
	tasked := self exitedProcesses: 2.
	self
		ensureLockFileOf: workerManager
		isDeletedAfter: [ runner
				critical: [ exited
						with: #('2' '10' '9')
						do: [ :aProcess :anIndex | workerManager recordProcess: aProcess index: anIndex ].
					tasked
						with: #('12' '3')
						do: [ :aProcess :anIndex | 
							| connection |
							workerManager recordProcess: aProcess index: anIndex.
							connection := self connectionWithWorkerIndex: anIndex.
							runner managerStartupAndShutdown registerWorker: connection.
							runner noteWorkerAssignedTask: connection ].
					workerManager noteExitedProcesses: exited at: DateAndTime now ].
			workerManager announcePending ].
	self assert: runner workerRestartsStopped.
	self
		assert: (self attribute: 'Worker restarts stopped' in: runner summaryAttributes) second.
	attributes := workerManager restartsAttributes.
	self assert: (self attribute: 'Restarts stopped' in: attributes) second.
	self
		assert: (self attribute: 'Failures' in: attributes) second
		equals: '3 / 3 within 10 minutes'.
	self
		assert: (self attribute: 'Tasked workers' in: attributes) second
		equals: '3, 12'.
	lastRow := self attribute: 'Last failed worker' in: attributes.
	self assert: lastRow second equals: '9'.
	self assert: (lastRow third collect: #value) asArray equals: #('2' '10' '9').
	^ runner
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> runnerWithExampleProcessesRecordingIn: spawns [
	"Answer a runner without workers whose worker manager creates running example processes instead of spawning worker images.
	Each creation adds { worker index. process. sharedAccess owned. creating process } to spawns"

	| runner |
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown workerManager
		processFactory: [ :index | 
			| process |
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawns
				add: {index.
						process.
						runner sharedAccess isOwnerProcess.
						Processor activeProcess}.
			process ].
	^ runner
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> runnerWithOneWatchedWorkerRecordingIn: spawns [
	"Answer a runner with example processes (see #runnerWithExampleProcessesRecordingIn:) and a pool of 1 worker.
	Its watchdog passes every 50 milliseconds, so that a worker exit is seen quickly, and its restarts stop after 2 failures"

	| runner |
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	runner managerStartupAndShutdown workerManager
		watchdogPeriod: 50 milliSeconds;
		maxFailures: 2.
	^ runner
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> runnerWithProcess: aProcess index: aString [
	"Answer a runner without workers, not started, whose worker manager has recorded aProcess as the worker with index aString"

	| runner workerManager |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		critical: [ workerManager recordProcess: aProcess index: aString.
			workerManager processes add: aProcess ].
	^ runner
]

{ #category : #private }
GtRrWorkerManagerExamples >> runnerWithoutPortPoolSize: anInteger [
	"Answer a runner without a port (#none) whose local worker manager has a pool of anInteger workers"

	| runner |
	runner := GtRemoteRunner new port: #none.
	runner managerStartupAndShutdown: GtRrLocalManagerStartupAndShutdown new.
	runner managerStartupAndShutdown
		changesSync: false;
		poolSize: anInteger.
	^ runner
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> runnerWithoutWorkers [
	"Answer a runner whose worker manager has a pool of 0 workers.
	It has a port, so starting it starts the watchdog, but no worker process"

	| runner |
	runner := GtRemoteRunner new port: 0.
	runner managerStartupAndShutdown: GtRrLocalManagerStartupAndShutdown new.
	runner managerStartupAndShutdown
		changesSync: false;
		poolSize: 0.
	^ runner
]

{ #category : #examples }
GtRrWorkerManagerExamples >> sessionChangeCancelsWaitingJobs [
	"When the watchdog finds that the image session changed, it stops starting workers and cancels the jobs waiting for one, with the session changed reason, outside sharedAccess.
	The example process keeps running: without the cancellation the job would wait forever"

	<gtExample>
	<return: #GtRrTasksJob>
	| spawns runner workerManager job terminatedWithinSharedAccess |
	spawns := OrderedCollection new.
	terminatedWithinSharedAccess := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		when: GtRrJobTerminatedAnnouncement
		do: [ :each | terminatedWithinSharedAccess add: runner sharedAccess isOwnerProcess ]
		for: self.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the worker'.
	job := runner submitJob: self simpleJob.
	self assert: job state equals: #started.
	workerManager instVarNamed: #currentSession put: Object new.
	workerManager signalWatchdog.
	self
		waitFor: [ job state = #cancelled ]
		description: 'The waiting job was not cancelled after the session change'.
	self assert: workerManager state identicalTo: #sessionIdChanged.
	self
		assert: job errorDetails errorMessage
		equals: 'No worker can run this job: the image session changed, workers are not restarted'.
	self assert: terminatedWithinSharedAccess asArray equals: #(false) ]
		ensure: [ runner stop ].
	^ job
]

{ #category : #examples }
GtRrWorkerManagerExamples >> sessionChangeWhileStartingTerminatesTheWorker [
	"A worker process started while the image session changed (the image was saved and restarted) is terminated instead of recorded, as when the worker manager is shut down"

	<gtExample>
	<return: #GtRrWorkerManager>
	| blocked release runner workerManager created |
	blocked := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			blocked signal.
			release wait.
			created := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself ].
	[ runner start.
	self
		deny: (blocked waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	workerManager instVarNamed: #currentSession put: Object new.
	release signal.
	self
		waitFor: [ created notNil and: [ created isRunning not ] ]
		description: 'The worker started during the session change was left running'.
	runner
		critical: [ self assert: workerManager processes isEmpty.
			self assert: workerManager startingCount equals: 0 ] ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> settingsAreUsed [
	"A failure window and a failure limit that are set decide when restarts stop, and the failure window describes why.
	Setting them to nil restores the defaults, the failure limit depends on the pool size again"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager now |
	workerManager := self workerManagerWithPoolSize: 2.
	workerManager
		failureWindow: 1 minute;
		maxFailures: 2.
	self assert: workerManager failureWindow equals: 1 minute.
	self assert: workerManager maxFailures equals: 2.
	now := DateAndTime now.
	self
		note: 1
		exitsOf: workerManager
		at: now.
	"Within 10 minutes, but not within the 1 minute window: the first failure is forgotten"
	self
		note: 1
		exitsOf: workerManager
		at: now + 2 minutes.
	self assert: workerManager failures size equals: 1.
	self deny: workerManager restartsStopped.
	"Two failures reach the limit of 2, the default would be 3"
	self
		note: 1
		exitsOf: workerManager
		at: now + 2 minutes + 30 seconds.
	self assert: workerManager restartsStopped.
	self
		assert: workerManager restartsStoppedDescription
		equals: 'worker restarts were stopped after 2 workers exited on their own within 1 minute, before running a task'.
	workerManager
		failureWindow: nil;
		maxFailures: nil.
	self assert: workerManager failureWindow equals: 10 minutes.
	self assert: workerManager maxFailures equals: 3.
	workerManager poolSize: 20.
	self assert: workerManager maxFailures equals: 10.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> settingsHaveDefaults [
	"Unless set, the failure window is 10 minutes, the watchdog period 30 seconds, and the failure limit half the pool, at least three workers"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager |
	workerManager := self workerManagerWithPoolSize: 1.
	self assert: workerManager failureWindow equals: 10 minutes.
	self assert: workerManager watchdogPeriod equals: 30 seconds.
	self assert: workerManager maxFailures equals: 3.
	workerManager poolSize: 20.
	self assert: workerManager maxFailures equals: 10.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> settingsHaveFloors [
	"A failure limit below 1 is used as 1, so that the restarts don't stop before any worker exited.
	A watchdog period below 10 milliseconds (here zero, negative, or 500 microseconds, which rounds to 0 milliseconds) is used as 10 milliseconds, so that the watchdog can't busy-loop"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager |
	workerManager := self workerManagerWithPoolSize: 2.
	workerManager maxFailures: 0.
	self assert: workerManager maxFailures equals: 1.
	workerManager maxFailures: -3.
	self assert: workerManager maxFailures equals: 1.
	workerManager remoteRunner
		critical: [ workerManager checkFailuresAt: DateAndTime now ].
	self deny: workerManager restartsStopped.
	self
		note: 1
		exitsOf: workerManager
		at: DateAndTime now.
	self assert: workerManager restartsStopped.
	{0 seconds.
		-1 seconds.
		Duration nanoSeconds: 500000}
		do: [ :each | 
			workerManager watchdogPeriod: each.
			self assert: workerManager watchdogPeriod equals: 10 milliSeconds.
			self assert: workerManager watchdogPeriod asMilliSeconds equals: 10 ].
	workerManager watchdogPeriod: 20 milliSeconds.
	self assert: workerManager watchdogPeriod equals: 20 milliSeconds.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> shutdownWhileStartingAWorkerLeavesNoProcess [
	"Stopping the runner while the watchdog is starting a worker, outside sharedAccess, doesn't leave that worker running: the watchdog terminates it instead of recording it"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager spawning release created stopped |
	spawning := Semaphore new.
	release := Semaphore new.
	stopped := false.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			spawning signal.
			release wait.
			created := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself ].
	[ runner start.
	self
		deny: (spawning waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	runner stop.
	stopped := true.
	release signal.
	self
		waitFor: [ created notNil and: [ created isRunning not ] ]
		description: 'The worker started during the shutdown was left running'.
	self assert: workerManager processes isEmpty.
	self deny: workerManager isRunning ]
		ensure: [ release signal.
			stopped ifFalse: [ runner stop ] ].
	^ workerManager
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> simpleJob [
	^GtRrTasksJob new tasks: {GtRrScriptTask script: '#done'}
]

{ #category : #examples }
GtRrWorkerManagerExamples >> startedWorkerIsRecordedBeforeTheNextStarts [
	"Each worker process is recorded as soon as it is started, before the next one is: a worker that registers and is assigned a task while the watchdog is still starting the others (on Windows each start waits a second) is known, so its exit is not a failure"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns secondSpawning release runner workerManager first |
	spawns := OrderedCollection new.
	secondSpawning := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			| process |
			spawns size = 1
				ifTrue: [ secondSpawning signal.
					release wait ].
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawns add: index -> process.
			process ].
	[ runner start.
	self
		deny: (secondSpawning waitTimeoutSeconds: 10)
		description: 'The watchdog did not start the second worker'.
	first := spawns first.
	runner
		critical: [ self assert: workerManager processes asArray equals: {first value}.
			runner noteWorkerAssignedTask: (self connectionWithWorkerIndex: first key).
			self assert: workerManager taskedWorkerIndices asArray equals: {first key} ].
	release signal.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 2 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not record the second worker'.
	"The first worker exits after being assigned a task: it is replaced, it is not a failure"
	first value isRunning: false.
	workerManager watchDogCheck.
	self assert: workerManager failures isEmpty.
	self assert: spawns size equals: 3.
	self assert: (workerManager processes includes: first value) not ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> stopOnSessionChange [
	"Ensure that the worker manager stops the watchdog when the session changes"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager semaphore process |
	workerManager := GtRrWorkerManager new.
	semaphore := Semaphore new.
	process := [ semaphore wait ] fork.
	[ workerManager processes add: process.
	workerManager startWatchdog.
	self assert: workerManager isRunning.
	workerManager instVarNamed: #currentSession put: Object new.
	workerManager signalWatchdog.
	self waitForManagerWatchdog: workerManager.
	self deny: workerManager isRunning.
	self assert: workerManager state identicalTo: #sessionIdChanged ]
		ensure: [ semaphore signal.
			workerManager shutdownLocalWorkers ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> stoppedAndTaskedWorkerIsReplacedOnce [
	"A worker that was assigned a task, then stopped on purpose by the runner, is replaced once when its process exits, and is not a failure.
	Both its records are forgotten with its process"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager connection replaceable |
	process := (self exitedProcesses: 1) first.
	runner := self runnerWithProcess: process index: '1'.
	workerManager := runner managerStartupAndShutdown workerManager.
	connection := self connectionWithWorkerIndex: '1'.
	runner critical: [ runner noteWorkerAssignedTask: connection ].
	runner noteWorkerStopped: connection.
	runner
		critical: [ self assert: workerManager taskedWorkerIndices asArray equals: #('1').
			self assert: workerManager stoppedWorkerIndices asArray equals: #('1').
			self assert: (workerManager isReplacedOnExit: process).
			workerManager processes remove: process.
			replaceable := workerManager
					noteExitedProcesses: {process}
					at: DateAndTime now.
			self assert: replaceable asArray equals: {process}.
			self assert: workerManager taskedWorkerIndices isEmpty.
			self assert: workerManager stoppedWorkerIndices isEmpty ].
	self assert: workerManager failures isEmpty.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> stoppedWorkersAreNotFailures [
	"A worker the runner stopped on purpose (e.g. its job was terminated) is not a failure when its process exits"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager exited stoppedOnPurpose |
	workerManager := self workerManagerWithPoolSize: 2.
	exited := self exitedProcesses: 2.
	workerManager
		recordProcess: exited first index: '1';
		recordProcess: exited second index: '2'.
	workerManager processes addAll: exited.
	workerManager workerStopped: (self connectionWithWorkerIndex: '1').
	stoppedOnPurpose := workerManager remoteRunner critical: [ 
		workerManager noteExitedProcesses: exited at: DateAndTime now ].
	self assert: stoppedOnPurpose asArray equals: { exited first }.
	self assert: workerManager failures size equals: 1.
	self assert: workerManager failures first value equals: '2'.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> stoppedWorkersAreReplacedAfterRestartsStopped [
	"Once the restarts are stopped, failed workers are no longer replaced.
	Workers that the runner stops on purpose (job terminated, task timeout, heartbeat lost) still are, otherwise the pool would drain"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager |
	workerManager := self workerManagerWithPoolSize: 2.
	self note: 3 exitsOf: workerManager at: DateAndTime now.
	self assert: workerManager restartsStopped.
	self deny: workerManager canStartWorkers.
	self assert: workerManager canReplaceStoppedWorkers.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> stoppedWorkersAwaitingReplacementKeepJobs [
	"After the restarts stopped, a worker that the runner stopped on purpose will be replaced once its process exits.
	Until then jobs keep waiting for it instead of being cancelled"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager stopped |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	stopped := (self exitedProcesses: 1) first.
	runner
		critical: [ workerManager recordProcess: stopped index: '4'.
			workerManager processes add: stopped ].
	self assert: workerManager noWorkersExpectedReason notNil.
	workerManager workerStopped: (self connectionWithWorkerIndex: '4').
	self assert: workerManager noWorkersExpectedReason isNil ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> strictRunnerPassesStrictSymbolComparisonToWorkers [
	"Local workers get the attribute strictSymbolComparison when the runner compares Strings and Symbols strictly, once"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager normalArguments strictArguments attribute |
	workerManager := self workerManagerWithPoolSize: 1.
	workerManager remoteIpAddress: '7084'.
	attribute := #('--attribute' 'strictSymbolComparison' 'true').
	normalArguments := GtStrictSymbolComparisonFlag
			useStrictComparison: false
			during: [ workerManager newWorkerLocalProcessArgumentsFor: workerManager settings index: '1' ].
	strictArguments := GtStrictSymbolComparisonFlag
			useStrictComparison: true
			during: [ workerManager newWorkerLocalProcessArgumentsFor: workerManager settings index: '1' ].
	self deny: (normalArguments includes: 'strictSymbolComparison').
	self assert: (strictArguments occurrencesOf: 'strictSymbolComparison') equals: 1.
	self
		assert: (strictArguments
				copyFrom: (strictArguments indexOf: 'strictSymbolComparison') - 1
				to: (strictArguments indexOf: 'strictSymbolComparison') + 1) asArray
		equals: attribute.
	self assert: strictArguments size equals: normalArguments size + 3.
	workerManager addArguments: attribute.
	strictArguments := GtStrictSymbolComparisonFlag
			useStrictComparison: true
			during: [ workerManager newWorkerLocalProcessArgumentsFor: workerManager settings index: '1' ].
	self assert: (strictArguments occurrencesOf: 'strictSymbolComparison') equals: 1.
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> taskAssignmentReachesTheWorkerManager [
	"Assigning a task to a worker tells the worker manager, so the worker's exit is not a failure.
	An in-image worker stands in for the local worker process with index 1.
	The process is recorded after the start: starting forgets the workers of a previous start"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager worker completed job |
	process := GtRrWorkerManagerExampleProcess new
			id: 1;
			isRunning: true;
			yourself.
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	completed := Semaphore new.
	job := self simpleJob.
	job
		when: GtRrJobCompletedAnnouncement
		do: [ :each | completed signal ]
		for: self.
	[ runner start.
	runner
		critical: [ workerManager recordProcess: process index: '1'.
			workerManager processes add: process ].
	worker := GtRrInImageWorker new
			remoteRunner: runner;
			yourself.
	worker attributes at: #gtRrWorkerIndex put: '1'.
	worker start.
	runner submitJob: job.
	self
		deny: (completed waitTimeoutSeconds: 20)
		description: 'The job did not complete on the in-image worker'.
	self assert: (runner critical: [ workerManager isReplacedOnExit: process ]).
	process isRunning: false.
	workerManager watchDogCheck.
	self assert: workerManager processes isEmpty.
	self assert: workerManager failures isEmpty ]
		ensure: [ worker ifNotNil: [ worker stop ].
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> taskedWorkerExitIsNotAFailure [
	"A worker that was assigned a task, then exits, is not a failure: the task retry strategy handles a worker that exits while running a task (e.g. a test that crashes the VM).
	The watchdog replaces it.
	A worker the manager didn't start (e.g. in-image) has no worker index and is ignored"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager connection replaceable |
	process := (self exitedProcesses: 1) first.
	runner := self runnerWithProcess: process index: '1'.
	workerManager := runner managerStartupAndShutdown workerManager.
	connection := self connectionWithWorkerIndex: '1'.
	runner
		critical: [ runner managerStartupAndShutdown registerWorker: connection.
			runner noteWorkerAssignedTask: connection.
			self assert: workerManager taskedWorkerIndices asArray equals: #('1').
			runner
				noteWorkerAssignedTask: (GtRrWorkerConnection new
						attributes: GtStringContentDictionary new;
						yourself).
			"The connection without a worker index records nothing"
			self assert: workerManager taskedWorkerIndices asArray equals: #('1').
			self assert: workerManager stoppedWorkerIndices isEmpty.
			self assert: (workerManager isReplacedOnExit: process).
			replaceable := workerManager
					noteExitedProcesses: {process}
					at: DateAndTime now ].
	self assert: replaceable asArray equals: {process}.
	self assert: workerManager failures isEmpty.
	"The worker index is forgotten with its process"
	self assert: (runner critical: [ workerManager taskedWorkerIndices ]) isEmpty.
	self deny: (runner critical: [ workerManager isReplacedOnExit: process ]).
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> taskedWorkerExitsAreReplacedByTheWatchdog [
	"A worker that exits after being assigned a task is not a failure: the watchdog replaces it on its next pass, however often this happens.
	Five workers of a pool of 1 exit in turn after being assigned a task, more than the failure limit of 2. Each is replaced by the next worker started, no failure is noted and the restarts are not stopped.
	The watchdog of the run starts all the workers, outside sharedAccess. The last replacement is recorded before its replaced announcement is made, so it is known once the fifth exit is announced"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns replaced runner workerManager watchdog |
	spawns := OrderedCollection new.
	replaced := OrderedCollection new.
	runner := self runnerWithOneWatchedWorkerRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		when: GtRrWorkerReplacedAnnouncement
		do: [ :each | replaced add: each ]
		for: self.
	[ runner start.
	watchdog := workerManager instVarNamed: #watchDog.
	self
		exit: 5
		workersOf: runner
		tasked: true
		spawns: spawns
		replaced: replaced.
	self assert: spawns size equals: 6.
	self
		assert: (runner critical: [ workerManager processes asArray ])
		equals: {spawns last second}.
	self assert: workerManager failures isEmpty.
	self deny: workerManager restartsStopped.
	self assert: workerManager canStartWorkers.
	self assert: replaced size equals: 5.
	replaced
		withIndexDo: [ :each :index | 
			self assert: each oldProcess identicalTo: (spawns at: index) second.
			self assert: each newProcess identicalTo: (spawns at: index + 1) second ].
	self assert: spawns last second isRunning.
	self
		assert: (spawns noneSatisfy: [ :each | each third ])
		description: 'A worker was started within sharedAccess'.
	self
		assert: (spawns allSatisfy: [ :each | each fourth == watchdog ])
		description: 'A worker was not started by the watchdog of the run' ]
		ensure: [ runner stop ].
	self assert: (spawns noneSatisfy: [ :each | each second isRunning ]).
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> taskedWorkersAreReplacedAfterRestartsStopped [
	"Once the restarts are stopped, a worker that was assigned a task is still replaced when it exits, like a worker the runner stopped on purpose.
	Its worker index is forgotten with its process"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager replaceable |
	process := GtRrWorkerManagerExampleProcess new
			id: 4;
			isRunning: true;
			yourself.
	runner := self runnerWithProcess: process index: '4'.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	self
		note: 3
		exitsOf: workerManager
		at: DateAndTime now.
	self assert: workerManager restartsStopped.
	runner
		critical: [ runner noteWorkerAssignedTask: (self connectionWithWorkerIndex: '4').
			process isRunning: false.
			self assert: (workerManager isReplacedOnExit: process).
			workerManager processes remove: process.
			replaceable := workerManager
					noteExitedProcesses: {process}
					at: DateAndTime now.
			self assert: replaceable asArray equals: {process}.
			self
				assert: (workerManager missingWorkerCountReplacing: replaceable size)
				equals: 1.
			self assert: workerManager taskedWorkerIndices isEmpty ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> terminatedWatchdogIsForkedAgain [
	"A watchdog that was terminated is replaced when it is woken, e.g. by pool growth: the new watchdog starts the worker"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager oldWatchdog newWatchdog |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	[ runner start.
	oldWatchdog := workerManager instVarNamed: #watchDog.
	oldWatchdog terminate.
	self
		waitFor: [ oldWatchdog isTerminated ]
		description: 'The watchdog was not terminated'.
	runner managerStartupAndShutdown poolSize: 1.
	self
		waitFor: [ workerManager processes size = 1 ]
		description: 'No watchdog started the worker'.
	newWatchdog := workerManager instVarNamed: #watchDog.
	self assert: newWatchdog ~~ oldWatchdog.
	self deny: newWatchdog isTerminated.
	self
		assert: (spawns collect: [ :each | each fourth ]) asArray
		equals: {newWatchdog} ] ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> unknownWorkerIndexRecordsNothing [
	"A connection whose worker index isn't one of the worker manager's processes (e.g. a worker of another runner), or that has no worker index (e.g. an in-image worker), records nothing when it is assigned a task or stopped"

	<gtExample>
	<return: #GtRrWorkerManager>
	| process runner workerManager connections |
	process := GtRrWorkerManagerExampleProcess new
			id: 1;
			isRunning: true;
			yourself.
	runner := self runnerWithProcess: process index: '1'.
	workerManager := runner managerStartupAndShutdown workerManager.
	connections := {self connectionWithWorkerIndex: '99'.
			GtRrWorkerConnection new
				attributes: GtStringContentDictionary new;
				yourself}.
	connections
		do: [ :each | 
			runner critical: [ runner noteWorkerAssignedTask: each ].
			runner noteWorkerStopped: each ].
	runner
		critical: [ self assert: workerManager taskedWorkerIndices isEmpty.
			self assert: workerManager stoppedWorkerIndices isEmpty.
			self deny: (workerManager isReplacedOnExit: process) ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> untaskedWorkerExitsStopRestartsByTheWatchdog [
	"Unlike in #taskedWorkerExitsAreReplacedByTheWatchdog, the workers exit on their own before being assigned a task, so each exit is a failure.
	The first exit is replaced. The second reaches the failure limit of 2: the watchdog stops the restarts, announces the worker replaced by nil, and starts no further worker.
	No further worker is checked for five watchdog periods: each pass would start the missing worker if the restarts weren't stopped.
	The restarts stopped announcement resolves the log file of the last failed worker, which creates a lock file, see #ensureLockFileOf:isDeletedAfter:"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns replaced stopped runner workerManager watchdog |
	spawns := OrderedCollection new.
	replaced := OrderedCollection new.
	stopped := OrderedCollection new.
	runner := self runnerWithOneWatchedWorkerRecordingIn: spawns.
	workerManager := runner managerStartupAndShutdown workerManager.
	runner
		when: GtRrWorkerReplacedAnnouncement
		do: [ :each | replaced add: each ]
		for: self.
	runner
		when: GtRrWorkerRestartsStoppedAnnouncement
		do: [ :each | stopped add: each ]
		for: self.
	self
		ensureLockFileOf: workerManager
		isDeletedAfter: [ [ runner start.
			watchdog := workerManager instVarNamed: #watchDog.
			self
				exit: 2
				workersOf: runner
				tasked: false
				spawns: spawns
				replaced: replaced.
			self assert: workerManager restartsStopped.
			self deny: workerManager canStartWorkers.
			self assert: stopped size equals: 1.
			self
				assert: (workerManager failures collect: #value) asArray
				equals: { spawns first first. spawns second first }.
			self assert: replaced first newProcess identicalTo: spawns second second.
			self assert: replaced last newProcess isNil.
			self
				deny: [ spawns size > 2 ]
				becomesTrueWithin: 250 milliSeconds
				description: 'The watchdog started a worker after the restarts were stopped'.
			self assert: (runner critical: [ workerManager processes isEmpty ]).
			self
				assert: (spawns allSatisfy: [ :each | each fourth == watchdog ])
				description: 'A worker was not started by the watchdog of the run' ]
				ensure: [ runner stop ] ].
	self assert: (spawns noneSatisfy: [ :each | each second isRunning ]).
	^ workerManager
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> waitFor: aBlock description: aString [
	"Wait up to 10 seconds for aBlock to answer true, fail with aString otherwise"

	| deadline |
	deadline := DateAndTime now + 10 seconds.
	[ aBlock value ]
		whileFalse: [ DateAndTime now > deadline
				ifTrue: [ ^ self assert: false description: aString ].
			50 milliSeconds wait ]
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> waitForManagerWatchdog: workerManager [ 
	| count |

	count := 0.
	[ count < 300 and: [ workerManager isRunning ] ] whileTrue:
		[ 100 milliseconds wait.
		count := count + 1 ].
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchDogStopsRestarts [
	"The watchdog replaces the workers that exited until too many failed.
	Then it stops starting workers: the exited workers are not replaced and the workers still running are kept.
	The replacements and the stopped restarts are announced outside sharedAccess"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager exited running replaced stopped withinSharedAccess |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	replaced := OrderedCollection new.
	stopped := OrderedCollection new.
	withinSharedAccess := OrderedCollection new.
	runner
		when: GtRrWorkerReplacedAnnouncement
			do: [ :each | 
				replaced add: each.
				withinSharedAccess add: runner sharedAccess isOwnerProcess ]
			for: self;
		when: GtRrWorkerRestartsStoppedAnnouncement
			do: [ :each | 
				stopped add: each.
				withinSharedAccess add: runner sharedAccess isOwnerProcess ]
			for: self.
	[ runner start.
	exited := self exitedProcesses: 3.
	running := GtRrWorkerManagerExampleProcess new
			id: 4;
			isRunning: true;
			yourself.
	runner
		critical: [ exited
				doWithIndex: [ :each :index | workerManager recordProcess: each index: index printString ].
			workerManager processes
				addAll: exited;
				add: running ].
	workerManager watchDogCheck.
	self assert: workerManager restartsStopped.
	self assert: workerManager processes asArray equals: {running}.
	self assert: replaced size equals: 3.
	self assert: (replaced allSatisfy: [ :each | each newProcess isNil ]).
	self assert: stopped size equals: 1.
	self assert: stopped first runningWorkerCount equals: 1.
	self
		assert: (stopped first failures collect: [ :each | each value ]) asArray
		equals: #('1' '2' '3').
	self
		assert: stopped first lastLogFile
		equals: (workerManager logFileForIndex: '3').
	self assert: withinSharedAccess asArray equals: #(false false false false) ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchdogErrorReleasesSharedAccess [
	"An error inside a watchdog pass, within sharedAccess, unwinds the pass: sharedAccess is released, the error is emitted as a signal, and the watchdog's next pass runs.
	Only the signals of this example's error are counted, another worker manager may emit some meanwhile"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager logger acquired exited bad ownSignals |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	logger := MemoryLogger new.
	bad := Object new.
	ownSignals := [ logger recordings
			select: [ :each | 
				(each exception isKindOf: MessageNotUnderstood)
					and: [ each exception receiver == bad ] ] ].
	[ logger startFor: GtRrWorkerManagerWatchdogErrorSignal.
	runner start.
	"An object that doesn't understand #isRunning makes the next pass fail"
	runner critical: [ workerManager processes add: bad ].
	workerManager signalWatchdog.
	self
		waitFor: [ ownSignals value notEmpty ]
		description: 'The watchdog pass did not fail'.
	acquired := Semaphore new.
	[ runner critical: [ acquired signal ] ] fork.
	self
		deny: (acquired waitTimeoutSeconds: 5)
		description: 'The failed watchdog pass left sharedAccess owned'.
	"The next pass runs"
	exited := (self exitedProcesses: 1) first.
	runner
		critical: [ workerManager processes
				removeAll;
				add: exited.
			workerManager recordProcess: exited index: '1' ].
	workerManager signalWatchdog.
	self
		waitFor: [ workerManager processes isEmpty ]
		description: 'The watchdog did not carry on after the failed pass'.
	self assert: workerManager failures size equals: 1 ]
		ensure: [ logger stop.
			runner critical: [ workerManager processes remove: bad ifAbsent: [  ] ].
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchdogPeriodIsUsed [
	"The watchdog wakes up every watchdog period when it isn't signalled.
	Nothing signals it when the example process exits, so only a short period lets it replace the process within the wait, the default of 30 seconds would not"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns runner workerManager |
	spawns := OrderedCollection new.
	runner := self runnerWithExampleProcessesRecordingIn: spawns.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager watchdogPeriod: 200 milliSeconds.
	self assert: workerManager watchdogPeriod equals: 200 milliSeconds.
	[ runner start.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 1 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The watchdog did not start the worker'.
	spawns first second isRunning: false.
	self
		waitFor: [ spawns size = 2 ]
		description: 'The watchdog did not wake up after its period'.
	self assert: (spawns collect: [ :each | each fourth ]) asSet size equals: 1 ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchdogTerminatedBeforeRecordingTerminatesTheWorker [
	"Terminating the watchdog after it started a worker process, while it waits for sharedAccess to record it, terminates that process: it is neither recorded nor left running, and nothing stays counted as starting.
	The termination is requested from another process: it waits for the watchdog to unwind, which needs sharedAccess.
	Growing the pool afterwards forks a new watchdog, which starts the full pool"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns spawned release runner workerManager watchdog created terminator |
	spawns := OrderedCollection new.
	spawned := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			| process |
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawns add: process.
			watchdog
				ifNil: [ watchdog := Processor activeProcess.
					created := process.
					spawned signal.
					release wait ].
			process ].
	[ runner start.
	self
		deny: (spawned waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	runner
		critical: [ release signal.
			self
				waitFor: [ (watchdog suspendingList isKindOf: Semaphore)
						and: [ watchdog suspendingList ~~ release ] ]
				description: 'The watchdog did not wait for sharedAccess to record the worker'.
			terminator := [ watchdog terminate ]
					forkNamed: 'GtRrWorkerManagerExamples watchdog terminator'.
			"The terminator waits on a semaphore once the watchdog is unwinding"
			self
				waitFor: [ terminator suspendingList isKindOf: Semaphore ]
				description: 'The watchdog termination did not start' ].
	self
		waitFor: [ watchdog isTerminated
				and: [ terminator isTerminated and: [ created isRunning not ] ] ]
		description: 'The worker started by the terminated watchdog was left running'.
	runner
		critical: [ self assert: workerManager startingCount equals: 0.
			self assert: workerManager processes isEmpty ].
	runner managerStartupAndShutdown poolSize: 2.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 2 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The new watchdog did not start the full pool'.
	self deny: (workerManager processes includes: created).
	self assert: spawns size equals: 3 ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchdogTerminatedInTheFactoryReleasesItsReservation [
	"Terminating the watchdog while it is starting a worker (here blocked in the process factory, before any process exists) leaves nothing counted as starting and nothing recorded.
	Growing the pool afterwards forks a new watchdog, which starts the full pool"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawns blocked release runner workerManager watchdog |
	spawns := OrderedCollection new.
	blocked := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			| process |
			watchdog
				ifNil: [ watchdog := Processor activeProcess.
					blocked signal.
					release wait ].
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			spawns add: process.
			process ].
	[ runner start.
	self
		deny: (blocked waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	watchdog terminate.
	self
		waitFor: [ watchdog isTerminated ]
		description: 'The watchdog was not terminated'.
	runner
		critical: [ self assert: workerManager startingCount equals: 0.
			self assert: workerManager processes isEmpty ].
	self assert: spawns isEmpty.
	runner managerStartupAndShutdown poolSize: 3.
	self
		waitFor: [ runner
				critical: [ workerManager processes size = 3 and: [ workerManager startingCount = 0 ] ] ]
		description: 'The new watchdog did not start the full pool'.
	self assert: spawns size equals: 3 ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> workerManagerWithPoolSize: anInteger [

	^ GtRrWorkerManager new
		remoteRunner: GtRemoteRunner new;
		poolSize: anInteger;
		yourself
]

{ #category : #examples }
GtRrWorkerManagerExamples >> workerTaskedBeforeItIsRecordedIsNotAFailure [
	"A worker that is assigned a task after its process was started but before the watchdog records it is known by its reserved index: once recorded, its exit is replaced, not a failure"

	<gtExample>
	<return: #GtRrWorkerManager>
	| spawned release runner workerManager watchdog created |
	spawned := Semaphore new.
	release := Semaphore new.
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager
		processFactory: [ :index | 
			| process |
			process := GtRrWorkerManagerExampleProcess new
					id: index;
					isRunning: true;
					yourself.
			created
				ifNil: [ watchdog := Processor activeProcess.
					created := index -> process.
					spawned signal.
					release wait ].
			process ].
	[ runner start.
	self
		deny: (spawned waitTimeoutSeconds: 10)
		description: 'The watchdog did not start a worker'.
	runner
		critical: [ release signal.
			self
				waitFor: [ (watchdog suspendingList isKindOf: Semaphore)
						and: [ watchdog suspendingList ~~ release ] ]
				description: 'The watchdog did not wait for sharedAccess to record the worker'.
			self assert: workerManager processes isEmpty.
			runner noteWorkerAssignedTask: (self connectionWithWorkerIndex: created key).
			self assert: workerManager taskedWorkerIndices asArray equals: {created key} ].
	self
		waitFor: [ runner critical: [ workerManager processes includes: created value ] ]
		description: 'The watchdog did not record the worker'.
	created value isRunning: false.
	workerManager watchDogCheck.
	self assert: workerManager failures isEmpty.
	self deny: (workerManager processes includes: created value).
	self assert: workerManager processes size equals: 1 ]
		ensure: [ release signal.
			runner stop ].
	^ workerManager
]
