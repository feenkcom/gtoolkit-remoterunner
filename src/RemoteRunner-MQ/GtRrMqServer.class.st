Class {
	#name : #GtRrMqServer,
	#superclass : #Object,
	#instVars : [
		'remoteRunner',
		'mqHostName',
		'mqProcessor',
		'mqTaskProcessor',
		'runnerControlChannelDefinition',
		'taskResultDefinition',
		'taskQueueDefinition',
		'queuePrefix',
		'startSession'
	],
	#category : #'RemoteRunner-MQ-Runner'
}

{ #category : #'start - stop' }
GtRrMqServer >> deleteQueues [
	"Delete the receiver's queues.
	The names are unique to the receiver, so the queues are not recreated with the same name.
	Only the image session that started the receiver deletes them."
	| rabbitManager |
	self isInStartSession ifFalse: [^self].
	rabbitManager := RabbitMqHttpClient
				host: self mqHostName
				port: 15672
				user: self mqUsername
				password: self mqPassword.
	"Queues are created the first time that STOMP accesses them, so may not exist yet.
	Ignore Not Found errors here."
	
	[rabbitManager
		deleteQueue: self taskQueueBaseName vhost: '/';
		deleteQueue: self runnerControlChannelBaseName vhost: '/';
		deleteQueue: self taskResultBaseName vhost: '/']
			on: RabbitMqClientError
			do: 
				[:ex |
				| response |
				response := ex client response.
				(response code = 404 and: [response statusLine reason = 'Not Found'])
					ifTrue: [ex resume]
					ifFalse: [ex pass]]
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> gtResultQueueSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Result Queue';
		priority: 10;
		object: [ self mqMonitor ];
		view: #gtResultQueueSummaryFor:
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> gtRrStopOnWorker [

	self stop.
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> gtRunnerControlSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Runner Control';
		priority: 10;
		object: [ self mqMonitor ];
		view: #gtRunnerControlSummaryFor:
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> gtTaskQueueSummaryFor: aView [
	<gtView>
	^ aView forward
		title: 'Task Queue';
		priority: 10;
		object: [ self mqMonitor ];
		view: #gtTaskQueueSummaryFor:
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> handleMqListenerException: closingException source: aMqProcessor [
	"Handle the processor loop exiting.
	The MqProcessor must be stopped as part of this handling."
	| msg |
	
	"If the mqProcessor has changed it has been manually reset,
	do nothing."
	mqProcessor == aMqProcessor ifFalse: [ ^ self ].
	"If the image with the remote runner was saved and used for the workers,
	this is where we find out and shut down the remote runner."
	GtRrWorker isCommandLineWorker ifTrue: 
		[ aMqProcessor privateStop.
		remoteRunner stop.
		^ self ].
	"If this is part of a requested stop, do nothing"
	aMqProcessor isStopping ifTrue: [ ^ self ].

	msg := String streamContents: [ :stream |
		stream 
			<< aMqProcessor defaultListenerExceptionMessage;
			cr; cr;
			<< 'The Remote Runner will now be stopped.'; cr ].
	aMqProcessor privateStop.
	remoteRunner stop.
	self error: msg.
]

{ #category : #initialization }
GtRrMqServer >> initialize [
	super initialize.
	queuePrefix := NetNameResolver localHostName , '_' , UUID new asString.
	self reset
]

{ #category : #testing }
GtRrMqServer >> isInStartSession [
	"Answer a boolean indicating whether the image is running in the session that started the receiver.
	An image saved with a running server and reused, e.g. as a worker, is in another session and must not touch the live server's queues."
	^startSession == Smalltalk session
]

{ #category : #testing }
GtRrMqServer >> isRunning [

	^ mqProcessor isNotNil and:
		[ mqProcessor isRunning ]
]

{ #category : #accessing }
GtRrMqServer >> mqHostName [
	^ mqProcessor mqHostName
]

{ #category : #accessing }
GtRrMqServer >> mqHostName: aString [

	mqProcessor mqHostName: aString
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> mqMonitor [

	^ GtRrRabbitMqMonitor new
		mqServer: self
]

{ #category : #accessing }
GtRrMqServer >> mqPassword [

	^ mqProcessor mqPassword
]

{ #category : #accessing }
GtRrMqServer >> mqPassword: aString [

	mqProcessor mqPassword: aString
]

{ #category : #accessing }
GtRrMqServer >> mqPort [
	^ mqProcessor mqPort
]

{ #category : #accessing }
GtRrMqServer >> mqPort: anInteger [

	mqProcessor mqPort: anInteger
]

{ #category : #private }
GtRrMqServer >> mqProcessor [

	^ [ :message | self processMqMessage: message ]
]

{ #category : #accessing }
GtRrMqServer >> mqUsername [

	^ mqProcessor mqUsername
]

{ #category : #accessing }
GtRrMqServer >> mqUsername: aString [

	mqProcessor mqUsername: aString
]

{ #category : #accessing }
GtRrMqServer >> newWorkerConnection [

	^ GtRrMqWorkerConnection new
]

{ #category : #'start - stop' }
GtRrMqServer >> purgeQueues [
	"Purge the permanent queues"
	| rabbitManager |
	rabbitManager := RabbitMqHttpClient
				host: self mqHostName
				port: 15672
				user: self mqUsername
				password: self mqPassword.
	"Queues are created the first time that STOMP accesses them, so may not exist yet.
	Ignore Not Found errors here."
	
	[rabbitManager
		purgeQueue: self taskQueueBaseName vhost: '/';
		purgeQueue: self runnerControlChannelBaseName vhost: '/';
		purgeQueue: self taskResultBaseName vhost: '/']
			on: RabbitMqClientError
			do: 
				[:ex |
				| response |
				response := ex client response.
				(response code = 404 and: [response statusLine reason = 'Not Found'])
					ifTrue: [ex resume]
					ifFalse: [ex pass]]
]

{ #category : #'start - stop' }
GtRrMqServer >> reconnect [
	"The RabbitMQ STOMP server doesn't seem to handle queue expiration during a connection.  To minimise the chance of a server state change happening during a connection the server may be reconnected when it may have been idle for some time.
	Note that the mqProcessor is stopped by injecting a ConnectionClosed exception in to the lsitener process.  The scheduling of this activity is non-determinstic, so a new mqProcessor is created and the existing one left to exit in its own time."

	mqProcessor critical:	
		[ mqProcessor stop.
		mqProcessor waitForStop.
		self reset.
		self startMqProcessor. ].
]

{ #category : #accessing }
GtRrMqServer >> remoteRunner [
	^ remoteRunner
]

{ #category : #accessing }
GtRrMqServer >> remoteRunner: anObject [
	remoteRunner := anObject
]

{ #category : #initialization }
GtRrMqServer >> reset [
	| newProcessor |

	newProcessor := GtRrStompMqProcessor new
		owner: self.
	mqProcessor ifNotNil: [ :aMqProcessor |
		newProcessor 
			mqHostName: aMqProcessor  mqHostName;
			mqPort: aMqProcessor mqPort;
			mqUsername: aMqProcessor mqUsername;
			mqPassword: aMqProcessor mqPassword ].
	mqTaskProcessor := GtRrMqTaskProcessor new
		gtRrMqServer: self;
		gtRrMqProcessor: newProcessor.
	mqProcessor := newProcessor.
]

{ #category : #accessing }
GtRrMqServer >> runnerControlChannelBaseName [
	"Answer the name of the runner control queue of this server, unique to the host and server instance"
	^queuePrefix , '_runner_control'
]

{ #category : #accessing }
GtRrMqServer >> runnerControlChannelDefinition [
	"Answer the cached definition of the runner control queue, built from #runnerControlChannelBaseName."
	^runnerControlChannelDefinition
		ifNil: 
			[runnerControlChannelDefinition := GtRrStompMqProcessor
						runnerControlChannelDefinitionFor: self runnerControlChannelBaseName]
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> sendBlockClosure: aBlockClosure to: aGtRrMqQueueDefinition [

	mqProcessor sendGtMessage: (GtRrBlockClosureMessage new
			blockClosure: aBlockClosure)
		to: aGtRrMqQueueDefinition.
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> sendRpcBlockClosure: aBlockClosure to: workerCommandDestination [

	^ self sendRpcMessage: (GtRrBlockClosureMessage new
			blockClosure: aBlockClosure)
		to: workerCommandDestination.
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> sendRpcMessage: aGtRrMessage to: workerCommandDestination [

	^ mqProcessor sendCommandRpcMessage: aGtRrMessage 
		to: workerCommandDestination.
]

{ #category : #private }
GtRrMqServer >> sendWorkerTaskContext: aWorkerTaskContext [
	| taskMessage |

	GtRrMqQueueTaskStartingSignal new
		taskId: aWorkerTaskContext taskId;
		isRetry: false;
		emit.
	taskMessage := GtRrRunnerTaskMessage new
		task: aWorkerTaskContext.
	mqProcessor sendGtMessage: taskMessage to: self taskQueueDefinition.
	GtRrMqQueueTaskCompletedSignal new
		taskId: aWorkerTaskContext taskId;
		isRetry: false;
		emit.
]

{ #category : #private }
GtRrMqServer >> sendWorkerTaskContextFirst: aWorkerTaskContext [
	| taskMessage |

	GtRrMqQueueTaskStartingSignal new
		taskId: aWorkerTaskContext taskId;
		isRetry: true;
		emit.
	taskMessage := GtRrRunnerTaskMessage new
		task: aWorkerTaskContext.
	mqProcessor 
		sendGtMessage: taskMessage 
		to: self taskQueueDefinition
		headers: { 'priority' -> '2' } asDictionary.
	GtRrMqQueueTaskCompletedSignal new
		taskId: aWorkerTaskContext taskId;
		isRetry: true;
		emit.
]

{ #category : #'start - stop' }
GtRrMqServer >> start [
	"Connect to the MessageQueue and start listening for messages"
	self isRunning ifTrue: [^self].
	startSession := Smalltalk session.
	self startMqProcessor
]

{ #category : #'start - stop' }
GtRrMqServer >> startMqProcessor [

	mqProcessor
		commandChannelDefinition: self runnerControlChannelDefinition;
		messageChannelDefinition: self taskResultDefinition.
	mqProcessor start.
	mqProcessor subscribeToTaskMessages.
]

{ #category : #private }
GtRrMqServer >> startSession: aSession [
	startSession := aSession
]

{ #category : #accessing }
GtRrMqServer >> stompMqAdditonalOptionsFor: aGtRrJobContext [
	"Answer the addtional command line options for workers using RabbitMQ"
	| mqLargeMessageUrl |

	mqLargeMessageUrl := aGtRrJobContext job propertyAt: 'mqLargeMessageDirectory'
		ifPresent: [ :aUrl | aUrl ]
		ifAbsent: [ (FileLocator imageDirectory resolve / 'MQ') asZnUrl ].
	mqLargeMessageUrl asFileReference ensureCreateDirectory.
	^ Array streamContents: [ :aStream |
		aStream
			nextPut: '--connectionStrategy';
			nextPut: 'stompMq';
			nextPut: '--attribute';
			nextPut: GtRrWorker stompMqQueueNames;
			nextPut: self stompMqQueueNamesAttribute;
			nextPut: '--attribute';
			nextPut: 'mqLargeMessageUrl';
			nextPut: mqLargeMessageUrl asString ]
]

{ #category : #accessing }
GtRrMqServer >> stompMqQueueNames [
	"Answer the queue names as passed to the worker on the command line.
	29.05.25 temporary backward compatibility"
	
	^ self stompMqQueueNamesAttribute
]

{ #category : #accessing }
GtRrMqServer >> stompMqQueueNamesAttribute [
	"Answer the queue names as passed to the worker on the command line"
	
	^ String streamContents: [ :sStream |
		sStream 
			<< self runnerControlChannelDefinition stompName;
			<< ':';
			<< self taskQueueDefinition stompName;
			<< ':';
			<< self taskResultDefinition stompName ]
]

{ #category : #'start - stop' }
GtRrMqServer >> stop [
	"Stop the processor, waiting for its subscriptions to be gone, and delete the receiver's queues.
	If the broker can't be reached the queues are left to expire, see GtRrStompMqProcessor class>>#queueTtl."
	
	[self isRunning
		ifTrue: 
			[mqProcessor stop.
			mqProcessor waitForStop].
	[self deleteQueues] on: NetworkError , SocketError , ZnIncomplete
		do: 
			[:ex |
			(GtRrMqQueueDeletionFailedSignal new)
				queuePrefix: queuePrefix;
				exception: ex;
				emit]]
			ensure: [self reset]
]

{ #category : #'start - stop' }
GtRrMqServer >> stopRequested [
	"The remote runner isn't stopped by the MQ.  Do nothing."
]

{ #category : #'as yet unclassified' }
GtRrMqServer >> stopWorker: workerId [

	self isRunning ifFalse: [ ^ self ].
	mqProcessor sendGtMessage: GtRrRunnerQuitMessage new 
		to: (GtRrStompMqProcessor workerControlDefinitionFor: workerId).
]

{ #category : #accessing }
GtRrMqServer >> taskQueueBaseName [
	"Answer the name of the task queue of this server, unique to the host and server instance"
	^queuePrefix , '_task_queue'
]

{ #category : #accessing }
GtRrMqServer >> taskQueueDefinition [
	"Answer the cached definition of the task queue, built from #taskQueueBaseName."
	^taskQueueDefinition
		ifNil: 
			[taskQueueDefinition := GtRrStompMqProcessor
						taskQueueDefinitionFor: self taskQueueBaseName]
]

{ #category : #accessing }
GtRrMqServer >> taskResultBaseName [
	"Answer the name of the task result queue of this server, unique to the host and server instance"
	^queuePrefix , '_task_result'
]

{ #category : #accessing }
GtRrMqServer >> taskResultDefinition [
	"Answer the cached definition of the task result queue, built from #taskResultBaseName."
	^taskResultDefinition
		ifNil: 
			[taskResultDefinition := GtRrStompMqProcessor
						taskResultDefinitionFor: self taskResultBaseName]
]
