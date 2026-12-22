"
I am a {{gtClass:GtRemoteRunner}} whose workers communicate through a RabbitMQ broker using STOMP.

Each {{gtClass:GtRrMqServer}} uses three queues: `<host>_<uuid>_runner_control`, `<host>_<uuid>_task_queue` and `<host>_<uuid>_task_result`. The prefix is fixed when the server is created, so several runners can share one machine and one broker. The names reach the workers in the `GtRrWorker stompMqQueueNames` attribute (see {{gtMethod:GtRrMqServer>>#stompMqAdditonalOptionsFor:}}).

The queues are deleted when the server stops, but only in the image session that started it (see {{gtMethod:GtRrMqServer>>#isInStartSession}}): an image saved with a running runner and reused, e.g. as a worker, must not delete the live runner's queues. Queues left behind by an image that crashed or didn't stop its runner expire through `x-expires` ({{gtMethod:GtRrStompMqProcessor class>>#queueTtl}}).

Possible extension: an orphan sweep at start, through `RabbitMqHttpClient`, over the queues with this host's prefix. It would judge a set orphaned by its runner control queue having no consumers, since a task queue between jobs has no consumers either.
"
Class {
	#name : #GtRemoteRunnerMq,
	#superclass : #GtRemoteRunner,
	#category : #'RemoteRunner-MQ-Runner'
}

{ #category : #private }
GtRemoteRunnerMq >> addNotStartedTimeoutFor: taskContext [
	"Watch the supplied task until it has started, unless the job timeout fires first.
	Must be called within sharedAccess."
	| timeout deadline |
	timeout := GtRrTaskNotStartedTimeout notStartedTimeout.
	deadline := DateAndTime now + timeout.
	(taskContext needsNotStartedTimeoutBefore: deadline) ifFalse: [^self].
	timeoutManager addContext: (GtRrTaskNotStartedTimeout
				taskContext: taskContext
				timeout: timeout
				deadline: deadline)
]

{ #category : #adding }
GtRemoteRunnerMq >> addTaskContext: taskContext [
	"Submit the supplied task for processing."
	self critical: 
			[(self isRunning and: [taskContext jobContext isStarted]) ifFalse: [^self].
			server sendWorkerTaskContext: taskContext asWorkerTaskContext.
			self addCurrentlyExecutingTask: taskContext.
			self addNotStartedTimeoutFor: taskContext]
]

{ #category : #adding }
GtRemoteRunnerMq >> addTaskContextFirst: taskContext [
	"Add the supplied taskContext to the front of the queue."
	self critical: 
			[(self isRunning and: [taskContext jobContext isStarted]) ifFalse: [^self].
			server sendWorkerTaskContextFirst: taskContext asWorkerTaskContext.
			self addCurrentlyExecutingTask: taskContext.
			self addNotStartedTimeoutFor: taskContext]
]

{ #category : #accessing }
GtRemoteRunnerMq >> defaultConnectionStrategy [

	^ #stompMq
]

{ #category : #initialization }
GtRemoteRunnerMq >> defaultManagerStartupAndShutdown [
	^ GtRrCodeSyncedLocalManagerStartupAndShutdown new
]

{ #category : #'as yet unclassified' }
GtRemoteRunnerMq >> gtResultQueueSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Result MQ';
		priority: 54;
		object: [ server mqMonitor ];
		view: #gtResultQueueSummaryFor:
]

{ #category : #'as yet unclassified' }
GtRemoteRunnerMq >> gtRunnerControlSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Runner Control MQ';
		priority: 56;
		object: [ server mqMonitor ];
		view: #gtRunnerControlSummaryFor:
]

{ #category : #'as yet unclassified' }
GtRemoteRunnerMq >> gtTaskQueueSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Task MQ';
		priority: 52;
		object: [ server mqMonitor ];
		view: #gtTaskQueueSummaryFor:
]

{ #category : #accessing }
GtRemoteRunnerMq >> port: aString [
	"For MessageQueue, this is the address of the MQ server."

	port := aString.

	runnerStats 
		portNumber: port;
		isRunning: self isRunning.
]

{ #category : #private }
GtRemoteRunnerMq >> taskCompletedForWorkerId: workerId [
	(self isFinishedWithWorkerId: workerId)
		ifTrue: 
			[runnerStats updateAvailableWorkerCounts: availableWorkers.
			self stopWorkerId: workerId reason: 'Finished with worker']
]

{ #category : #testing }
GtRemoteRunnerMq >> useMessageQueue [

	^ true
]

{ #category : #accessing }
GtRemoteRunnerMq >> workerConnectionStrategyId [
	"Answer the connection strategy to be used.
	Use the default strategy."
	
	^ #stompMq
]
