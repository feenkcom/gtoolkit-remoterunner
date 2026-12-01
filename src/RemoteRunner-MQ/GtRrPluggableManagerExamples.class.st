"
Examples of a {{gtClass:GtRrPluggableManager}} with a {{gtClass:GtRrWorkerManager}}: the pluggable manager passes the worker restart messages on to its worker manager, so the workers that the runner stops on purpose are not counted as failures.
"
Class {
	#name : #GtRrPluggableManagerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-MQ'
}

{ #category : #private }
GtRrPluggableManagerExamples >> exitedProcesses: anInteger [
	^ (1 to: anInteger)
		collect: [ :each | 
			GtRrWorkerManagerExampleProcess new
				id: each;
				isRunning: false;
				yourself ]
]

{ #category : #private }
GtRrPluggableManagerExamples >> mqRunnerWith: aGtRrWorkerManager [
	"Answer a GtRemoteRunnerMq whose pluggable manager has the supplied worker manager.
	It talks to a GtRrExamplesMqServerRecorder instead of a broker, and is not started"

	^ GtRemoteRunnerMq new
		managerStartupAndShutdown: (GtRrPluggableManager new
				workerManager: aGtRrWorkerManager;
				yourself);
		server: GtRrExamplesMqServerRecorder new;
		yourself
]

{ #category : #examples }
GtRrPluggableManagerExamples >> mqStoppedWorkerIsNotAFailure [
	"Stopping an MQ worker tells the pluggable manager's worker manager that it was stopped on purpose (e.g. its job was terminated).
	When its process exits it is replaced, not counted as a failure"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager runner process connection stoppedOnPurpose |
	workerManager := self workerManager.
	runner := self mqRunnerWith: workerManager.
	self assert: workerManager remoteRunner identicalTo: runner.
	process := (self exitedProcesses: 1) first.
	runner critical: [ workerManager recordProcess: process index: '1' ].
	connection := GtRrMqWorkerConnection new
			remoteRunner: runner;
			attributes: (GtStringContentDictionary new
					at: #id put: 'example-worker-1';
					at: #gtRrWorkerIndex put: '1';
					yourself);
			yourself.
	[ connection stopWithReason: 'Example stop' ]
		ensure: [ runner stopTimeoutManager ].
	self
		assert: runner server stoppedWorkerIds asArray
		equals: #('example-worker-1').
	stoppedOnPurpose := runner
			critical: [ workerManager noteExitedProcesses: {process} at: DateAndTime now ].
	self assert: stoppedOnPurpose asArray equals: {process}.
	self assert: workerManager failures isEmpty.
	^ workerManager
]

{ #category : #examples }
GtRrPluggableManagerExamples >> mqTaskStartedAfterItsContextIsGoneMarksTheWorker [
	"A task-started message for a task that is no longer considered executing (e.g. it timed out meanwhile) still tells the worker manager that the registered worker was assigned a task: the worker runs it, so its exit is not a failure.
	The worker is put directly in the runner's registered workers: the runner has no server manager to register it through"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager runner process connection workerTaskContext |
	workerManager := self workerManager.
	runner := self mqRunnerWith: workerManager.
	process := (self exitedProcesses: 1) first.
	connection := GtRrMqWorkerConnection new
			remoteRunner: runner;
			attributes: (GtStringContentDictionary new
					at: #id put: 'example-worker-1';
					at: #gtRrWorkerIndex put: '1';
					yourself);
			yourself.
	[ runner
		critical: [ workerManager recordProcess: process index: '1'.
			(runner instVarNamed: #registeredWorkers)
				at: 'example-worker-1'
				put: connection ].
	runner submitJob: (GtRrTasksJob new tasks: {GtRrExampleValueTask new}).
	self assert: runner server sentTaskContexts size equals: 1.
	workerTaskContext := runner server sentTaskContexts first.
	runner
		critical: [ runner currentlyExecutingTasks removeKey: workerTaskContext taskContextId.
			self deny: (workerManager isReplacedOnExit: process) ].
	GtRrWorkerTaskStartedMessage new
		taskContextId: workerTaskContext taskContextId;
		taskId: workerTaskContext taskId;
		jobId: workerTaskContext jobId;
		workerId: 'example-worker-1';
		processMq: nil
			processor: nil
			for: runner managerStartupAndShutdown.
	runner
		critical: [ self assert: workerManager taskedWorkerIndices asArray equals: #('1').
			self assert: (workerManager isReplacedOnExit: process) ] ]
		ensure: [ runner stopTimeoutManager ].
	^ workerManager
]

{ #category : #examples }
GtRrPluggableManagerExamples >> mqTaskStartedWorkerIsNotAFailure [
	"An MQ worker takes its task from the queue, then tells the runner that it started it.
	The runner passes this on to the pluggable manager's worker manager, so the worker's exit is not a failure.
	The worker is put directly in the runner's registered workers: the runner has no server manager to register it through"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager runner process connection workerTaskContext replaceable |
	workerManager := self workerManager.
	runner := self mqRunnerWith: workerManager.
	process := (self exitedProcesses: 1) first.
	connection := GtRrMqWorkerConnection new
			remoteRunner: runner;
			attributes: (GtStringContentDictionary new
					at: #id put: 'example-worker-1';
					at: #gtRrWorkerIndex put: '1';
					yourself);
			yourself.
	[ runner
		critical: [ workerManager recordProcess: process index: '1'.
			(runner instVarNamed: #registeredWorkers)
				at: 'example-worker-1'
				put: connection ].
	runner submitJob: (GtRrTasksJob new tasks: {GtRrExampleValueTask new}).
	self assert: runner server sentTaskContexts size equals: 1.
	workerTaskContext := runner server sentTaskContexts first.
	self deny: (runner critical: [ workerManager isReplacedOnExit: process ]).
	GtRrWorkerTaskStartedMessage new
		taskContextId: workerTaskContext taskContextId;
		taskId: workerTaskContext taskId;
		jobId: workerTaskContext jobId;
		workerId: 'example-worker-1';
		processMq: nil
			processor: nil
			for: runner managerStartupAndShutdown.
	replaceable := runner
			critical: [ self assert: (workerManager isReplacedOnExit: process).
				workerManager noteExitedProcesses: {process} at: DateAndTime now ] ]
		ensure: [ runner stopTimeoutManager ].
	self assert: replaceable asArray equals: {process}.
	self assert: workerManager failures isEmpty.
	^ workerManager
]

{ #category : #examples }
GtRrPluggableManagerExamples >> restartsReachTheWorkerManager [
	"The runner's worker restart state and retry go through the pluggable manager to its worker manager.
	Workers may connect from other machines, so the pluggable manager doesn't cancel jobs even when the restarts are stopped"

	<gtExample>
	<return: #GtRrWorkerManager>
	| workerManager runner |
	workerManager := self workerManager.
	runner := self mqRunnerWith: workerManager.
	[ workerManager startLocalWorkers.
	self assert: workerManager processes isEmpty.
	self deny: runner workerRestartsStopped.
	runner
		critical: [ workerManager
				noteExitedProcesses: (self exitedProcesses: 3)
				at: DateAndTime now ].
	self assert: workerManager restartsStopped.
	self assert: runner workerRestartsStopped.
	self
		assert: (runner critical: [ runner managerStartupAndShutdown noWorkersExpectedReason ])
				isNil.
	runner retryWorkerStartup.
	self deny: workerManager restartsStopped.
	self deny: runner workerRestartsStopped.
	self assert: workerManager failures isEmpty ]
		ensure: [ workerManager shutdownLocalWorkers.
			runner stopTimeoutManager ].
	^ workerManager
]

{ #category : #examples }
GtRrPluggableManagerExamples >> withoutWorkerManager [
	"Without a worker manager the runner restarts no worker: there are no restarts to stop or retry, and assigning a task to a worker or stopping it needs no bookkeeping"

	<gtExample>
	<return: #GtRrPluggableManager>
	| manager connection |
	manager := GtRrPluggableManager new.
	connection := GtRrMqWorkerConnection new
			attributes: (GtStringContentDictionary new
					at: #gtRrWorkerIndex put: '1';
					yourself);
			yourself.
	self deny: manager workerRestartsStopped.
	manager retryWorkerStartup.
	manager workerAssignedTask: connection.
	manager workerStopped: connection.
	self assert: manager noWorkersExpectedReason isNil.
	self deny: manager workerRestartsStopped.
	^ manager
]

{ #category : #private }
GtRrPluggableManagerExamples >> workerManager [
	"Answer a worker manager with a pool of 0 workers: starting it starts the watchdog, but no worker process"

	^ GtRrWorkerManager new
		forLocalStompMq;
		changesSync: false;
		poolSize: 0;
		yourself
]
