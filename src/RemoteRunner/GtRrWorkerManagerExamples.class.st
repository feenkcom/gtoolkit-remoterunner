Class {
	#name : #GtRrWorkerManagerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #'private - helpers' }
GtRrWorkerManagerExamples >> connectionWithWorkerIndex: aString [

	^ GtRrWorkerConnection new
		attributes: (GtStringContentDictionary new
			at: #gtRrWorkerIndex put: aString;
			yourself)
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
	"A worker whose process can't even be started is a failure, the error doesn't reach the watchdog.
	A watchdog pass that should start several workers stops at the first failure, so that it is counted once"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager |
	runner := self runnerWithoutWorkers.
	runner managerStartupAndShutdown poolSize: 2.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager settings
		serverExecutable: FileLocator temp / 'GtRrNoSuchExecutable.exe'.
	[ runner start.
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
	self assert: workerManager failures size equals: 3 ] ensure: [ runner stop ].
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
		description: 'A worker was started by the caller instead of the watchdog'.
	self assert: workerManager failures isEmpty ] ensure: [ runner stop ].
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
	[ runner start.	"The watchdog can't start its pass while the example owns sharedAccess"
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
			at: #gtRrWorkerIndex.	"The process of the stopped worker exits"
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
GtRrWorkerManagerExamples >> restartsStopWhenWorkersCannotStart [
	"Start a real worker process that cannot start (its worker class does not exist).
	The watchdog restarts it until too many failed, then stops the restarts and cancels the waiting job.
	Takes about 90 seconds: the watchdog checks the workers every 30 seconds"

	<gtExample>
	<noTest>
	<timeLimit: 300000>
	<return: #GtRemoteRunner>
	| runner workerManager stopped ended job |
	runner := GtRemoteRunner new port: 0.
	runner managerStartupAndShutdown: GtRrLocalManagerStartupAndShutdown new.
	runner managerStartupAndShutdown
		changesSync: false;
		poolSize: 1.
	workerManager := runner managerStartupAndShutdown workerManager.
	workerManager workerClassName: 'GtRrNoSuchWorkerClass'.
	stopped := Semaphore new.
	ended := Semaphore new.
	runner
		when: GtRrWorkerRestartsStoppedAnnouncement
		do: [:each | stopped signal]
		for: self.
	job := self simpleJob.
	"A terminated job announces its completion, its state is #cancelled"
	job
		when: GtRrJobCompletedAnnouncement
		do: [:each | ended signal]
		for: self.
	[runner start.
	runner submitJob: job.
	self deny: (stopped waitTimeoutSeconds: 180)
		description: 'The worker restarts were not stopped'.
	self deny: (ended waitTimeoutSeconds: 30)
		description: 'The job did not end'.
	self assert: job state equals: #cancelled.
	self assert: workerManager failures size equals: 3.
	self assert: workerManager processes isEmpty.
	self assert: (job errorDetails errorMessage
				includesSubstring: 'No worker can run this job: worker restarts were stopped')]
		ensure: [runner stop].
	^runner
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
GtRrWorkerManagerExamples >> stopOnSessionChange [
	"Ensure that the worker manager stops the watchdog when the session changes"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager semaphore process |
	workerManager := GtRrWorkerManager new.
	semaphore := Semaphore new.
	process := [ semaphore wait ] fork.
	workerManager processes add: process.
	workerManager startWatchdog.
	self assert: workerManager isRunning.
	workerManager instVarNamed: #currentSession put: Object new.
	workerManager signalWatchdog.
	self waitForManagerWatchdog: workerManager.
	self deny: workerManager isRunning.
	self assert: workerManager state identicalTo: #sessionIdChanged.
	semaphore signal.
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
			runner
				noteWorkerAssignedTask: (GtRrWorkerConnection new
						attributes: GtStringContentDictionary new;
						yourself).
			self assert: (workerManager isReplacedOnExit: process).
			replaceable := workerManager
					noteExitedProcesses: {process}
					at: DateAndTime now ].
	self assert: replaceable asArray equals: {process}.
	self assert: workerManager failures isEmpty.	"The worker index is forgotten with its process"
	self deny: (runner critical: [ workerManager isReplacedOnExit: process ]).
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> taskedWorkersAreReplacedAfterRestartsStopped [
	"Once the restarts are stopped, a worker that was assigned a task is still replaced when it exits, like a worker the runner stopped on purpose.
	Its exit doesn't add to the failures"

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
				equals: 1 ].
	self assert: workerManager failures size equals: 3.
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
	Then it stops starting workers: the exited workers are not replaced and the workers still running are kept"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager exited running replaced stopped |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	replaced := OrderedCollection new.
	stopped := OrderedCollection new.
	runner
		when: GtRrWorkerReplacedAnnouncement
			do: [ :each | replaced add: each ]
			for: self;
		when: GtRrWorkerRestartsStoppedAnnouncement
			do: [ :each | stopped add: each ]
			for: self.
	[ runner start.
	exited := self exitedProcesses: 3.
	running := GtRrWorkerManagerExampleProcess new
		id: 4;
		isRunning: true;
		yourself.
	runner critical: [ 
		exited doWithIndex: [ :each :index | 
			workerManager recordProcess: each index: index printString ].
		workerManager processes
			addAll: exited;
			add: running ].
	workerManager watchDogCheck.
	self assert: workerManager restartsStopped.
	self assert: workerManager processes asArray equals: { running }.
	self assert: replaced size equals: 3.
	self assert: (replaced allSatisfy: [ :each | each newProcess isNil ]).
	self assert: stopped size equals: 1.
	self assert: stopped first runningWorkerCount equals: 1.
	self assert: (stopped first failures collect: [ :each | each value ]) asArray equals: #('1' '2' '3') ]
		ensure: [ runner stop ].
	^ workerManager
]

{ #category : #examples }
GtRrWorkerManagerExamples >> watchdogErrorReleasesSharedAccess [
	"An error inside a watchdog pass, within sharedAccess, unwinds the pass: sharedAccess is released, the error is emitted as a signal, and the watchdog's next pass runs"

	<gtExample>
	<return: #GtRrWorkerManager>
	| runner workerManager logger acquired exited |
	runner := self runnerWithoutWorkers.
	workerManager := runner managerStartupAndShutdown workerManager.
	logger := MemoryLogger new.
	[ logger startFor: GtRrWorkerManagerWatchdogErrorSignal.
	runner start.	"An object that doesn't understand #isRunning makes the next pass fail"
	runner critical: [ workerManager processes add: Object new ].
	workerManager signalWatchdog.
	self
		waitFor: [ logger recordings notEmpty ]
		description: 'The watchdog pass did not fail'.
	acquired := Semaphore new.
	[ runner critical: [ acquired signal ] ] fork.
	self
		deny: (acquired waitTimeoutSeconds: 5)
		description: 'The failed watchdog pass left sharedAccess owned'.
	self assert: (logger recordings first exception isKindOf: MessageNotUnderstood).	"The next pass runs"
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
			runner
				critical: [ workerManager processes removeAllSuchThat: [ :each | each class == Object ] ].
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
