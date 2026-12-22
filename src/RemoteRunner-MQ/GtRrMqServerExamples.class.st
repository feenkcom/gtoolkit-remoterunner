Class {
	#name : #GtRrMqServerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-MQ'
}

{ #category : #private }
GtRrMqServerExamples >> baseNamesOf: aGtRrMqServer [
	^
	{aGtRrMqServer runnerControlChannelBaseName.
	aGtRrMqServer taskQueueBaseName.
	aGtRrMqServer taskResultBaseName}
]

{ #category : #examples }
GtRrMqServerExamples >> deleteQueuesDoesNothingInAnotherSession [
	"A server started in another image session, e.g. a copy saved with a running runner and reused as a worker, must not delete the live server's queues.
	The unresolvable host makes the example fail if the broker were contacted."
	<gtExample>
	<return: #GtRrMqServer>
	| server |
	server := GtRrMqServer new.
	server mqHostName: 'gtrr-no-broker.invalid'.
	server startSession: Smalltalk session class new.
	self deny: server isInStartSession.
	server deleteQueues.
	^server
]

{ #category : #examples }
GtRrMqServerExamples >> deleteQueuesDoesNothingWhenNeverStarted [
	"A server that was never started has no queues to delete and doesn't contact the broker.
	The unresolvable host makes the example fail if the broker were contacted."
	<gtExample>
	<return: #GtRrMqServer>
	| server |
	server := GtRrMqServer new.
	server mqHostName: 'gtrr-no-broker.invalid'.
	self deny: server isInStartSession.
	server deleteQueues.
	^server
]

{ #category : #examples }
GtRrMqServerExamples >> queueNamesStartWithHostAndFitRabbitMqLimit [
	"The queue names start with the host name and stay within the RabbitMQ limit of 255 bytes."
	<gtExample>
	<return: #GtRrMqServer>
	| server hostPrefix |
	server := GtRrMqServer new.
	hostPrefix := NetNameResolver localHostName , '_'.
	(self baseNamesOf: server) do: 
			[:each |
			self assert: (each beginsWith: hostPrefix).
			self assert: each utf8Encoded size <= 255].
	^server
]

{ #category : #examples }
GtRrMqServerExamples >> serversHaveDistinctQueueNames [
	"Two servers on the same host use different queues, so several runners can share a host and a broker."
	<gtExample>
	<return: #GtRrMqServer>
	| serverA serverB namesA namesB |
	serverA := GtRrMqServer new.
	serverB := GtRrMqServer new.
	namesA := self baseNamesOf: serverA.
	namesB := self baseNamesOf: serverB.
	namesA with: namesB do: [:nameA :nameB | self deny: nameA equals: nameB].
	self assert: namesA asSet size equals: 3.
	^serverB
]

{ #category : #examples }
GtRrMqServerExamples >> stompMqQueueNamesAttributeSplitsIntoQueueNames [
	"A worker given the server's queue names attribute finds the server's queues."
	<gtExample>
	<return: #GtRrMqServer>
	| server worker strategy |
	server := GtRrMqServer new.
	strategy := GtRrMqWorkerConnectionStrategy new.
	worker := GtRrWorker new.
	worker attributes at: GtRrWorker stompMqQueueNames
		put: server stompMqQueueNamesAttribute.
	worker connectionStrategy: strategy.
	self assert: strategy runnerControlChannelDefinition basename
		equals: server runnerControlChannelBaseName.
	self assert: strategy taskQueueDefinition basename
		equals: server taskQueueBaseName.
	self assert: strategy taskResultDefinition basename
		equals: server taskResultBaseName.
	^server
]

{ #category : #examples }
GtRrMqServerExamples >> stopWithUnreachableBrokerEmitsSignal [
	"A server whose broker can't be reached while deleting its queues still stops, and reports the failure as a signal.
	The unresolvable host fails at once with a NameLookupFailure."
	<gtExample>
	<return: #GtRrMqServer>
	| server logger |
	server := GtRrMqServer new.
	server mqHostName: 'gtrr-no-broker.invalid'.
	server startSession: Smalltalk session.
	self assert: server isInStartSession.
	logger := MemoryLogger new.
	logger runFor: GtRrMqQueueDeletionFailedSignal during: [server stop].
	self assert: logger recordings size equals: 1.
	self assert: (logger recordings first exception isKindOf: NetworkError).
	self assert: logger recordings first queuePrefix
		equals: (server taskQueueBaseName copyReplaceAll: '_task_queue' with: '').
	^server
]
