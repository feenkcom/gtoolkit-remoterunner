Class {
	#name : #GtRrMqWorkerConnectionStrategy,
	#superclass : #GtRrWorkerConnectionStrategy,
	#instVars : [
		'nextTask',
		'nextTaskSemaphore',
		'mqProcessor',
		'ackFrame',
		'taskResultName',
		'largeMessageUrl',
		'runnerControlChannelDefinition',
		'taskQueueDefinition',
		'slotMutex'
	],
	#category : #'RemoteRunner-MQ-Worker'
}

{ #category : #commands }
GtRrMqWorkerConnectionStrategy >> commandCurrentTaskContextId [

	^ mqProcessor sendRpcBlockClosure: [ :mqMessage :gtProcessor :owner |
		owner worker ]
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> completeTask: aTaskContext [
	"Acknowledge aTaskContext's message so that the MQ server can deliver the next task.
	Only the task in the slot owns the ack frame: a late or duplicate report of another task leaves the slot alone and writes nothing.
	The slot is cleared before the frame is written, as the next task may be delivered as soon as the frame is received."
	| isCurrentTask currentAckFrame |
	slotMutex critical: 
			[isCurrentTask := nextTask notNil
						and: [nextTask taskContextId = aTaskContext taskContextId].
			isCurrentTask
				ifTrue: 
					[currentAckFrame := ackFrame.
					nextTask := ackFrame := nil]].
	isCurrentTask
		ifTrue: [currentAckFrame ifNotNil: [mqProcessor write: currentAckFrame]]
		ifFalse: 
			[(GtRrMqStaleTaskReportSignal new)
				taskContextId: aTaskContext taskContextId;
				taskId: aTaskContext taskId;
				jobId: aTaskContext jobId;
				emit]
]

{ #category : #'api - running' }
GtRrMqWorkerConnectionStrategy >> connectDuring: aBlock [
	"Evaluate aBlock passing in a connected PharoLinkApplication"

	^ aBlock value: self
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> currentTaskContext [
	^slotMutex critical: [nextTask]
]

{ #category : #actions }
GtRrMqWorkerConnectionStrategy >> evaluateOnRunner: aCleanBlock arguments: args [
	"Pass the supplied block to the RemoteRunner for evaluation.
	The block format is: [ :remoteRunner :args | ... ].
	No response is received."

	mqProcessor
		sendBlockClosure: [ :mqMessage :aGtRrProcessor :anOwner :arguments |
			arguments first valueWithArguments:
				{ anOwner. arguments allButFirst } ]
		arguments: { aCleanBlock }, args
		to: runnerControlChannelDefinition.
]

{ #category : #'as yet unclassified' }
GtRrMqWorkerConnectionStrategy >> handleMqListenerException: closingException source: aMqProcessor [
	"Shut down the worker (and potentially exit the image)"

	"If the mqProcessor has changed it has been manually reset,
	do nothing."
	mqProcessor == aMqProcessor ifFalse: [ ^ self ].
	aMqProcessor isStopping ifTrue: [ ^ self ].
	aMqProcessor privateStop.
	self error: aMqProcessor defaultListenerExceptionMessage.
]

{ #category : #'as yet unclassified' }
GtRrMqWorkerConnectionStrategy >> initialize [
	super initialize.
	nextTaskSemaphore := Semaphore new.
	slotMutex := Mutex new.
	mqProcessor := GtRrStompMqProcessor new owner: self
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> largeMessageUrl [
	^largeMessageUrl
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> largeMessageUrl: aZnUrl [
	largeMessageUrl := aZnUrl
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> localAddressString [

	^ mqProcessor localAddressString
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqHostName [

	^ mqProcessor mqHostName
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqHostName: aString [

	mqProcessor mqHostName: aString
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqPassword [

	^ mqProcessor mqPassword
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqPassword: aString [

	mqProcessor mqPassword: aString
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqPort [

	^ mqProcessor mqPort
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqPort: anInteger [

	mqProcessor mqPort: anInteger
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> mqProcessor: aGtRrStompMqProcessor [
	"Set the processor used to communicate with the MQ server.
	Examples use this to install a recorder in place of a connected processor."
	mqProcessor := aGtRrStompMqProcessor
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqUsername [

	^ mqProcessor mqUsername
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> mqUsername: aString [

	mqProcessor mqUsername: aString
]

{ #category : #'as yet unclassified' }
GtRrMqWorkerConnectionStrategy >> nextTask [
	"Wait for the next task to be delivered, notify the runner that it has started and answer it.
	A signal without a task in the slot means the slot bookkeeping is broken: fail explicitly rather than waiting again, so the log names the problem."
	| task |
	GtRrWorkerWaitForTaskAnnouncement new emit.
	nextTaskSemaphore wait.
	task := slotMutex critical: [nextTask].
	task
		ifNil: [^self error: 'Task semaphore signalled without a delivered task'].
	mqProcessor sendGtMessage: ((GtRrWorkerTaskStartedMessage new)
				taskContextId: task taskContextId;
				taskId: task taskId;
				jobId: task jobId;
				workerId: worker uid)
		to: self taskResultDefinition.
	^task
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> registerWith: myself [
	| registerMessage result promise |

	GtRrWorkerRegisterStartingSignal new emit.
	worker syncChangesWith: myself.
	registerMessage := GtRrWorkerRegisterMessage new 
		attributes: worker attributes.
	promise := mqProcessor sendCommandRpcMessage: registerMessage 
		to: self runnerControlChannelDefinition 
		response: self workerControlDefinition.
	promise wait
		then: [ :aResult | result := aResult ]
		otherwise: [ result := false ].
	result ifFalse: [ worker
		stop;
		logAndQuit: 'Registration Rejected' ].
	GtRrWorkerRegisterCompletedSignal new emit.
]

{ #category : #'api - running' }
GtRrMqWorkerConnectionStrategy >> rejectRedeliveredTask: task ackFrame: anAckFrame [
	"Tasks are typically redelivered because the original worker died or lost connection.
	Mark the task as failed and notify the runner so it can decide what to do based on the retry strategy.
	The redelivered task is never run, so its frame is acknowledged directly, leaving the slot of any running task untouched."
	self sendTaskFailed: task with: (Error new messageText: 'Task redelivered').
	mqProcessor write: anAckFrame
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> remoteAddressString [

	^ mqProcessor remoteAddressString
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> retrieveChangesFromServerWith: myself [ 
	| events encodedChangesMessage promise |


	GtRrWorkerRetrieveChangesStartingSignal new
		workerId: worker uid;
		emit.
	encodedChangesMessage := GtRrWorkerEncodedChangesMessage new 
		workerId: worker uid;
		headReference: GtRrChangesSync headReference.
	promise := mqProcessor sendCommandRpcMessage: encodedChangesMessage 
		to: self runnerControlChannelDefinition 
		response: self workerControlDefinition.
	promise wait
		then: [ :aResult | events := aResult ]
		otherwise: [ :ex | self error: 'Unable to retrieve changes: ', ex messageText ].
	GtRrWorkerRetrieveChangesCompletedSignal new
		workerId: worker uid;
		emit.
	
	^ events
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> runnerControlChannelDefinition [

	^ runnerControlChannelDefinition ifNil: 
		[ | stompName basename |
		stompName := (':' split: (worker attributes at: GtRrWorker stompMqQueueNames)) first.
		basename := ('/' split: stompName) last.
		runnerControlChannelDefinition := GtRrStompMqProcessor runnerControlChannelDefinitionFor: basename ]
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> runnerControlChannelStompName [

	^ self runnerControlChannelDefinition stompName
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> sendHeartbeat [
	| start end heartbeatMessage |

	start := Time microsecondClockValue.
	GtRrWorkerHeatbeatStartingSignal new emit.
	worker lastHeartbeat: DateAndTime now.
	heartbeatMessage := GtRrWorkerHeatbeatMessage new workerId: worker uid.
	mqProcessor sendGtMessage: heartbeatMessage to: self runnerControlChannelDefinition.
	end := Time microsecondClockValue.
	GtRrWorkerHeartbeatCompletedSignal new
		milliseconds: ((end - start) / 1000) rounded;
		emit.
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> sendTaskFailed: aTaskContext with: anError [
	"Notify the runner that aTaskContext failed with anError.
	The ack frame is not touched."
	| taskFailedMessage executionData |
	(GtRrWorkerTaskCompletedSignal new)
		taskId: aTaskContext taskId;
		message: 'ERROR: ' , anError printString;
		emit.
	executionData := self executionDataFromTaskContext: aTaskContext.
	executionData errorDetails: ((GtRrErrorDetails new)
				errorMessage: (anError messageText ifEmpty: [anError printString]);
				trace: anError stackString).
	taskFailedMessage := (GtRrWorkerTaskFailedMessage new)
				taskContextId: aTaskContext taskContextId;
				workerId: worker uid;
				jobId: aTaskContext jobId;
				taskId: aTaskContext taskId;
				executionData: executionData.
	mqProcessor sendGtMessage: taskFailedMessage to: self taskResultDefinition
]

{ #category : #'api - running' }
GtRrMqWorkerConnectionStrategy >> setNextTask: aGtRrTask ackFrame: anAckFrame [
	"Save the supplied task & ackFrame and notify the worker that the task is available.
	The ackFrame will be sent back to the MQ to notify it that the task is complete and the next one can be delivered.
	The semaphore is signalled after the slot is released, so that the woken task process can read the slot immediately.
	An occupied slot is detected under the mutex, but the error is signalled after releasing it, so that error handling doesn't hold the slot."
	| runningTask |
	slotMutex critical: 
			[nextTask
				ifNil: 
					[nextTask := aGtRrTask.
					ackFrame := anAckFrame]
				ifNotNil: [runningTask := nextTask]].
	runningTask
		ifNotNil: 
			[^self
				error: 'Task ' , aGtRrTask taskId asString , ' delivered while '
						, runningTask taskId asString , ' is still running'].
	nextTaskSemaphore signal
]

{ #category : #Sysext }
GtRrMqWorkerConnectionStrategy >> socketAddress: aString [

	self 
		mqHostName: (GtRrStompMqProcessor hostNameFrom: aString);
		mqPort: (GtRrStompMqProcessor portFrom: aString).
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> start [

	mqProcessor
		commandChannelDefinition: self workerControlDefinition;
		messageChannelDefinition: self taskQueueDefinition.
	largeMessageUrl ifNotNil: [ mqProcessor largeMessageUrl: largeMessageUrl ].
	mqProcessor start.
	worker attributes
		at: #workerIpAddress
		ifAbsentPut: [ mqProcessor localAddress ].
	worker registerWith: self.
	mqProcessor subscribeToTaskMessages.
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> stop [

	mqProcessor ifNotNil: [ mqProcessor stop ].
	mqProcessor := nil.
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> stopRequested [

	mqProcessor setStopRequested.
	worker stop.
]

{ #category : #naming }
GtRrMqWorkerConnectionStrategy >> strategyName [

	^ #mqConnectionStrategy
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> taskDone: aTaskContext with: anObject [
	| taskDoneMessage |
	(GtRrWorkerTaskCompletedSignal new)
		taskId: aTaskContext taskId;
		message: 'Success: ' , anObject printString;
		emit.
	taskDoneMessage := (GtRrWorkerTaskDoneMessage new)
				taskContextId: aTaskContext taskContextId;
				workerId: worker uid;
				jobId: aTaskContext jobId;
				taskId: aTaskContext taskId;
				executionData: (self executionDataFromTaskContext: aTaskContext);
				result: anObject.
	mqProcessor sendGtMessage: taskDoneMessage to: self taskResultDefinition.
	self completeTask: aTaskContext
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> taskFailed: aTaskContext with: anError [
	self sendTaskFailed: aTaskContext with: anError.
	self completeTask: aTaskContext
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> taskQueueDefinition [

	^ taskQueueDefinition ifNil: 
		[ | stompName basename |
		stompName := (':' split: (worker attributes at: GtRrWorker stompMqQueueNames)) second.
		basename := ('/' split: stompName) last.
		taskQueueDefinition := GtRrStompMqProcessor taskQueueDefinitionFor: basename ]
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> taskQueueStompName [

	^ self taskQueueDefinition stompName
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> taskResultDefinition [

	^ taskResultName ifNil: 
		[ | stompName basename |
		stompName := (':' split: (worker attributes at: GtRrWorker stompMqQueueNames)) third.
		basename := ('/' split: stompName) last.
		taskResultName := GtRrStompMqProcessor taskResultDefinitionFor: basename ]
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> taskResultStompName [

	^ self taskResultDefinition stompName
]

{ #category : #'start-stop' }
GtRrMqWorkerConnectionStrategy >> taskSubscriptionId [
	^ 'task-', worker uid
]

{ #category : #private }
GtRrMqWorkerConnectionStrategy >> unregisterWith: aPharoLinkApplication [

	self notYetImplemented.
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> workerControlDefinition [

	^ GtRrStompMqProcessor workerControlDefinitionFor: worker uid.
]

{ #category : #accessing }
GtRrMqWorkerConnectionStrategy >> workerControlTopicName [

	^ GtRrStompMqProcessor workerControlTopicNameFor: worker uid.
]
