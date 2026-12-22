Class {
	#name : #GtRemoteRunnerStompMqExamples,
	#superclass : #GtRemoteRunnerProcessExamples,
	#category : #'RemoteRunner-NoTest'
}

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> cleanupAfterProcessorStartFailure [
	<gtExample>
	| failed neverStarted |
	failed := GtRrStompMqExamplesFailingProcessor new.
	neverStarted := GtRrStompMqProcessor new.
	self
		should: [ [ failed start ]
				ensure: [ self
						stopProcessors: {failed.
								neverStarted}
						deletingQueues: #()
						on: GtRrMqServer new ] ]
		raise: Error
		whoseDescriptionIncludes: 'Example connection failure'
		description: 'Expected the fixture connection failure'.
	self assert: failed isStopped.
	self assert: neverStarted state equals: #notStarted.
	^ {failed.
		neverStarted}
]

{ #category : #private }
GtRemoteRunnerStompMqExamples >> completedJobOn: runner [
	| job completed |
	job := self simpleJob.
	completed := Semaphore new.
	job
		when: GtRrJobCompletedAnnouncement
		do: [ completed signal ]
		for: self.
	runner submitJob: job.
	self
		waitOn: completed
		for: 30
		description: 'Job did not complete'.
	self assert: job state equals: #completed.
	self deny: job hasErrors.
	self assert: job results first result equals: #done.
	^ job
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> mqCommandMessage [
	"Confirm basic ability to send a command message"

	<gtExample>
	| worker workerCommandChannelDefinition workerSemaphore runner runnerCommandChannelDefinition gtMessage server |
	self setUp.
	server := GtRrMqServer new.
	workerSemaphore := Semaphore new.
	workerCommandChannelDefinition := GtRrStompMqProcessor
			workerControlDefinitionFor: UUID new asString.
	worker := GtRrStompMqProcessor new
			commandChannelDefinition: workerCommandChannelDefinition;
			commandCallback: [ :mqMessage1 :gtMessage1 :owner1 | 
				gtMessage := gtMessage1.
				workerSemaphore signal ].
	runnerCommandChannelDefinition := server runnerControlChannelDefinition.
	runner := GtRrStompMqProcessor new
			commandChannelDefinition: runnerCommandChannelDefinition.

	[ worker start.
	runner start.
	runner sendGtMessage: GtRrPingMessage new to: workerCommandChannelDefinition.
	self
		waitOn: workerSemaphore
		for: 20
		description: 'Command not received'.
	self assert: gtMessage class = GtRrPingMessage ]
		ensure: [ self
				stopProcessors: {worker.
						runner}
				deletingQueues: {runnerCommandChannelDefinition}
				on: server ]
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> mqCommandRpcMessage [
	"Confirm the ability to send an RPC and receive a response"

	<gtExample>
	| worker workerCommandChannelDefinition runner runnerCommandChannelDefinition result promise server |
	self setUp.
	server := GtRrMqServer new.
	workerCommandChannelDefinition := GtRrStompMqProcessor
			workerControlDefinitionFor: UUID new asString.
	worker := GtRrStompMqProcessor new
			commandChannelDefinition: workerCommandChannelDefinition.
	runnerCommandChannelDefinition := server runnerControlChannelDefinition.
	runner := GtRrStompMqProcessor new
			commandChannelDefinition: runnerCommandChannelDefinition.
	[ worker start.
	runner start.
	promise := runner
			sendCommandRpcMessage: (GtRrBlockClosureMessage new blockClosure: [ 42 ])
			to: workerCommandChannelDefinition
			response: runnerCommandChannelDefinition.
	promise wait
		then: [ :value | result := value ]
		otherwise: [ :ex | self error: ex messageText ].
	self assert: result equals: 42 ]
		ensure: [ self
				stopProcessors: {worker.
						runner}
				deletingQueues: {runnerCommandChannelDefinition}
				on: server ]
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> mqTaskMessage [
	"Confirm basic ability to send a command message"

	<gtExample>
	| worker workerCommandChannelDefinition messageChannelDefinition workerSemaphore runner runnerCommandChannelDefinition times server |
	self setUp.
	server := GtRrMqServer new.
	times := OrderedCollection new: 5.
	workerSemaphore := Semaphore new.
	workerCommandChannelDefinition := GtRrStompMqProcessor
			workerControlDefinitionFor: UUID new asString.
	messageChannelDefinition := server taskQueueDefinition.
	worker := GtRrStompMqProcessor new
			commandChannelDefinition: workerCommandChannelDefinition;
			commandCallback: [ :mqMessage1 :gtMessage1 :owner1 | self error: 'Shouldn''t be called' ];
			messageChannelDefinition: messageChannelDefinition;
			taskCallback: [ :mqMessage1 :gtMessage1 :owner1 | 
				gtMessage1 seconds seconds wait.
				times add: Time microsecondClockValue.
				times size = 5 ifTrue: [ workerSemaphore signal ].
				worker write: mqMessage1 ackFrame ].
	runnerCommandChannelDefinition := server runnerControlChannelDefinition.
	runner := GtRrStompMqProcessor new
			commandChannelDefinition: runnerCommandChannelDefinition.

	[ worker
		start;
		subscribeToTaskMessages.
	runner start.
	5
		timesRepeat: [ runner
				sendGtMessage: (GtRrWaitMessage new seconds: 1)
				to: messageChannelDefinition ].
	self
		waitOn: workerSemaphore
		for: 20
		description: 'Command not received'.
	self assert: times size equals: 5.
	self
		assert: (times last - times first) / 1000 > 4000
		description: 'Message returned prematurely' ]
		ensure: [ self
				stopProcessors: {worker.
						runner}
				deletingQueues: {runnerCommandChannelDefinition.
						messageChannelDefinition}
				on: server ]
]

{ #category : #'private - helpers' }
GtRemoteRunnerStompMqExamples >> setUp [
	super setUp
]

{ #category : #'private - helpers' }
GtRemoteRunnerStompMqExamples >> simpleRunner [
	"Answer a started RemoteRunner.
	It is up to the caller to stop the runner (and thus the workers)."

	| manager |
	self ignoreWorkerExamples ifTrue: [ ^ self ].
	GtRrStompMqProcessor defaultHost
		ifNil: [ GtRrStompMqProcessor defaultHost: 'localhost' ].
	manager := GtRrPluggableManager new.
	manager
		serverManager: GtRrMqServerManager new;
		workerManager: (GtRrStompMqExamplesWorkerManager new
				forStompMq;
				autoRestart: false;
				changesSync: false;
				poolSize: 1);
		codeSyncManager: GtRrCodeSyncManager new.
	remoteRunner := GtRemoteRunnerMq new.
	remoteRunner managerStartupAndShutdown: manager.
	remoteRunner startLogging.

	self assert: remoteRunner taskQueue size equals: 0.
	self assert: remoteRunner currentlyExecutingJobs size equals: 0.
	self assert: remoteRunner currentlyExecutingTasks size equals: 0.
	^ remoteRunner
]

{ #category : #private }
GtRemoteRunnerStompMqExamples >> stopProcessors: processors deletingQueues: definitions on: server [
	| client |
	processors
		do: [ :processor | 
			processor state = #starting
				ifTrue: [ [ processor mqClient ifNotNil: [ :mqClient | mqClient close ] ]
						ensure: [ processor privateStop ] ]
				ifFalse: [ processor state = #notStarted
						ifFalse: [ processor
								stop;
								waitForStop ] ] ].
	definitions ifEmpty: [ ^ self ].
	client := RabbitMqHttpClient
			host: server mqHostName
			port: 15672
			user: server mqUsername
			password: server mqPassword.
	definitions
		do: [ :definition | 
			[ client deleteQueue: definition basename vhost: '/' ]
				on: RabbitMqClientError
				do: [ :ex | ex client response code = 404 ifFalse: [ ex pass ] ] ]
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> twoRunnersHaveIndependentQueues [
	<gtExample>
	"<noTest>"
	| first second firstRegistered secondRegistered jobs |
	self ignoreWorkerExamples ifTrue: [ ^ self ].
	first := self simpleRunner.
	second := self simpleRunner.
	firstRegistered := Semaphore new.
	secondRegistered := Semaphore new.
	first
		when: GtRrWorkerRegisteredAnnouncement
		do: [ firstRegistered signal ]
		for: self.
	second
		when: GtRrWorkerRegisteredAnnouncement
		do: [ secondRegistered signal ]
		for: self.
	jobs := OrderedCollection new.
	[ first start.
	second start.
	self
		waitOn: firstRegistered
		for: 30
		description: 'First worker did not register'.
	self
		waitOn: secondRegistered
		for: 30
		description: 'Second worker did not register'.
	self
		deny: first server stompMqQueueNamesAttribute
		equals: second server stompMqQueueNamesAttribute.
	jobs
		add: (self completedJobOn: first);
		add: (self completedJobOn: second).
	first stop.
	jobs add: (self completedJobOn: second) ]
		ensure: [ [ first stop ] ensure: [ second stop ] ].
	^ jobs
]

{ #category : #'as yet unclassified' }
GtRemoteRunnerStompMqExamples >> workerForRunner: aGtRemoteRunner [
	| newWorker |
	newWorker := GtRrWorker new
			connectionStrategy: GtRrMqWorkerConnectionStrategy new.
	newWorker attributes
		at: 'changesSync' put: false;
		at: GtRrWorker stompMqQueueNames
			put: aGtRemoteRunner server stompMqQueueNamesAttribute;
		at: 'workerJobId' put: 'anyJob'.
	^ newWorker
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> workerQueueConfiguration [
	<gtExample>
	| runner server manager args worker expected |
	server := GtRrMqServer new.
	runner := GtRemoteRunnerMq new server: server.
	manager := GtRrStompMqExamplesWorkerManager new
			remoteRunner: runner;
			remoteIpAddress: 'localhost:0';
			forStompMq;
			yourself.
	args := manager newWorkerLocalProcessArgumentsFor: manager settings index: '1'.
	expected := server stompMqQueueNamesAttribute.
	self
		assert: (args copyFrom: args size - 2 to: args size) asArray
		equals: {'--attribute'.
				GtRrWorker stompMqQueueNames.
				expected}.
	worker := self workerForRunner: runner.
	self
		assert: (worker attributes at: GtRrWorker stompMqQueueNames)
		equals: expected.
	self
		assert: worker connectionStrategy runnerControlChannelDefinition stompName
		equals: server runnerControlChannelDefinition stompName.
	self
		assert: worker connectionStrategy taskQueueDefinition stompName
		equals: server taskQueueDefinition stompName.
	self
		assert: worker connectionStrategy taskResultDefinition stompName
		equals: server taskResultDefinition stompName.
	^ worker
]

{ #category : #examples }
GtRemoteRunnerStompMqExamples >> workersUseTheirOwnRunnerQueues [
	<gtExample>
	| first second firstWorker secondWorker |
	first := GtRemoteRunnerMq new server: GtRrMqServer new.
	second := GtRemoteRunnerMq new server: GtRrMqServer new.
	firstWorker := self workerForRunner: first.
	secondWorker := self workerForRunner: second.
	self
		deny: firstWorker connectionStrategy runnerControlChannelDefinition stompName
		equals: secondWorker connectionStrategy runnerControlChannelDefinition stompName.
	self
		deny: firstWorker connectionStrategy taskQueueDefinition stompName
		equals: secondWorker connectionStrategy taskQueueDefinition stompName.
	self
		deny: firstWorker connectionStrategy taskResultDefinition stompName
		equals: secondWorker connectionStrategy taskResultDefinition stompName.
	^ {firstWorker.
		secondWorker}
]
